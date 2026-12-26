import Foundation

/// A task Shifty does on its own at set times, such as "every weekday at 9, find new remote React jobs".
public struct Routine: Codable, Equatable, Identifiable, Sendable {
    public var id = UUID()
    /// What to do, written so Shifty can follow it later without the conversation.
    public var task: String
    public var hour: Int, minute: Int
    /// Calendar weekdays, 1 for Sunday to 7 for Saturday. Empty means every day.
    public var days: [Int]
    /// Done once at the next matching time, then removed.
    public var isOnce: Bool
    public var createdAt: Date
    public var lastRun: Date?
    public var failures = 0
    public var isPaused = false

    public static let maxRoutines = 20
    public static let maxFailures = 3
    /// A run missed while the Mac slept is made up for this long afterwards, and then skipped.
    public static let catchUp: TimeInterval = 6 * 3600

    public init(task: String, hour: Int, minute: Int, days: [Int] = [], isOnce: Bool = false, createdAt: Date) {
        self.task = task
        self.hour = hour
        self.minute = minute
        self.days = days
        self.isOnce = isOnce
        self.createdAt = createdAt
    }

    /// From the model's reply: "HH:MM" on a 24-hour clock and day names such as "mon". Nil when unusable.
    public static func make(task: String, time: String, days: [String], isOnce: Bool, now: Date) -> Routine? {
        let task = String(task.trimmingCharacters(in: .whitespacesAndNewlines).prefix(500))
        let parts = time.trimmingCharacters(in: .whitespaces).split(separator: ":").compactMap { Int($0) }
        guard task.count >= 3, parts.count == 2, (0..<24).contains(parts[0]), (0..<60).contains(parts[1]) else { return nil }
        let names = ["sun": 1, "mon": 2, "tue": 3, "wed": 4, "thu": 5, "fri": 6, "sat": 7]
        let numbers = Set(days.compactMap { names[String($0.lowercased().prefix(3))] }).sorted()
        return Routine(task: task, hour: parts[0], minute: parts[1], days: numbers.count == 7 ? [] : numbers, isOnce: isOnce, createdAt: now)
    }

    /// The latest planned time at or before `now`, looking back a week.
    public func lastPlanned(before now: Date, calendar: Calendar) -> Date? {
        for back in 0...7 {
            guard let day = calendar.date(byAdding: .day, value: -back, to: now),
                  let time = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day) else { continue }
            guard time <= now else { continue }
            if days.isEmpty || days.contains(calendar.component(.weekday, from: time)) { return time }
        }
        return nil
    }

    public func isDue(at now: Date, calendar: Calendar) -> Bool {
        guard !isPaused, let planned = lastPlanned(before: now, calendar: calendar) else { return false }
        return planned > (lastRun ?? createdAt) && now.timeIntervalSince(planned) < Self.catchUp
    }

    /// "Weekdays at 09:00", for Settings and for the model.
    public var when: String {
        let time = String(format: "%02d:%02d", hour, minute)
        let names = ["", "Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
        let daysText: String
        switch days {
        case [] where isOnce: return "Once at " + time
        case []: daysText = "Every day"
        case [2, 3, 4, 5, 6]: daysText = "Weekdays"
        case [1, 7]: daysText = "Weekends"
        default: daysText = days.map { names[$0] }.joined(separator: ", ")
        }
        return (isOnce ? "Once, " : "") + daysText + " at " + time
    }

    /// The routines part of the model's instructions.
    public static func briefing(_ routines: [Routine]) -> String {
        guard !routines.isEmpty else { return "" }
        return "\n\nThe user's routines (tasks you do on your own at set times):\n"
            + routines.map { "- \($0.when): \($0.task)\($0.isPaused ? " (paused)" : "")" }.joined(separator: "\n")
    }

    /// The routine the model named to cancel: its task, or words from it.
    public static func matching(_ words: String, in routines: [Routine]) -> Routine? {
        let wanted = words.lowercased().trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        guard wanted.count >= 3 else { return nil }
        return routines.first { $0.task.lowercased() == wanted }
            ?? routines.first { $0.task.lowercased().contains(wanted) || wanted.contains($0.task.lowercased()) }
    }
}
