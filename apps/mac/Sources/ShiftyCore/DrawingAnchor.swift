import CoreGraphics

/// A window as the window server lists it, in global points with the origin at the top left of the main display.
public struct WindowSnapshot: Equatable, Sendable {
    public let id: UInt32, pid: Int32, frame: CGRect
    public init(id: UInt32, pid: Int32, frame: CGRect) {
        self.id = id
        self.pid = pid
        self.frame = frame
    }
}

/// Keeps drawings on the window they were drawn over: they move with it, scroll with its page,
/// and hide while another window covers them.
public struct DrawingAnchor: Equatable, Sendable {
    public let window: WindowSnapshot
    /// The middle of the drawings when they were made, in the same global points.
    public let center: CGPoint
    public private(set) var scrolled: CGSize = .zero

    /// `windows` are ordered front to back. Nil when only the desktop is under the drawings.
    public init?(center: CGPoint, windows: [WindowSnapshot]) {
        guard let window = Self.window(at: center, in: windows) else { return nil }
        self.window = window
        self.center = center
    }

    public static func window(at point: CGPoint, in windows: [WindowSnapshot]) -> WindowSnapshot? {
        windows.first { $0.frame.contains(point) }
    }

    /// How far the drawings have moved: the window's move plus the page's scroll.
    public func offset(windowFrame now: CGRect) -> CGSize {
        CGSize(width: now.minX - window.frame.minX + scrolled.width, height: now.minY - window.frame.minY + scrolled.height)
    }

    /// Shown only while the window is the frontmost one under the drawings.
    public func isVisible(in windows: [WindowSnapshot]) -> Bool {
        guard let now = windows.first(where: { $0.id == window.id }) else { return false }
        let offset = offset(windowFrame: now.frame)
        let point = CGPoint(x: center.x + offset.width, y: center.y + offset.height)
        // Scrolled out of its window: nothing to show.
        guard now.frame.contains(point) else { return false }
        return Self.window(at: point, in: windows)?.id == window.id
    }

    /// A scroll made over the window. `delta` is how far the content moved, positive down and right.
    public mutating func scroll(by delta: CGSize, at pointer: CGPoint, in windows: [WindowSnapshot]) {
        guard Self.window(at: pointer, in: windows)?.id == window.id else { return }
        scrolled.width += delta.width
        scrolled.height += delta.height
    }
}
