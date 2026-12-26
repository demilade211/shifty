import Foundation

/// A few tasks offered once each morning, from what Shifty knows about the user and what it did lately.
/// One small text-only request with no screenshot, and none at all when Shifty knows nothing to go on.
public enum MorningPlan {
    public static let maxTasks = 3
    static let hours = 6..<12

    /// The first free moment between 6 and noon, once a day.
    public static func isDue(now: Date, last: Date?, calendar: Calendar = .current) -> Bool {
        guard hours.contains(calendar.component(.hour, from: now)) else { return false }
        guard let last else { return true }
        return !calendar.isDate(last, inSameDayAs: now)
    }

    /// Something to go on: notes, instructions, routines or recent jobs.
    public static func hasContext(aboutUser: String, recentJobs: [String]) -> Bool {
        !aboutUser.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !recentJobs.isEmpty
    }

    static let instructions = """
    You are Shifty, a helper that works on the user's Mac: it can open apps and sites, read pages and files, fill forms, write and send messages when asked. It is morning. Suggest up to 3 useful things Shifty could do for the user today, based only on what you know about them and what they asked lately. Each is one instruction Shifty can carry out, in the user's own voice, under 14 words, such as "Find 5 new remote React jobs and list them". Put one per line, with no numbers, bullets or other text. Prefer things they do often or left unfinished. Never suggest sending, paying, deleting or submitting anything on its own. If nothing is useful, reply with nothing.
    """

    public static func request(aboutUser: String, recentJobs: [String], now: Date, pricing: ModelPricing = .terra) throws -> Data {
        let day = now.formatted(.dateTime.weekday(.wide).day().month(.wide))
        let jobs = recentJobs.isEmpty ? "None." : recentJobs.prefix(10).map { "- " + String($0.prefix(160)) }.joined(separator: "\n")
        return try JSONSerialization.data(withJSONObject: [
            "model": pricing.model,
            "instructions": instructions + aboutUser,
            "input": [["role": "user", "content": "Today is \(day).\nWhat the user asked Shifty lately, newest first:\n\(jobs)"]],
            "reasoning": ["effort": "none"],
            "max_output_tokens": 200,
            "store": false,
        ] as [String: Any])
    }

    /// Up to three short tasks, one per line, without numbers or bullets.
    public static func tasks(from text: String) -> [String] {
        text.split(whereSeparator: \.isNewline)
            .map { $0.replacingOccurrences(of: #"^\s*([-*•]|\d+[.)])\s*"#, with: "", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "\"“”"))) }
            .filter { !$0.isEmpty && $0.count <= 100 && ActionGate.riskyWord(in: $0).map { !["send", "pay", "delete", "submit", "buy", "transfer"].contains($0) } ?? true }
            .prefix(maxTasks).map { $0 }
    }
}
