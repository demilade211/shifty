import Foundation

/// Reads a spoken answer to a yes-or-no question. Only short, plain answers count: anything longer
/// is a new instruction, and a yes never comes from a guess.
public enum ReplyWords {
    public enum Meaning: Equatable, Sendable { case yes, no }

    public static func meaning(_ words: String) -> Meaning? {
        let plain = words.lowercased().components(separatedBy: CharacterSet.letters.union(.init(charactersIn: "'")).inverted)
            .filter { !$0.isEmpty && $0 != "shifty" && $0 != "please" }
            .joined(separator: " ")
        let yes: Set = ["yes", "yeah", "yep", "yup", "sure", "ok", "okay", "go ahead", "do it", "yes do it", "yes go ahead", "go for it", "confirm",
                        "correct", "that's right", "yes that's right", "yes do", "do", "ok go ahead", "okay go ahead", "ok do it", "okay do it",
                        "yeah go ahead", "yeah do it", "yes sure", "sure go ahead", "of course", "absolutely"]
        let no: Set = ["no", "nope", "nah", "don't", "do not", "no don't", "don't do it", "no thanks", "no thank you", "cancel", "stop", "no stop",
                       "never mind", "not now", "wait", "no wait", "hold on", "no cancel"]
        if yes.contains(plain) { return .yes }
        if no.contains(plain) { return .no }
        return nil
    }
}
