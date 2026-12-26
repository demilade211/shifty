import Foundation
import ShiftyCore

enum AssistantError: Error, Equatable {
    case noKey, badKey, noCredit, busy, offline, limitReached, screenPermission, captureFailed, microphonePermission, speechPermission, dictationOff, noSpeechRecognition, accessibilityPermission, takenOver, taskLimit, noMicrophone, notHeard, unusable, refused, server(Int)

    /// Whether the pop-up offers a button that fixes it.
    var hasFix: Bool {
        switch self {
        case .noKey, .badKey, .limitReached, .accessibilityPermission, .microphonePermission, .speechPermission, .dictationOff, .screenPermission: true
        default: false
        }
    }

    var message: String {
        switch self {
        case .noKey: "Add your OpenAI API key in Settings to start asking."
        case .badKey: "OpenAI did not accept your API key. Check it in Settings."
        case .noCredit: "Your OpenAI account is out of credit. Add some on OpenAI's billing page."
        case .busy: "OpenAI is limiting requests right now. Wait a moment and try again."
        case .offline: "Could not reach OpenAI. Check your internet connection and try again."
        case .limitReached: "You have reached your monthly spending limit. Raise it in Settings to continue."
        case .screenPermission: "Shifty needs permission to see your screen. Turn on Shifty in the list, then reopen it."
        case .captureFailed: "Could not take a picture of this display. Try again."
        case .microphonePermission: "Shifty needs the microphone to hear you. Allow it, then hold Command+Up Arrow again."
        case .speechPermission: "To hear its name, Shifty needs Speech Recognition. Turn on Shifty in the list, then switch listening on again."
        case .dictationOff: "To hear its name, Shifty needs Dictation on this Mac. Turn on Dictation in Keyboard settings, then press Control+Option+L again."
        case .noSpeechRecognition: "This Mac cannot recognise speech by itself. Hold Command+Up Arrow to talk instead."
        case .accessibilityPermission: "To click and type for you, Shifty needs Accessibility. Turn on Shifty in the list, then ask again."
        case .takenOver: "You took over, so I stopped. Ask me to carry on when you are ready."
        case .taskLimit: "This is taking longer than it should, so I stopped. Tell me how to continue."
        case .noMicrophone: "No working microphone was found. Check your sound input in System Settings."
        case .notHeard: "I did not hear anything. Please try again."
        case .unusable: "The reply could not be read. Try asking again."
        case .refused: "OpenAI's model declined to answer that."
        case .server(let status): "OpenAI returned an error (\(status)). Try again shortly."
        }
    }
}

struct OpenAIClient {
    var base = URL(string: "https://api.openai.com/v1")!

    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral // keeps no cache or cookies on disk
        configuration.timeoutIntervalForRequest = 60
        return URLSession(configuration: configuration)
    }()

    private struct Failure: Decodable {
        struct Detail: Decodable { let code: String? }
        let error: Detail?
    }

    /// Opens the connection early, without the key or any content, so the first question does not wait for it.
    func warmUp() {
        var request = URLRequest(url: base.appending(path: "responses"))
        request.httpMethod = "HEAD"
        Self.session.dataTask(with: request).resume()
    }

    /// Sends the request and hands over each event as it arrives.
    func stream(_ body: Data, key: String, onEvent: @MainActor (AskProtocol.StreamEvent) throws -> Void) async throws {
        try await send(body, to: "responses", type: "application/json", key: key) { bytes in
            for try await line in bytes.lines {
                if let event = AskProtocol.event(fromLine: line) { try await onEvent(event) }
            }
        }
    }

    /// One reply, whole, for small text-only requests.
    func respond(_ body: Data, key: String) async throws -> Data {
        try await send(body, to: "responses", type: "application/json", key: key, read: Self.collect)
    }

    /// Turns speech into text.
    func transcribe(_ wav: Data, key: String) async throws -> String {
        let boundary = UUID().uuidString
        let body = TranscribeProtocol.requestBody(wav: wav, boundary: boundary)
        let data = try await send(body, to: "audio/transcriptions", type: "multipart/form-data; boundary=\(boundary)", key: key, read: Self.collect)
        guard let text = TranscribeProtocol.text(from: data) else { throw AssistantError.unusable }
        return text
    }

    private func send<T: Sendable>(
        _ body: Data, to path: String, type: String, key: String, read: (URLSession.AsyncBytes) async throws -> T
    ) async throws -> T {
        var request = URLRequest(url: base.appending(path: path))
        request.httpMethod = "POST"
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.setValue(type, forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        do {
            let (bytes, response) = try await Self.session.bytes(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard 200..<300 ~= status else { throw Self.error(status: status, body: try await Self.collect(bytes)) }
            return try await read(bytes)
        } catch let error as URLError {
            if error.code == .cancelled { throw CancellationError() }
            throw AssistantError.offline
        }
    }

    private static func collect(_ bytes: URLSession.AsyncBytes) async throws -> Data {
        var data = Data()
        for try await byte in bytes.prefix(100_000) { data.append(byte) }
        return data
    }

    private static func error(status: Int, body: Data) -> AssistantError {
        switch status {
        case 401, 403: return .badKey
        case 429:
            let code = (try? JSONDecoder().decode(Failure.self, from: body))?.error?.code
            return code == "insufficient_quota" ? .noCredit : .busy
        default: return .server(status)
        }
    }
}
