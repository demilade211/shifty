import AppKit
import ShiftyCore
import SwiftUI

/// Keeps the drawings on one display attached to the window they were drawn over, and offers an × to close them.
/// Works only while there are drawings: a light check of the window list a few times a second, and scroll events.
@MainActor
final class DrawingKeeper {
    private let drawings: DisplayDrawings
    private let displayID: CGDirectDisplayID
    private let screenFrame: CGRect
    private let onClose: () -> Void
    private var anchor: DrawingAnchor?
    private var timer: Timer?
    private var scrollMonitor: Any?
    private var closePanel: NSPanel?
    /// Union of the drawings, display-local, as drawn.
    private var bounds: CGRect = .zero

    init(drawings: DisplayDrawings, displayID: CGDirectDisplayID, screenFrame: CGRect, onClose: @escaping () -> Void) {
        self.drawings = drawings
        self.displayID = displayID
        self.screenFrame = screenFrame
        self.onClose = onClose
    }

    func keep(_ items: [Drawing]) {
        stop()
        drawings.offset = .zero
        drawings.isHidden = false
        guard !items.isEmpty else { return }
        bounds = items.map { $0.kind == .note ? CGRect(origin: $0.start, size: CGSize(width: 200, height: 30)) : $0.bounds }
            .reduce(CGRect.null) { $0.union($1) }
        let origin = CGDisplayBounds(displayID).origin
        anchor = DrawingAnchor(center: CGPoint(x: origin.x + bounds.midX, y: origin.y + bounds.midY), windows: Self.windows())
        showCloseButton()
        guard anchor != nil else { return } // over the desktop: nothing moves under them
        timer = Timer.scheduledTimer(withTimeInterval: 0.15, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.check() } }
        scrollMonitor = NSEvent.addGlobalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            // Pixel deltas from trackpads and smooth mice; a plain wheel gives lines, roughly 40 points each in browsers.
            let scale: CGFloat = event.hasPreciseScrollingDeltas ? 1 : 40
            let delta = CGSize(width: event.scrollingDeltaX * scale, height: event.scrollingDeltaY * scale)
            let pointer = CGEvent(source: nil)?.location ?? .zero
            MainActor.assumeIsolated { self?.scrolled(delta, at: pointer) }
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        if let scrollMonitor { NSEvent.removeMonitor(scrollMonitor) }
        scrollMonitor = nil
        anchor = nil
        closePanel?.orderOut(nil)
    }

    private func scrolled(_ delta: CGSize, at pointer: CGPoint) {
        anchor?.scroll(by: delta, at: pointer, in: Self.windows())
        check()
    }

    private func check() {
        guard let anchor else { return }
        let windows = Self.windows()
        guard let now = windows.first(where: { $0.id == anchor.window.id }) else {
            // Minimised, on another Space or closed. Closed windows take their drawings with them.
            if !Self.exists(anchor.window.id) { return onClose() }
            return setHidden(true)
        }
        let offset = anchor.offset(windowFrame: now.frame)
        if drawings.offset != offset { drawings.offset = offset }
        setHidden(!anchor.isVisible(in: windows))
        placeCloseButton()
    }

    private func setHidden(_ hidden: Bool) {
        if drawings.isHidden != hidden { drawings.isHidden = hidden }
        if hidden { closePanel?.orderOut(nil) } else if closePanel?.isVisible == false { closePanel?.orderFrontRegardless() }
    }

    // MARK: Close button

    private func showCloseButton() {
        if closePanel == nil {
            let panel = NSPanel(contentRect: CGRect(x: 0, y: 0, width: 26, height: 26), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            panel.isReleasedWhenClosed = false
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = false
            panel.becomesKeyOnlyIfNeeded = true
            panel.hidesOnDeactivate = false
            panel.level = .screenSaver
            panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
            panel.contentView = NSHostingView(rootView: CloseDrawingsButton { [weak self] in self?.onClose() })
            closePanel = panel
        }
        placeCloseButton()
        closePanel?.orderFrontRegardless()
    }

    private func placeCloseButton() {
        guard let closePanel else { return }
        // Just outside the top right corner of the drawings, kept on the display.
        let local = CGPoint(x: min(bounds.maxX + drawings.offset.width + 8, screenFrame.width - 30),
                            y: max(bounds.minY + drawings.offset.height - 30, 4))
        let global = ScreenMapping.global(fromLocal: local, in: screenFrame)
        let origin = CGPoint(x: global.x, y: global.y - 26)
        if closePanel.frame.origin != origin { closePanel.setFrameOrigin(origin) }
    }

    // MARK: Window list

    private static let mine = ProcessInfo.processInfo.processIdentifier

    /// Ordinary windows of other apps, front to back.
    static func windows() -> [WindowSnapshot] {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        return list.compactMap { info in
            guard (info[kCGWindowLayer as String] as? Int) == 0, let pid = info[kCGWindowOwnerPID as String] as? Int32, pid != mine,
                  let id = info[kCGWindowNumber as String] as? UInt32,
                  let boundsInfo = info[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: boundsInfo as CFDictionary) else { return nil }
            return WindowSnapshot(id: id, pid: pid, frame: frame)
        }
    }

    private static func exists(_ id: UInt32) -> Bool {
        !((CGWindowListCopyWindowInfo(.optionIncludingWindow, CGWindowID(id)) as? [[String: Any]]) ?? []).isEmpty
    }
}

private struct CloseDrawingsButton: View {
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(Theme.text)
                .frame(width: 22, height: 22)
                .background(Circle().fill(isHovered ? Theme.raised : Theme.surface))
                .overlay(Circle().stroke(Theme.border))
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .frame(width: 26, height: 26)
        .help("Clear drawings")
        .accessibilityLabel("Clear drawings")
    }
}
