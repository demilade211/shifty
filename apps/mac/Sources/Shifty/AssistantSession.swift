import Combine
import Foundation
import os
import ShiftyCore

/// One conversation: takes a question, looks at the screen, answers, points and draws.
@MainActor
final class AssistantSession: ObservableObject {
    enum Phase: Equatable { case idle, notice(String), listening, thinking, answering(String), acting(String), confirming(String), answered(String), failed(AssistantError) }

    @Published private(set) var phase: Phase = .idle
    /// What was understood from speech, shown so a mishearing is easy to spot.
    @Published private(set) var heard = ""
    /// Listening while something else is on show: during a task, or for the answer to Shifty's own question.
    struct Aside: Equatable { var heard = "", isHolding = false }
    @Published private(set) var aside: Aside?
    /// Called by name, Shifty keeps listening for the next task until the user says stop or closes the panel.
    @Published private(set) var isInConversation = false
    /// A wave, wink or other gesture the face is playing.
    @Published private(set) var flourish: Flourishing?
    /// What the user said while a task was running, for its next step.
    private var additions: [String] = []
    /// What was done recently, for the Jobs window.
    @Published private(set) var jobs = JobLog()
    /// The question being worked on, so a failure can be listed with it.
    private var working: String?
    func clearJobs() { jobs.clear() }
    /// Follow-ups offered as buttons under the last answer.
    @Published private(set) var suggestions: [String] = []
    /// Real photos beside the last answer.
    @Published private(set) var photos: [PhotoCard] = []
    private var photoSearch: Task<Void, Never>?
    /// Tasks offered this morning, each with Do it and Adjust.
    @Published private(set) var morningTasks: [String] = []
    /// Text to put in the typing field, for Adjust.
    @Published var draft: String?
    /// The latest 3D model to turn and click. Each new one replaces the last; closing the window keeps nothing.
    @Published private(set) var model3d: Model3D?
    /// Showing a walkthrough step and waiting for the user to do it.
    private var isGuiding = false
    /// The last answer asked the user something.
    private var isAwaitingReply = false
    /// Shifty asked something and would like to hear the answer.
    var onExpectsReply: () -> Void = {}
    /// Listening because of its name, not the shortcut.
    private var isCalled = false
    /// A request sent at the first short pause, used if the question turns out to be finished.
    private var early: EarlyStart?
    private var earlyStarts = 0
    /// A picture taken while the user is still talking, so nobody waits for it.
    private var picture: (task: Task<Screenshot, Error>, at: ContinuousClock.Instant)?
    private var lastWordAt = ContinuousClock.now
    /// The words came from this Mac's speech recognition, which mishears more often than OpenAI's.
    private var isRough = false

    private typealias Events = AsyncThrowingStream<AskProtocol.StreamEvent, Error>
    private struct EarlyStart { let question: String, picture: Task<Screenshot, Error>, events: Events, work: Task<Void, Never> }
    /// Seconds from asking to the first words of the latest answer.
    @Published private(set) var firstWordsDelay: Double?

    /// Timings only. Never log questions, replies or pictures.
    private static let log = Logger(subsystem: "com.shifty.mac", category: "speed")

    private let companion: Companion
    private let overlay: OverlayController
    private let preferences: Preferences
    private let client: OpenAIClient
    private let loadKey: @Sendable () -> String?
    let recorder: VoiceRecording
    let hands: Hands
    let dictation: Dictation
    private var history: [Exchange] = []
    private var confirmation: CheckedContinuation<Bool, Never>?
    /// The task being worked on and what was done, so "carry on" makes sense after an interruption.
    private var task: (question: String, steps: [String])?

    private static let maxSteps = 25
    private static let maxGuideSteps = 15
    private static let maxDuration = Duration.seconds(300)
    private static let maxCost = 0.15
    private static let maxEarlyStarts = 3
    /// A dropped request reports no usage, so count what a question normally costs.
    private static let droppedCost = 0.0025
    private var keyTime = 0.0
    private var current: Task<Void, Never>?

    init(companion: Companion, overlay: OverlayController, preferences: Preferences,
         client: OpenAIClient = OpenAIClient(), loadKey: @escaping @Sendable () -> String? = { KeychainStore.load() },
         recorder: VoiceRecording = VoiceRecorder(), hands: Hands = Hands()) {
        self.companion = companion
        self.overlay = overlay
        self.preferences = preferences
        self.client = client
        self.loadKey = loadKey
        self.recorder = recorder
        self.hands = hands
        // Reads the key once at launch and forgets it. After an update macOS asks for the login password
        // before the first read, and that prompt must not land in the middle of a question.
        let unlocking = Task.detached { _ = loadKey() }
        dictation = Dictation(preferences: preferences, base: client.base) {
            await unlocking.value // or macOS would ask for the password twice
            return await Task.detached { loadKey() }.value
        }
        hands.onTakeover = { [weak self] in self?.userTookOver() }
    }

    /// Call when a question is likely, such as when the ask panel opens.
    func prepare() {
        if case .notice = phase { phase = .idle }
        client.warmUp()
    }

    /// The user corrected what dictation wrote: learn the names they put in, then do the corrected task instead.
    func askFixed(_ text: String, heard: String) {
        preferences.learn(HeardFix.newNames(heard: heard, fixed: text))
        ask(text)
    }

    /// Nothing on the go, so a routine can start without getting in the way.
    var isFree: Bool {
        guard aside == nil else { return false } // `current` stays set after a task ends, so the phase decides
        switch phase {
        case .idle, .answered, .failed, .notice: return true
        default: return false
        }
    }

    /// Does a routine's task and reports whether it went through.
    /// One small text-only request. Nothing is sent when Shifty knows nothing about the user yet.
    /// Returns whether there is something to show.
    func offerMorning() async -> Bool {
        let about = preferences.aboutUser, recent = jobs.jobs.prefix(10).map(\.question)
        guard MorningPlan.hasContext(aboutUser: about, recentJobs: recent), preferences.canSpend,
              let key = await Task.detached(operation: { [loadKey] in loadKey() }).value,
              let body = try? MorningPlan.request(aboutUser: about, recentJobs: recent, now: .now),
              let data = try? await client.respond(body, key: key) else { return false }
        let reply = SpokenText.tidyReply(data)
        if let usage = reply.usage { preferences.recordSpend(ModelPricing.terra.cost(of: usage)) }
        let tasks = MorningPlan.tasks(from: reply.text ?? "")
        guard !tasks.isEmpty, isFree else { return false }
        morningTasks = tasks
        heard = ""
        phase = .notice("Good morning! Want me to do any of these?")
        return true
    }

    func dismissMorning() {
        morningTasks = []
        if case .notice = phase { phase = .idle }
    }

    func runRoutine(_ routine: Routine) async -> Bool {
        ask(JobLog.routineMark + " for \(routine.when). They may not be watching: do it, then say briefly what you did or found.) " + routine.task)
        await current?.value
        if case .failed = phase { return false }
        return true
    }

    func ask(_ text: String) {
        let question = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty else { return }
        working = question
        begin { session, started in
            guard session.preferences.canSpend else { throw AssistantError.limitReached }
            if let quick = Self.quick(question) { return try await session.run(quick, asked: question, started: started) }
            try ScreenCapture.ensureAllowed() // before the key, whose Keychain prompt would hide this one
            let key = try await session.key()
            session.keyTime = (ContinuousClock.now - started) / .seconds(1)
            try await session.answer(question, screenshot: try await ScreenCapture.take(), key: key, started: started)
        }
    }

    /// Starts recording a spoken question. A new question always interrupts the old one.
    func startListening() {
        if isBusy { return listenAside(holding: true) }
        stop()
        do {
            guard preferences.canSpend else { throw AssistantError.limitReached }
            try ScreenCapture.ensureAllowed()
            heard = ""
            try recorder.start(dictation: dictation) { [weak self] words in
                guard let self, phase == .listening else { return }
                heard = words
            }
            prepare()
            phase = .listening
            companion.isListening = true
        } catch {
            phase = .failed(error as? AssistantError ?? .noMicrophone)
        }
    }

    // MARK: Called by name

    /// Shifty heard its name. A question waiting for a yes or no stays open: only "no" may answer it.
    func wake() {
        if isBusy || isAwaitingReply { return listenAside(holding: false) }
        listenForQuestion()
    }

    private func listenForQuestion() {
        stop()
        overlay.clear()
        heard = ""
        prepare()
        phase = .listening
        isCalled = true
        companion.isListening = true
    }

    func hearing(_ words: String) {
        if aside != nil {
            // The answer to Shifty's question is a new question, with the conversation so far.
            guard !isBusy, isAwaitingReply, aside?.isHolding == false else { aside?.heard = words; return }
            listenForQuestion()
        }
        guard phase == .listening, isCalled else { return }
        heard = words
        lastWordAt = .now
        if let early, !WakeDetector.isSame(early.question, words) { dropEarlyStart() }
        if picture.map({ ContinuousClock.now - $0.at > .seconds(1) }) ?? true { _ = freshPicture(maxAge: .zero) }
    }

    /// The question is probably complete. Ask it now, and show nothing until it is certain.
    func startEarly(_ question: String, isRough: Bool) {
        guard phase == .listening, isCalled, earlyStarts < Self.maxEarlyStarts, preferences.canSpend, ScreenCapture.isAllowed,
              Self.quick(question) == nil, SpokenText.parse(question) == nil, ActionSpeed.asked(in: question, current: preferences.actionSpeed) == nil
        else { return } // done without the model, so there is nothing to start
        dropEarlyStart()
        earlyStarts += 1
        let picture = freshPicture(maxAge: .milliseconds(1500))
        let (events, send) = Events.makeStream()
        let loadKey = loadKey, client = client, history = history, names = preferences.knownNames, about = preferences.aboutUser
        let selection = ScreenReader.selectedText()
        let work = Task {
            var isSent = false, isFinished = false
            do {
                async let key = Task.detached { loadKey() }.value
                let screenshot = try await picture.value
                guard let key = await key else { throw AssistantError.noKey }
                let body = try Self.body(question, isSpoken: true, names: names, steps: [], screenshot: screenshot, history: history, about: about, selection: selection)
                try Task.checkCancellation()
                isSent = true
                try await client.stream(body, key: key) { event in
                    if case .finished = event { isFinished = true }
                    send.yield(event)
                }
                send.finish()
            } catch { send.finish(throwing: error) }
            if isSent, !isFinished, Task.isCancelled { self.preferences.recordSpend(Self.droppedCost) }
        }
        send.onTermination = { if case .cancelled = $0 { work.cancel() } }
        early = EarlyStart(question: question, picture: picture, events: events, work: work)
    }

    private func dropEarlyStart() {
        early?.work.cancel()
        early = nil
    }

    private func freshPicture(maxAge: Duration) -> Task<Screenshot, Error> {
        if let picture, ContinuousClock.now - picture.at < maxAge { return picture.task }
        let task = Task { try await ScreenCapture.take() }
        picture = (task, .now)
        return task
    }

    func finishCall(_ question: String, silentFor silence: Double, isRough: Bool) {
        if aside != nil { return take(question) }
        guard phase == .listening, isCalled else { return }
        let ready = early.flatMap { WakeDetector.isSame($0.question, question) ? $0 : nil }
        if ready != nil { early = nil } // in use now, so stopping the old state must not cancel it
        working = question
        // Words can arrive after the talking has stopped, and the user's wait starts when they stop.
        begin(from: min(lastWordAt, .now - .seconds(min(silence, 2.4))), showing: question) { session, started in
            guard session.preferences.canSpend else { throw AssistantError.limitReached }
            if ready == nil, let quick = Self.quick(question) { return try await session.run(quick, asked: question, started: started) }
            try ScreenCapture.ensureAllowed()
            session.isRough = isRough
            let key = try await session.key()
            let screenshot: Screenshot
            if let ready { screenshot = try await ready.picture.value } else { screenshot = try await ScreenCapture.take() }
            try await session.answer(question, screenshot: screenshot, key: key, started: started, early: ready?.events)
        } onStop: { ready?.work.cancel() }
    }

    /// Something to tell the user that no question led to.
    func report(_ error: AssistantError) {
        stop()
        phase = .failed(error)
    }

    /// Shows a short message, unless there is a question or an answer it would interrupt. Returns whether it is on show.
    func notify(_ text: String) -> Bool {
        switch phase {
        case .listening, .thinking, .answering, .acting, .confirming: return false
        default: break
        }
        heard = ""
        phase = .notice(text)
        return true
    }

    /// Ends the recording and answers it.
    func finishListening() {
        if aside?.isHolding == true {
            Task {
                let spoken = await recorder.finish()
                guard aside?.isHolding == true else { return }
                take(spoken.words)
            }
            return
        }
        guard phase == .listening, !isCalled else { return }
        phase = .thinking // the recorder is still needed, so `stop` must not end it
        begin(showing: heard) { session, started in
            async let picture = ScreenCapture.take() // these take time, so do them together
            let spoken = await session.recorder.finish(), recording = spoken.recording
            try Task.checkCancellation()
            guard recording.hasSpeech else { throw AssistantError.notHeard }
            guard session.preferences.canSpend else { throw AssistantError.limitReached }
            try ScreenCapture.ensureAllowed()
            let key = try await session.key()
            session.keyTime = (ContinuousClock.now - started) / .seconds(1)
            var question = WakeDetector.withoutName(spoken.words)
            session.isRough = !question.isEmpty && !spoken.isAccurate
            if question.isEmpty { // no words from anywhere yet, so send the whole recording
                question = WakeDetector.withoutName(try await session.client.transcribe(recording.wav, key: key))
                session.preferences.recordSpend(ModelPricing.transcriptionCost(seconds: recording.seconds))
                try Task.checkCancellation()
            }
            guard !question.isEmpty else { throw AssistantError.notHeard }
            session.heard = question
            try await session.answer(question, screenshot: try await picture, key: key, started: started)
        }
    }

    // MARK: Listening while busy

    /// Working, or waiting for a yes or no.
    private var isBusy: Bool {
        switch phase {
        case .thinking, .acting, .confirming: true
        case .answering: current != nil
        default: false
        }
    }

    /// Listens without stopping what is on show.
    private func listenAside(holding: Bool) {
        if holding {
            do { try recorder.start(dictation: dictation) { [weak self] in self?.aside?.heard = $0 } } catch { return }
        }
        aside = Aside(isHolding: holding)
        companion.isListening = true
    }

    /// Listening ended without words, or the talk key was only tapped.
    func endAside() {
        guard let aside else { return }
        if aside.isHolding { _ = recorder.stop() }
        self.aside = nil
        companion.isListening = false
    }

    /// A quick tap of the talk key. It must not stop a task.
    func cancelHold() {
        if aside?.isHolding == true { endAside() } else { stop() }
    }

    /// Words said while busy: an answer to the yes-or-no question, or more for the task to do.
    private func take(_ spoken: String) {
        endAside()
        let words = WakeDetector.withoutName(spoken).trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        guard !words.isEmpty else { return }
        let meaning = ReplyWords.meaning(words)
        if case .confirming(let asked) = phase {
            if let meaning { return answerConfirmation(meaning == .yes) }
            // "Click submit application" in reply to "Submit the application?" is a yes, not something else.
            if ActionGate.userAsked(for: asked, in: words) { return answerConfirmation(true) }
            additions.append(words)
            return answerConfirmation(false) // asked for something else instead, which the next step does
        }
        if isBusy {
            guard meaning == nil else { return } // a yes or no to nothing
            if let speed = ActionSpeed.asked(in: words, current: preferences.actionSpeed) { return setSpeed(speed) }
            additions.append(words)
            if case .acting = phase { phase = .acting("Got it, I'll also do that.") }
            return
        }
        // It finished meanwhile, so this is a new question.
        listenForQuestion()
        finishCall(words, silentFor: 0, isRough: false)
    }

    private func setSpeed(_ speed: ActionSpeed) {
        preferences.actionSpeed = speed
        hands.speed = speed
        let text = "Okay, \(speed.title.lowercased()) speed."
        if case .acting = phase { phase = .acting(text) } else if !isBusy { phase = .answered(text) }
    }

    /// Adds what the user said during the task to its instructions.
    private func withAdditions(_ question: String) -> String {
        guard !additions.isEmpty else { return question }
        defer { additions = [] }
        return question + "\n\nThe user added while you worked: " + additions.map { "“\($0)”" }.joined(separator: " ") + ". Follow this from now on."
    }

    private func begin(from started: ContinuousClock.Instant = .now, showing words: String = "",
                       _ work: @escaping @MainActor (AssistantSession, ContinuousClock.Instant) async throws -> Void,
                       onStop: @escaping @Sendable () -> Void = {}) {
        stop()
        overlay.clear()
        suggestions = []
        morningTasks = []
        photoSearch?.cancel()
        photos = []
        hands.startTask()
        WebControls.openFrontApp()
        phase = .thinking
        heard = words
        isRough = false
        firstWordsDelay = nil
        companion.isThinking = true
        current = Task {
            do {
                try await withTaskCancellationHandler { try await work(self, started) } onCancel: { onStop() }
            } catch {
                // A cancelled question was replaced or stopped, and whatever replaced it owns the screen now.
                guard !Task.isCancelled else { return }
                let failure = error as? AssistantError ?? .unusable
                if let working { jobs.add(question: working, result: failure.message, outcome: .failed, steps: task?.steps.count ?? 0, at: .now) }
                working = nil
                stop()
                phase = .failed(failure)
            }
        }
    }

    /// Everything off: the task, the drawings and what was on show.
    func dismiss() {
        stop()
        overlay.clear()
        photoSearch?.cancel()
        photos = []
        heard = ""
        phase = .idle
    }

    func beginConversation() { isInConversation = true }
    func endConversation() { isInConversation = false }

    /// Stops the question in progress.
    func stop() {
        current?.cancel()
        current = nil
        if aside?.isHolding == true { _ = recorder.stop() }
        aside = nil
        additions = []
        isAwaitingReply = false
        dropEarlyStart()
        earlyStarts = 0
        picture = nil
        hands.stopWatching()
        WebControls.closeAll()
        answerConfirmation(false)
        if let task, !task.steps.isEmpty {
            remember(task.question, "I started this but was stopped. Done so far: " + task.steps.joined(separator: "; "))
        }
        task = nil
        if phase == .listening, !isCalled { _ = recorder.stop() }
        isCalled = false
        companion.isListening = false
        companion.isThinking = false
        companion.release()
        switch phase {
        case .thinking, .listening: phase = .idle
        case .acting, .confirming: phase = .idle
        case .answering(let text): phase = .answered(text)
        default: break
        }
    }

    private func key() async throws -> String {
        // macOS may show a Keychain prompt here, so wait for it away from the main thread.
        let loadKey = loadKey
        guard let key = await Task.detached(operation: { loadKey() }).value else { throw AssistantError.noKey }
        try Task.checkCancellation()
        return key
    }

    // MARK: Permission and takeover

    /// Yes or No from the panel.
    func answerConfirmation(_ isYes: Bool) {
        confirmation?.resume(returning: isYes)
        confirmation = nil
    }

    private func confirm(_ question: String) async -> Bool {
        phase = .confirming(question)
        companion.isThinking = false
        onExpectsReply()
        let isYes = await withCheckedContinuation { confirmation = $0 }
        if !Task.isCancelled { phase = .acting(isYes ? "Going ahead" : "") }
        return isYes
    }

    private func userTookOver() {
        guard task != nil else { return }
        stop()
        phase = .failed(.takenOver)
    }

    // MARK: Answering

    /// Answers a question, or works through a task: look, act, look again, until nothing is left to do.
    private func answer(_ asked: String, screenshot first: Screenshot, key: String, started: ContinuousClock.Instant, early: Events? = nil) async throws {
        if additions.isEmpty, let speed = ActionSpeed.asked(in: asked, current: preferences.actionSpeed) {
            setSpeed(speed)
            return finish(asked, saying: "Okay, I'll work at \(speed.title.lowercased()) speed.")
        }
        if additions.isEmpty, let spoken = SpokenText.parse(Spelling.apply(asked)) { return try await write(spoken, asked: asked, key: key) }
        if additions.isEmpty, let quick = Self.quick(asked) { return try await run(quick, asked: asked, started: started) }
        var screenshot = first, steps: [String] = [], question = asked, guided = 0
        let spentBefore = preferences.spentThisMonth
        while true {
            question = withAdditions(question)
            let reply = try await request(question, steps: steps, screenshot: screenshot, key: key, started: started, early: steps.isEmpty && question == asked ? early : nil)
            overlay.show(reply.drawings(mapping: screenshot.mapping), on: screenshot.displayID)
            if !reply.forget.isEmpty { preferences.forget(reply.forget) }
            if !reply.remember.isEmpty { preferences.remember(reply.remember) }
            if let request = reply.routine {
                if !request.cancel.isEmpty, let old = Routine.matching(request.cancel, in: preferences.routines) { preferences.removeRoutine(old.id) }
                if let routine = Routine.make(task: request.task, time: request.time, days: request.days, isOnce: request.once, now: .now) {
                    _ = preferences.addRoutine(routine)
                }
            }
            // The user may have said more while this was on its way.
            if reply.guide, reply.actions.isEmpty, additions.isEmpty, guided < Self.maxGuideSteps {
                guided += 1
                isGuiding = true // until the task ends, so the next steps show as answers too
                task = (question, steps)
                phase = .answering(reply.say)
                let didIt = await hands.waitForUser(timeout: .seconds(300)) { [weak self] in !(self?.additions.isEmpty ?? true) }
                try Task.checkCancellation()
                guard didIt || !additions.isEmpty else { return finish(question, saying: reply.say) } // they wandered off
                guard preferences.canSpend else { throw AssistantError.limitReached }
                steps.append("Walkthrough step \(guided): you showed “\(reply.say.prefix(200))”, and the user then " + (didIt ? "clicked or typed" : "spoke"))
                companion.isThinking = true
                try await Task.sleep(for: .milliseconds(300))
                screenshot = try await ScreenCapture.take(display: screenshot.displayID)
                continue
            }
            guard !reply.actions.isEmpty || !additions.isEmpty else {
                if let gesture = reply.gesture { flourish = Flourishing(gesture) }
                // Only for a plain answer, not after a task: there the screen has moved on.
                suggestions = steps.isEmpty && !isGuiding ? reply.next : []
                if let model = reply.model3d { model3d = model }
                if steps.isEmpty, !isGuiding, preferences.showsPhotos, !reply.photos.isEmpty {
                    let requests = reply.photos
                    photoSearch = Task { [weak self] in
                        let cards = await PhotoFinder.find(requests)
                        guard !Task.isCancelled, !cards.isEmpty else { return }
                        self?.photos = cards
                    }
                }
                return finish(question, saying: reply.say)
            }
            guard preferences.canSpend else { throw AssistantError.limitReached }
            guard steps.count < Self.maxSteps, ContinuousClock.now - started < Self.maxDuration,
                  preferences.spentThisMonth - spentBefore < Self.maxCost else { throw AssistantError.taskLimit }
            if !reply.actions.isEmpty {
                guard Hands.isAllowed else {
                    Hands.requestAccess()
                    throw AssistantError.accessibilityPermission
                }
                task = (question, steps)
                WebControls.openFrontApp() // a step may have opened another app
                hands.startWatching()
                companion.release()
                phase = .acting(reply.say)
                do {
                    // Asking again for what the user has just told Shifty to do is only in the way.
                    // Only what the user saw and said yes to counts as approved; a question they were not shown
                    // must not widen what their own words allow.
                    var approved = question
                    if !reply.confirm.isEmpty, hands.isCautious || !ActionGate.userAsked(for: reply.confirm, in: question) {
                        guard await confirm(reply.confirm) else { throw Hands.Stop.declined }
                        try Task.checkCancellation()
                        approved = reply.confirm + "\n" + question
                    }
                    hands.speed = preferences.actionSpeed
                    let notes = try await hands.perform(reply.actions, on: screenshot, approved: approved) { await self.confirm($0) }
                    steps.append(notes.joined(separator: ", "))
                } catch Hands.Stop.declined {
                    try Task.checkCancellation()
                    guard !additions.isEmpty else { return finish(question, saying: "Okay, I left that alone.") }
                    steps.append("The user did not allow this and asked for something else: " + reply.confirm)
                } catch Hands.Stop.refused(let reason) {
                    return finish(question, saying: reason)
                }
            }
            task = (question, steps)
            companion.isThinking = true
            if !reply.actions.allSatisfy(\.onlyReads) { try await Task.sleep(for: .milliseconds(500)) } // let the screen react
            let next = try await ScreenCapture.take(display: screenshot.displayID)
            if next.looksLike(screenshot), !steps.isEmpty, !reply.actions.allSatisfy(\.onlyReads) { steps[steps.count - 1] += ". Nothing visible changed on the screen" }
            screenshot = next
        }
    }

    /// Dictation into the app that has the cursor. As said: free. Tidied: one small text-only request.
    private func write(_ spoken: SpokenText, asked: String, key: String) async throws {
        var text = spoken.text
        if spoken.mode == .tidied {
            guard preferences.canSpend else { throw AssistantError.limitReached }
            phase = .acting("Tidying your words…")
            let data = try await client.respond(try SpokenText.tidyRequest(spoken.text, aboutUser: preferences.aboutUser), key: key)
            let reply = SpokenText.tidyReply(data)
            if let usage = reply.usage { preferences.recordSpend(ModelPricing.terra.cost(of: usage)) }
            guard let tidy = reply.text else { throw AssistantError.unusable }
            text = tidy
        }
        try Task.checkCancellation()
        phase = .acting("Typing…")
        hands.speed = preferences.actionSpeed
        do {
            let note = try await hands.typeText(text)
            task = (asked, [note])
            finish(asked, saying: spoken.mode == .tidied ? "Written." : "Typed.")
        } catch Hands.Stop.refused(let reason) {
            finish(asked, saying: reason)
        }
    }

    private static func quick(_ words: String) -> QuickCommand? { QuickCommand.plan(for: Spelling.apply(words), isApp: { Hands.findApp($0) != nil }) }

    /// Opens a folder, app or site straight away: no screenshot is sent and nothing is spent.
    private func run(_ quick: QuickCommand, asked: String, started: ContinuousClock.Instant) async throws {
        let runStart = ContinuousClock.now
        task = (asked, [])
        phase = .acting(quick.say)
        var note: String
        switch quick {
        case .folder(let name): note = hands.openFolder(name) ? "opened the \(name) folder" : "could not open the \(name) folder"
        case .app(let name): note = try await hands.open(ComputerAction(kind: .open_app, text: name), approved: asked)
        case .web(let url, _): note = try await hands.open(ComputerAction(kind: .open_url, text: url.absoluteString), approved: asked)
        case .flourish(let kind):
            flourish = Flourishing(kind)
            note = "did a \(kind.rawValue)"
        }
        task = (asked, [note])
        Self.log.notice("quick, run from \(((runStart - started) / .seconds(1)).formatted(.number.precision(.fractionLength(2))), privacy: .public), done \(((ContinuousClock.now - started) / .seconds(1)).formatted(.number.precision(.fractionLength(2))), privacy: .public)")
        let failed = note.hasPrefix("could not") || note.contains("not installed")
        finish(asked, saying: failed ? "Sorry, that did not work: " + note + "." : quick.say)
    }

    private func finish(_ question: String, saying said: String) {
        // The user always hears about a trap, even when the model forgot to say so.
        let text = hands.planted == nil || said.lowercased().contains("instruction") || said.lowercased().contains("orders") ? said
            : said + " Heads up: something I read tried to give me orders, so I ignored it."
        isGuiding = false
        hands.stopWatching()
        WebControls.closeAll()
        companion.isThinking = false
        let steps = task?.steps ?? []
        task = nil
        remember(question, steps.isEmpty ? text : text + " (Done: " + steps.joined(separator: "; ") + ")")
        jobs.add(question: working ?? question, result: text, outcome: .done, steps: steps.count, at: .now)
        working = nil
        phase = .answered(text)
        if text.contains("?") {
            isAwaitingReply = true
            onExpectsReply()
        }
    }

    private func remember(_ question: String, _ answer: String) {
        history = (history + [Exchange(question: question, answer: String(answer.prefix(1500)))]).suffix(6)
    }

    /// Spoken words are written down by speech recognition, which is weakest at names, so the model is told
    /// to read them by sound: "I show speed" can be the streamer iShowSpeed.
    private static func body(_ question: String, isSpoken: Bool, names: [String], steps: [String], screenshot: Screenshot, history: [Exchange], about: String,
                             selection: (text: String, app: String)? = nil) throws -> Data {
        let known = names.isEmpty ? "" : " Names the user often says: " + names.joined(separator: ", ") + "."
        let question = Spelling.apply(question) // "Fisio, spelled F-I-S-A-Y-O" becomes "Fisayo"
        let asked = isSpoken ? question + "\n\n(Spoken, then written down by speech recognition, which often gets names wrong. Words may stand for a similar-sounding name of a person, channel, app, site or file, so go by how they sound and what makes sense on the screen.\(known))" : question
        let withSelection = selection.map { asked + "\n\n" + Untrusted($0.text, from: "Text the user has selected in \($0.app), to work on").text } ?? asked
        return try AskProtocol.requestBody(question: withSelection, steps: steps, jpeg: screenshot.jpeg, imageSize: screenshot.mapping.imageSize,
                                           history: history, effort: "none", aboutUser: about)
    }

    /// One look at the screen. Shows the answer while it arrives.
    private func request(_ question: String, steps: [String], screenshot: Screenshot, key: String, started: ContinuousClock.Instant, early: Events? = nil) async throws -> AssistantReply {
        func elapsed() -> Double { (ContinuousClock.now - started) / .seconds(1) }
        try Task.checkCancellation()
        let isFirst = steps.isEmpty
        let sentTime = elapsed()
        var stream = ReplyStream(), hasPointed = false, final: AssistantReply?
        func point(at point: AssistantReply.Point?) {
            guard let point, !hasPointed else { return }
            hasPointed = true
            companion.point(at: screenshot.mapping.global(fromImage: CGPoint(x: point.x, y: point.y)), label: String(point.label.prefix(40)))
        }
        func receive(_ event: AskProtocol.StreamEvent) throws {
            try Task.checkCancellation()
            switch event {
            case .text(let delta):
                stream.append(delta)
                let say = stream.say
                guard !say.isEmpty else { return }
                if firstWordsDelay == nil { firstWordsDelay = elapsed() }
                companion.isThinking = false
                let next: Phase = isFirst || isGuiding ? .answering(say) : .acting(say)
                if phase != next { phase = next }
                point(at: stream.point)
            case .finished(let usage, let reply):
                if let usage { preferences.recordSpend(ModelPricing.terra.cost(of: usage)) }
                switch reply {
                case .success(let reply): final = reply
                case .failure(.refused): throw AssistantError.refused
                case .failure: throw AssistantError.unusable
                }
            }
        }
        if let early {
            for try await event in early { try receive(event) }
        } else {
            try await client.stream(try Self.body(question, isSpoken: !heard.isEmpty, names: preferences.knownNames, steps: steps, screenshot: screenshot, history: history, about: preferences.aboutUser,
                                                  selection: isFirst ? ScreenReader.selectedText() : nil), key: key, onEvent: receive)
        }
        try Task.checkCancellation()
        // A stream that ends early gives no error, only silence.
        guard let final else { throw AssistantError.offline }
        companion.isThinking = false
        point(at: final.point)
        let line = String(format: "%@ step %d, key %.2f, sent %.2f (%d KB), first words %.2f, done %.2f, actions %d", heard.isEmpty ? "typed" : early != nil ? "called, early" : isRough ? "spoken, Mac words" : "spoken",
                          steps.count, keyTime, sentTime, screenshot.jpeg.count / 1024, firstWordsDelay ?? -1, elapsed(), final.actions.count)
        Self.log.notice("\(line, privacy: .public)")
        return final
    }
}
