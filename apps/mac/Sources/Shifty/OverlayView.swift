import ShiftyCore
import SwiftUI

/// Drawings on one display.
@MainActor
final class DisplayDrawings: ObservableObject {
    @Published var items: [Drawing] = []
    /// How far the window under the drawings has moved or scrolled since they were made.
    @Published var offset: CGSize = .zero
    /// Another window covers the drawings' window.
    @Published var isHidden = false
}

/// Everything Shifty puts on top of one display.
struct OverlayView: View {
    let displayFrame: CGRect
    @ObservedObject var drawings: DisplayDrawings
    @ObservedObject var companion: Companion

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            ZStack(alignment: .topLeading) {
                Color.clear
                ForEach(drawings.items) { DrawingView(drawing: $0, displaySize: displayFrame.size) }
            }
            .offset(drawings.offset)
            .opacity(drawings.isHidden ? 0 : 1)
            .animation(.easeOut(duration: 0.15), value: drawings.isHidden)
            if companion.isVisible || companion.mode != .following || companion.isThinking || companion.isListening {
                if let target = companion.target, companion.mode == .pointing, displayFrame.contains(target) {
                    TargetRing().position(local(target))
                }
                if displayFrame.contains(companion.position) {
                    CompanionView(companion: companion).position(local(companion.position))
                    if companion.mode == .pointing, !companion.label.isEmpty { label }
                }
            }
        }
        .frame(width: displayFrame.width, height: displayFrame.height)
        .accessibilityHidden(true)
    }

    private func local(_ point: CGPoint) -> CGPoint { ScreenMapping.local(fromGlobal: point, in: displayFrame) }

    private var label: some View {
        let spot = local(companion.position)
        let onRight = spot.x < displayFrame.width - 400
        return Text(companion.label)
            .noteStyle(border: Theme.accent)
            .fixedSize()
            .frame(width: 0, alignment: onRight ? .leading : .trailing)
            .position(x: spot.x + (onRight ? 20 : -20), y: min(spot.y + 8, displayFrame.height - 20))
    }
}

private struct CompanionView: View {
    @ObservedObject var companion: Companion
    @State private var spinning = false

    var body: some View {
        ZStack {
            if companion.isListening { TargetRing() }
            if companion.isThinking {
                Circle().trim(from: 0, to: 0.3)
                    .stroke(Theme.accent, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                    .frame(width: 42, height: 42)
                    .rotationEffect(.degrees(spinning ? 360 : 0))
                    .animation(.linear(duration: 0.9).repeatForever(autoreverses: false), value: spinning)
                    .onAppear { spinning = true }
                    .onDisappear { spinning = false }
            }
            ShiftyHand()
        }
    }
}

private struct TargetRing: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulsing = false

    var body: some View {
        Circle().stroke(Theme.accent, lineWidth: 1.5)
            .frame(width: 28, height: 28)
            .scaleEffect(pulsing ? 1.35 : 0.9)
            .opacity(pulsing ? 0.35 : 1)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.7).repeatForever(), value: pulsing)
            .onAppear { pulsing = !reduceMotion }
    }
}

private struct DrawingView: View {
    let drawing: Drawing
    let displaySize: CGSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var progress: CGFloat = 0

    var body: some View {
        content.onAppear {
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.5)) { progress = 1 }
        }
    }

    @ViewBuilder private var content: some View {
        let color = Theme.color(drawing.color)
        switch drawing.kind {
        case .note:
            // Kept on the display even when the model places it at the very edge.
            let width: CGFloat = 260
            Text(drawing.text)
                .noteStyle(border: color)
                .frame(width: width, alignment: .topLeading)
                .offset(x: max(8, min(drawing.start.x, displaySize.width - width - 8)),
                        y: max(8, min(drawing.start.y, displaySize.height - 110)))
                .opacity(progress)
        case .highlight:
            DrawingShape(drawing: drawing).fill(color.opacity(0.28 * progress))
                .overlay(DrawingShape(drawing: drawing).stroke(color.opacity(progress), lineWidth: 1))
        default:
            // A dark line underneath keeps the mark readable on any background.
            ForEach([false, true], id: \.self) { isColor in
                DrawingShape(drawing: drawing).trim(from: 0, to: progress)
                    .stroke(isColor ? color : Theme.outline,
                            style: StrokeStyle(lineWidth: isColor ? 2 : 3.5, lineCap: .round, lineJoin: .round))
            }
        }
    }
}

private struct DrawingShape: Shape {
    let drawing: Drawing

    func path(in _: CGRect) -> Path {
        var path = Path()
        switch drawing.kind {
        case .circle:
            // Slightly larger than the area, so the mark goes around the control and not over it.
            path.addEllipse(in: drawing.bounds.insetBy(dx: -drawing.bounds.width * 0.12 - 6, dy: -drawing.bounds.height * 0.12 - 6))
        case .box:
            path.addRoundedRect(in: drawing.bounds.insetBy(dx: -5, dy: -5), cornerSize: CGSize(width: 8, height: 8))
        case .highlight:
            path.addRoundedRect(in: drawing.bounds, cornerSize: CGSize(width: 4, height: 4))
        case .arrow:
            path.move(to: drawing.start)
            path.addLine(to: drawing.end)
            let (first, second) = drawing.arrowHead
            path.move(to: first)
            path.addLine(to: drawing.end)
            path.addLine(to: second)
        case .line:
            path.move(to: drawing.start)
            path.addLine(to: drawing.end)
        case .note:
            break
        }
        return path
    }
}

private extension View {
    func noteStyle(border: Color) -> some View {
        font(.system(size: 14, weight: .semibold, design: .rounded))
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 11).padding(.vertical, 7)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.smallRadius))
            .overlay(RoundedRectangle(cornerRadius: Theme.smallRadius).stroke(border, lineWidth: 1))
    }
}
