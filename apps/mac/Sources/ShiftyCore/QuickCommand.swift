import Foundation

/// Simple requests that need no screenshot and no model: open a folder, an app or a site, or search one.
/// They are done at once and cost nothing. Anything else, or anything with more in it, goes to the model.
public enum QuickCommand: Equatable, Sendable {
    case folder(String)
    case app(String)
    case web(URL, name: String)
    /// Something just for fun, like a wave or a wink.
    case flourish(Flourish)

    /// What to show while it is done.
    public var say: String {
        switch self {
        case .folder(let name): "Opening your \(name) folder."
        case .app(let name): "Opening \(name)."
        case .web(_, let name): name
        case .flourish(let flourish): flourish.say
        }
    }

    /// `isApp` says whether an app of that exact name is installed.
    public static func plan(for words: String, isApp: (String) -> Bool) -> QuickCommand? {
        let text = clean(words)
        guard !text.isEmpty, text.count < 80 else { return nil }
        if let flourish = Flourish.match(text) { return .flourish(flourish) }
        if let query = match(text, #"^(?:search|look up|find)(?: for)? (.+) on youtube$"#) ?? match(text, #"^(?:search|look up) youtube for (.+)$"#)
            ?? match(text, #"^(?:open|go to) youtube and (?:search|look up)(?: for)? (.+)$"#) ?? match(text, #"^play (.+) on youtube$"#) {
            return search("https://www.youtube.com/results?search_query=", query, on: "YouTube")
        }
        if let query = match(text, #"^(?:search|look up)(?: for)? (.+) on google$"#) ?? match(text, #"^(?:search|google)(?: google)? for (.+)$"#)
            ?? match(text, #"^google (.+)$"#) {
            return search("https://www.google.com/search?q=", query, on: "Google")
        }
        if let place = match(text, #"^(?:open|show|go to|take me to)(?: up)?(?: my| the)? (downloads|documents|desktop|pictures|music|movies)(?: folder)?$"#) {
            return .folder(place.prefix(1).uppercased() + place.dropFirst().lowercased())
        }
        if let name = match(text, #"^(?:open|launch|start|go to)(?: the)? (.+?)(?: app)?$"#)?.lowercased() {
            if isApp(name) { return .app(name) }
            if let site = sites[name] { return .web(site, name: "Opening \(name.capitalized).") }
        }
        return nil
    }

    private static func search(_ base: String, _ query: String, on site: String) -> QuickCommand? {
        guard query.count >= 2, let encoded = query.addingPercentEncoding(withAllowedCharacters: .alphanumerics), let url = URL(string: base + encoded)
        else { return nil }
        return .web(url, name: "Searching \(site) for \(query).")
    }

    private static func match(_ text: String, _ pattern: String) -> String? {
        guard let found = text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) else { return nil }
        let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive)
        guard let result = regex?.firstMatch(in: text, range: NSRange(found, in: text)), result.numberOfRanges > 1,
              let range = Range(result.range(at: 1), in: text) else { return nil }
        let value = text[range].trimmingCharacters(in: .whitespaces)
        return value.isEmpty ? nil : value
    }

    /// Without the name, politeness or end punctuation. Anything that joins two tasks stays, so it does not match.
    static func clean(_ words: String) -> String {
        var text = words.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        for prefix in ["hey shifty", "shifty", "okay", "ok", "please", "can you", "could you", "would you", "i want you to", "just"] {
            text = text.trimmingCharacters(in: .whitespaces.union(CharacterSet(charactersIn: ",")))
            let lower = text.lowercased()
            if lower.hasPrefix(prefix + " ") || lower.hasPrefix(prefix + ",") { text = String(text.dropFirst(prefix.count)) }
        }
        for suffix in ["please", "for me", "now"] {
            text = text.trimmingCharacters(in: .whitespaces.union(.punctuationCharacters))
            if text.lowercased().hasSuffix(" " + suffix) { text = String(text.dropLast(suffix.count)) }
        }
        return text.trimmingCharacters(in: .whitespaces.union(.punctuationCharacters))
    }

    private static let sites: [String: URL] = [
        "youtube": "https://www.youtube.com", "google": "https://www.google.com", "gmail": "https://mail.google.com",
        "whatsapp web": "https://web.whatsapp.com", "chatgpt": "https://chatgpt.com", "x": "https://x.com", "twitter": "https://x.com",
        "instagram": "https://www.instagram.com", "linkedin": "https://www.linkedin.com", "netflix": "https://www.netflix.com",
    ].compactMapValues { URL(string: $0) }
}
