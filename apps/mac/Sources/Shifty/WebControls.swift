import AppKit

/// Chrome-family browsers hide their buttons from Accessibility until a screen reader asks for them.
/// Shifty asks while it works, so its safety checks can read names like "Send" and "Submit" there too, and puts things back afterwards. Only what Shifty turned on is turned off.
/// Chrome answers slowly while it builds its buttons, so the asking happens off the main thread
/// and never delays an answer.
@MainActor
enum WebControls {
    private static var opened: [pid_t: String] = [:]
    /// Work for the apps, in order, so turning off never overtakes turning on.
    private static var queue: Task<Void, Never>?

    /// Chrome needs a few seconds to build its buttons, so this is called as a question starts,
    /// well before the first click.
    static func openFrontApp() {
        guard let app = NSWorkspace.shared.frontmostApplication, opened[app.processIdentifier] == nil,
              let switchName = switchName(for: app) else { return }
        let pid = app.processIdentifier
        opened[pid] = switchName
        enqueue {
            guard Self.read(switchName, of: pid) != true else { return false } // a screen reader already has it on
            Self.write(switchName, true, of: pid)
            return true
        } after: { turnedOn in
            if !turnedOn { opened[pid] = "" } // remembered, so it is not asked again, but never turned off
        }
    }

    static func closeAll() {
        let apps = opened.filter { !$0.value.isEmpty }
        opened = [:]
        for (pid, switchName) in apps {
            enqueue {
                // Chrome can be busy for a second or two; check, and try again once.
                for _ in 0..<2 {
                    Self.write(switchName, false, of: pid)
                    if Self.read(switchName, of: pid) != true { break }
                    try? await Task.sleep(for: .milliseconds(500))
                }
                return true
            } after: { _ in }
        }
    }

    private static func enqueue(_ work: @escaping @Sendable () async -> Bool, after: @escaping @MainActor (Bool) -> Void) {
        let previous = queue
        queue = Task {
            await previous?.value
            let result = await Task.detached(operation: work).value
            after(result)
        }
    }

    private nonisolated static func element(_ pid: pid_t) -> AXUIElement {
        let element = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(element, 2)
        return element
    }

    private nonisolated static func read(_ name: String, of pid: pid_t) -> Bool? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element(pid), name as CFString, &value) == .success else { return nil }
        return value as? Bool
    }

    // Chrome reports an error even when it does what was asked, so the result is read back instead.
    private nonisolated static func write(_ name: String, _ isOn: Bool, of pid: pid_t) {
        AXUIElementSetAttributeValue(element(pid), name as CFString, isOn ? kCFBooleanTrue : kCFBooleanFalse)
    }

    /// Not Electron apps yet (their switch is AXManualAccessibility): some, such as VS Code, notice it and
    /// change into a screen reader mode, which would surprise the user.
    private static func switchName(for app: NSRunningApplication) -> String? {
        guard let id = app.bundleIdentifier, chromium.contains(id) else { return nil }
        return "AXEnhancedUserInterface"
    }

    private static let chromium: Set = [
        "com.google.Chrome", "com.google.Chrome.beta", "com.google.Chrome.canary", "org.chromium.Chromium", "com.brave.Browser",
        "com.microsoft.edgemac", "company.thebrowser.Browser", "com.vivaldi.Vivaldi", "com.operasoftware.Opera",
    ]
}
