import CoreGraphics
import Foundation

/// One thing the model wants done, in screenshot pixels. Untrusted until `ActionGate` has judged it.
public struct ComputerAction: Decodable, Equatable, Sendable {
    public enum Kind: String, Decodable, CaseIterable, Sendable {
        case click, double_click, right_click, drag, scroll, type, key, wait, open_app, open_url, open_file, find_file, read_file, read_page
    }

    public let kind: Kind
    public let x: Double, y: Double, x2: Double, y2: Double
    public let text: String

    public init(kind: Kind, x: Double = 0, y: Double = 0, x2: Double = 0, y2: Double = 0, text: String = "") {
        self.kind = kind
        self.x = x
        self.y = y
        self.x2 = x2
        self.y2 = y2
        self.text = text
    }

    public var start: CGPoint { CGPoint(x: x, y: y) }
    public var end: CGPoint { CGPoint(x: x2, y: y2) }
    /// How far to scroll in points, positive down and right. Nil when the direction makes no sense.
    public func scrollDistance(screenHeight: Double) -> CGSize? {
        let screens = y2.isFinite && y2 != 0 ? min(abs(y2), 20) : 1
        let distance = screens * screenHeight * 0.7 // some of the old view stays visible
        switch text.trimmingCharacters(in: .whitespaces).lowercased() {
        case "up": return CGSize(width: 0, height: -distance)
        case "down": return CGSize(width: 0, height: distance)
        case "left": return CGSize(width: -distance, height: 0)
        case "right": return CGSize(width: distance, height: 0)
        default: return nil
        }
    }

    public var usesPointer: Bool { [.click, .double_click, .right_click, .drag, .scroll].contains(kind) }
    public var usesKeyboard: Bool { kind == .type || kind == .key }
    /// Only looks: nothing on the screen changes.
    public var onlyReads: Bool { [.find_file, .read_file, .read_page].contains(kind) }
}

/// A key with its modifiers, such as "cmd+shift+n".
public struct KeyCombo: Equatable, Sendable {
    public struct Modifiers: OptionSet, Sendable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }
        public static let command = Modifiers(rawValue: 1), shift = Modifiers(rawValue: 2)
        public static let option = Modifiers(rawValue: 4), control = Modifiers(rawValue: 8)
    }

    public let code: UInt16
    public let name: String
    public let modifiers: Modifiers

    public static let enter = KeyCombo(code: 36, name: "return", modifiers: [])

    public init(code: UInt16, name: String, modifiers: Modifiers) {
        self.code = code
        self.name = name
        self.modifiers = modifiers
    }

    public init?(_ text: String) {
        var modifiers: Modifiers = [], name: String?
        for part in text.lowercased().split(separator: "+").map({ $0.trimmingCharacters(in: .whitespaces) }) {
            switch part {
            case "cmd", "command", "meta", "super": modifiers.insert(.command)
            case "shift": modifiers.insert(.shift)
            case "alt", "option", "opt": modifiers.insert(.option)
            case "ctrl", "control": modifiers.insert(.control)
            default:
                guard name == nil else { return nil }
                name = Self.aliases[part] ?? part
            }
        }
        guard let name, let code = Self.codes[name] else { return nil }
        self.init(code: code, name: name, modifiers: modifiers)
    }

    private static let aliases = [
        "enter": "return", "esc": "escape", "backspace": "delete", "del": "forwarddelete", "arrowup": "up", "arrowdown": "down",
        "arrowleft": "left", "arrowright": "right", "page_up": "pageup", "page_down": "pagedown",
    ]

    /// macOS key positions, on a US keyboard.
    private static let codes: [String: UInt16] = [
        "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9, "b": 11, "q": 12, "w": 13, "e": 14, "r": 15,
        "y": 16, "t": 17, "1": 18, "2": 19, "3": 20, "4": 21, "6": 22, "5": 23, "=": 24, "9": 25, "7": 26, "-": 27, "8": 28, "0": 29,
        "]": 30, "o": 31, "u": 32, "[": 33, "i": 34, "p": 35, "return": 36, "l": 37, "j": 38, "'": 39, "k": 40, ";": 41, "\\": 42,
        ",": 43, "/": 44, "n": 45, "m": 46, ".": 47, "tab": 48, "space": 49, "`": 50, "delete": 51, "escape": 53, "home": 115,
        "pageup": 116, "forwarddelete": 117, "end": 119, "pagedown": 121, "left": 123, "right": 124, "down": 125, "up": 126,
    ]
}
