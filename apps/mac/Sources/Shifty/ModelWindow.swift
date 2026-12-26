import AppKit
import SceneKit
import ShiftyCore

/// A floating window with a 3D model: drag to turn it, scroll or pinch to zoom, click a part to ask about it.
@MainActor
final class ModelWindow: NSPanel {
    private let scene = ModelView()
    private let label = NSTextField(labelWithString: "")
    private var model: Model3D?
    var onAsk: (String) -> Void = { _ in }

    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 560, height: 460), styleMask: [.titled, .closable, .resizable, .nonactivatingPanel, .utilityWindow],
                   backing: .buffered, defer: true)
        isReleasedWhenClosed = false
        level = .floating
        hidesOnDeactivate = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        minSize = NSSize(width: 320, height: 280)
        appearance = NSAppearance(named: .darkAqua)
        scene.allowsCameraControl = true
        scene.autoenablesDefaultLighting = true
        scene.antialiasingMode = .multisampling4X
        scene.backgroundColor = NSColor(red: 0.07, green: 0.08, blue: 0.11, alpha: 1)
        scene.onHover = { [weak self] name in self?.show(name) }
        scene.onClick = { [weak self] name in
            guard let self, let model = self.model else { return }
            self.onAsk(model.question(about: name))
        }
        label.font = .systemFont(ofSize: 13, weight: .medium)
        label.textColor = NSColor(white: 0.85, alpha: 1)
        label.alignment = .center
        let stack = NSStackView(views: [scene, label])
        stack.orientation = .vertical
        stack.spacing = 8
        stack.edgeInsets = NSEdgeInsets(top: 0, left: 0, bottom: 10, right: 0)
        scene.setContentHuggingPriority(.defaultLow, for: .vertical)
        contentView = stack
    }

    func show(_ model: Model3D) {
        self.model = model
        title = model.title
        scene.scene = Self.build(model)
        scene.pointOfView = nil // the camera control starts from the default view of the new scene
        show(nil)
        if !isVisible, let area = NSScreen.underCursor?.visibleFrame {
            setFrameOrigin(NSPoint(x: area.maxX - frame.width - 24, y: area.midY - frame.height / 2))
        }
        orderFrontRegardless()
    }

    private func show(_ part: String?) {
        label.stringValue = part.map { "\($0): click to ask about it" } ?? "Drag to turn · scroll to zoom · click a part to ask about it"
    }

    private static func build(_ model: Model3D) -> SCNScene {
        let scene = SCNScene()
        let holder = SCNNode()
        for part in model.parts {
            let node = SCNNode(geometry: geometry(part.shape))
            node.name = part.name
            node.position = SCNVector3(part.x, part.y, part.z)
            node.scale = SCNVector3(part.width, part.height, part.depth)
            node.eulerAngles = SCNVector3(part.turn_x * .pi / 180, part.turn_y * .pi / 180, part.turn_z * .pi / 180)
            let (red, green, blue) = Model3D.rgb(part.color) ?? (0.54, 0.56, 0.6)
            let material = SCNMaterial()
            material.lightingModel = .physicallyBased
            material.diffuse.contents = NSColor(red: red, green: green, blue: blue, alpha: 1)
            material.roughness.contents = 0.55
            material.metalness.contents = 0.1
            node.geometry?.materials = [material]
            holder.addChildNode(node)
        }
        // A slow turn shows the model is 3D; it stops when the user drags, as the camera then moves instead.
        holder.runAction(.repeatForever(.rotateBy(x: 0, y: .pi * 2, z: 0, duration: 24)))
        scene.rootNode.addChildNode(holder)
        let camera = SCNNode()
        camera.camera = SCNCamera()
        camera.camera?.fieldOfView = 45
        camera.position = SCNVector3(0, 3.5, 13)
        camera.look(at: SCNVector3(0, 0, 0))
        scene.rootNode.addChildNode(camera)
        let ambient = SCNNode()
        ambient.light = SCNLight()
        ambient.light?.type = .ambient
        ambient.light?.intensity = 350
        scene.rootNode.addChildNode(ambient)
        return scene
    }

    /// Shapes of size 1 along each axis, so a part's scale is its size.
    private static func geometry(_ shape: Model3D.Shape) -> SCNGeometry {
        switch shape {
        case .box: SCNBox(width: 1, height: 1, length: 1, chamferRadius: 0.04)
        case .sphere: SCNSphere(radius: 0.5)
        case .cylinder: SCNCylinder(radius: 0.5, height: 1)
        case .cone: SCNCone(topRadius: 0, bottomRadius: 0.5, height: 1)
        case .torus: SCNTorus(ringRadius: 0.38, pipeRadius: 0.12)
        case .capsule: SCNCapsule(capRadius: 0.25, height: 1)
        case .pyramid: SCNPyramid(width: 1, height: 1, length: 1)
        }
    }
}

/// Tells a click on a part apart from a drag that turns the model, and lights up the part under the pointer.
private final class ModelView: SCNView {
    var onHover: (String?) -> Void = { _ in }
    var onClick: (String) -> Void = { _ in }
    private var downAt: NSPoint?
    private var lit: SCNNode?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }

    private func part(at point: NSPoint) -> SCNNode? {
        hitTest(convert(point, from: nil), options: [.searchMode: SCNHitTestSearchMode.closest.rawValue]).first?.node
    }

    override func mouseMoved(with event: NSEvent) {
        let node = part(at: event.locationInWindow)
        guard node !== lit else { return }
        lit?.geometry?.firstMaterial?.emission.contents = NSColor.black
        node?.geometry?.firstMaterial?.emission.contents = NSColor(red: 0.18, green: 0.36, blue: 0.75, alpha: 1)
        lit = node
        onHover(node?.name)
    }

    override func mouseExited(with event: NSEvent) {
        lit?.geometry?.firstMaterial?.emission.contents = NSColor.black
        lit = nil
        onHover(nil)
    }

    override func mouseDown(with event: NSEvent) {
        downAt = event.locationInWindow
        super.mouseDown(with: event)
    }

    override func mouseUp(with event: NSEvent) {
        super.mouseUp(with: event)
        guard let start = downAt else { return }
        downAt = nil
        let end = event.locationInWindow
        guard hypot(end.x - start.x, end.y - start.y) < 4, let name = part(at: end)?.name else { return }
        onClick(name)
    }
}
