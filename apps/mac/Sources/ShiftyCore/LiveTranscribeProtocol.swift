import Foundation

/// Messages for OpenAI's live transcription: sound goes up while someone talks, words come back.
/// Checked 2026-12-21 at developers.openai.com/api/docs/guides/realtime-transcription.
public enum LiveTranscribeProtocol {
    public enum Event: Equatable, Sendable {
        case ready
        case delta(item: String, text: String)
        case completed(item: String, text: String)
        /// This piece could not be turned into words.
        case failed(item: String)
        /// Our message with this id was not accepted. Empty when the server does not say which.
        case rejected(id: String)
        case other
    }

    /// The names are only hints, so the model writes "Shifty" and "Downloads" rather than words that sound alike.
    public static func setup(keywords: [String], language: String?) throws -> String {
        var transcription: [String: Any] = [
            "model": ModelPricing.liveTranscriptionModel, "delay": "low",
            "prompt": "Someone talking to Shifty, an assistant on their Mac. They ask about what is on the screen, or ask it to open, click, type or find things. They may spell a name letter by letter; write each spelled letter as a capital joined by hyphens, like F-I-S-A-Y-O. Spelled letters can sound like short words, such as “if” for F, “is” for S or “why” for Y: write them as letters.",
            "keywords": clean(keywords),
        ]
        if let language, language.count == 2 { transcription["languages"] = [language] }
        return try json(["type": "session.update", "event_id": "setup", "session": ["type": "transcription", "audio": ["input": [
            "format": ["type": "audio/pcm", "rate": Int(Recording.sampleRate)], "transcription": transcription, "turn_detection": NSNull(),
        ]]]])
    }

    public static func sound(_ samples: [Int16]) throws -> String {
        let bytes = samples.withUnsafeBytes { Data($0) } // every supported Mac is little-endian, as is the API
        return try json(["type": "input_audio_buffer.append", "audio": bytes.base64EncodedString()])
    }

    /// Asks for the final words of everything sent since the last time.
    public static let commitID = "commit"
    public static let commit = #"{"type":"input_audio_buffer.commit","event_id":"commit"}"#

    public static func event(from text: String) -> Event {
        struct Message: Decodable {
            struct Failure: Decodable { let event_id: String? }
            let type: String, item_id: String?, delta: String?, transcript: String?, error: Failure?
        }
        guard let message = try? JSONDecoder().decode(Message.self, from: Data(text.utf8)) else { return .other }
        let item = message.item_id ?? ""
        return switch message.type {
        case "session.updated": .ready
        case "conversation.item.input_audio_transcription.delta": .delta(item: item, text: message.delta ?? "")
        case "conversation.item.input_audio_transcription.completed": .completed(item: item, text: message.transcript ?? "")
        case "conversation.item.input_audio_transcription.failed": .failed(item: item)
        case "error": .rejected(id: message.error?.event_id ?? "")
        default: .other
        }
    }

    /// The API refuses the whole list when one name holds these characters.
    private static func clean(_ keywords: [String]) -> [String] {
        var seen: Set<String> = []
        return keywords.map { String($0.unicodeScalars.filter { !"<>".unicodeScalars.contains($0) && !CharacterSet.controlCharacters.contains($0) }).trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && $0.count <= 40 && seen.insert($0.lowercased()).inserted }.prefix(40).map { $0 }
    }

    private static func json(_ object: [String: Any]) throws -> String {
        String(decoding: try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]), as: UTF8.self)
    }
}

/// The words of one question, which may arrive in several pieces, each first as a draft and then final.
public struct LiveTranscript: Equatable, Sendable {
    private var order: [String] = []
    private var pieces: [String: String] = [:]
    private var final: Set<String> = []

    public init() {}

    public mutating func draft(_ item: String, adding text: String) {
        guard !final.contains(item) else { return }
        if pieces[item] == nil { order.append(item) }
        pieces[item, default: ""] += text
    }

    public mutating func settle(_ item: String, _ text: String) {
        if pieces[item] == nil { order.append(item) }
        pieces[item] = text
        final.insert(item)
    }

    public var text: String {
        order.compactMap { pieces[$0]?.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }.joined(separator: " ")
    }
}
