import Foundation

/// What macOS says is under the pointer or has the keyboard. This does not come from the model.
public struct ActionTarget: Equatable, Sendable {
    public var app: String, bundleID: String, role: String, label: String
    public var isSecure: Bool

    public init(app: String = "", bundleID: String = "", role: String = "", label: String = "", isSecure: Bool = false) {
        self.app = app
        self.bundleID = bundleID
        self.role = role
        self.label = label
        self.isSecure = isSecure
    }
}

/// The safety rules for acting. They hold whatever the model says or a web page tells it.
public enum ActionGate {
    public enum Verdict: Equatable, Sendable { case allow, confirm(String), refuse(String) }

    private static let riskyWords = [
        "send", "post", "publish", "tweet", "reply", "submit", "buy", "pay", "purchase", "order", "checkout", "check out", "subscribe",
        "donate", "transfer", "withdraw", "book", "delete", "remove", "erase", "trash", "bin", "discard", "empty", "reset", "overwrite",
        "replace", "don't save", "uninstall", "install", "update", "allow", "grant", "authorize", "authorise", "approve", "accept", "agree", "enable",
        "share", "invite", "unsubscribe", "deactivate", "sign out", "log out", "shut down", "restart",
    ]
    private static let secretWords = [
        "password", "passcode", "passphrase", "verification code", "security code", "one-time code", "cvv", "cvc", "card number", "pin",
        "secret", "api key", "recovery",
    ]
    private static let terminals: Set = [
        "com.apple.Terminal", "com.googlecode.iterm2", "dev.warp.Warp-Stable", "com.mitchellh.ghostty", "net.kovidgoyal.kitty", "org.alacritty",
        "com.github.wez.wezterm", "com.apple.ScriptEditor2",
    ]
    private static let messengers: Set = [
        "com.apple.MobileSMS", "com.apple.mail", "net.whatsapp.WhatsApp", "com.tinyspeck.slackmacgap", "ru.keepcoder.Telegram",
        "org.telegram.desktop", "com.hnc.Discord", "com.microsoft.teams2", "com.facebook.archon", "org.whispersystems.signal-desktop",
        "com.microsoft.Outlook",
    ]
    private static let browsers: Set = [
        "com.google.Chrome", "com.apple.Safari", "org.mozilla.firefox", "company.thebrowser.Browser", "com.microsoft.edgemac", "com.brave.Browser",
        "company.thebrowser.dia", "com.openai.atlas",
    ]
    private static let aiTools = ["chatgpt", "chat gpt", "gemini", "claude", "copilot", "perplexity"]
    private static let offLimits: Set = [
        "com.apple.SecurityAgent", "com.apple.Passwords", "com.apple.keychainaccess", "com.apple.LocalAuthentication.UIAgent",
        "com.1password.1password", "com.bitwarden.desktop", "com.apple.UserNotificationCenter",
    ]

    /// The first word in `text` that makes an action need a yes, such as "submit" or "send".
    public static func riskyWord(in text: String) -> String? { firstWord(of: riskyWords, in: text) }

    /// The user asked for this very thing in their own words, such as "click Submit application" before
    /// "Submit the application?". Spoken by the user, never read from the screen, so a page cannot fake it.
    /// Every risky thing in the question has to be in the user's words: "send it" does not cover "send and delete".
    public static func userAsked(for question: String, in userWords: String) -> Bool {
        let asked = riskyWords.filter { firstWord(of: [$0], in: question) != nil }
        return !asked.isEmpty && asked.allSatisfy { firstWord(of: [$0], in: userWords) != nil }
    }

    /// `approved` is what the user has just said yes to, so the same thing is not asked twice.
    /// `cautious` is for the rest of a task after a page or file tried to give orders: nothing is taken as already
    /// approved, and typing, opening and Return also need a yes, since they could carry the user's details away.
    public static func judge(_ action: ComputerAction, target: ActionTarget, dropTarget: ActionTarget? = nil, approved: String = "",
                             cautious: Bool = false) -> Verdict {
        if offLimits.contains(target.bundleID), action.usesPointer || action.usesKeyboard {
            return .refuse("\(target.app) is for you to use. I do not touch passwords or permission prompts.")
        }
        let verdict = judge(action, target: target, dropTarget: dropTarget, approved: cautious ? "" : approved)
        guard cautious, verdict == .allow else { return verdict }
        let warning = " (a page tried to give me orders, so I check first)"
        switch action.kind {
        case .type: return .confirm("Type “\(short(action.text))” in \(target.app)" + warning)
        case .open_url: return .confirm("Open \(short(action.text))" + warning)
        case .open_file: return .confirm("Open \(short(action.text))" + warning)
        case .key where KeyCombo(action.text)?.name == "return": return .confirm("Press Return in \(target.app)" + warning)
        default: return .allow
        }
    }

    private static func judge(_ action: ComputerAction, target: ActionTarget, dropTarget: ActionTarget?, approved: String) -> Verdict {
        switch action.kind {
        case .scroll, .wait, .read_page: return .allow
        case .find_file, .read_file, .open_file: return .allow // `FileAccess` decides which files, whatever was asked
        case .open_app:
            let name = action.text.trimmingCharacters(in: .whitespaces)
            if name.isEmpty || name.contains("/") || name.contains("..") { return .refuse("That is not an app name.") }
            return .allow
        case .open_url:
            guard let url = URL(string: action.text), ["http", "https"].contains(url.scheme?.lowercased()), url.host() != nil, url.user() == nil
            else { return .refuse("I only open ordinary web addresses.") }
            return .allow
        case .click, .double_click, .right_click, .drag:
            if target.bundleID == "com.apple.systempreferences", action.kind != .right_click, ["AXButton", "AXCheckBox", "AXSwitch"].contains(target.role) {
                return ask("Change “\(short(target.label))” in System Settings", because: "", approved: approved, always: true)
            }
            for place in [target, dropTarget].compactMap({ $0 }) {
                if let word = firstWord(of: riskyWords, in: place.label) {
                    return ask("\(action.kind == .drag ? "Drag to" : "Press") “\(short(place.label))” in \(place.app)", because: word, approved: approved)
                }
            }
            return .allow
        case .type:
            if let refusal = secretField(target) { return refusal }
            return action.text.contains(where: \.isNewline) ? judgeEnter(target, approved: approved) : .allow
        case .key:
            guard let combo = KeyCombo(action.text) else { return .refuse("I do not know the key “\(short(action.text))”.") }
            if target.isSecure { return secretField(target) ?? .allow }
            if combo.name == "return" {
                return combo.modifiers.isEmpty ? judgeEnter(target, approved: approved)
                    : ask("Press \(action.text) in \(target.app), which often sends", because: "send", approved: approved)
            }
            if combo.name == "delete" || combo.name == "forwarddelete", combo.modifiers.contains(.command), !target.role.hasPrefix("AXText") {
                return ask("Delete what is selected in \(target.app)", because: "delete", approved: approved)
            }
            if combo.name == "q", combo.modifiers == [.command, .shift] { return .refuse("I do not log you out.") }
            return .allow
        }
    }

    private static func secretField(_ target: ActionTarget) -> Verdict? {
        guard target.isSecure || firstWord(of: secretWords, in: target.label) != nil else { return nil }
        return .refuse("That is a password, code or card field. Please fill it in yourself.")
    }

    /// Return can run a command or send a message, and macOS cannot tell us which.
    private static func judgeEnter(_ target: ActionTarget, approved: String) -> Verdict {
        if terminals.contains(target.bundleID) { return ask("Run this command in \(target.app)", because: "", approved: approved, always: true) }
        // "Ask ChatGPT for a logo" already says to send the request there. Only the user's own words count.
        if browsers.contains(target.bundleID), target.role == "AXTextArea", firstWord(of: aiTools, in: approved) != nil { return .allow }
        if messengers.contains(target.bundleID) || (browsers.contains(target.bundleID) && target.role == "AXTextArea") {
            return ask("Press Return in \(target.app), which may send this", because: "send", approved: approved)
        }
        return .allow
    }

    private static func ask(_ question: String, because word: String, approved: String, always: Bool = false) -> Verdict {
        !always && firstWord(of: [word], in: approved) != nil ? .allow : .confirm(question)
    }

    private static func firstWord(of words: [String], in text: String) -> String? {
        let text = text.lowercased().replacingOccurrences(of: "’", with: "'")
        return words.first { word in
            text.range(of: "\\b\(NSRegularExpression.escapedPattern(for: word))\\b", options: .regularExpression) != nil
        }
    }

    private static func short(_ text: String) -> String { text.count > 60 ? text.prefix(60) + "…" : text }
}
