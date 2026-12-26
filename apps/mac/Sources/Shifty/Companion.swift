import AppKit
import ShiftyCore

/// Where the companion is and what it is doing. Positions are global points (y up).
@MainActor
final class Companion: ObservableObject {
    enum Mode: Equatable { case following, flying, pointing, returning }

    @Published private(set) var position: CGPoint
    @Published private(set) var gaze: CGVector = .zero
    @Published private(set) var mode: Mode = .following
    @Published private(set) var label = ""
    @Published private(set) var target: CGPoint?
    @Published var isThinking = false
    @Published var isListening = false
    @Published var isVisible: Bool

    /// The companion is Shifty's pointing hand; this puts its fingertip just below and right of the cursor tip.
    private static let restingOffset = CGVector(dx: 17, dy: -17)
    private static let pointingSeconds = 6.0

    private var timer: Timer?
    private var flight: FlightPath?
    private var flightStarted = 0.0
    private var pointingEnds = 0.0
    private var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    private var resting: CGPoint {
        let mouse = NSEvent.mouseLocation
        return CGPoint(x: mouse.x + Self.restingOffset.dx, y: mouse.y + Self.restingOffset.dy)
    }

    init(isVisible: Bool) {
        self.isVisible = isVisible
        position = NSEvent.mouseLocation
    }

    func start() {
        let timer = Timer(timeInterval: 1 / 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func point(at target: CGPoint, label: String) {
        self.target = target
        self.label = label
        fly(to: CGPoint(x: target.x + 14, y: target.y - 14), mode: .flying)
    }

    /// Goes back to the cursor early, for example when a new question is asked.
    func release() {
        guard mode == .flying || mode == .pointing else { return }
        label = ""
        target = nil
        fly(to: resting, mode: .returning)
    }

    private func fly(to destination: CGPoint, mode: Mode) {
        flight = FlightPath(start: position, end: destination)
        flightStarted = CACurrentMediaTime()
        self.mode = mode
    }

    private func tick() {
        let now = CACurrentMediaTime()
        switch mode {
        case .following:
            follow()
        case .flying, .returning:
            guard let flight else { mode = .following; return }
            let elapsed = reduceMotion ? flight.duration : now - flightStarted
            move(to: flight.position(at: elapsed))
            guard flight.isFinished(at: elapsed) else { return }
            self.flight = nil
            if mode == .flying {
                mode = .pointing
                pointingEnds = now + Self.pointingSeconds
                if let target { gaze = Self.direction(from: position, to: target) }
            } else {
                mode = .following
            }
        case .pointing:
            if now >= pointingEnds { release() }
        }
    }

    /// Eases towards the cursor, and publishes nothing once settled so an idle companion costs nothing.
    private func follow() {
        let goal = resting
        let dx = goal.x - position.x, dy = goal.y - position.y
        if hypot(dx, dy) < 0.5 {
            if gaze != .zero { gaze = .zero }
            return
        }
        let easing: CGFloat = reduceMotion ? 1 : 0.22
        move(to: CGPoint(x: position.x + dx * easing, y: position.y + dy * easing))
    }

    private func move(to point: CGPoint) {
        if hypot(point.x - position.x, point.y - position.y) > 0.3 { gaze = Self.direction(from: position, to: point) }
        position = point
    }

    private static func direction(from start: CGPoint, to end: CGPoint) -> CGVector {
        let dx = end.x - start.x, dy = end.y - start.y, length = max(hypot(dx, dy), 0.001)
        return CGVector(dx: dx / length, dy: -dy / length) // flipped, because views have y pointing down
    }
}
