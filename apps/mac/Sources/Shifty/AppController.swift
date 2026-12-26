import AppKit
import Carbon.HIToolbox
import Combine
import ShiftyCore
import SwiftUI

@MainActor
final class AppController: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let preferences = Preferences()
    private lazy var companion = Companion(isVisible: preferences.showsCompanion)
    private lazy var overlay = OverlayController(companion: companion)
    private lazy var session = makeSession()
    private lazy var askPanel = AskPanel(session: session, preferences: preferences) { [weak self] in self?.openSettings() }
    private let listener = WakeListener()
    private var statusItem: NSStatusItem?
    private var settingsWindow: NSWindow?
    private var jobsWindow: NSWindow?
    private lazy var modelWindow: ModelWindow = {
        let window = ModelWindow()
        window.onAsk = { [weak self] question in
            self?.session.ask(question)
            self?.askPanel.showReply()
        }
        return window
    }()
    private var hotKeys: HotKeys?
    private var holdTimer: Task<Void, Never>?
    private var subscriptions: Set<AnyCancellable> = []
    private var routineRunner: RoutineRunner?

    func applicationDidFinishLaunching(_: Notification) {
        #if DEBUG
        // Runs beside the owner's Shifty, so it takes no shortcuts, shows nothing and keeps its own spending record.
        if let bench = CommandLine.arguments.first(where: { $0.hasPrefix("--bench=") }) {
            Task {
                await Bench(preferences: Preferences(store: UserDefaults(suiteName: "com.shifty.mac.bench")!)).run(String(bench.dropFirst(8)))
                NSApp.terminate(nil)
            }
            return
        }
        #endif
        NSApp.mainMenu = editMenu()
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = ShiftyArt.menuBarFace
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item

        _ = overlay
        session.hands.willTouch = { [weak self] in self?.askPanel.stepAside(for: $0) }
        session.hands.didTouch = { [weak self] in self?.askPanel.stepBack() }
        session.hands.willType = { [weak self] in self?.askPanel.releaseKeyboard() }
        // A question nobody can see would stall the task.
        // Published values arrive before they are set, so wait a turn or the panel would redraw the old text.
        session.$phase.receive(on: RunLoop.main).sink { [weak self] in
            if case .confirming = $0 { self?.askPanel.showReply() }
        }.store(in: &subscriptions)
        listener.dictation = session.dictation
        Task { await LiveWords.prepare() }
        companion.start()
        preferences.$showsCompanion.sink { [weak self] in self?.companion.isVisible = $0 }.store(in: &subscriptions)

        listener.onFailure = { [weak self] error in
            guard let self else { return }
            preferences.listensForName = false
            showListening()
            session.report(error)
            askPanel.showReply()
        }
        listener.onEvent = { [weak self] in self?.called($0) }
        session.onExpectsReply = { [weak self] in self?.listener.expectReply() }
        session.$model3d.compactMap { $0 }.receive(on: RunLoop.main).sink { [weak self] in self?.modelWindow.show($0) }.store(in: &subscriptions)
        session.$isInConversation.receive(on: RunLoop.main).sink { [weak self] in self?.listener.isInConversation = $0 }.store(in: &subscriptions)
        preferences.$listensForName.removeDuplicates().receive(on: RunLoop.main).sink { [weak self] in self?.setListening($0) }.store(in: &subscriptions)
        #if DEBUG
        // Test builds only: open the Jobs window by itself, so it can be checked without the menu bar.
        if let seconds = ProcessInfo.processInfo.environment["SHIFTY_TEST_MORNING"].flatMap(Double.init) {
            DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
                Task { if await self?.session.offerMorning() == true { self?.askPanel.showReply() } }
            }
        }
        if let seconds = ProcessInfo.processInfo.environment["SHIFTY_TEST_OPEN_JOBS"].flatMap(Double.init) {
            DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in self?.openJobs() }
        }
        #endif
        routineRunner = RoutineRunner(preferences: preferences, isFree: { [weak self] in self?.session.isFree ?? false }) { [weak self] routine in
            guard let self else { return false }
            askPanel.showReply()
            return await session.runRoutine(routine)
        }
        routineRunner?.offerMorning = { [weak self] in
            guard let self, await session.offerMorning() else { return }
            askPanel.showReply()
        }
        askPanel.onClose = { [weak self] in
            self?.session.endConversation()
            self?.listener.cancelQuestion()
        }

        let hotKeys = HotKeys()
        let registered = [
            hotKeys.register(key: kVK_Space) { [weak self] in self?.askPanel.toggle() },
            hotKeys.register(key: kVK_UpArrow, modifiers: cmdKey, action: { [weak self] in self?.talkKeyPressed() },
                             release: { [weak self] in self?.talkKeyReleased() }),
            hotKeys.register(key: kVK_ANSI_L) { [weak self] in self?.toggleListening() },
            hotKeys.register(key: kVK_ANSI_X) { [weak self] in self?.clearScreen() },
        ]
        if registered.contains(false) { NSLog("Shifty: a keyboard shortcut is already used by another app") }
        self.hotKeys = hotKeys
        if !UserDefaults.standard.bool(forKey: "hasShownIcon") {
            UserDefaults.standard.set(true, forKey: "hasShownIcon")
            showIcon()
        }
        #if DEBUG
        runTestArguments()
        #endif
    }

    /// Opening Shifty while it is already running is how people look for it, so show both ways in.
    func applicationShouldHandleReopen(_: NSApplication, hasVisibleWindows _: Bool) -> Bool {
        if !askPanel.isVisible { askPanel.toggle() }
        showIcon()
        return false
    }

    /// Points at the menu bar icon. Full-screen apps hide the menu bar, so the label says how to reveal it.
    private func showIcon() {
        Task {
            try? await Task.sleep(for: .seconds(1)) // macOS places a new icon shortly after launch
            guard let window = statusItem?.button?.window else { return }
            companion.point(at: CGPoint(x: window.frame.midX, y: window.frame.midY), label: "My menu is here. Hidden? Move the mouse to the top")
        }
    }

    // MARK: Listening for the name

    private func setListening(_ isOn: Bool) {
        guard isOn else {
            let wasOn = listener.isOn
            listener.turnOff()
            showListening()
            if wasOn { notify("I've stopped listening. Press Control+Option+L when you want me back.") }
            return
        }
        Task {
            do {
                try await listener.turnOn()
                // Switched off again while macOS was asking for permission.
                if !preferences.listensForName { listener.turnOff() }
                if listener.isOn { notify("I'm listening. Say “Shifty”, then ask me anything.") }
            } catch {
                preferences.listensForName = false
                session.report(error as? AssistantError ?? .noMicrophone)
                askPanel.showReply()
            }
            showListening()
        }
    }

    /// The menu bar icon is easy to miss, or hidden, so a change is also said in the pop-up.
    private func notify(_ text: String) {
        if session.notify(text), !askPanel.isOpenForTyping { askPanel.showReply() }
    }

    /// The menu bar icon always tells whether Shifty is listening.
    private func showListening() {
        statusItem?.button?.image = listener.isOn ? NSImage(systemSymbolName: "ear.fill", accessibilityDescription: "Shifty, listening") : ShiftyArt.menuBarFace
    }

    private func called(_ event: WakeDetector.Event) {
        switch event {
        case .woke:
            session.beginConversation()
            session.wake()
            askPanel.showReply()
        case .heard(let words): session.hearing(words)
        case .paused(let words): session.startEarly(words, isRough: !listener.isAccurate)
        case .finished(let words):
            if Spelling.isSpelling(words) { HearingNotes.spelled(words, from: listener.source.name, macWords: listener.source.macWords) }
            session.finishCall(words, silentFor: listener.silence, isRough: !listener.isAccurate)
        case .gaveUp:
            session.endAside()
            guard session.phase == .listening else { break }
            // In a conversation the panel stays open, still listening for the next task.
            if session.isInConversation { session.stop() } else { askPanel.close() }
        case .command(.stop):
            // To a yes-or-no question, "no" means no. Anything else stops everything.
            if case .confirming = session.phase {
                session.endAside()
                session.answerConfirmation(false)
            } else {
                askPanel.close()
            }
        case .command(.sleep):
            askPanel.close()
            preferences.listensForName = false
        }
    }

    @objc private func toggleListening() { preferences.listensForName.toggle() }

    // MARK: Talk shortcut

    /// Recording starts at once so the first word is not lost. The panel waits a moment, because
    /// Command+Up Arrow is also a common editing shortcut and a quick press is probably a habit.
    private func talkKeyPressed() {
        listener.pause()
        session.startListening()
        holdTimer?.cancel()
        holdTimer = Task {
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            holdTimer = nil
            if listener.isOn { session.beginConversation() }
            askPanel.showReply()
        }
    }

    private func talkKeyReleased() {
        defer { listener.resume() }
        if let holdTimer {
            holdTimer.cancel()
            self.holdTimer = nil
            session.cancelHold()
        } else {
            session.finishListening()
        }
    }

    // MARK: Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        func add(_ title: String, _ action: Selector, key: String = "", on: Bool? = nil) {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
            item.target = self
            if !key.isEmpty { item.keyEquivalentModifierMask = [.control, .option] }
            if let on { item.state = on ? .on : .off }
            menu.addItem(item)
        }
        add("Ask Shifty", #selector(ask), key: " ")
        add("Listen for “Shifty”", #selector(toggleListening), key: "l", on: preferences.listensForName)
        add("Clear Drawings", #selector(clearScreen), key: "x")
        add("Show Me a Demo", #selector(demo))
        add("Jobs…", #selector(openJobs))
        menu.addItem(.separator())
        add("Show Companion", #selector(toggleCompanion), on: preferences.showsCompanion)
        if !ScreenCapture.isAllowed { add("Allow Screen Recording…", #selector(allowCapture)) }
        menu.addItem(.separator())
        let spend = NSMenuItem(title: String(format: "About $%.3f of $%.2f this month", preferences.spentThisMonth, preferences.monthlyLimit), action: nil, keyEquivalent: "")
        menu.addItem(spend)
        add("Settings…", #selector(openSettings))
        menu.addItem(NSMenuItem(title: "Quit Shifty", action: #selector(NSApplication.terminate), keyEquivalent: "q"))
    }

    /// Menu bar apps get no Edit menu by default, and without one Command+V does not work in text fields.
    private func editMenu() -> NSMenu {
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll), keyEquivalent: "a")
        let main = NSMenu(), item = NSMenuItem()
        item.submenu = edit
        main.addItem(item)
        return main
    }

    @objc private func ask() { askPanel.toggle() }
    @objc private func toggleCompanion() { preferences.showsCompanion.toggle() }
    @objc private func allowCapture() { ScreenCapture.openPrivacySettings() }

    @objc private func clearScreen() {
        overlay.clear()
        companion.release()
    }

    @objc private func openJobs() {
        if jobsWindow == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: JobsView(session: session)))
            window.title = "Shifty Jobs"
            window.styleMask = [.titled, .closable, .resizable]
            window.isReleasedWhenClosed = false
            window.center()
            jobsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        jobsWindow?.makeKeyAndOrderFront(nil)
    }

    @objc private func openSettings() {
        askPanel.orderOut(nil)
        if settingsWindow == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(preferences: preferences)))
            window.title = "Shifty Settings"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.center()
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    /// Shows every kind of drawing. Works offline and costs nothing.
    @objc private func demo() {
        guard let screen = NSScreen.underCursor, let id = screen.displayID else { return }
        let w = screen.frame.width, h = screen.frame.height
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: w * x, y: h * y) }
        overlay.show([
            Drawing(kind: .circle, start: point(0.18, 0.3), end: point(0.28, 0.4), color: .blue),
            Drawing(kind: .note, start: point(0.16, 0.45), end: point(0.16, 0.45), text: "I can circle things", color: .blue),
            Drawing(kind: .box, start: point(0.42, 0.3), end: point(0.56, 0.4), color: .green),
            Drawing(kind: .note, start: point(0.42, 0.45), end: point(0.42, 0.45), text: "box them", color: .green),
            Drawing(kind: .highlight, start: point(0.7, 0.33), end: point(0.86, 0.37), color: .yellow),
            Drawing(kind: .note, start: point(0.7, 0.45), end: point(0.7, 0.45), text: "or highlight them", color: .yellow),
            Drawing(kind: .line, start: point(0.18, 0.62), end: point(0.36, 0.62), color: .red),
            Drawing(kind: .arrow, start: point(0.42, 0.72), end: point(0.6, 0.62), color: .orange),
        ], on: id)
        companion.point(at: ScreenMapping.global(fromLocal: point(0.62, 0.61), in: screen.frame), label: "And point here")
    }

    // MARK: Testing

    private func makeSession() -> AssistantSession {
        #if DEBUG
        // Local testing only. The real key is never sent to a test server.
        let recorder: VoiceRecording = ProcessInfo.processInfo.environment["SHIFTY_TEST_VOICE"] == nil ? TestRecorder() : VoiceRecorder()
        if let address = ProcessInfo.processInfo.environment["SHIFTY_TEST_API"], let url = URL(string: address) {
            return AssistantSession(companion: companion, overlay: overlay, preferences: preferences,
                                    client: OpenAIClient(base: url), loadKey: { "test-key" }, recorder: recorder)
        }
        #endif
        return AssistantSession(companion: companion, overlay: overlay, preferences: preferences)
    }

    #if DEBUG
    private func runTestArguments() {
        for argument in CommandLine.arguments {
            if argument == "--demo" { demo() }
            if argument == "--settings" { openSettings() }
            if argument.hasPrefix("--ask=") {
                askPanel.toggle()
                NSLog("Shifty test: keyboard held after opening = %d", askPanel.isKeyWindow)
                askPanel.releaseKeyboard()
                NSLog("Shifty test: keyboard held after sending = %d", askPanel.isKeyWindow)
                session.ask(String(argument.dropFirst(6)))
            }
        }
    }
    #endif
}

#if DEBUG
/// Stands in for the microphone in local tests: a tone, or silence with SHIFTY_TEST_SILENCE.
@MainActor
private final class TestRecorder: VoiceRecording {
    func start(dictation _: Dictation, onWords: @escaping @MainActor (String) -> Void) throws { Task { onWords("Where is the") } }
    func finish() async -> SpokenWords { SpokenWords(recording: stop()) }
    func stop() -> Recording {
        let volume = ProcessInfo.processInfo.environment["SHIFTY_TEST_SILENCE"] == nil ? 8000.0 : 0
        return Recording(samples: (0..<24_000).map { Int16(volume * sin(Double($0) * 0.17)) })
    }
}
#endif
