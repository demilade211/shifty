import AppKit
import os
import ShiftyCore

/// OpenAI's live transcription of one question. It hears far better than the Mac, so it is used
/// for everything after the name. The Mac's own words stand in whenever this one fails.
@MainActor
final class CloudWords {
    private enum Piece: Sendable { case setup([String]), sound([Int16]), commit }

    private(set) var words = ""
    /// The connection broke or was refused. Nothing more will come.
    private(set) var hasFailed = false
    var onChange: () -> Void = {}
    let openedAt = ContinuousClock.now

    private var transcript = LiveTranscript()
    private var isReady = false, isClosed = false
    private var pending = 0
    private var askedAt = ContinuousClock.now
    private var socket: URLSessionWebSocketTask?
    private var work: Task<Void, Never>?
    private let onSpend: (Double) -> Void
    private nonisolated let pieces: AsyncStream<Piece>.Continuation
    private nonisolated let sent = OSAllocatedUnfairLock(initialState: 0)

    private static let session = URLSession(configuration: .ephemeral)
    private static var language: String? { Locale.current.language.languageCode?.identifier }
    /// Give up on final words after this long, and use what there is.
    private static let patience = Duration.seconds(3)

    /// Connects at once but sends no sound, which costs nothing.
    init(base: URL, key: @escaping @Sendable () async -> String?, onSpend: @escaping (Double) -> Void) {
        self.onSpend = onSpend
        let (stream, pieces) = AsyncStream<Piece>.makeStream()
        self.pieces = pieces
        work = Task { [weak self] in
            do {
                guard let key = await key(), let request = Self.request(base: base, key: key) else { throw AssistantError.noKey }
                try Task.checkCancellation()
                let socket = Self.session.webSocketTask(with: request)
                self?.socket = socket
                socket.resume()
                try await socket.send(.string(LiveTranscribeProtocol.setup(keywords: ["Shifty"], language: Self.language)))
                let sending = Task.detached {
                    for await piece in stream {
                        let message = switch piece {
                        case .setup(let names): try LiveTranscribeProtocol.setup(keywords: names, language: await Self.language)
                        case .sound(let samples): try LiveTranscribeProtocol.sound(samples)
                        case .commit: LiveTranscribeProtocol.commit
                        }
                        try await socket.send(.string(message))
                    }
                }
                defer { sending.cancel() }
                while case .string(let text) = try await socket.receive() { self?.receive(LiveTranscribeProtocol.event(from: text)) }
            } catch {}
            self?.fail()
        }
    }

    private static func request(base: URL, key: String) -> URLRequest? {
        var parts = URLComponents(url: base.appending(path: "realtime"), resolvingAgainstBaseURL: false)
        parts?.scheme = base.scheme == "http" ? "ws" : "wss"
        parts?.queryItems = [URLQueryItem(name: "intent", value: "transcription")]
        guard let url = parts?.url else { return nil }
        var request = URLRequest(url: url)
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        return request
    }

    private func receive(_ event: LiveTranscribeProtocol.Event) {
        guard !isClosed else { return }
        switch event {
        case .ready: isReady = true
        case .delta(let item, let text): transcript.draft(item, adding: text)
        case .completed(let item, let text):
            transcript.settle(item, text)
            pending = max(0, pending - 1)
        case .failed: pending = max(0, pending - 1)
        case .rejected(LiveTranscribeProtocol.commitID): pending = max(0, pending - 1)
        case .rejected: if !isReady { fail() } // later on it is only the hints, and the first setup still holds
        case .other: return
        }
        words = transcript.text
        onChange()
    }

    private func fail() {
        guard !isClosed, !hasFailed else { return }
        hasFailed = true
        onChange()
    }

    /// Names that are likely to be said now. Call when the question begins.
    func expect(_ names: [String]) { pieces.yield(.setup(names)) }

    /// Called on the audio thread.
    nonisolated func append(_ samples: [Int16]) {
        guard !samples.isEmpty else { return }
        sent.withLock { $0 += samples.count }
        pieces.yield(.sound(samples))
    }

    /// It has gone quiet, so ask for the final words.
    func settle() {
        guard !hasFailed else { return }
        if pending == 0 { askedAt = .now }
        pending += 1
        pieces.yield(.commit)
    }

    /// Final words are on their way.
    var isWaiting: Bool { !hasFailed && pending > 0 && !isOverdue }
    var isOverdue: Bool { pending > 0 && ContinuousClock.now - askedAt > Self.patience }

    /// Finds out whether an unused connection still works.
    func ping() {
        guard let socket, isReady else { return }
        socket.sendPing { @Sendable [weak self] error in
            if error != nil { Task { @MainActor in self?.fail() } }
        }
    }

    func close() {
        guard !isClosed else { return }
        isClosed = true
        onChange = {}
        pieces.finish()
        work?.cancel()
        socket?.cancel(with: .normalClosure, reason: nil)
        let seconds = Double(sent.withLock { $0 }) / Recording.sampleRate
        if seconds > 0 { onSpend(ModelPricing.liveTranscriptionCost(seconds: seconds)) }
    }
}

/// Hands out connections for accurate dictation. While listening for the name it keeps one open and
/// silent, because connecting takes 1.3 to 2 seconds.
@MainActor
final class Dictation {
    private let preferences: Preferences
    private let base: URL
    private let key: @Sendable () async -> String?
    private var spare: CloudWords?
    private var timer: Timer?
    private var wakeObserver: NSObjectProtocol?

    init(preferences: Preferences, base: URL, key: @escaping @Sendable () async -> String?) {
        self.preferences = preferences
        self.base = base
        self.key = key
    }

    private var isAllowed: Bool { preferences.usesAccurateDictation && preferences.canSpend }

    /// A connection for one question, or nil when the Mac's own words must do.
    func begin() -> CloudWords? {
        guard isAllowed else { return nil }
        let words = spare.flatMap { $0.hasFailed ? nil : $0 } ?? connect()
        spare = nil
        words.expect(["Shifty"] + preferences.knownNames + Self.windowTitles + Self.likelyNames)
        if timer != nil { Task { refresh() } }
        return words
    }

    var keepsSpare = false {
        didSet {
            guard keepsSpare != oldValue else { return }
            timer?.invalidate()
            timer = nil
            wakeObserver.map(NSWorkspace.shared.notificationCenter.removeObserver)
            wakeObserver = nil
            guard keepsSpare else { return dropSpare() }
            let timer = Timer(timeInterval: 30, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.refresh() } }
            timer.tolerance = 5
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
            // Connections do not survive sleep.
            wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.dropSpare(); self?.refresh() }
            }
            refresh()
        }
    }

    /// OpenAI ends a connection after an hour, so replace it well before.
    private func refresh() {
        if let spare, !isAllowed || spare.hasFailed || ContinuousClock.now - spare.openedAt > .seconds(1500) { dropSpare() }
        if let spare { spare.ping() } else if keepsSpare, isAllowed { spare = connect() }
    }

    private func dropSpare() {
        spare?.close()
        spare = nil
    }

    private func connect() -> CloudWords {
        CloudWords(base: base, key: key) { [preferences] in preferences.recordSpend($0) }
    }

    /// The titles of the windows on screen, such as a video or a document, cut into names. Shifty may see
    /// these, since it has Screen Recording; they go only to the dictation of this question.
    private static var windowTitles: [String] {
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        let mine = ProcessInfo.processInfo.processIdentifier
        let titles = windows.filter { ($0[kCGWindowLayer as String] as? Int) == 0 && ($0[kCGWindowOwnerPID as String] as? Int32) != mine }
            .compactMap { $0[kCGWindowName as String] as? String }.prefix(6)
        return titles.flatMap { title in
            title.components(separatedBy: CharacterSet(charactersIn: "-—–|·•:")).map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { $0.count >= 3 && $0.count <= 40 }
        }
    }

    /// The usual folders and the apps that are open.
    private static var likelyNames: [String] {
        ["Finder", "Downloads", "YouTube", "Google", "Documents", "Desktop", "Applications", "Trash", "System Settings", "Safari", "Chrome", "WhatsApp"]
            + NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }.compactMap(\.localizedName)
    }
}
