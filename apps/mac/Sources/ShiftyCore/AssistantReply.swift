import CoreGraphics
import Foundation

/// What the model sends back, in screenshot pixels. Untrusted until `drawings(mapping:)` cleans it up.
public struct AssistantReply: Decodable, Equatable, Sendable {
    public struct Point: Decodable, Equatable, Sendable {
        public let x: Double, y: Double, label: String
    }
    struct Mark: Decodable, Equatable, Sendable {
        let kind: DrawingKind, x: Double, y: Double, x2: Double, y2: Double, text: String, color: DrawingColor
    }

    public let say: String
    public let point: Point?
    let marks: [Mark]
    /// What needs the user's yes before `actions` run. Empty when nothing does.
    public let confirm: String
    public let actions: [ComputerAction]
    /// A wave, wink or other gesture to play with the answer. Nil for "none".
    public let gesture: Flourish?
    /// A note to keep about the user, and one to drop. Empty when there is none.
    public let remember: String, forget: String
    /// A walkthrough step: the user does it themselves, and Shifty looks again once they have.
    public let guide: Bool
    /// Up to 3 short follow-ups the user may want next, offered as buttons.
    public let next: [String]
    /// A routine to set up or cancel. Nil, or an empty task and cancel, when there is none.
    public struct RoutineRequest: Decodable, Equatable, Sendable {
        public let task: String, time: String, days: [String], once: Bool, cancel: String
    }
    public let routine: RoutineRequest?
    /// Real photos to show beside the answer, found by these general search words.
    public let photos: [PhotoRequest]
    /// A 3D model to turn and click, or nil.
    public let model3d: Model3D?

    private enum CodingKeys: CodingKey { case say, point, marks, confirm, actions, gesture, remember, forget, guide, next, routine, photos, model3d }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        say = try values.decode(String.self, forKey: .say)
        point = try values.decodeIfPresent(Point.self, forKey: .point)
        marks = try values.decode([Mark].self, forKey: .marks)
        confirm = try values.decodeIfPresent(String.self, forKey: .confirm)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        actions = Array((try values.decodeIfPresent([ComputerAction].self, forKey: .actions) ?? []).prefix(Self.maxActions))
        gesture = (try? values.decodeIfPresent(String.self, forKey: .gesture)).flatMap { $0.flatMap(Flourish.init(rawValue:)) }
        remember = (try? values.decodeIfPresent(String.self, forKey: .remember)) ?? ""
        forget = (try? values.decodeIfPresent(String.self, forKey: .forget)) ?? ""
        guide = (try? values.decodeIfPresent(Bool.self, forKey: .guide)) ?? false
        routine = (try? values.decodeIfPresent(RoutineRequest.self, forKey: .routine)) ?? nil
        next = Self.suggestions((try? values.decodeIfPresent([String].self, forKey: .next)) ?? [])
        photos = PhotoRequest.clean((try? values.decodeIfPresent([PhotoRequest].self, forKey: .photos)) ?? [])
        model3d = Model3D.clean((try? values.decodeIfPresent(Model3D.self, forKey: .model3d)) ?? nil)
    }

    /// Short, distinct and few, so they fit as buttons under the answer.
    static func suggestions(_ raw: [String]) -> [String] {
        raw.map { $0.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "\"“”"))) }
            .filter { !$0.isEmpty && $0.count <= 40 }
            .reduce(into: [String]()) { list, item in if !list.contains(where: { $0.caseInsensitiveCompare(item) == .orderedSame }) { list.append(item) } }
            .prefix(3).map { $0 }
    }

    static let maxMarks = 8
    static let maxActions = 20
    static let maxNoteLength = 140

    public func drawings(mapping: ScreenMapping) -> [Drawing] {
        marks.prefix(Self.maxMarks).compactMap { mark in
            let text = String(mark.text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.maxNoteLength))
            if mark.kind == .note, text.isEmpty { return nil }
            let drawing = Drawing(
                kind: mark.kind,
                start: mapping.local(fromImage: CGPoint(x: mark.x, y: mark.y)),
                end: mapping.local(fromImage: CGPoint(x: mark.x2, y: mark.y2)),
                text: text, color: mark.color)
            // A mark with no size would be an invisible or misleading speck.
            if mark.kind != .note, drawing.bounds.width < 3, drawing.bounds.height < 3 { return nil }
            return drawing
        }
    }
}
