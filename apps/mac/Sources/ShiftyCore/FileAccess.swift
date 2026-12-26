import Foundation

/// Which of the owner's files Shifty may find and read for a task, and how much of them goes to the model.
/// Holds whatever the model asks for: a page cannot talk Shifty into reading keys or system files.
public enum FileAccess {
    public static let readableTypes: Set = ["pdf", "txt", "md", "markdown", "rtf", "rtfd", "doc", "docx", "odt", "html", "htm", "csv", "json", "xml", "tex"]
    /// About 6,000 tokens, under a cent each time it is sent.
    public static let maxCharacters = 24_000

    private static let secretWords = [
        "password", "passwd", "keychain", "secret", "token", "credential", "wallet", "seed", "recovery", "private key", "id_rsa", "id_ed25519",
        ".env", ".pem", ".p12", ".key",
    ]

    /// The full path to read, or why not.
    public static func checkRead(_ requested: String, home: String) -> Result<String, Refusal> {
        let path = resolve(requested, home: home)
        guard let path else { return .failure(.notAPath) }
        if let refusal = refusal(for: path, home: home) { return .failure(refusal) }
        let type = (path as NSString).pathExtension.lowercased()
        guard readableTypes.contains(type) else { return .failure(.unreadableType(type.isEmpty ? "no type" : type)) }
        return .success(path)
    }

    /// A file or folder Shifty may open with its usual app. Programs and installers are never opened.
    public static func checkOpen(_ requested: String, home: String) -> Result<String, Refusal> {
        guard let path = resolve(requested, home: home) else { return .failure(.notAPath) }
        if let refusal = refusal(for: path, home: home) { return .failure(refusal) }
        let type = (path as NSString).pathExtension.lowercased()
        if runnableTypes.contains(type) { return .failure(.runnable(type)) }
        return .success(path)
    }

    private static let runnableTypes: Set = [
        "app", "command", "sh", "zsh", "bash", "tool", "pkg", "mpkg", "dmg", "scpt", "applescript", "workflow", "terminal", "jar", "py",
        "rb", "pl", "js", "mjs", "exe", "bat", "shortcut", "prefpane", "kext", "plugin",
    ]

    /// Search results Shifty may show the model: inside home, not hidden, not secret.
    public static func isFindable(_ path: String, home: String) -> Bool { refusal(for: path, home: home) == nil }

    public enum Refusal: Error, Equatable, Sendable {
        case notAPath, outsideHome, hidden, secret, unreadableType(String), runnable(String)

        public var note: String {
            switch self {
            case .notAPath: "that is not a file path"
            case .outsideHome: "only files in the user's own folders can be read"
            case .hidden: "hidden and system files are not read"
            case .secret: "files that may hold passwords or keys are not read"
            case .unreadableType(let type): "Shifty cannot read \(type) files"
            case .runnable(let type): "Shifty does not open programs or installers (.\(type)); the user can open it"
            }
        }
    }

    /// Text sent to the model: tidied, and cut short with a note when it is long.
    public static func clip(_ text: String, limit: Int = maxCharacters) -> String {
        var lines: [String] = [], blank = false
        for line in text.replacingOccurrences(of: "\r\n", with: "\n").split(separator: "\n", omittingEmptySubsequences: false) {
            let line = line.replacingOccurrences(of: #"[ \t\u00A0]+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
            if line.isEmpty {
                if !blank, !lines.isEmpty { lines.append("") }
                blank = true
            } else {
                lines.append(line)
                blank = false
            }
        }
        let tidy = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        guard tidy.count > limit else { return tidy }
        return String(tidy.prefix(limit)) + "\n[cut here: \(tidy.count - limit) more characters]"
    }

    /// Words to search for, safe to hand to Spotlight: letters, digits, spaces and a few marks only.
    public static func searchWords(_ text: String) -> String {
        let kept = text.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) || " -_.".unicodeScalars.contains($0) }
        return String(String.UnicodeScalarView(kept)).split(separator: " ").prefix(6).joined(separator: " ")
    }

    private static func resolve(_ requested: String, home: String) -> String? {
        var text = requested.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "\"'“”")))
        if text.hasPrefix("file://"), let url = URL(string: text) { text = url.path }
        if text == "~" || text.hasPrefix("~/") { text = home + text.dropFirst() }
        guard text.hasPrefix("/") else { return nil }
        return URL(fileURLWithPath: text).standardizedFileURL.resolvingSymlinksInPath().path
    }

    private static func refusal(for path: String, home: String) -> Refusal? {
        let home = URL(fileURLWithPath: home).standardizedFileURL.resolvingSymlinksInPath().path
        guard path.hasPrefix(home + "/") else { return .outsideHome }
        let inside = path.dropFirst(home.count + 1).split(separator: "/")
        if inside.first == "Library" || inside.contains(where: { $0.hasPrefix(".") }) { return .hidden }
        let lower = path.lowercased()
        if secretWords.contains(where: lower.contains) { return .secret }
        return nil
    }
}
