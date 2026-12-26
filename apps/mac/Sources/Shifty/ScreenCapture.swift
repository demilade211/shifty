import AppKit
import ScreenCaptureKit
import ShiftyCore

struct Screenshot {
    let jpeg: Data
    let displayID: CGDirectDisplayID
    let mapping: ScreenMapping
    /// A tiny grey copy, for noticing whether anything changed.
    let thumbnail: [UInt8]

    static let thumbnailSize = (width: 180, height: 116)

    /// True when two pictures look the same apart from specks such as the clock or a blinking cursor.
    func looksLike(_ other: Screenshot) -> Bool {
        guard thumbnail.count == other.thumbnail.count, !thumbnail.isEmpty else { return false }
        return zip(thumbnail, other.thumbnail).filter { abs(Int($0) - Int($1)) > 8 }.count < 12
    }

    static func thumbnail(of image: CGImage) -> [UInt8] {
        let (width, height) = thumbnailSize
        var pixels = [UInt8](repeating: 0, count: width * height)
        let isDrawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                                          space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        return isDrawn ? pixels : []
    }

    /// A picture position as a mouse event position: points from the top left of the main display.
    func screenPoint(_ point: CGPoint) -> CGPoint {
        let local = mapping.local(fromImage: point), display = CGDisplayBounds(displayID)
        return CGPoint(x: display.minX + local.x, y: display.minY + local.y)
    }
}

/// Takes one screenshot of the display under the cursor, in memory, without Shifty's own windows.
@MainActor
enum ScreenCapture {
    static var isAllowed: Bool { CGPreflightScreenCaptureAccess() }

    /// Asking is what adds Shifty to the Screen Recording list; checking alone does not.
    static func requestAccess() { CGRequestScreenCaptureAccess() }

    static func ensureAllowed() throws {
        guard isAllowed else {
            requestAccess()
            throw AssistantError.screenPermission
        }
    }

    static func openPrivacySettings() {
        requestAccess()
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") { NSWorkspace.shared.open(url) }
    }

    /// macOS applies a new Screen Recording permission only after the app restarts.
    static func reopenApp() {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration) { _, error in
            guard error == nil else { return }
            Task { @MainActor in NSApp.terminate(nil) }
        }
    }

    /// Takes a picture of one display: the given one, or the one under the cursor.
    static func take(display wanted: CGDirectDisplayID? = nil) async throws -> Screenshot {
        try ensureAllowed()
        guard let screen = NSScreen.screens.first(where: { $0.displayID == wanted }) ?? NSScreen.underCursor, let displayID = screen.displayID else { throw AssistantError.captureFailed }
        let frame = screen.frame
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            guard let display = content.displays.first(where: { $0.displayID == displayID }) else { throw AssistantError.captureFailed }
            let ownApp = content.applications.filter { $0.processID == ProcessInfo.processInfo.processIdentifier }
            let size = ScreenMapping.imageSize(for: frame.size)
            let configuration = SCStreamConfiguration()
            configuration.width = Int(size.width)
            configuration.height = Int(size.height)
            configuration.showsCursor = false
            let image = try await SCScreenshotManager.captureImage(
                contentFilter: SCContentFilter(display: display, excludingApplications: ownApp, exceptingWindows: []),
                configuration: configuration)
            guard let jpeg = NSBitmapImageRep(cgImage: image).representation(using: .jpeg, properties: [.compressionFactor: 0.85])
            else { throw AssistantError.captureFailed }
            return Screenshot(jpeg: jpeg, displayID: displayID, mapping: ScreenMapping(imageSize: size, displayFrame: frame),
                              thumbnail: Screenshot.thumbnail(of: image))
        } catch let error as AssistantError {
            throw error
        } catch {
            throw AssistantError.captureFailed
        }
    }
}
