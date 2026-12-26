import Foundation
import ShiftyCore

/// User settings and this month's estimated spend.
@MainActor
final class Preferences: ObservableObject {
    private let store: UserDefaults

    @Published var showsCompanion: Bool { didSet { store.set(showsCompanion, forKey: "showsCompanion") } }
    /// Photo cards beside answers, from Wikimedia Commons. Only the general search words leave the Mac.
    @Published var showsPhotos: Bool { didSet { store.set(showsPhotos, forKey: "showsPhotos") } }
    /// A few tasks offered once each morning. Off until the owner turns it on.
    @Published var offersMorningTasks: Bool { didSet { store.set(offersMorningTasks, forKey: "offersMorningTasks") } }
    /// When the last morning offer was made, so there is one a day at most.
    var lastMorning: Date? {
        get { store.object(forKey: "lastMorning") as? Date }
        set { store.set(newValue, forKey: "lastMorning") }
    }
    /// Listen for the name "Shifty". Off until the user turns it on.
    @Published var listensForName: Bool { didSet { store.set(listensForName, forKey: "listensForName") } }
    /// OpenAI turns speech into words, instead of this Mac.
    @Published var usesAccurateDictation: Bool { didSet { store.set(usesAccurateDictation, forKey: "usesAccurateDictation") } }
    /// Names the user often says, such as people, channels or apps, separated by commas. They help dictation.
    @Published var knownWords: String { didSet { store.set(knownWords, forKey: "knownWords") } }
    var knownNames: [String] {
        knownWords.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }.prefix(20).map { $0 }
    }
    /// Remembers names the user had to correct, newest first.
    func learn(_ names: [String]) {
        guard !names.isEmpty else { return }
        knownWords = HeardFix.remember(names, in: knownNames).joined(separator: ", ")
    }
    /// How the user wants Shifty to work, in their own words. Sent with every question.
    @Published var customInstructions: String { didSet { store.set(customInstructions, forKey: "customInstructions") } }
    /// Notes Shifty was asked to keep. Stay on this Mac; the user can see and remove each one in Settings.
    @Published private(set) var memory: Memory { didSet { store.set(memory.notes, forKey: "memoryNotes") } }
    func remember(_ note: String) { memory.add(note) }
    @discardableResult func forget(_ what: String) -> Bool { memory.forget(what) }
    var aboutUser: String { Memory.briefing(instructions: customInstructions, notes: memory.notes) + Routine.briefing(routines) }
    /// Tasks Shifty does by itself at set times. Stay on this Mac.
    @Published var routines: [Routine] { didSet { store.set(try? JSONEncoder().encode(routines), forKey: "routines") } }
    /// Adds or replaces a routine with the same task. False when there are too many.
    func addRoutine(_ routine: Routine) -> Bool {
        routines.removeAll { $0.task.caseInsensitiveCompare(routine.task) == .orderedSame }
        guard routines.count < Routine.maxRoutines else { return false }
        routines.append(routine)
        return true
    }
    func removeRoutine(_ id: UUID) { routines.removeAll { $0.id == id } }
    @Published var actionSpeed: ActionSpeed { didSet { store.set(actionSpeed.rawValue, forKey: "actionSpeed") } }
    @Published var monthlyLimit: Double { didSet { store.set(monthlyLimit, forKey: "monthlyLimit") } }
    @Published private var ledger: SpendLedger { didSet { store.set(try? JSONEncoder().encode(ledger), forKey: "spend") } }

    init(store: UserDefaults = .standard) {
        self.store = store
        store.register(defaults: ["showsCompanion": true, "showsPhotos": true, "monthlyLimit": 10.0, "usesAccurateDictation": true])
        showsCompanion = store.bool(forKey: "showsCompanion")
        showsPhotos = store.bool(forKey: "showsPhotos")
        offersMorningTasks = store.bool(forKey: "offersMorningTasks")
        listensForName = store.bool(forKey: "listensForName")
        usesAccurateDictation = store.bool(forKey: "usesAccurateDictation")
        knownWords = store.string(forKey: "knownWords") ?? ""
        monthlyLimit = store.double(forKey: "monthlyLimit")
        actionSpeed = store.string(forKey: "actionSpeed").flatMap(ActionSpeed.init(rawValue:)) ?? .fast
        routines = store.data(forKey: "routines").flatMap { try? JSONDecoder().decode([Routine].self, from: $0) } ?? []
        customInstructions = store.string(forKey: "customInstructions") ?? ""
        memory = Memory(notes: store.stringArray(forKey: "memoryNotes") ?? [])
        ledger = store.data(forKey: "spend").flatMap { try? JSONDecoder().decode(SpendLedger.self, from: $0) }
            ?? SpendLedger(month: Self.month)
    }

    private static var month: String {
        let parts = Calendar(identifier: .gregorian).dateComponents([.year, .month], from: Date())
        return String(format: "%04d-%02d", parts.year ?? 0, parts.month ?? 0)
    }

    var spentThisMonth: Double { ledger.total(in: Self.month) }
    var canSpend: Bool { ledger.allowsRequest(limit: monthlyLimit, in: Self.month) }
    func recordSpend(_ cost: Double) { ledger.add(cost, in: Self.month) }
}
