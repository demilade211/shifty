import CoreGraphics

/// The companion's arc from one spot to another, in global coordinates (y points up).
/// Timing and arc constants come from Clicky (MIT); see THIRD_PARTY_NOTICES.md.
public struct FlightPath: Equatable, Sendable {
    public let start: CGPoint
    public let end: CGPoint
    public let duration: Double
    private let control: CGPoint

    public init(start: CGPoint, end: CGPoint) {
        self.start = start
        self.end = end
        let distance = hypot(end.x - start.x, end.y - start.y)
        duration = min(max(Double(distance) / 800, 0.6), 1.4)
        control = CGPoint(x: (start.x + end.x) / 2, y: (start.y + end.y) / 2 + min(distance * 0.2, 80))
    }

    /// Position after `elapsed` seconds, easing in and out.
    public func position(at elapsed: Double) -> CGPoint {
        let linear = min(max(elapsed / duration, 0), 1)
        let t = CGFloat(linear * linear * (3 - 2 * linear))
        let u = 1 - t
        return CGPoint(
            x: u * u * start.x + 2 * u * t * control.x + t * t * end.x,
            y: u * u * start.y + 2 * u * t * control.y + t * t * end.y)
    }

    public func isFinished(at elapsed: Double) -> Bool { elapsed >= duration }
}
