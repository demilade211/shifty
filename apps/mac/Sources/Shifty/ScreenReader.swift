import AppKit
import Carbon.HIToolbox
import ShiftyCore

/// Asks macOS what is on screen, through Accessibility, so safety rules do not depend on the model's word.
@MainActor
enum ScreenReader {
    static func target(at point: CGPoint) -> ActionTarget {
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.4)
        var element: AXUIElement?
        guard AXUIElementCopyElementAtPosition(system, Float(point.x), Float(point.y), &element) == .success, let element else { return frontApp() }
        return describe(element)
    }

    static func focused() -> ActionTarget {
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.4)
        guard let element = child(system, kAXFocusedUIElementAttribute) else { return frontApp() }
        return describe(element)
    }

    /// Presses the button, link or other control under `point` through Accessibility, without moving the
    /// pointer. False when there is no such control or the app does not support it, so the mouse is used.
    static func press(at point: CGPoint) -> Bool {
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.4)
        var element: AXUIElement?
        guard AXUIElementCopyElementAtPosition(system, Float(point.x), Float(point.y), &element) == .success, var current = element else { return false }
        var pid: pid_t = 0
        AXUIElementGetPid(current, &pid)
        guard pid != ProcessInfo.processInfo.processIdentifier else { return false }
        // The text or icon under the pointer often sits inside the control.
        for _ in 0..<4 {
            if pressable.contains(text(current, kAXRoleAttribute)) {
                var names: CFArray?
                guard AXUIElementCopyActionNames(current, &names) == .success, (names as? [String] ?? []).contains(kAXPressAction) else { return false }
                return AXUIElementPerformAction(current, kAXPressAction as CFString) == .success
            }
            guard let parent = child(current, kAXParentAttribute) else { return false }
            current = parent
        }
        return false
    }

    private static let pressable: Set = [
        "AXButton", "AXLink", "AXCheckBox", "AXRadioButton", "AXMenuItem", "AXMenuBarItem", "AXMenuButton", "AXPopUpButton", "AXDisclosureTriangle", "AXTab",
    ]

    /// The text the user has selected in another app, for "make this shorter". Never from a password field.
    static func selectedText() -> (text: String, app: String)? {
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.3)
        guard let element = child(system, kAXFocusedUIElementAttribute) else { return nil }
        var pid: pid_t = 0
        AXUIElementGetPid(element, &pid)
        guard pid != ProcessInfo.processInfo.processIdentifier, text(element, kAXSubroleAttribute) != kAXSecureTextFieldSubrole else { return nil }
        let selected = text(element, kAXSelectedTextAttribute).trimmingCharacters(in: .whitespacesAndNewlines)
        guard selected.count >= 2, !IsSecureEventInputEnabled() else { return nil }
        return (String(selected.prefix(6000)), NSRunningApplication(processIdentifier: pid)?.localizedName ?? "another app")
    }

    private static func frontApp() -> ActionTarget {
        let app = NSWorkspace.shared.frontmostApplication
        return ActionTarget(app: app?.localizedName ?? "this app", bundleID: app?.bundleIdentifier ?? "")
    }

    private static func describe(_ element: AXUIElement) -> ActionTarget {
        var pid: pid_t = 0
        AXUIElementGetPid(element, &pid)
        guard pid != ProcessInfo.processInfo.processIdentifier else { return frontApp() }
        let app = NSRunningApplication(processIdentifier: pid)
        // The text or icon under the pointer often sits inside the real button, so look outwards for one.
        var current: AXUIElement? = element, control = element
        for _ in 0..<4 {
            guard let candidate = current else { break }
            if controls.contains(text(candidate, kAXRoleAttribute)) { control = candidate; break }
            current = child(candidate, kAXParentAttribute)
        }
        let role = text(control, kAXRoleAttribute)
        let isTextField = role.hasPrefix("AXText") || role == "AXComboBox"
        var names = [kAXTitleAttribute, kAXDescriptionAttribute, kAXHelpAttribute, kAXPlaceholderValueAttribute].map { text(control, $0) }
        if let title = child(control, kAXTitleUIElementAttribute) { names.append(text(title, kAXValueAttribute)) }
        // Never read what is inside a text field: it can be private, and it is not a name.
        if !isTextField {
            names.append(text(control, kAXValueAttribute))
            for inner in children(control).prefix(6) where !text(inner, kAXRoleAttribute).hasPrefix("AXTextField") {
                names += [text(inner, kAXTitleAttribute), text(inner, kAXValueAttribute), text(inner, kAXDescriptionAttribute)]
            }
        }
        let label = names.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.reduce(into: [String]()) { list, name in
            if !name.isEmpty, name.count < 200, !list.contains(name) { list.append(name) }
        }.joined(separator: " · ")
        return ActionTarget(app: app?.localizedName ?? "this app", bundleID: app?.bundleIdentifier ?? "", role: role, label: label,
                            isSecure: text(control, kAXSubroleAttribute) == kAXSecureTextFieldSubrole)
    }

    /// All the words in the front window, such as a long web page or document, beyond what fits on the screen.
    /// What is typed in text fields is left out, as everywhere else in Shifty.
    static func pageText() -> String {
        guard let app = NSWorkspace.shared.frontmostApplication, app.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return "" }
        let element = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(element, 0.5)
        // Chrome and other Chromium apps build their page tree only when asked.
        AXUIElementSetAttributeValue(element, "AXManualAccessibility" as CFString, kCFBooleanTrue)
        guard let window = child(element, kAXFocusedWindowAttribute) ?? child(element, kAXMainWindowAttribute) else { return "" }
        var parts: [String] = [], visited = 0, length = 0
        let deadline = Date().addingTimeInterval(2)
        func walk(_ node: AXUIElement, depth: Int) {
            guard visited < 8000, length < FileAccess.maxCharacters * 2, depth < 60, Date() < deadline else { return }
            visited += 1
            let role = text(node, kAXRoleAttribute)
            if role.hasPrefix("AXText") || role == "AXComboBox" || text(node, kAXSubroleAttribute) == kAXSecureTextFieldSubrole { return }
            if role == "AXStaticText" || role == "AXHeading" || role == "AXLink" {
                let words = text(node, kAXValueAttribute).isEmpty ? text(node, kAXTitleAttribute) : text(node, kAXValueAttribute)
                let trimmed = words.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty, parts.last != trimmed {
                    parts.append(trimmed)
                    length += trimmed.count
                }
                if role == "AXStaticText" { return }
            }
            for inner in children(node) { walk(inner, depth: depth + 1) }
        }
        walk(window, depth: 0)
        return parts.joined(separator: "\n")
    }

    private static let controls: Set = [
        "AXButton", "AXCheckBox", "AXRadioButton", "AXSwitch", "AXMenuItem", "AXMenuBarItem", "AXMenuButton", "AXPopUpButton", "AXLink", "AXTextField",
        "AXTextArea", "AXComboBox", "AXDockItem", "AXDisclosureTriangle",
    ]

    private static func value(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
    }

    private static func text(_ element: AXUIElement, _ name: String) -> String { value(element, name) as? String ?? "" }

    private static func child(_ element: AXUIElement, _ name: String) -> AXUIElement? {
        guard let value = value(element, name), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement) // the type was checked on the line above
    }

    private static func children(_ element: AXUIElement) -> [AXUIElement] { value(element, kAXChildrenAttribute) as? [AXUIElement] ?? [] }
}
