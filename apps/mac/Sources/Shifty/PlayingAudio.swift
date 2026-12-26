import AppKit
import IOKit.pwr_mgt

/// Whether another app is playing sound. Browsers and players tell macOS so, to keep it awake.
/// During a conversation Shifty acts on any words, so while a video plays it needs its name again:
/// otherwise the video would give it tasks.
@MainActor
enum PlayingAudio {
    static var isActive: Bool {
        var found: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsByProcess(&found) == kIOReturnSuccess,
              let byProcess = found?.takeRetainedValue() as? [NSNumber: [[String: Any]]] else { return false }
        let me = ProcessInfo.processInfo.processIdentifier
        return byProcess.contains { pid, assertions in
            pid.int32Value != me && NSRunningApplication(processIdentifier: pid.int32Value) != nil
                && assertions.contains { ($0["AssertName"] as? String)?.localizedCaseInsensitiveContains("playing") == true }
        }
    }
}
