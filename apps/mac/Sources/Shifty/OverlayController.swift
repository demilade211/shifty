import AppKit
import ShiftyCore
import SwiftUI

/// Owns one click-through window per display and decides what is drawn on each.
@MainActor
final class OverlayController {
    private struct Display { let panel: NSPanel, drawings: DisplayDrawings, keeper: DrawingKeeper }

    private let companion: Companion
    private var displays: [CGDirectDisplayID: Display] = [:]

    init(companion: Companion) {
        self.companion = companion
        rebuild()
        NotificationCenter.default.addObserver(
            self, selector: #selector(screensChanged), name: NSApplication.didChangeScreenParametersNotification, object: nil)
    }

    func show(_ drawings: [Drawing], on display: CGDirectDisplayID) {
        guard let target = displays[display] else { return }
        target.drawings.items = drawings
        target.keeper.keep(drawings)
    }

    func clear() {
        displays.values.forEach {
            $0.keeper.stop()
            $0.drawings.items = []
        }
    }

    /// Displays moved or changed size, so existing drawings would point at the wrong things.
    @objc private func screensChanged() { rebuild() }

    private func rebuild() {
        displays.values.forEach {
            $0.keeper.stop()
            $0.panel.close()
        }
        displays = [:]
        for screen in NSScreen.screens {
            guard let id = screen.displayID else { continue }
            let drawings = DisplayDrawings()
            let panel = NSPanel(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            panel.isReleasedWhenClosed = false
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = false
            panel.ignoresMouseEvents = true
            panel.hidesOnDeactivate = false
            panel.level = .screenSaver
            panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
            panel.contentView = NSHostingView(rootView: OverlayView(displayFrame: screen.frame, drawings: drawings, companion: companion))
            panel.setFrame(screen.frame, display: true)
            panel.orderFrontRegardless()
            let keeper = DrawingKeeper(drawings: drawings, displayID: id, screenFrame: screen.frame) { [weak self] in self?.clear() }
            displays[id] = Display(panel: panel, drawings: drawings, keeper: keeper)
        }
    }
}

extension NSScreen {
    var displayID: CGDirectDisplayID? {
        deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
    }

    static var underCursor: NSScreen? {
        screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } ?? main
    }
}
