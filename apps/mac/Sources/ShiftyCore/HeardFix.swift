import Foundation

/// When the user corrects what dictation wrote, the words they had to put in are usually names it
/// does not know. Those become hints, so the same name is heard right next time.
public enum HeardFix {
    /// The words in `fixed` that `heard` did not have, with neighbours kept together as one name.
    public static func newNames(heard: String, fixed: String) -> [String] {
        let known = Set(words(in: heard).map { $0.lowercased() })
        var names: [String] = [], phrase: [String] = []
        func close() {
            let name = phrase.joined(separator: " ")
            if name.count >= 3, !phrase.allSatisfy({ common.contains($0.lowercased()) }) { names.append(name) }
            phrase = []
        }
        for word in words(in: fixed) {
            if known.contains(word.lowercased()) { close() } else { phrase.append(word) }
        }
        close()
        var seen = Set<String>()
        return names.filter { seen.insert($0.lowercased()).inserted }.prefix(5).map { $0 }
    }

    /// Puts new names first and drops the oldest past `limit`, without repeats.
    public static func remember(_ names: [String], in known: [String], limit: Int = 20) -> [String] {
        var seen = Set<String>()
        return (names + known).filter { seen.insert($0.lowercased()).inserted }.prefix(limit).map { $0 }
    }

    private static func words(in text: String) -> [String] {
        text.components(separatedBy: CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "'’.&-")).inverted)
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: ".'’-")) }.filter { !$0.isEmpty }
    }

    /// Small words a correction often adds that are never names.
    private static let common: Set<String> = ["a", "an", "the", "to", "of", "in", "on", "at", "for", "and", "or", "my", "me",
        "it", "is", "go", "open", "please", "can", "you", "then", "with", "from", "this", "that", "up", "now"]
}
