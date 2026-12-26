import Foundation

/// Reads a reply while it is still arriving, so the answer can be shown without waiting for all of it. Relies on the schema order: "say", then "point", then "marks".
public struct ReplyStream: Sendable {
    private var text = ""

    public init() {}

    public mutating func append(_ delta: String) { text += delta }

    /// The answer so far, without any half-received escape code.
    public var say: String { scan()?.say ?? "" }

    /// The target, once it has fully arrived.
    public var point: AssistantReply.Point? {
        guard let rest = scan()?.rest, let end = rest.range(of: ",\"marks\"", options: .literal) ?? rest.range(of: ", \"marks\"", options: .literal)
        else { return nil }
        let whole = "{\"say\":\"\"" + rest[..<end.lowerBound] + ",\"marks\":[]}"
        return (try? JSONDecoder().decode(AssistantReply.self, from: Data(whole.utf8)))?.point
    }

    /// `rest` is everything after the closing quote of "say", or nil while the answer is still arriving.
    private func scan() -> (say: String, rest: String?)? {
        guard let key = text.range(of: "\"say\"", options: .literal) else { return nil }
        let bytes = Array(text[key.upperBound...].utf8)
        guard let open = bytes.firstIndex(of: UInt8(ascii: "\"")) else { return nil }
        var index = open + 1
        while index < bytes.count, bytes[index] != UInt8(ascii: "\"") {
            let length = bytes[index] == UInt8(ascii: "\\") ? Self.escapeLength(bytes, at: index) : 1
            guard let length, index + length <= bytes.count else { break }
            index += length
        }
        let isComplete = index < bytes.count && bytes[index] == UInt8(ascii: "\"")
        let literal = Data(bytes[open..<index] + [UInt8(ascii: "\"")])
        guard let say = try? JSONDecoder().decode(String.self, from: literal) else { return nil }
        return (say, isComplete ? String(decoding: bytes[(index + 1)...], as: UTF8.self) : nil)
    }

    /// Emoji arrive as two \u codes that only make sense together. Nil when too little has arrived to tell.
    private static func escapeLength(_ bytes: [UInt8], at index: Int) -> Int? {
        guard index + 1 < bytes.count else { return nil }
        guard bytes[index + 1] == UInt8(ascii: "u") else { return 2 }
        guard index + 6 <= bytes.count, let code = UInt32(String(decoding: bytes[(index + 2)..<(index + 6)], as: UTF8.self), radix: 16)
        else { return nil }
        return (0xD800..<0xDC00).contains(code) ? 12 : 6
    }
}
