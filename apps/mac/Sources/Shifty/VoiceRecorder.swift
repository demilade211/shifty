import AppKit
import AVFoundation
import os
import ShiftyCore
import Speech

/// Records the microphone into memory while the talk shortcut is held.
@MainActor
protocol VoiceRecording: AnyObject {
    /// `onWords` gets the words so far, as they are said, when that is possible.
    func start(dictation: Dictation, onWords: @escaping @MainActor (String) -> Void) throws
    func stop() -> Recording
    /// Stops and waits a moment for the final words. They are empty when there are none.
    func finish() async -> SpokenWords
}

struct SpokenWords {
    var recording = Recording(), words = ""
    /// The words came from OpenAI, not from this Mac.
    var isAccurate = false
}

@MainActor
final class VoiceRecorder: VoiceRecording {
    private var engine: AVAudioEngine?
    private var stream: WordStream?
    private var words = "", areWordsFinal = false
    private var cloud: CloudWords?
    private var connecting: Task<Void, Never>?
    private var session = 0
    private let microphone = OSAllocatedUnfairLock(uncheckedState: MicrophoneState())

    private static var permission: AVAuthorizationStatus { AVCaptureDevice.authorizationStatus(for: .audio) }

    static func openPrivacySettings(_ pane: String = "Privacy_Microphone") {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") { NSWorkspace.shared.open(url) }
    }

    func start(dictation: Dictation, onWords: @escaping @MainActor (String) -> Void) throws {
        _ = stop()
        guard Self.permission == .authorized else {
            if Self.permission == .notDetermined { AVCaptureDevice.requestAccess(for: .audio) { @Sendable _ in } }
            throw AssistantError.microphonePermission
        }
        #if DEBUG
        if let path = ProcessInfo.processInfo.environment["SHIFTY_TEST_VOICE"] {
            let stream = startWords(onWords), mine = session
            microphone.withLockUnchecked { $0 = MicrophoneState(words: stream) }
            MicrophoneState.play(path, into: microphone) { [weak self] in self?.session == mine }
            return connect(dictation, onWords)
        }
        #endif
        let engine = AVAudioEngine() // a new engine each time follows a changed microphone, such as AirPods
        let input = engine.inputNode, format = input.outputFormat(forBus: 0)
        let tap = try MicrophoneState.tap(from: format, into: microphone)
        let stream = startWords(onWords)
        microphone.withLockUnchecked { $0 = MicrophoneState(words: stream) }
        input.installTap(onBus: 0, bufferSize: 4096, format: format, block: tap)
        do { try engine.start() } catch {
            input.removeTap(onBus: 0)
            _ = stop()
            throw AssistantError.noMicrophone
        }
        self.engine = engine
        connect(dictation, onWords)
    }

    private func connect(_ dictation: Dictation, _ onWords: @escaping @MainActor (String) -> Void) {
        connecting = Task { [weak self] in
            // Command+Up Arrow is also an editing shortcut, so a quick press must not send any sound.
            try? await Task.sleep(for: .milliseconds(250))
            guard let self, !Task.isCancelled, let cloud = dictation.begin() else { return }
            self.cloud = cloud
            cloud.onChange = { [weak cloud] in if let cloud, !cloud.words.isEmpty { onWords(cloud.words) } }
            microphone.withLockUnchecked {
                cloud.append($0.recording.samples)
                $0.cloud = cloud
            }
        }
    }

    /// Words while speaking are a nicety, so without permission or support there are simply none.
    private func startWords(_ onWords: @escaping @MainActor (String) -> Void) -> WordStream? {
        switch SFSpeechRecognizer.authorizationStatus() {
        case .authorized: break
        case .notDetermined:
            SFSpeechRecognizer.requestAuthorization { @Sendable _ in }
            return nil
        default: return nil
        }
        let mine = session
        stream = LiveWords.start { [weak self] update in
            guard let self, self.session == mine else { return }
            if update.isOver { self.areWordsFinal = true }
            guard let words = update.words, !words.isEmpty else { return }
            self.words = words
            if self.cloud?.words.isEmpty ?? true { onWords(words) }
        }
        return stream
    }

    func finish() async -> SpokenWords {
        connecting?.cancel()
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        microphone.withLockUnchecked { $0.words }?.endAudio()
        let mine = session
        if let cloud, microphone.withLockUnchecked({ $0.recording }).hasSpeech {
            cloud.settle()
            while cloud.isWaiting, session == mine, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(20)) }
            guard session == mine, !Task.isCancelled else { return SpokenWords() }
            if !cloud.hasFailed, !cloud.isOverdue, !cloud.words.isEmpty {
                let words = cloud.words
                return SpokenWords(recording: stop(), words: words, isAccurate: true)
            }
        }
        let deadline = ContinuousClock.now + .milliseconds(700)
        while stream != nil, !areWordsFinal, ContinuousClock.now < deadline, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(20)) }
        guard session == mine, !Task.isCancelled else { return SpokenWords() } // a new recording has begun
        let words = words
        return SpokenWords(recording: stop(), words: words)
    }

    func stop() -> Recording {
        session += 1
        words = ""
        areWordsFinal = false
        connecting?.cancel()
        connecting = nil
        cloud?.close()
        cloud = nil
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
        stream?.cancel()
        stream = nil
        return microphone.withLockUnchecked { state in
            defer { state = MicrophoneState() }
            return state.recording
        }
    }
}
