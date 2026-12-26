import AppKit
import ShiftyCore

/// Starts routines when they are due: checked every 30 seconds while the Mac is awake, one at a time,
/// only when Shifty is free and the screen is unlocked. A run missed during sleep is made up within 6 hours.
/// The morning tasks are offered from here too, before any routine.
@MainActor
final class RoutineRunner {
    private let preferences: Preferences
    private let isFree: () -> Bool
    private let run: (Routine) async -> Bool
    private var timer: Timer?
    private var isRunning = false
    /// Offers the morning tasks, if the owner wants them.
    var offerMorning: () async -> Void = {}

    init(preferences: Preferences, isFree: @escaping () -> Bool, run: @escaping (Routine) async -> Bool) {
        self.preferences = preferences
        self.isFree = isFree
        self.run = run
        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.check() } }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.check() }
        }
    }

    private static var isLocked: Bool {
        (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool ?? false
    }

    func check(now: Date = .now) {
        guard !isRunning, !Self.isLocked, isFree(), preferences.canSpend else { return }
        if preferences.offersMorningTasks, MorningPlan.isDue(now: now, last: preferences.lastMorning) {
            preferences.lastMorning = now // marked first, so it is offered once even if it fails
            isRunning = true
            Task {
                await offerMorning()
                isRunning = false
            }
            return
        }
        guard let routine = preferences.routines.first(where: { $0.isDue(at: now, calendar: .current) }) else { return }
        isRunning = true
        update(routine.id) { $0.lastRun = now } // marked first, so it never starts twice
        Task {
            let worked = await run(routine)
            if routine.isOnce, worked {
                preferences.removeRoutine(routine.id)
            } else {
                update(routine.id) {
                    $0.failures = worked ? 0 : $0.failures + 1
                    if $0.failures >= Routine.maxFailures { $0.isPaused = true }
                }
            }
            isRunning = false
        }
    }

    private func update(_ id: UUID, _ change: (inout Routine) -> Void) {
        guard let index = preferences.routines.firstIndex(where: { $0.id == id }) else { return }
        change(&preferences.routines[index])
    }
}
