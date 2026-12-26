import Foundation

/// Little things Shifty does with its face and hands when asked: wave, wink, clap and so on.
/// Just for fun, so they are done at once, with no screenshot and no model.
public enum Flourish: String, CaseIterable, Equatable, Sendable {
    case wave, wink, thumbsUp, clap, heart, dance

    /// How long the face plays it, in seconds.
    public var duration: Double {
        switch self {
        case .wave: 2.2
        case .wink: 1.4
        case .thumbsUp: 1.9
        case .clap: 2.0
        case .heart: 2.4
        case .dance: 3.2
        }
    }

    /// What the bubble says while it plays.
    public var say: String {
        switch self {
        case .wave: "Hi there! 👋"
        case .wink: "😉"
        case .thumbsUp: "👍 You've got this!"
        case .clap: "👏 Well done!"
        case .heart: "Love you too! 💙"
        case .dance: "💃 Dancing!"
        }
    }

    /// The whole request has to be the gesture, so "wave at Dana on the call" still goes to the model.
    static func match(_ text: String) -> Flourish? {
        let lower = text.lowercased()
        return patterns.first { _, pattern in lower.range(of: pattern, options: .regularExpression) != nil }?.0
    }

    private static let ask = #"^(?:(?:can you |could you )?(?:do|give me|show me|send me|i want|can i (?:get|have)) (?:a |an |some |your )?(?:little |big )?)?"#
    private static let patterns: [(Flourish, String)] = [
        (.wave, ask + #"(?:wave(?: (?:at|to) me)?(?: hi| hello)?|say (?:hi|hello)(?: to me)?|(?:hi|hello)(?: shifty| there)?)$"#),
        (.wink, ask + #"wink(?: at me)?$"#),
        (.thumbsUp, ask + #"thumbs? up$"#),
        (.clap, ask + #"(?:clap(?: your hands)?(?: for me)?|applaud|round of applause)$"#),
        (.heart, ask + #"(?:hearts?|love|(?:i )?love you(?: shifty)?)$"#),
        (.dance, ask + #"(?:dance|dance moves|moves|show me your moves)$"#),
    ]
}

/// A flourish that has started, so the face knows how far through it is.
public struct Flourishing: Equatable, Sendable {
    public let kind: Flourish
    /// Seconds since the reference date, as `Date.timeIntervalSinceReferenceDate`.
    public let start: Double

    public init(_ kind: Flourish, start: Double = Date.timeIntervalSinceReferenceDate) {
        self.kind = kind
        self.start = start
    }

    /// From 0 to 1 while it plays, otherwise nil.
    public func progress(at time: Double) -> Double? {
        let progress = (time - start) / kind.duration
        return progress >= 0 && progress < 1 ? progress : nil
    }
}
