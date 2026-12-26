import Foundation

/// Decides, from the words heard so far, when someone has called Shifty and when they have finished.
/// Pure logic: it never touches the microphone, and `now` is any clock in seconds.
public struct WakeDetector: Sendable {
    public enum Command: Equatable, Sendable { case stop, sleep }
    public enum Event: Equatable, Sendable {
        case woke, heard(String), finished(String), command(Command)
        /// A short pause: probably finished, so work can start, but more words may still come.
        case paused(String)
        /// The name was said, and then nothing.
        case gaveUp
    }

    // Words arrive in bursts up to a second apart, so silence in the sound tells more than a gap between words.
    // The noisy values are for rooms that are never silent.
    static let shortPause = 0.4, noisyShortPause = 1.2, commandPause = 0.6, noisyCommandPause = 1.4, pause = 1.5, noisyPause = 2.6, unfinishedPause = 2.6
    static let patience = 6.0, longest = 60.0

    private var wokeAt: Double?
    private var changedAt = 0.0
    private var question = ""
    private var earlier = ""
    private var hasPaused = false
    /// Seconds to wait for the first word.
    private var patience = WakeDetector.patience
    /// False during a conversation: any words start the next question, as in Skydive.
    public var needsName = true
    /// Woken by words alone, so a lone "um" or "you" is noise, not a question.
    private var wokeWithoutName = false

    /// Starts over, but stays in the conversation.
    private mutating func reset() {
        let needsName = needsName
        self = WakeDetector()
        self.needsName = needsName
    }

    public init() {}

    public var isAwake: Bool { wokeAt != nil }

    /// Listens without the name, because Shifty has just asked the user something.
    public mutating func listen(at now: Double, patience: Double = 10) {
        reset()
        wokeAt = now
        changedAt = now
        self.patience = patience
    }

    /// Seconds since the words last changed.
    public func unchangedFor(at now: Double) -> Double { now - changedAt }

    /// Takes everything the recogniser has understood since it was last restarted.
    /// `isWhole` means the transcript always holds everything said, so nothing from before is added to it.
    public mutating func hear(_ transcript: String, at now: Double, isWhole: Bool = false) -> [Event] {
        var events: [Event] = []
        var called = Self.afterName(in: transcript)
        if wokeAt == nil {
            let isUnnamed = called == nil
            if isUnnamed, !needsName, !Self.isNoise(transcript) { called = transcript.trimmingCharacters(in: .whitespacesAndNewlines) }
            guard called != nil else { return [] }
            reset()
            wokeWithoutName = isUnnamed
            wokeAt = now
            changedAt = now
            events.append(.woke)
        }
        var words = called ?? transcript
        // After a pause the recogniser sometimes starts again from nothing. Keep what came before.
        if called == nil, earlier.isEmpty, !isWhole { earlier = question }
        if called != nil || isWhole { earlier = "" }
        if !earlier.isEmpty { words = earlier + " " + words }
        if words != question {
            // Late punctuation and capitals are the recogniser tidying up, not someone talking.
            if !Self.isSame(words, question) {
                changedAt = now
                hasPaused = false
            }
            question = words
            if !words.isEmpty { events.append(.heard(words)) }
        }
        return events
    }

    /// Call often. A pause ends the question, and a noisy room needs a longer one.
    /// While final words are on their way (`isWaiting`) a pause can give a head start, but nothing ends.
    public mutating func tick(at now: Double, quietFor: Double, isWaiting: Bool = false) -> Event? {
        guard let wokeAt else { return nil }
        if question.isEmpty {
            guard now - wokeAt > patience else { return nil }
            reset()
            return .gaveUp
        }
        let isCommand = Self.command(in: question) != nil, unchangedFor = now - changedAt
        /// Silent for long enough, with the last words in, or no new words for the longer time.
        func isPause(_ silence: Double, noisy: Double) -> Bool { quietFor > silence && unchangedFor > 0.1 || unchangedFor > noisy }
        // "Open my downloads and" is not over yet: someone is thinking of the next word.
        let pause = Self.looksUnfinished(question) ? Self.unfinishedPause : Self.pause
        let isFinished = isCommand ? isPause(Self.commandPause, noisy: Self.noisyCommandPause) : isPause(pause, noisy: max(pause, Self.noisyPause))
        guard isFinished && !isWaiting || now - wokeAt > Self.longest else {
            guard !hasPaused, !isCommand, question.contains(" "), !Self.looksUnfinished(question), isPause(Self.shortPause, noisy: Self.noisyShortPause) else { return nil }
            hasPaused = true
            return .paused(question)
        }
        let words = question, isNoise = wokeWithoutName && Self.isNoise(words)
        reset()
        if isNoise { return .gaveUp }
        if let command = Self.command(in: words) { return .command(command) }
        return .finished(words)
    }

    /// Ends in a comma or a word that needs more after it.
    static func looksUnfinished(_ words: String) -> Bool {
        let trimmed = words.trimmingCharacters(in: .whitespaces)
        if trimmed.hasSuffix(",") || trimmed.hasSuffix("-") || trimmed.hasSuffix("…") { return true }
        let last = trimmed.lowercased().split(whereSeparator: { !$0.isLetter && $0 != "'" }).last.map(String.init) ?? ""
        // Spelling a name letter by letter, with pauses between: "the spelling is F, I, S".
        if last.count == 1 && last != "i" || ["spell", "spelled", "spelling", "spelt"].contains(last) { return true }
        return ["and", "or", "but", "then", "the", "a", "an", "my", "your", "to", "of", "in", "on", "at", "for", "with", "from", "into",
                "is", "are", "can", "could", "please", "um", "uh", "erm", "so", "this", "that", "which", "where", "what", "how", "if"].contains(last)
            && !trimmed.hasSuffix("?") && !trimmed.hasSuffix(".")
    }

    /// What the recogniser writes for a cough, a breath or someone in the background, not a request.
    static func isNoise(_ words: String) -> Bool {
        let plain = words.lowercased().components(separatedBy: CharacterSet.letters.inverted).filter { !$0.isEmpty }.joined(separator: " ")
        return plain.count < 2 || ["you", "uh", "um", "umm", "hmm", "hm", "mm", "mhm", "oh", "ah", "eh", "the", "a", "i", "and", "so",
                                   "thank you", "thanks", "bye", "huh", "yeah yeah", "okay okay"].contains(plain)
    }

    /// True when only punctuation, spaces or capitals differ.
    public static func isSame(_ a: String, _ b: String) -> Bool {
        func plain(_ text: String) -> String { text.lowercased().filter { $0.isLetter || $0.isNumber } }
        return plain(a) == plain(b)
    }

    /// The name as recognisers write it. The split ones count only after a greeting: "Shift T" alone is a key.
    private static let name = #"shifty|shiftie|shifti|shiffty|(hey|hay|day|pay|hi|ok|okay|k)\W+(shift\W+(t|tea|tee|teeth)|shitty)"#

    /// The words after "Shifty", or nil when the name was not said.
    static func afterName(in transcript: String) -> String? {
        guard let name = transcript.range(of: #"\b(\#(name))\b"#, options: [.regularExpression, .caseInsensitive]) else { return nil }
        return String(transcript[name.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
    }

    /// Removes the call itself from a question: "Hey Shifty, where is Save?" becomes "where is Save?".
    public static func withoutName(_ text: String) -> String {
        guard let match = text.range(of: #"^\W*((hey|hi|hello|ok|okay|yo)\W+)?(\#(name))\b[\s,.!:;-]*"#, options: [.regularExpression, .caseInsensitive])
        else { return text }
        return String(text[match.upperBound...])
    }

    /// Commands that Shifty obeys by itself, free and at once.
    public static func command(in words: String) -> Command? {
        let plain = words.lowercased().components(separatedBy: CharacterSet.letters.inverted).filter { !$0.isEmpty && $0 != "please" }.joined(separator: " ")
        if ["stop listening", "go to sleep", "sleep", "goodbye", "good night", "turn off", "stop listening to me"].contains(plain) { return .sleep }
        if ["stop", "stop it", "stop that", "cancel", "cancel that", "never mind", "nevermind", "forget it", "no", "be quiet", "quiet", "shut up", "close",
            "go away"].contains(plain) || plain.hasSuffix(" never mind") || plain.hasSuffix(" cancel that") || plain.hasSuffix(" forget it") { return .stop }
        return nil
    }
}
