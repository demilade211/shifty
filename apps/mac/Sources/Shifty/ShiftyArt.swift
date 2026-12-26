import AppKit
import SwiftUI

/// The companion: Shifty's own blue mitten hand, pointing up and to the left, at the cursor or at what it shows.
/// Its fingertip sits `tipOffset` points from the middle of the view, in that direction.
struct ShiftyHand: View {
    var size: CGFloat = 30

    /// How far the fingertip is from the middle of the view, along each axis.
    static func tipOffset(size: CGFloat) -> CGFloat { size * 0.5 * cos(.pi / 4) }

    var body: some View {
        Canvas { context, canvas in
            context.translateBy(x: canvas.width / 2, y: canvas.height / 2)
            context.rotate(by: .degrees(-45))
            HandPainter(size: size).paint(in: &context)
        }
        .frame(width: size * 1.4, height: size * 1.4)
        .accessibilityHidden(true)
    }
}

/// Draws the pointing hand upright, centred on the palm, finger towards the top.
private struct HandPainter {
    let size: CGFloat

    private func box(_ x: Double, _ y: Double, _ width: Double, _ height: Double, _ corner: Double) -> Path {
        Path(roundedRect: CGRect(x: x * size, y: y * size, width: width * size, height: height * size), cornerRadius: corner * size)
    }

    private func point(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x * size, y: y * size) }

    func paint(in context: inout GraphicsContext) {
        let palm = box(-0.21, -0.06, 0.42, 0.38, 0.17)
        let finger = box(-0.18, -0.5, 0.15, 0.56, 0.075)
        // Three curled fingers, as knuckles along the top of the palm.
        var knuckles = Path()
        for x in [0.02, 0.1, 0.17] { knuckles.addPath(Path(ellipseIn: CGRect(x: (x - 0.065) * size, y: -0.12 * size, width: 0.13 * size, height: 0.15 * size))) }
        let shape = palm.union(finger).union(knuckles)
        // The thumb folds across the front of the curled fingers, as in a pointing emoji.
        let thumb = box(-0.23, 0.05, 0.31, 0.13, 0.065).applying(CGAffineTransform(rotationAngle: -0.12))

        var shadowed = context
        shadowed.addFilter(.shadow(color: Theme.faceDeep.opacity(0.6), radius: size * 0.06, y: size * 0.03))
        shadowed.fill(shape, with: .linearGradient(Gradient(colors: [Theme.faceLight, Theme.accent, Theme.faceDeep]),
                                                   startPoint: point(-0.2, -0.45), endPoint: point(0.2, 0.32)))
        var lit = context
        lit.clip(to: shape)
        lit.fill(box(-0.15, -0.47, 0.05, 0.3, 0.025), with: .color(.white.opacity(0.35))) // light along the finger
        // Creases between the curled fingers, and a thin dark edge so the hand reads on blue and on white.
        for x in [0.06, 0.135] {
            var crease = Path()
            crease.move(to: point(x, -0.04))
            crease.addLine(to: point(x, 0.04))
            context.stroke(crease, with: .color(Theme.ink.opacity(0.35)), style: StrokeStyle(lineWidth: size * 0.025, lineCap: .round))
        }
        let edge = StrokeStyle(lineWidth: size * 0.035, lineJoin: .round)
        context.stroke(shape, with: .color(Theme.ink.opacity(0.7)), style: edge)
        context.fill(thumb, with: .linearGradient(Gradient(colors: [Theme.faceLight, Theme.accent]), startPoint: point(0, 0.03), endPoint: point(0, 0.2)))
        context.stroke(thumb, with: .color(Theme.ink.opacity(0.7)), style: edge)
    }
}

/// The app icon: Shifty waving, on a deep blue tile. `scripts/make-icon.sh` turns it into Resources/AppIcon.icns.
struct AppIconView: View {
    let side: CGFloat

    var body: some View {
        Canvas { context, canvas in
            let s = canvas.width / 1024
            // Apple's grid: an 824-point tile in a 1024-point canvas.
            let tile = Path(roundedRect: CGRect(x: 100 * s, y: 100 * s, width: 824 * s, height: 824 * s), cornerRadius: 185 * s, style: .continuous)
            var shadowed = context
            shadowed.addFilter(.shadow(color: .black.opacity(0.35), radius: 14 * s, y: 8 * s))
            shadowed.fill(tile, with: .linearGradient(Gradient(colors: [Color(red: 0.13, green: 0.19, blue: 0.42), Color(red: 0.04, green: 0.07, blue: 0.19)]),
                                                      startPoint: CGPoint(x: 512 * s, y: 100 * s), endPoint: CGPoint(x: 512 * s, y: 924 * s)))
            var inside = context
            inside.clip(to: tile)
            inside.fill(Path(ellipseIn: CGRect(x: 170 * s, y: 190 * s, width: 684 * s, height: 684 * s)),
                        with: .radialGradient(Gradient(colors: [Theme.faceLight.opacity(0.45), .clear]), center: CGPoint(x: 512 * s, y: 532 * s), startRadius: 0, endRadius: 342 * s))
            var pose = Pose.resting(.idle)
            pose.lookY = 0.1; pose.tilt = 5; pose.smile = 1.15; pose.mouthOpen = 0.56; pose.browLift = 0.03
            pose.rightHand = 1; pose.rightX = 0.5; pose.rightY = -0.16; pose.rightTurn = 14
            var face = inside
            face.translateBy(x: -20 * s, y: 30 * s)
            FacePainter(pose: pose, size: 520 * s, mood: .idle, time: 0, flourish: nil)
                .paint(in: &face, center: CGPoint(x: 512 * s, y: 512 * s))
        }
        .frame(width: side, height: side)
    }
}

enum ShiftyArt {
    /// Writes the icon set that iconutil turns into AppIcon.icns.
    @MainActor
    static func writeIconSet(to folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for points in [16, 32, 128, 256, 512] {
            for scale in [1, 2] {
                let renderer = ImageRenderer(content: AppIconView(side: CGFloat(points * scale)))
                renderer.scale = 1
                guard let image = renderer.cgImage else { throw CocoaError(.fileWriteUnknown) }
                let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
                let name = scale == 1 ? "icon_\(points)x\(points).png" : "icon_\(points)x\(points)@2x.png"
                try data?.write(to: folder.appendingPathComponent(name))
            }
        }
    }

    /// Shifty's face for the menu bar: a round head with eyes and a smile cut out, and the gap in its teeth.
    /// A template image, so macOS colours it for light and dark menu bars.
    static let menuBarFace: NSImage = {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.setFillColor(NSColor.black.cgColor)
            context.fillEllipse(in: CGRect(x: 1, y: 1, width: 16, height: 16))
            context.setBlendMode(.clear)
            context.fillEllipse(in: CGRect(x: 4.4, y: 5.6, width: 3.2, height: 3.6))
            context.fillEllipse(in: CGRect(x: 10.4, y: 5.6, width: 3.2, height: 3.6))
            let mouth = CGMutablePath()
            mouth.move(to: CGPoint(x: 5, y: 10.6))
            mouth.addQuadCurve(to: CGPoint(x: 13, y: 10.6), control: CGPoint(x: 9, y: 11.4))
            mouth.addCurve(to: CGPoint(x: 5, y: 10.6), control1: CGPoint(x: 13.2, y: 15), control2: CGPoint(x: 4.8, y: 15))
            context.addPath(mouth)
            context.fillPath()
            // Two front teeth with the missing one between them.
            context.setBlendMode(.normal)
            for x in [7.0, 9.8] { context.addPath(CGPath(roundedRect: CGRect(x: x, y: 10.4, width: 1.3, height: 1.5), cornerWidth: 0.5, cornerHeight: 0.5, transform: nil)) }
            context.fillPath()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Shifty"
        return image
    }()
}
