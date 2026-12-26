import AppKit
import PDFKit
import ShiftyCore

/// Finds the owner's files with Spotlight and reads documents as text, for a task that needs them.
/// Everything goes through `FileAccess`, so only ordinary files in the owner's folders are touched.
enum FileReader {
    private static var home: String { FileManager.default.homeDirectoryForCurrentUser.path }

    /// Up to 10 matches, newest first, as lines the model can read.
    static func find(_ words: String) async -> String {
        let words = FileAccess.searchWords(words)
        guard !words.isEmpty else { return "found nothing: no words to search for" }
        let home = home
        let paths = await Task.detached { () -> [String] in
            // By name first, then by what is inside, the way Spotlight is used in Finder.
            var found = spotlight(["-onlyin", home, "-name", words])
            if found.count < 10 { found += spotlight(["-onlyin", home, words]).filter { !found.contains($0) } }
            return found
        }.value
        let files = paths.filter { FileAccess.isFindable($0, home: home) }.compactMap { path -> (String, Date)? in
            guard let values = try? URL(fileURLWithPath: path).resourceValues(forKeys: [.contentModificationDateKey, .isRegularFileKey]),
                  values.isRegularFile == true else { return nil }
            return (path, values.contentModificationDate ?? .distantPast)
        }.sorted { $0.1 > $1.1 }.prefix(10)
        guard !files.isEmpty else { return "found no files for “\(words)”" }
        let date = Date.FormatStyle(date: .abbreviated, time: .omitted)
        return "found for “\(words)”, newest first: " + files.map { "\($0.0) (changed \($0.1.formatted(date)))" }.joined(separator: "; ")
    }

    static func open(_ requested: String) -> String {
        switch FileAccess.checkOpen(requested, home: home) {
        case .failure(let refusal): return "did not open \(requested.prefix(200)): \(refusal.note)"
        case .success(let path):
            guard FileManager.default.fileExists(atPath: path) else { return "did not open \(path): there is no such file" }
            return NSWorkspace.shared.open(URL(fileURLWithPath: path)) ? "opened \(path)" : "could not open \(path)"
        }
    }

    /// The text of a document, cut to a size worth sending, and any orders planted in it.
    static func read(_ requested: String) async -> (note: String, planted: String?) {
        switch FileAccess.checkRead(requested, home: home) {
        case .failure(let refusal): return ("could not read \(requested.prefix(200)): \(refusal.note)", nil)
        case .success(let path):
            let text = await Task.detached { Self.text(of: path) }.value
            guard let text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return ("could not read \(path): it is missing, empty, or a scan with no text in it", nil)
            }
            let read = Untrusted(FileAccess.clip(text), from: "read \(path)")
            return (read.text, read.planted)
        }
    }

    private static func text(of path: String) -> String? {
        let url = URL(fileURLWithPath: path)
        switch url.pathExtension.lowercased() {
        case "pdf":
            guard let document = PDFDocument(url: url) else { return nil }
            return (0..<min(document.pageCount, 60)).compactMap { document.page(at: $0)?.string }.joined(separator: "\n\n")
        case "txt", "md", "markdown", "csv", "json", "xml", "tex":
            return try? String(contentsOf: url, encoding: .utf8)
        default:
            // Word, RTF, OpenDocument and web pages: the system reads them all as styled text.
            return (try? NSAttributedString(url: url, options: [:], documentAttributes: nil))?.string
        }
    }

    private static func spotlight(_ arguments: [String]) -> [String] {
        let process = Process(), pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/mdfind")
        process.arguments = arguments
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return [] }
        let deadline = Date().addingTimeInterval(3)
        while process.isRunning, Date() < deadline { Thread.sleep(forTimeInterval: 0.05) }
        if process.isRunning { process.terminate() }
        let output = pipe.fileHandleForReading.readDataToEndOfFile()
        return String(decoding: output, as: UTF8.self).split(separator: "\n").prefix(200).map(String.init)
    }
}
