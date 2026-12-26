import AppKit
import Carbon.HIToolbox
import ShiftyCore

/// Moves the mouse and types. Every action passes `ActionGate`, and the user's own input always wins.
@MainActor
final class Hands {
    enum Stop: Error { case declined, refused(String) }

    /// Marks Shifty's own events, so the user's real ones can be told apart.
    private static let tag: Int64 = 0x53_4849_4654
    private static let source: CGEventSource? = {
        let source = CGEventSource(stateID: .hidSystemState)
        source?.userData = tag
        return source
    }()

    /// Called when the user clicks, scrolls or types while Shifty is working.
    var onTakeover: () -> Void = {}
    /// Called with a screen position before it is used, so Shifty's own panel can get out of the way.
    var willTouch: (CGPoint) -> Void = { _ in }
    var didTouch: () -> Void = {}
    var willType: () -> Void = {}

    private var monitor: Any?
    private var travelled: CGFloat = 0
    private var lastMove = ContinuousClock.now - .seconds(60)
    private var isDragging = false

    static var isAllowed: Bool { AXIsProcessTrusted() }

    /// Shows the macOS request, which also adds Shifty to the Accessibility list.
    static func requestAccess() {
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }

    static func openPrivacySettings() {
        requestAccess()
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") { NSWorkspace.shared.open(url) }
    }

    // MARK: Watching the user

    func startWatching() {
        guard monitor == nil else { return }
        let events: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .leftMouseDown, .rightMouseDown, .otherMouseDown, .scrollWheel, .keyDown]
        monitor = NSEvent.addGlobalMonitorForEvents(matching: events) { [weak self] event in
            guard event.cgEvent?.getIntegerValueField(.eventSourceUserData) != Self.tag else { return }
            MainActor.assumeIsolated { self?.userDid(event) }
        }
    }

    func stopWatching() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        releaseMouse()
    }

    private func userDid(_ event: NSEvent) {
        if event.type == .keyDown, Self.isShiftyShortcut(event) { return } // talking to Shifty is not taking over
        switch event.type {
        case .mouseMoved, .leftMouseDragged:
            // A nudge of the desk is not a takeover.
            if ContinuousClock.now - lastMove > .milliseconds(500) { travelled = 0 }
            travelled += hypot(event.deltaX, event.deltaY)
            lastMove = .now
        case .scrollWheel where event.momentumPhase != []: break // still coasting from an earlier scroll
        default: onTakeover()
        }
    }

    private static func isShiftyShortcut(_ event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection([.command, .control, .option, .shift])
        if flags == .command, event.keyCode == 126 { return true } // Command+Up Arrow, talk
        return flags == [.control, .option] && [49, 37, 7].contains(event.keyCode) // Space, L, X
    }

    /// For a walkthrough: true once the user has clicked or typed and then paused for a moment, false when
    /// `stop` says so first or time runs out. Shifty's own events and shortcuts do not count.
    func waitForUser(timeout: Duration, stop: @escaping @MainActor () -> Bool) async -> Bool {
        final class Last { var at: ContinuousClock.Instant? }
        let last = Last()
        let monitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseUp, .rightMouseUp, .keyUp]) { event in
            guard event.cgEvent?.getIntegerValueField(.eventSourceUserData) != Self.tag, !Self.isShiftyShortcut(event) else { return }
            MainActor.assumeIsolated { last.at = .now }
        }
        defer { if let monitor { NSEvent.removeMonitor(monitor) } }
        let start = ContinuousClock.now
        while ContinuousClock.now - start < timeout, !Task.isCancelled {
            if stop() { return false }
            // Typing a word is several keys: wait until they stop.
            if let at = last.at, ContinuousClock.now - at > .milliseconds(1200) { return true }
            try? await Task.sleep(for: .milliseconds(100))
        }
        return false
    }

    private var userIsMoving: Bool { travelled > 30 && ContinuousClock.now - lastMove < .seconds(1) }

    // MARK: Acting

    /// Does the actions in order and returns a note about each. Stops early if the user moves the mouse,
    /// because the rest of the group was planned for a screen that may have changed.
    /// Set before each step from the user's choice; may change in the middle of a task.
    var speed: ActionSpeed = .fast
    /// Set once a page or file in this task tried to give orders; every action that could carry details away then
    /// needs a yes. The session clears it when a new task starts.
    var isCautious = false
    /// The planted words, for the session to tell the user about.
    private(set) var planted: String?

    func sawPlanted(_ words: String) {
        isCautious = true
        if planted == nil { planted = words }
    }

    func startTask() {
        isCautious = false
        planted = nil
    }

    func perform(_ actions: [ComputerAction], on screenshot: Screenshot, approved: String, ask: (String) async -> Bool) async throws -> [String] {
        while userIsMoving { try await Task.sleep(for: .milliseconds(100)) }
        travelled = 0
        var notes: [String] = []
        defer { releaseMouse() }
        for (index, action) in actions.enumerated() {
            try Task.checkCancellation()
            if index > 0, speed.betweenActions > .zero { try await Task.sleep(for: speed.betweenActions) }
            if userIsMoving { return notes + ["The user moved the mouse, so the rest of this step was skipped"] }
            let start = screenshot.screenPoint(action.start), end = screenshot.screenPoint(action.end)
            let target = action.usesPointer ? ScreenReader.target(at: start) : ScreenReader.focused()
            let dropTarget = action.kind == .drag ? ScreenReader.target(at: end) : nil
            switch ActionGate.judge(action, target: target, dropTarget: dropTarget, approved: approved, cautious: isCautious) {
            case .allow: break
            case .refuse(let reason): throw Stop.refused(reason)
            case .confirm(let question):
                guard await ask(question + "?") else { throw Stop.declined }
                try Task.checkCancellation()
                // The screen may have changed while the question was open.
                let now = action.usesPointer ? ScreenReader.target(at: start) : ScreenReader.focused()
                guard now == target else { return notes + ["The screen changed before this could be done, so it was skipped"] }
                travelled = 0
            }
            notes.append(try await perform(action, from: start, to: end, target: target, screenHeight: screenshot.mapping.displayFrame.height))
        }
        return notes
    }

    private func perform(_ action: ComputerAction, from start: CGPoint, to end: CGPoint, target: ActionTarget, screenHeight: Double) async throws -> String {
        let place = target.label.isEmpty ? "(\(Int(action.x)), \(Int(action.y)))" : "“\(target.label.prefix(60))”"
        switch action.kind {
        case .click where ScreenReader.press(at: start):
            // Pressed without touching the pointer, so the user can keep working.
            try await Task.sleep(for: .milliseconds(120))
            return "pressed \(place)"
        case .click, .double_click, .right_click:
            try await glide(to: start)
            willTouch(start)
            defer { didTouch() }
            let button: CGMouseButton = action.kind == .right_click ? .right : .left
            for count in 1...(action.kind == .double_click ? 2 : 1) {
                mouse(action.kind == .right_click ? .rightMouseDown : .leftMouseDown, start, button, clicks: count)
                try? await Task.sleep(for: .milliseconds(40)) // finish the click even when stopped
                mouse(action.kind == .right_click ? .rightMouseUp : .leftMouseUp, start, button, clicks: count)
                try await Task.sleep(for: .milliseconds(60))
            }
            return "\(action.kind.rawValue) on \(place)"
        case .drag:
            try await glide(to: start)
            willTouch(start)
            defer { didTouch() }
            mouse(.leftMouseDown, start, .left)
            isDragging = true
            try await Task.sleep(for: .milliseconds(120))
            for step in 1...20 {
                let t = CGFloat(step) / 20
                mouse(.leftMouseDragged, CGPoint(x: start.x + (end.x - start.x) * t, y: start.y + (end.y - start.y) * t), .left)
                try await Task.sleep(for: .milliseconds(15))
            }
            try await Task.sleep(for: .milliseconds(120))
            releaseMouse()
            return "drag from \(place) to (\(Int(action.x2)), \(Int(action.y2)))"
        case .scroll:
            try await glide(to: start)
            willTouch(start)
            defer { didTouch() }
            guard let distance = action.scrollDistance(screenHeight: screenHeight) else { return "did not scroll: the direction must be up, down, left or right" }
            // Many small turns, like a real wheel. Some apps ignore or cut short one huge one.
            let turns = max(8, Int(max(abs(distance.width), abs(distance.height)) / 120))
            for _ in 0..<turns {
                CGEvent(scrollWheelEvent2Source: Self.source, units: .pixel, wheelCount: 2, wheel1: -Int32(distance.height / Double(turns)),
                        wheel2: -Int32(distance.width / Double(turns)), wheel3: 0)?.post(tap: .cghidEventTap)
                try await Task.sleep(for: .milliseconds(12))
            }
            try await Task.sleep(for: .milliseconds(250))
            return "scrolled \(action.text)"
        case .type:
            willType()
            for character in action.text.prefix(4000) {
                try Task.checkCancellation()
                // The keyboard can move to a password prompt at any moment.
                guard !IsSecureEventInputEnabled() else { throw Stop.refused("A password field has the keyboard, so I stopped typing.") }
                if character.isNewline { press(.enter) } else { type(character) }
                try await Task.sleep(for: speed.keystroke)
            }
            return "typed “\(action.text.prefix(200))”"
        case .key:
            guard let combo = KeyCombo(action.text) else { return "unknown key" }
            guard !IsSecureEventInputEnabled() else { throw Stop.refused("A password field has the keyboard, so I stopped typing.") }
            willType()
            press(combo)
            try await Task.sleep(for: .milliseconds(80))
            return "pressed \(action.text)"
        case .wait:
            try await Task.sleep(for: .seconds(1))
            return "waited"
        case .open_app:
            guard let url = Self.findApp(action.text) else { return "“\(action.text)” is not installed" }
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = true
            guard (try? await NSWorkspace.shared.openApplication(at: url, configuration: configuration)) != nil else { return "could not open \(action.text)" }
            try await Task.sleep(for: .milliseconds(900))
            return "opened \(action.text)"
        case .open_file:
            let note = FileReader.open(action.text)
            try await Task.sleep(for: .milliseconds(400))
            return note
        case .find_file: return await FileReader.find(action.text)
        case .read_file:
            let read = await FileReader.read(action.text)
            if let planted = read.planted { sawPlanted(planted) }
            return read.note
        case .read_page:
            let words = ScreenReader.pageText()
            let app = NSWorkspace.shared.frontmostApplication?.localizedName ?? "the front window"
            guard !words.isEmpty else { return "could not read the words in \(app): it shows none to Accessibility" }
            let read = Untrusted(FileAccess.clip(words), from: "read the words in \(app)")
            if let planted = read.planted { sawPlanted(planted) }
            return read.text
        case .open_url:
            guard let url = URL(string: action.text), NSWorkspace.shared.open(url) else { return "could not open that address" }
            try await Task.sleep(for: .milliseconds(1200))
            return "opened \(action.text.prefix(200))"
        }
    }

    static func findApp(_ name: String) -> URL? {
        let name = name.trimmingCharacters(in: .whitespaces).lowercased().replacingOccurrences(of: ".app", with: "")
        let folders = ["/Applications", "/System/Applications", "/System/Applications/Utilities", "/Applications/Utilities",
                       "/System/Library/CoreServices", NSHomeDirectory() + "/Applications"]
        for folder in folders {
            let apps = (try? FileManager.default.contentsOfDirectory(at: URL(filePath: folder), includingPropertiesForKeys: nil)) ?? []
            if let match = apps.first(where: { $0.pathExtension == "app" && $0.deletingPathExtension().lastPathComponent.lowercased() == name }) { return match }
        }
        return nil
    }

    // MARK: Events

    /// Moves the pointer where the user can follow it.
    /// Opens an app or a web address for a quick command, which has no screenshot. The same rules apply.
    func open(_ action: ComputerAction, approved: String) async throws -> String {
        let nowhere = ActionTarget(app: "", bundleID: "")
        guard action.kind == .open_app || action.kind == .open_url else { return "could not do that" }
        guard case .allow = ActionGate.judge(action, target: nowhere, approved: approved) else { throw Stop.refused("I only open apps and ordinary web addresses.") }
        return try await perform(action, from: .zero, to: .zero, target: nowhere, screenHeight: 0)
    }

    /// Types into whatever has the keyboard, for dictation. Line breaks are Shift+Return, which makes a new
    /// line without sending in chat apps. Password fields are refused, as everywhere.
    func typeText(_ text: String) async throws -> String {
        let target = ScreenReader.focused()
        let plain = ComputerAction(kind: .type, text: text.replacingOccurrences(of: "\n", with: " "))
        if case .refuse(let reason) = ActionGate.judge(plain, target: target) { throw Stop.refused(reason) }
        willType()
        let newLine = KeyCombo(code: KeyCombo.enter.code, name: "return", modifiers: .shift)
        for character in text.prefix(8000) {
            try Task.checkCancellation()
            guard !IsSecureEventInputEnabled() else { throw Stop.refused("A password field has the keyboard, so I stopped typing.") }
            if character.isNewline { press(newLine) } else { type(character) }
            try await Task.sleep(for: speed.keystroke)
        }
        return "typed into \(target.app)"
    }

    /// One of the user's own folders, from the fixed list quick commands allow.
    func openFolder(_ name: String) -> Bool {
        guard ["Downloads", "Documents", "Desktop", "Pictures", "Music", "Movies"].contains(name) else { return false }
        return NSWorkspace.shared.open(FileManager.default.homeDirectoryForCurrentUser.appending(path: name, directoryHint: .isDirectory))
    }

    private func glide(to point: CGPoint) async throws {
        let from = CGEvent(source: nil)?.location ?? point
        let steps = max(10, Int(speed.glide / .milliseconds(12)))
        for step in 1...steps {
            let t = CGFloat(step) / CGFloat(steps), eased = t * t * (3 - 2 * t)
            mouse(.mouseMoved, CGPoint(x: from.x + (point.x - from.x) * eased, y: from.y + (point.y - from.y) * eased), .left)
            try await Task.sleep(for: .milliseconds(12))
        }
        if speed.hover > .zero { try await Task.sleep(for: speed.hover) }
    }

    private func mouse(_ type: CGEventType, _ point: CGPoint, _ button: CGMouseButton, clicks: Int = 1) {
        guard let event = CGEvent(mouseEventSource: Self.source, mouseType: type, mouseCursorPosition: point, mouseButton: button) else { return }
        event.setIntegerValueField(.mouseEventClickState, value: Int64(clicks))
        event.flags = []
        event.post(tap: .cghidEventTap)
    }

    /// Never leaves a button held down, whatever ended the task.
    private func releaseMouse() {
        guard isDragging else { return }
        isDragging = false
        mouse(.leftMouseUp, CGEvent(source: nil)?.location ?? .zero, .left)
    }

    private func press(_ combo: KeyCombo) {
        var flags: CGEventFlags = []
        if combo.modifiers.contains(.command) { flags.insert(.maskCommand) }
        if combo.modifiers.contains(.shift) { flags.insert(.maskShift) }
        if combo.modifiers.contains(.option) { flags.insert(.maskAlternate) }
        if combo.modifiers.contains(.control) { flags.insert(.maskControl) }
        for isDown in [true, false] {
            let event = CGEvent(keyboardEventSource: Self.source, virtualKey: combo.code, keyDown: isDown)
            event?.flags = flags
            event?.post(tap: .cghidEventTap)
        }
    }

    private func type(_ character: Character) {
        let units = Array(String(character).utf16)
        for isDown in [true, false] {
            let event = CGEvent(keyboardEventSource: Self.source, virtualKey: 0, keyDown: isDown)
            event?.flags = []
            event?.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
            event?.post(tap: .cghidEventTap)
        }
    }
}
