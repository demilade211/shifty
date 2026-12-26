import Foundation

/// Names dictation cannot know, like Fisayo, can be spelled out loud: "message Fisio, the spelling is F-I-S-A-Y-O".
/// The letters become one word, the explanation is taken out, and the misheard word is swapped for the spelled one.
public enum Spelling {
    public static func apply(_ words: String) -> String {
        var (text, spelled) = joinLetters(in: withoutExamples(words))
        for name in spelled.filter({ $0.isName }).map(\.word) + capsNames(in: text) {
            if let fixed = explain(name, in: text) { text = fixed }
        }
        return tidy(text)
    }

    /// Whether the words spell something out, or talk about spelling.
    public static func isSpelling(_ words: String) -> Bool {
        words.range(of: #"\b(spell\w*|spelt)\b"#, options: [.regularExpression, .caseInsensitive]) != nil
            || !joinLetters(in: withoutExamples(words)).1.isEmpty
    }

    /// "F for Frank, I as in India" becomes "F, I": the example words are easier to hear than the letters.
    private static func withoutExamples(_ words: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: #"\b([A-Za-z])\s+(?:for|as\s+in|like)\s+([A-Za-z][\p{L}'’]*)"#, options: .caseInsensitive)
        else { return words }
        var text = words
        for match in regex.matches(in: words, range: NSRange(words.startIndex..., in: words)).reversed() {
            guard let all = Range(match.range, in: words), let letter = Range(match.range(at: 1), in: words),
                  let example = Range(match.range(at: 2), in: words),
                  words[letter].lowercased() == words[example].prefix(1).lowercased() else { continue }
            text.replaceSubrange(all, with: words[letter].uppercased())
        }
        return text
    }

    // MARK: Letters to words

    private struct Token {
        let range: Range<String.Index>
        let letters: String?
        let exact: Int // letters written as letters, which count for more than letters written as words
        let isRisky: Bool // a letter name that is also an everyday word
        let lower: String
    }

    private struct Spelled { let word: String; let isName: Bool }

    private static func tokens(in text: String) -> [Token] {
        guard let regex = try? NSRegularExpression(pattern: #"[\p{L}\p{N}][\p{L}\p{N}'’.\-]*"#) else { return [] }
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { match in
            guard let range = Range(match.range, in: text) else { return nil }
            var word = String(text[range])
            while word.hasSuffix(".") || word.hasSuffix("-") { word.removeLast() }
            let lower = word.lowercased()
            if word.count == 1, word.first?.isASCII == true, word.first?.isLetter == true {
                return Token(range: range, letters: lower, exact: 1, isRisky: false, lower: lower)
            }
            if word.range(of: #"^[A-Za-z]([-.][A-Za-z])+$"#, options: .regularExpression) != nil {
                let letters = lower.filter(\.isLetter)
                return Token(range: range, letters: letters, exact: letters.count, isRisky: false, lower: lower)
            }
            if let letter = phonetic[lower] { return Token(range: range, letters: letter, exact: 1, isRisky: false, lower: lower) }
            if let letter = sayings[lower] { return Token(range: range, letters: letter, exact: 0, isRisky: false, lower: lower) }
            if let letter = riskySayings[lower] { return Token(range: range, letters: letter, exact: 0, isRisky: true, lower: lower) }
            return Token(range: range, letters: nil, exact: 0, isRisky: false, lower: lower)
        }
    }

    private static func joinLetters(in text: String) -> (String, [Spelled]) {
        let all = tokens(in: text)
        var runs: [(Range<String.Index>, Spelled)] = []
        var index = 0
        while index < all.count {
            guard all[index].letters != nil || all[index].lower == "double" else { index += 1; continue }
            var end = index
            while end + 1 < all.count, all[end + 1].letters != nil || all[end + 1].lower == "double",
                  isJoin(text[all[end].range.upperBound..<all[end + 1].range.lowerBound]) { end += 1 }
            var run = Array(all[index...end])
            // "The spelling is F I S": "is" and "as" lead into the letters and are not one.
            while let first = run.first, ["is", "as"].contains(first.lower), run.count > 1 { run.removeFirst() }
            // Everyday words like "you" or "oh" at the edges are more likely words than letters.
            if let last = run.last, last.isRisky, end + 1 < all.count,
               !text[last.range.upperBound..<all[end + 1].range.lowerBound].contains(where: { ",.;:!?".contains($0) }) { run.removeLast() }
            let before = all[max(0, index - 3)..<index].map(\.lower)
            let isCued = before.contains { cues.contains($0) }
            if let first = run.first, first.isRisky, !isCued { run.removeFirst() }
            if let spelled = spell(run, isCued: isCued) { runs.append((run.first!.range.lowerBound..<run.last!.range.upperBound, spelled)) }
            index = end + 1
        }
        var result = text
        for (range, spelled) in runs.reversed() { result.replaceSubrange(range, with: spelled.word) }
        return (result, runs.map(\.1))
    }

    private static func isJoin(_ gap: Substring) -> Bool { !gap.isEmpty && gap.allSatisfy { $0.isWhitespace || ",-.;".contains($0) } }

    private static func spell(_ run: [Token], isCued: Bool) -> Spelled? {
        var letters = "", doubled = false
        for token in run {
            if token.lower == "double" { doubled = true; continue }
            guard let letter = token.letters else { continue }
            letters += doubled ? letter + letter : letter
            doubled = false
        }
        let exact = run.reduce(0) { $0 + $1.exact }, sayings = run.filter { $0.letters != nil && $0.exact == 0 }.count
        guard letters.count >= 3, exact >= 2, sayings <= exact else { return nil }
        let isName = isCued || letters.count >= 5
        return Spelled(word: isName ? letters.prefix(1).uppercased() + letters.dropFirst() : letters.uppercased(), isName: isName)
    }

    /// Dictation sometimes writes the spelled name in capitals itself: "spelled FISAYO".
    private static func capsNames(in text: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: #"(?i:spell(?:ed|t|ing)?\b[^.]{0,30}?)\b([A-Z]{3,})\b"#) else { return [] }
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { match in
            Range(match.range(at: 1), in: text).map { text[$0].prefix(1) + text[$0].dropFirst().lowercased() }
        }
    }

    // MARK: Using the spelling

    /// Takes out "the spelling is Fisayo" and puts the name where the misheard word was. Nil when nothing says it was spelled.
    private static func explain(_ name: String, in text: String) -> String? {
        let said = #"(?i:(?:,|\.|;|\band\b)?\s*(?:\b(?:i|i'm|i’m)\s+(?:say|said|mean|meant)\s+)?)"#
        let n = #"\b(?i:"# + NSRegularExpression.escapedPattern(for: name) + #")\b[.,!]?"#
        let patterns = [
            said + #"(?i:(?:\b(?:the|its|it's|it’s|his|her|their|my)\s+)?(?:name's\s+|name\s+)?spelling\s+(?:of\s+(?:the\s+name\s+)?(?<heard>[\p{L}'’\-]+)\s+)?is\s+)"# + n,
            said + #"(?i:\b(?<heard>[\p{L}'’\-]+)\s+is\s+(?:spelled|spelt)\s+(?:as\s+|like\s+)?)"# + n,
            #"(?:,|;)?\s*(?i:\b(?:(?<inline>[\p{L}'’\-]+)\s+)?(?:spelled|spelt)\s+(?:as\s+|like\s+)?)"# + n,
            said + #"(?i:\b(?:let\s+me\s+spell|i'?m\s+spelling|i’m\s+spelling|i'?ll\s+spell|i’ll\s+spell|spell)\s+(?:it|that|the\s+name)?\s*(?:out\s*)?(?:for\s+you\s*)?[:,\-]?\s*(?:as\s+)?)"# + n,
        ]
        func valid(_ word: String?) -> String? {
            guard let word, !notNames.contains(word.lowercased()), word.lowercased() != name.lowercased() else { return nil }
            return word
        }
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern),
                  let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
                  let range = Range(match.range, in: text) else { continue }
            var rest = text
            // "Message Fisio spelled F-I-S-A-Y-O": the misheard word is right there, so the name takes its place.
            if let inline = valid(Range(match.range(withName: "inline"), in: text).map { String(text[$0]) }) {
                rest.replaceSubrange(range, with: " " + name)
                let others = tokens(in: rest).filter { $0.lower == inline.lowercased() }
                return replacing(others.map(\.range), in: rest, with: name)
            }
            rest.replaceSubrange(range, with: " ")
            return put(name, in: rest, for: valid(Range(match.range(withName: "heard"), in: text).map { String(text[$0]) }))
        }
        return nil
    }

    private static func put(_ name: String, in text: String, for heard: String?) -> String {
        let all = tokens(in: text).filter { !notNames.contains($0.lower) }, words = all.filter { $0.lower.count >= 2 }
        if let heard {
            let matches = words.filter { $0.lower == heard.lowercased() }
            if !matches.isEmpty { return replacing(matches.map(\.range), in: text, with: name) }
        }
        if words.contains(where: { $0.lower == name.lowercased() }) { return text }
        // The misheard word sounds like the name, so it is spelled nearly the same. Dictation may also split it in two ("Visa U").
        let target = name.lowercased(), limit = max(2, target.count / 2)
        var best: (Range<String.Index>, Int)?
        for (index, word) in all.enumerated() {
            if word.lower.count >= 2 {
                let distance = editDistance(word.lower.filter(\.isLetter), target)
                if distance <= limit, distance < best?.1 ?? .max { best = (word.range, distance) }
            }
            guard index + 1 < all.count, word.lower.count + all[index + 1].lower.count >= 3 else { continue }
            let next = all[index + 1], gap = text[word.range.upperBound..<next.range.lowerBound]
            guard gap.allSatisfy({ $0 == " " }), !gap.isEmpty else { continue }
            let distance = editDistance((word.lower + next.lower).filter(\.isLetter), target)
            // On a tie the pair wins over its own first word, which it covers.
            let beatsBest = best.map { distance < $0.1 || distance == $0.1 && $0.0 == word.range } ?? true
            if distance <= limit, beatsBest { best = (word.range.lowerBound..<next.range.upperBound, distance) }
        }
        if let best { return replacing([best.0], in: text, with: name) }
        let rest = text.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        return rest.isEmpty ? "The name is spelled \(name)." : text + " (the name is spelled \(name))"
    }

    private static func replacing(_ ranges: [Range<String.Index>], in text: String, with name: String) -> String {
        var result = text
        for range in ranges.sorted(by: { $0.lowerBound > $1.lowerBound }) {
            let possessive = text[range].hasSuffix("'s") || text[range].hasSuffix("’s") ? String(text[range].suffix(2)) : ""
            result.replaceSubrange(range, with: name + possessive)
        }
        return result
    }

    private static func editDistance(_ a: String, _ b: String) -> Int {
        let a = Array(a), b = Array(b)
        guard !a.isEmpty, !b.isEmpty else { return max(a.count, b.count) }
        var row = Array(0...b.count)
        for i in 1...a.count {
            var previous = row[0]
            row[0] = i
            for j in 1...b.count {
                let saved = row[j]
                row[j] = min(row[j] + 1, row[j - 1] + 1, previous + (a[i - 1] == b[j - 1] ? 0 : 1))
                previous = saved
            }
        }
        return row[b.count]
    }

    private static func tidy(_ text: String) -> String {
        var text = text
        for (pattern, with) in [(#"“\s*”"#, ""), (#"\s+([,.;!?])"#, "$1"), (#"([,.;])[,.;]+"#, "$1"), (#"\(\s+"#, "("), (#"[ \t]{2,}"#, " ")] {
            text = text.replacingOccurrences(of: pattern, with: with, options: .regularExpression)
        }
        return text.trimmingCharacters(in: .whitespaces.union(CharacterSet(charactersIn: ",;")))
    }

    // MARK: Words

    private static let cues: Set<String> = ["spelling", "spelled", "spelt", "spell", "is", "as", "it"]

    /// How letters sound when dictation writes them as words.
    private static let sayings: [String: String] = [
        "aitch": "h", "haitch": "h", "eff": "f", "ef": "f", "ess": "s", "es": "s", "vee": "v", "zed": "z", "zee": "z", "dee": "d", "gee": "g",
        "jay": "j", "kay": "k", "pee": "p", "cue": "q", "queue": "q", "ex": "x", "el": "l", "ell": "l", "em": "m", "en": "n", "bee": "b",
        "cee": "c", "tee": "t", "ay": "a", "double-u": "w", "double-you": "w",
    ]
    private static let riskySayings: [String: String] = [
        "if": "f", "is": "s", "eh": "a", "owe": "o", "eye": "i", "oh": "o", "why": "y", "you": "u", "are": "r", "see": "c", "sea": "c", "tea": "t", "pea": "p", "be": "b",
    ]

    /// The spelling alphabet, for anyone who spells that way.
    private static let phonetic: [String: String] = Dictionary(uniqueKeysWithValues: ["alpha", "bravo", "charlie", "delta", "echo",
        "foxtrot", "golf", "hotel", "india", "juliet", "kilo", "lima", "mike", "november", "oscar", "papa", "quebec", "romeo", "sierra",
        "tango", "uniform", "victor", "whiskey", "x-ray", "xray", "yankee", "zulu"].map { ($0, String($0.prefix(1))) })

    /// Words that are never the misheard name.
    private static let notNames: Set<String> = ["it", "it's", "it’s", "that", "that's", "name", "is", "the", "and", "to", "a", "an", "of",
        "my", "me", "send", "message", "text", "call", "email", "open", "find", "search", "for", "with", "on", "in", "say", "said",
        "this", "his", "her", "their", "spelling", "spelled", "spelt", "please", "shifty", "chat", "whatsapp", "contact", "reply", "tell",
        "go", "click", "type", "write", "named", "called", "person", "friend", "i", "i'm", "you", "your", "hi", "hello", "hey"]
}
