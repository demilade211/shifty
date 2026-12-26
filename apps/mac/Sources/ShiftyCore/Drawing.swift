import CoreGraphics
import Foundation

public enum DrawingKind: String, Codable, CaseIterable, Sendable {
    case circle, box, highlight, arrow, line, note
}

public enum DrawingColor: String, Codable, CaseIterable, Sendable {
    case orange, blue, green, yellow, red
}

/// One mark on the screen, in display-local points (top-left origin).
public struct Drawing: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let kind: DrawingKind
    public let start: CGPoint
    public let end: CGPoint
    public let text: String
    public let color: DrawingColor

    public init(kind: DrawingKind, start: CGPoint, end: CGPoint, text: String = "", color: DrawingColor = .orange) {
        id = UUID()
        self.kind = kind
        self.start = start
        self.end = end
        self.text = text
        self.color = color
    }

    public var bounds: CGRect {
        CGRect(x: min(start.x, end.x), y: min(start.y, end.y), width: abs(end.x - start.x), height: abs(end.y - start.y))
    }

    /// The two barbs of an arrow head, for a line ending at `end`.
    public var arrowHead: (CGPoint, CGPoint) {
        let angle = atan2(end.y - start.y, end.x - start.x)
        let length = min(13, max(7, hypot(end.x - start.x, end.y - start.y) * 0.3))
        func barb(_ offset: CGFloat) -> CGPoint {
            CGPoint(x: end.x - length * cos(angle + offset), y: end.y - length * sin(angle + offset))
        }
        return (barb(.pi / 6), barb(-.pi / 6))
    }
}
