import Foundation

/// What Shifty did recently, newest first, so the owner can see what routines found while they were away
/// and do a task again. Kept in memory only: questions and answers are never written to disk.
public struct JobLog: Equatable, Sendable {
    public struct Job: Equatable, Identifiable, Sendable {
        public enum Outcome: Equatable, Sendable { case done, failed }
        public let id: UUID
        public let question: String, result: String, outcome: Outcome
        public let steps: Int, finishedAt: Date, isRoutine: Bool
    }

    public private(set) var jobs: [Job] = []
    public static let maxJobs = 30

    public init() {}

    public mutating func add(question: String, result: String, outcome: Job.Outcome, steps: Int, at date: Date) {
        // Routines carry a note for the model in front; the owner only needs the task.
        let isRoutine = question.hasPrefix(Self.routineMark)
        var shown = question
        if isRoutine, let end = question.range(of: ") ") { shown = String(question[end.upperBound...]) }
        shown = shown.components(separatedBy: "\n\n").first ?? shown
        jobs.insert(Job(id: UUID(), question: String(shown.prefix(300)), result: String(result.prefix(1000)), outcome: outcome,
                        steps: steps, finishedAt: date, isRoutine: isRoutine), at: 0)
        if jobs.count > Self.maxJobs { jobs.removeLast(jobs.count - Self.maxJobs) }
    }

    public mutating func clear() { jobs.removeAll() }

    public static let routineMark = "(A routine the user set up"
}
