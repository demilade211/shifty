import CoreGraphics

/// The only place that converts between screenshot pixels, display-local points and global points.
public struct ScreenMapping: Equatable, Sendable {
    /// Size of the screenshot the model saw, in pixels.
    public let imageSize: CGSize
    /// The display in global coordinates (origin at the bottom left of the main display).
    public let displayFrame: CGRect

    public init(imageSize: CGSize, displayFrame: CGRect) {
        self.imageSize = imageSize
        self.displayFrame = displayFrame
    }

    /// Screenshot pixel to display-local point (top-left origin), kept inside the display.
    public func local(fromImage point: CGPoint) -> CGPoint {
        guard imageSize.width > 0, imageSize.height > 0 else { return .zero }
        let x = point.x / imageSize.width * displayFrame.width
        let y = point.y / imageSize.height * displayFrame.height
        return CGPoint(x: min(max(x, 0), displayFrame.width), y: min(max(y, 0), displayFrame.height))
    }

    public func global(fromImage point: CGPoint) -> CGPoint {
        Self.global(fromLocal: local(fromImage: point), in: displayFrame)
    }

    public static func local(fromGlobal point: CGPoint, in displayFrame: CGRect) -> CGPoint {
        CGPoint(x: point.x - displayFrame.minX, y: displayFrame.maxY - point.y)
    }

    public static func global(fromLocal point: CGPoint, in displayFrame: CGRect) -> CGPoint {
        CGPoint(x: displayFrame.minX + point.x, y: displayFrame.maxY - point.y)
    }

    /// Screenshot size for a display: at most `maxWidth` wide, never enlarged, same shape.
    public static func imageSize(for displaySize: CGSize, maxWidth: CGFloat = 1440) -> CGSize {
        let scale = min(1, maxWidth / max(displaySize.width, 1))
        return CGSize(width: (displaySize.width * scale).rounded(), height: (displaySize.height * scale).rounded())
    }
}
