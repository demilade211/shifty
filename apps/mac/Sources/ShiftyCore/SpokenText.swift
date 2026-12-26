import Foundation

/// Speech meant to be written into whatever app has the cursor: as said ("dictate …"), or tidied
/// from loose talk into what the user means to write ("ramble …"). No screenshot is needed.
public struct SpokenText: Equatable, Sendable {
    public enum Mode: Equatable, Sendable { case asSaid, tidied }
    public let mode: Mode
    public let text: String

    public init(mode: Mode, text: String) {
        self.mode = mode
        self.text = text
    }

    /// Nil unless the words start with one of the dictation phrases.
    public static func parse(_ words: String) -> SpokenText? {
        let text = QuickCommand.clean(words)
        let lower = text.lowercased()
        let asSaid = ["dictate", "dictation", "type exactly", "write exactly", "type this exactly", "type word for word"]
        let tidied = ["ramble", "rambling", "tidy this up", "tidy this", "tidy up", "clean this up", "polish this", "write this up"]
        for (mode, starts) in [(Mode.asSaid, asSaid), (.tidied, tidied)] {
            for start in starts where lower.hasPrefix(start) {
                let rest = text.dropFirst(start.count).trimmingCharacters(in: CharacterSet(charactersIn: " ,:;.-–—"))
                guard rest.count >= 2 else { return nil }
                return SpokenText(mode: mode, text: mode == .asSaid ? lines(rest) : rest)
            }
        }
        return nil
    }

    /// "new line" and "new paragraph" said out loud become breaks.
    static func lines(_ text: String) -> String {
        var result = text
        for (said, mark) in [("new paragraph", "\n\n"), ("new line", "\n"), ("next line", "\n")] {
            result = result.replacingOccurrences(of: #" *\b"# + said + #"\b[ ,.]*"#, with: mark, options: [.regularExpression, .caseInsensitive])
        }
        return result.trimmingCharacters(in: .whitespaces)
    }

    static let tidyInstructions = """
    The user spoke loosely and wants it written properly where their cursor is. Turn their words into the text they mean to write: \
    keep their meaning, facts, names, language and tone, drop fillers, repeats and false starts, fix grammar, and use paragraphs or \
    a short list only if that is clearly what they want. Add nothing they did not say. Reply with the finished text only: no quotes, \
    no introduction, no markdown.
    """

    /// A small text-only request: no screenshot, so it costs a fraction of a cent.
    public static func tidyRequest(_ words: String, aboutUser: String = "", pricing: ModelPricing = .terra) throws -> Data {
        try JSONSerialization.data(withJSONObject: [
            "model": pricing.model,
            "instructions": tidyInstructions + aboutUser,
            "input": [["role": "user", "content": words]],
            "reasoning": ["effort": "none"],
            "max_output_tokens": 1500,
            "store": false,
        ] as [String: Any])
    }

    /// The text and what it cost, or nil text when the reply has none.
    public static func tidyReply(_ data: Data) -> (text: String?, usage: TokenUsage?) {
        struct Reply: Decodable {
            struct Usage: Decodable {
                struct Details: Decodable { let cached_tokens: Int? }
                let input_tokens: Int, output_tokens: Int, input_tokens_details: Details?
            }
            struct Item: Decodable {
                struct Content: Decodable { let type: String, text: String? }
                let content: [Content]?
            }
            let output: [Item]?, usage: Usage?
        }
        guard let reply = try? JSONDecoder().decode(Reply.self, from: data) else { return (nil, nil) }
        let usage = reply.usage.map { TokenUsage(input: $0.input_tokens, cachedInput: $0.input_tokens_details?.cached_tokens ?? 0, output: $0.output_tokens) }
        let text = (reply.output ?? []).flatMap { $0.content ?? [] }.first { $0.type == "output_text" }?.text?
            .trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "\"“”")))
        return (text?.isEmpty == false ? text : nil, usage)
    }
}
