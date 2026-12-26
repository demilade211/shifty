import AppKit

// Used by scripts/make-icon.sh to draw the app icon from the same code as the face.
if let folder = CommandLine.arguments.first(where: { $0.hasPrefix("--write-icon-set=") }) {
    do { try ShiftyArt.writeIconSet(to: URL(fileURLWithPath: String(folder.dropFirst(17)))); exit(0) } catch { print(error); exit(1) }
}

let controller = AppController()
NSApplication.shared.delegate = controller
NSApplication.shared.setActivationPolicy(.accessory)
NSApplication.shared.run()
