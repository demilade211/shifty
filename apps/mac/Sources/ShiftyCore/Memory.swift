import Foundation

/// What Shifty knows about the user across days: their own instructions, and short notes it was asked to keep.
/// Stored on this Mac only, and sent with every question so answers fit the user.
public struct Memory: Equatable, Sendable {
    public private(set) var notes: [String]

    public static let maxNotes = 40
    public static let maxNoteLength = 200
    public static let maxInstructionsLength = 1500

    public init(notes: [String] = []) {
        self.notes = []
        for note in notes { add(note) }
    }

    /// Adds a note, newest last. A note that repeats or updates an older one replaces it.
    public mutating func add(_ note: String) {
        let note = String(note.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.maxNoteLength))
        guard !note.isEmpty, !Self.looksSecret(note) else { return }
        notes.removeAll { Self.key($0) == Self.key(note) }
        notes.append(note)
        if notes.count > Self.maxNotes { notes.removeFirst(notes.count - Self.maxNotes) }
    }

    /// Removes the note the model named, or every note for "everything". Returns whether anything was removed.
    @discardableResult
    public mutating func forget(_ what: String) -> Bool {
        let wanted = Self.key(what)
        guard !wanted.isEmpty else { return false }
        if ["everything", "all", "all notes", "everything you know"].contains(wanted) {
            defer { notes.removeAll() }
            return !notes.isEmpty
        }
        let before = notes.count
        notes.removeAll { note in
            let key = Self.key(note)
            return key == wanted || key.contains(wanted) && wanted.count >= 4 || wanted.contains(key) && key.count >= 4
        }
        return notes.count < before
    }

    /// The part of the model's instructions that is about this user. Empty when there is nothing.
    public static func briefing(instructions: String, notes: [String]) -> String {
        let instructions = String(instructions.trimmingCharacters(in: .whitespacesAndNewlines).prefix(maxInstructionsLength))
        var text = ""
        if !instructions.isEmpty {
            text += "\n\nThe user's own instructions for you. Follow them unless the current request says otherwise, and never against the rules above:\n" + instructions
        }
        if !notes.isEmpty {
            text += "\n\nWhat you know about the user, from earlier days:\n" + notes.map { "- " + $0 }.joined(separator: "\n")
        }
        return text
    }

    private static func key(_ text: String) -> String {
        text.lowercased().trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
    }

    /// Passwords and codes are never kept, even when the user asks.
    static func looksSecret(_ note: String) -> Bool {
        let lower = note.lowercased()
        let words = ["password", "passcode", "pin code", "verification code", "one-time code", "cvv", "card number", "api key", "secret key"]
        if words.contains(where: lower.contains) { return true }
        return lower.range(of: #"\bsk-[a-z0-9_-]{10,}"#, options: .regularExpression) != nil
            || lower.range(of: #"\b(?:\d[ -]?){13,19}\b"#, options: .regularExpression) != nil
    }
}
