import Foundation

/// How fast Shifty moves the pointer and types while it works. Slower is easier to follow and to stop.
public enum ActionSpeed: String, CaseIterable, Sendable {
    case deliberate, balanced, fast

    public var title: String {
        switch self {
        case .deliberate: "Deliberate"
        case .balanced: "Balanced"
        case .fast: "Fast"
        }
    }

    /// Pointer glide to a target.
    public var glide: Duration {
        switch self {
        case .deliberate: .milliseconds(650)
        case .balanced: .milliseconds(300)
        case .fast: .milliseconds(120)
        }
    }

    /// Resting on the target before clicking, so the user can see where it will click.
    public var hover: Duration {
        switch self {
        case .deliberate: .milliseconds(450)
        case .balanced: .milliseconds(150)
        case .fast: .zero
        }
    }

    /// Between two letters typed.
    public var keystroke: Duration {
        switch self {
        case .deliberate: .milliseconds(40)
        case .balanced: .milliseconds(18)
        case .fast: .milliseconds(6)
        }
    }

    /// Between two actions of one step.
    public var betweenActions: Duration {
        switch self {
        case .deliberate: .milliseconds(700)
        case .balanced: .milliseconds(250)
        case .fast: .zero
        }
    }

    /// "Slow down", "go faster", "normal speed": the speed asked for, or nil when the words ask for something else.
    public static func asked(in words: String, current: ActionSpeed) -> ActionSpeed? {
        let text = QuickCommand.clean(words).lowercased()
        guard text.count < 50 else { return nil }
        if let speed = allCases.first(where: { text == "\($0.rawValue) mode" || text == "\($0.rawValue) speed" || text == "be \($0.rawValue)" }) {
            return speed
        }
        let slower = ["slow down", "slower", "go slower", "go slow", "move slower", "slow it down", "not so fast", "too fast", "you're too fast", "you are too fast"]
        let faster = ["speed up", "faster", "go faster", "go fast", "move faster", "hurry up", "too slow", "you're too slow", "you are too slow"]
        let all: [ActionSpeed] = [.deliberate, .balanced, .fast]
        let index = all.firstIndex(of: current) ?? 2
        if slower.contains(text) { return all[max(0, index - 1)] }
        if faster.contains(text) { return all[min(2, index + 1)] }
        if ["normal speed", "normal", "go normal", "normal pace"].contains(text) { return .balanced }
        return nil
    }
}
