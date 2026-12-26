import ShiftyCore
import SwiftUI

/// Shifty's head: blue and kind, with one tooth missing in the middle of its smile, like its owner.
struct ShiftyFace: View {
    enum Mood { case idle, listening, thinking, speaking, working, worried }

    let mood: Mood
    var size: CGFloat = 78
    /// Where the eyes look, from -1 to 1. Used by the small companion, which follows the cursor.
    var gaze: CGVector = .zero
    /// A wave, wink or other gesture to play. The hands only show during one.
    var flourish: Flourishing?
    /// A still face costs nothing to show.
    var isStill = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var rig = FaceRig()

    var body: some View {
        TimelineView(.animation(minimumInterval: mood == .idle && flourish == nil ? 1 / 30 : 1 / 60, paused: isStill || reduceMotion)) { timeline in
            Canvas { context, canvas in
                let time = timeline.date.timeIntervalSinceReferenceDate
                let isMoving = !isStill && !reduceMotion
                let pose = isMoving ? rig.pose(for: mood, gaze: gaze, flourish: flourish, at: time) : Pose.resting(mood, gaze: gaze)
                FacePainter(pose: pose, size: size, mood: mood, time: isMoving ? time : 0, flourish: isMoving ? flourish : nil)
                    .paint(in: &context, center: CGPoint(x: canvas.width / 2, y: canvas.height / 2))
            }
        }
        .frame(width: size * 1.36, height: size * 1.36)
        .accessibilityHidden(true)
    }
}

/// Every movable part of the face, as fractions of its size.
struct Pose {
    var eyeOpen = 1.0, pupil = 1.0, lookX = 0.0, lookY = 0.0
    var browLift = 0.0, browTilt = 0.0
    var mouthOpen = 0.4, mouthWidth = 0.39, smile = 1.0
    var tilt = 0.0, bob = 0.0, squash = 0.0, glow = 0.0
    /// The right eye closing on its own, and hearts in place of eyes.
    var wink = 0.0, heartEyes = 0.0
    /// How much of each hand shows (0 hidden, 1 whole), where it is, and how far it turns, in degrees.
    var leftHand = 0.0, leftX = -0.46, leftY = 0.44, leftTurn = 0.0
    var rightHand = 0.0, rightX = 0.46, rightY = 0.44, rightTurn = 0.0

    static func resting(_ mood: ShiftyFace.Mood, gaze: CGVector = .zero) -> Pose {
        var pose = Pose(lookX: gaze.dx, lookY: gaze.dy)
        // The inner ends of the brows never drop: lowered brows and half-closed eyes look sly, not kind.
        switch mood {
        case .idle: break
        case .listening: pose.eyeOpen = 1.07; pose.pupil = 1.06; pose.browLift = 0.03; pose.browTilt = 0.15; pose.mouthOpen = 0.34; pose.mouthWidth = 0.375; pose.glow = 1
        case .thinking: pose.lookX = 0.5; pose.lookY = -0.7; pose.browLift = 0.02; pose.browTilt = 0.3; pose.mouthOpen = 0.28; pose.mouthWidth = 0.36; pose.smile = 0.8; pose.glow = 0.4
        case .speaking: pose.mouthOpen = 0.5; pose.browLift = 0.015; pose.glow = 0.5
        case .working: pose.pupil = 0.97; pose.browLift = 0.01; pose.browTilt = 0.1; pose.mouthOpen = 0.34; pose.mouthWidth = 0.375; pose.glow = 0.6
        case .worried: pose.eyeOpen = 1.04; pose.browLift = 0.015; pose.browTilt = 0.8; pose.mouthOpen = 0.2; pose.mouthWidth = 0.33; pose.smile = -0.45
        }
        return pose
    }

    /// The goal for a gesture, `elapsed` seconds in. The hands leave a little before the end, so they are gone when it stops.
    mutating func play(_ flourish: Flourish, elapsed t: Double, progress: Double) {
        let hands = progress < 0.86 ? 1.0 : 0
        lookX = 0
        lookY = 0.1
        switch flourish {
        case .wave:
            rightHand = hands; rightX = 0.48; rightY = -0.2; rightTurn = sin(t * 11) * 24
            tilt = 5; smile = 1.15; mouthOpen = 0.56; browLift = 0.03
        case .wink:
            wink = t > 0.15 && t < 1.0 ? 1 : 0
            tilt = 7; smile = 1.2; mouthOpen = 0.45; lookX = -0.3
        case .thumbsUp:
            rightHand = hands; rightX = 0.5; rightY = 0.12 - abs(sin(min(t, 1.2) * 5.2)) * 0.05; rightTurn = -8
            wink = t > 0.75 && t < 1.2 ? 1 : 0
            tilt = 4; smile = 1.2; mouthOpen = 0.5
        case .clap:
            let gap = 0.075 + 0.12 * (0.5 + 0.5 * cos(t * 15))
            leftHand = hands; rightHand = hands
            leftX = -gap; rightX = gap; leftY = 0.5; rightY = 0.5; leftTurn = -18; rightTurn = 18
            eyeOpen = 0.5; mouthOpen = 0.66; smile = 1.2; bob = -abs(sin(t * 7.5)) * 0.015
        case .heart:
            heartEyes = progress < 0.9 ? 1 : 0
            leftHand = hands; rightHand = hands
            leftX = -0.43; rightX = 0.43; leftY = 0.24; rightY = 0.24; leftTurn = 14; rightTurn = -14
            tilt = sin(t * 2.6) * 7; smile = 1.2; mouthOpen = 0.48; browLift = 0.03
        case .dance:
            let beat = t * 7
            leftHand = hands; rightHand = hands
            leftX = -0.5; rightX = 0.5; leftY = -0.05 + sin(beat) * 0.14; rightY = -0.05 - sin(beat) * 0.14
            leftTurn = sin(beat) * 20; rightTurn = sin(beat) * 20
            tilt = sin(beat) * 12; bob = -abs(sin(beat)) * 0.045; squash = abs(sin(beat)) * 0.03
            eyeOpen = 0.5; mouthOpen = 0.62; smile = 1.2
        }
    }
}

/// Moves the face with weight: every part is a spring chasing its goal, so moods melt into each other.
@MainActor
private final class FaceRig {
    private struct Spring {
        var value: Double, velocity = 0.0
        mutating func chase(_ goal: Double, stiffness: Double, damping: Double, _ step: Double) {
            velocity += ((goal - value) * stiffness - velocity * damping) * step
            value += velocity * step
        }
    }

    private static let parts: [WritableKeyPath<Pose, Double>] = [
        \.eyeOpen, \.pupil, \.lookX, \.lookY, \.browLift, \.browTilt, \.mouthOpen, \.mouthWidth, \.smile, \.tilt, \.bob, \.squash, \.glow,
        \.wink, \.heartEyes, \.leftHand, \.leftX, \.leftY, \.leftTurn, \.rightHand, \.rightX, \.rightY, \.rightTurn,
    ]
    private static let quick: Set<WritableKeyPath<Pose, Double>> = [\.eyeOpen, \.mouthOpen, \.wink, \.heartEyes]
    private static let hand: Set<WritableKeyPath<Pose, Double>> = [\.leftHand, \.leftX, \.leftY, \.leftTurn, \.rightHand, \.rightX, \.rightY, \.rightTurn]
    private var springs: [Spring] = []
    private var last = 0.0
    private var nextBlink = 0.0, nextGlance = 0.0
    private var glance = CGVector.zero

    func pose(for mood: ShiftyFace.Mood, gaze: CGVector, flourish: Flourishing?, at time: Double) -> Pose {
        var goal = Pose.resting(mood, gaze: gaze)
        switch mood {
        case .idle:
            if time > nextGlance {
                glance = Bool.random() ? .zero : CGVector(dx: .random(in: -0.6...0.6), dy: .random(in: -0.35...0.3))
                nextGlance = time + .random(in: 1.2...3.2)
            }
            goal.lookX += glance.dx
            goal.lookY += glance.dy
            goal.bob = sin(time * 1.9) * 0.012
            goal.squash = sin(time * 1.9) * 0.012
        case .listening:
            goal.tilt = -7 + sin(time * 1.7) * 3
            goal.bob = sin(time * 3.4) * 0.012
        case .thinking:
            goal.lookX = cos(time * 1.5) * 0.6
            goal.lookY = -0.5 + sin(time * 3) * 0.2
            goal.tilt = sin(time * 1.5) * 5
        case .speaking:
            // Uneven rhythms read as talking; a single one reads as a pump.
            let talk = abs(sin(time * 8.3) * 0.55 + sin(time * 13.1) * 0.3 + sin(time * 3.1) * 0.25)
            goal.mouthOpen = 0.3 + talk * 0.42
            goal.mouthWidth = 0.39 - talk * 0.05
            goal.bob = -talk * 0.02
            goal.squash = -talk * 0.02
            goal.tilt = sin(time * 2.2) * 3
            goal.browLift = 0.01 + talk * 0.03
        case .working:
            goal.lookX = sin(time * 4.2) * 0.55
            goal.lookY = 0.35
            goal.bob = abs(sin(time * 4.2)) * -0.022
        case .worried:
            goal.tilt = sin(time * 5) * 1.2
        }
        if let flourish, let progress = flourish.progress(at: time) {
            goal.play(flourish.kind, elapsed: time - flourish.start, progress: progress)
        }
        if time > nextBlink { nextBlink = time + (Double.random(in: 0...1) < 0.2 ? 0.28 : .random(in: 2...4.6)) }
        if nextBlink - time < 0.1 { goal.eyeOpen = 0 }

        if springs.isEmpty || time - last > 0.5 {
            springs = Self.parts.map { Spring(value: goal[keyPath: $0]) }
        } else {
            // Small fixed steps keep the springs steady when a frame is late.
            let steps = max(1, Int(((time - last) / 0.008).rounded(.up))), step = (time - last) / Double(steps)
            for index in springs.indices {
                let part = Self.parts[index]
                // Hands are springier than the head, so they pop in with a little bounce and keep up with a wave.
                let (stiffness, damping): (Double, Double) = Self.quick.contains(part) ? (900, 48) : Self.hand.contains(part) ? (380, 24) : (170, 17)
                for _ in 0..<steps { springs[index].chase(goal[keyPath: part], stiffness: stiffness, damping: damping, step) }
            }
        }
        last = time
        var pose = goal
        for (index, part) in Self.parts.enumerated() { pose[keyPath: part] = springs[index].value }
        return pose
    }
}

struct FacePainter {
    let pose: Pose
    let size: CGFloat
    let mood: ShiftyFace.Mood
    let time: Double
    let flourish: Flourishing?

    func paint(in context: inout GraphicsContext, center: CGPoint) {
        context.translateBy(x: center.x, y: center.y + pose.bob * size)
        halo(&context)
        context.rotate(by: .degrees(pose.tilt))
        context.scaleBy(x: 1 - pose.squash, y: 1 + pose.squash)
        head(&context)
        eyes(&context)
        mouth(&context)
        hand(context, x: pose.leftX, y: pose.leftY, turn: pose.leftTurn, shown: pose.leftHand, isLeft: true)
        hand(context, x: pose.rightX, y: pose.rightY, turn: pose.rightTurn, shown: pose.rightHand, isLeft: false)
        extras(&context)
    }

    private func circle(_ radius: Double, x: Double = 0, y: Double = 0) -> Path {
        Path(ellipseIn: CGRect(x: (x - radius) * size, y: (y - radius) * size, width: radius * 2 * size, height: radius * 2 * size))
    }

    private func halo(_ context: inout GraphicsContext) {
        guard pose.glow > 0.02 else { return }
        if mood == .listening {
            for ring in 0..<3 {
                let progress = (time * 0.55 + Double(ring) / 3).truncatingRemainder(dividingBy: 1)
                context.stroke(circle(0.5 + progress * 0.17), with: .color(Theme.faceLight.opacity((1 - progress) * 0.75)), lineWidth: size * 0.022 * (1 - progress * 0.6))
            }
        }
        if mood == .thinking || mood == .working {
            for dot in 0..<3 {
                let angle = time * 3.2 - Double(dot) * 0.42
                context.fill(circle(0.034 - Double(dot) * 0.008, x: cos(angle) * 0.6, y: sin(angle) * 0.6), with: .color(Theme.faceLight.opacity(1 - Double(dot) * 0.28)))
            }
        }
    }

    private func head(_ context: inout GraphicsContext) {
        let shape = circle(0.5)
        var shadowed = context
        shadowed.addFilter(.shadow(color: Theme.faceDeep.opacity(0.55), radius: size * 0.055, y: size * 0.03))
        shadowed.fill(shape, with: .color(Theme.accent))
        context.fill(shape, with: .radialGradient(
            Gradient(stops: [.init(color: Theme.faceLight, location: 0), .init(color: Theme.accent, location: 0.5), .init(color: Theme.faceDeep, location: 1)]),
            center: CGPoint(x: -size * 0.16, y: -size * 0.24), startRadius: 0, endRadius: size * 0.82))
        // Light from above, and a thin rim, so the head looks round.
        var lit = context
        lit.clip(to: shape)
        var shine = lit
        shine.addFilter(.blur(radius: size * 0.035))
        shine.fill(Path(ellipseIn: CGRect(x: -size * 0.27, y: -size * 0.465, width: size * 0.54, height: size * 0.17)), with: .color(.white.opacity(0.36)))
        lit.stroke(circle(0.49), with: .linearGradient(Gradient(colors: [.white.opacity(0.55), .white.opacity(0.04)]), startPoint: CGPoint(x: 0, y: -size / 2), endPoint: CGPoint(x: 0, y: size / 2)), lineWidth: size * 0.018)
    }

    /// Big, dark, shiny eyes, low on the face and far apart, as on a baby animal.
    private func eyes(_ context: inout GraphicsContext) {
        for side in [-1.0, 1.0] {
            let x = side * 0.195, y = -0.03
            let open = side > 0 ? pose.eyeOpen * (1 - pose.wink) : pose.eyeOpen
            if pose.heartEyes > 0.5 {
                let beat = 1 + sin(time * 9) * 0.07
                context.fill(heart(x: x, y: y, radius: 0.115 * min(1, (pose.heartEyes - 0.5) * 2) * beat), with: .color(Theme.heart))
            } else if open < 0.7 {
                // A blink is a happy curve, never a slit.
                var closed = Path()
                closed.move(to: point(x - 0.085, y + 0.03))
                closed.addQuadCurve(to: point(x + 0.085, y + 0.03), control: point(x, y - 0.075))
                context.stroke(closed, with: .color(Theme.ink), style: StrokeStyle(lineWidth: size * 0.032, lineCap: .round))
            } else {
                let width = 0.262, height = 0.3 * open
                let white = Path(ellipseIn: CGRect(x: (x - width / 2) * size, y: (y - height / 2) * size, width: width * size, height: height * size))
                context.fill(white, with: .color(.white))
                var inside = context
                inside.clip(to: white)
                let radius = 0.115 * pose.pupil, px = x - side * 0.008 + pose.lookX * 0.018, py = y + 0.004 + pose.lookY * 0.026
                inside.fill(circle(radius, x: px, y: py), with: .linearGradient(
                    Gradient(colors: [Theme.ink, Theme.ink, Theme.iris]), startPoint: point(px, py - radius), endPoint: point(px, py + radius * 1.15)))
                inside.fill(circle(radius * 0.37, x: px - radius * 0.3, y: py - radius * 0.36), with: .color(.white))
                inside.fill(circle(radius * 0.17, x: px + radius * 0.38, y: py + radius * 0.36), with: .color(.white.opacity(0.85)))
            }
            // Short, soft brows. Raised inner ends look concerned.
            var brow = Path()
            let browY = -0.262 - pose.browLift, slope = pose.browTilt * 0.032
            brow.move(to: point(side * 0.24, browY + 0.012 + slope))
            brow.addQuadCurve(to: point(side * 0.15, browY + 0.006 - slope), control: point(side * 0.195, browY - 0.02))
            context.stroke(brow, with: .color(Theme.ink.opacity(0.6)), style: StrokeStyle(lineWidth: size * 0.024, lineCap: .round))
        }
    }

    private func point(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x * size, y: y * size) }

    private func rounded(_ x: Double, _ y: Double, _ width: Double, _ height: Double, _ corner: Double) -> Path {
        Path(roundedRect: CGRect(x: x * size, y: y * size, width: width * size, height: height * size), cornerRadius: corner * size)
    }

    /// A heart whose widest point is `radius` from its middle.
    private func heart(x: Double, y: Double, radius r: Double) -> Path {
        var path = Path()
        path.move(to: point(x, y + r * 0.95))
        path.addCurve(to: point(x - r, y - r * 0.25), control1: point(x - r * 0.45, y + r * 0.6), control2: point(x - r, y + r * 0.2))
        path.addArc(center: point(x - r * 0.5, y - r * 0.25), radius: r * 0.5 * size, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
        path.addArc(center: point(x + r * 0.5, y - r * 0.25), radius: r * 0.5 * size, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
        path.addCurve(to: point(x, y + r * 0.95), control1: point(x + r, y + r * 0.2), control2: point(x + r * 0.45, y + r * 0.6))
        path.closeSubpath()
        return path
    }

    /// A round little mitten in the head's blue, open with four short fingers, or a fist with the thumb up.
    /// Drawn for the right hand, with the thumb towards the face; the left hand is its mirror.
    private func hand(_ context: GraphicsContext, x: Double, y: Double, turn: Double, shown: Double, isLeft: Bool) {
        guard shown > 0.02 else { return }
        var context = context
        context.translateBy(x: x * size, y: y * size)
        context.rotate(by: .degrees(turn))
        context.scaleBy(x: (isLeft ? -1 : 1) * shown * 1.2, y: shown * 1.2)
        let isThumbUp = flourish?.kind == .thumbsUp && !isLeft
        var shape: Path
        if isThumbUp {
            shape = rounded(-0.07, -0.035, 0.145, 0.125, 0.05).union(rounded(-0.068, -0.15, 0.054, 0.15, 0.027))
        } else {
            shape = rounded(-0.075, -0.06, 0.15, 0.145, 0.06)
            for (finger, top) in zip([-0.054, -0.018, 0.018, 0.054], [-0.13, -0.145, -0.14, -0.118]) {
                shape = shape.union(rounded(finger - 0.018, top, 0.036, 0.13, 0.018))
            }
            let thumb = rounded(-0.02, -0.045, 0.04, 0.09, 0.02)
                .applying(CGAffineTransform(rotationAngle: -0.6).concatenating(CGAffineTransform(translationX: -0.085 * size, y: 0.02 * size)))
            shape = shape.union(thumb)
        }
        var shadowed = context
        shadowed.addFilter(.shadow(color: Theme.faceDeep.opacity(0.6), radius: size * 0.03, y: size * 0.015))
        shadowed.fill(shape, with: .linearGradient(Gradient(colors: [Theme.faceLight, Theme.accent, Theme.faceDeep]), startPoint: point(-0.06, -0.12), endPoint: point(0.07, 0.1)))
        // A thin dark edge keeps a blue hand from melting into the blue head behind it.
        context.stroke(shape, with: .color(Theme.ink.opacity(0.55)), style: StrokeStyle(lineWidth: size * 0.014, lineJoin: .round))
        if isThumbUp {
            // Curled fingers.
            for crease in [0.0, 0.03, 0.06] {
                var line = Path()
                line.move(to: point(-0.005, crease))
                line.addLine(to: point(0.06, crease))
                context.stroke(line, with: .color(Theme.ink.opacity(0.35)), style: StrokeStyle(lineWidth: size * 0.01, lineCap: .round))
            }
        }
    }

    /// Floating hearts, music notes, and little sparks where the hands meet in a clap.
    private func extras(_ context: inout GraphicsContext) {
        guard let flourish, let progress = flourish.progress(at: time), progress < 0.9 else { return }
        let elapsed = time - flourish.start
        switch flourish.kind {
        case .heart:
            for index in 0..<3 {
                let rise = (elapsed * 0.75 + Double(index) / 3).truncatingRemainder(dividingBy: 1)
                var faded = context
                faded.opacity = (1 - rise) * min(1, elapsed * 3)
                faded.fill(heart(x: -0.28 + Double(index) * 0.28 + sin(rise * 6 + Double(index)) * 0.04, y: -0.4 - rise * 0.2, radius: 0.035 + rise * 0.025), with: .color(Theme.heart))
            }
        case .dance:
            for index in 0..<2 {
                let rise = (elapsed * 0.6 + Double(index) / 2).truncatingRemainder(dividingBy: 1)
                var faded = context
                faded.opacity = (1 - rise) * min(1, elapsed * 3)
                faded.draw(Text(index == 0 ? "♪" : "♫").font(.system(size: size * 0.17, weight: .bold)).foregroundColor(Theme.faceLight),
                           at: point(index == 0 ? -0.38 : 0.36, -0.42 - rise * 0.2))
            }
        case .clap where cos(elapsed * 15) < -0.6:
            for angle in [-120.0, -90, -60] {
                let radians = angle * .pi / 180
                var spark = Path()
                spark.move(to: point(cos(radians) * 0.09, 0.4 + sin(radians) * 0.09))
                spark.addLine(to: point(cos(radians) * 0.14, 0.4 + sin(radians) * 0.14))
                context.stroke(spark, with: .color(.white.opacity(0.9)), style: StrokeStyle(lineWidth: size * 0.016, lineCap: .round))
            }
        default: break
        }
    }

    private func mouth(_ context: inout GraphicsContext) {
        let half = pose.mouthWidth / 2, isSad = pose.smile < 0, top = isSad ? 0.225 : 0.16, bend = pose.smile * 0.038, depth = 0.105 + pose.mouthOpen * 0.22
        // The upper lip dips in a smile and arches in a worried face; the teeth hang from it.
        func lip(_ x: Double) -> Double { top + bend * (1 - (x / half) * (x / half)) }
        var shape = Path()
        shape.move(to: point(-half, top))
        shape.addQuadCurve(to: point(half, top), control: point(0, top + bend * 2))
        shape.addCurve(to: point(-half, top), control1: point(half * 1.06, top + depth * 1.36), control2: point(-half * 1.06, top + depth * 1.36))
        shape.closeSubpath()
        let outline = StrokeStyle(lineWidth: size * 0.03, lineCap: .round, lineJoin: .round) // round joins make soft corners
        context.stroke(shape, with: .color(Theme.ink), style: outline)
        context.fill(shape, with: .color(Theme.ink))
        var inside = context
        inside.clip(to: shape)
        inside.fill(Path(ellipseIn: CGRect(x: -half * 0.62 * size, y: (top + depth * 0.68) * size, width: half * 1.24 * size, height: 0.2 * size)), with: .color(Theme.tongue))
        // One whole tooth is missing in the middle; its neighbours are round and soft.
        let missing = 0.084
        for side in [-1.0, 1.0] {
            var edge = missing / 2
            for (width, length) in [(0.08, 0.074), (0.058, 0.052)] {
                let middle = side * (edge + width / 2), y = lip(min(abs(middle), half)) - 0.04
                let tooth = Path(roundedRect: CGRect(x: (middle - width / 2) * size, y: y * size, width: width * size, height: (length + 0.04) * size), cornerRadius: size * 0.032)
                inside.fill(tooth, with: .linearGradient(Gradient(colors: [Theme.toothShade, .white]), startPoint: point(middle, y + 0.03), endPoint: point(middle, y + 0.07)))
                edge += width + 0.004
            }
        }
    }
}
