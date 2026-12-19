import SwiftUI
import SceneKit
import MapKit
import AppKit
import simd

final class DraggableSCNView: SCNView {
    var onDrag: ((_ deltaX: CGFloat, _ deltaY: CGFloat) -> Void)?
    var onDragStart: (() -> Void)?
    var onZoom: ((_ delta: CGFloat) -> Void)?

    override func mouseDown(with event: NSEvent) {
        onDragStart?()
    }

    override func mouseDragged(with event: NSEvent) {
        onDrag?(event.deltaX, event.deltaY)
    }

    override func scrollWheel(with event: NSEvent) {
        onZoom?(event.scrollingDeltaY)
    }

    override func magnify(with event: NSEvent) {
        onZoom?(-event.magnification * 80)
    }
}

final class HolographicGlobeNSView: NSView {
    private let sceneView: DraggableSCNView
    private let globeNode = SCNNode()
    private let pinNode = SCNNode()
    private let material = SCNMaterial()
    private var isDragging = false
    private let cameraNode = SCNNode()
    private var cameraDistance: Float = 3.4

    override init(frame frameRect: NSRect) {
        sceneView = DraggableSCNView(frame: frameRect)
        super.init(frame: frameRect)
        sceneView.autoresizingMask = [.width, .height]
        addSubview(sceneView)
        setupScene()
        loadRealisticTexture()
        wireUpDragging()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func setupScene() {
        let scene = SCNScene()
        sceneView.scene = scene
        sceneView.backgroundColor = .clear
        sceneView.allowsCameraControl = false
        sceneView.antialiasingMode = .multisampling4X

        scene.background.contents = Self.starfieldTexture()

        material.diffuse.contents = NSColor.black
        material.emission.contents = Self.gridTexture()
        material.lightingModel = .constant
        material.isDoubleSided = true

        globeNode.geometry = Self.makeUVSphere(radius: 1.0, segments: 64, rings: 32, material: material)
        scene.rootNode.addChildNode(globeNode)

        let rimSphere = SCNSphere(radius: 1.01)
        let rimMaterial = SCNMaterial()
        rimMaterial.diffuse.contents = NSColor(calibratedRed: 0.35, green: 0.75, blue: 1.0, alpha: 0.06)
        rimMaterial.lightingModel = .constant
        rimSphere.materials = [rimMaterial]
        globeNode.addChildNode(SCNNode(geometry: rimSphere))

        let light = SCNLight()
        light.type = .omni
        light.intensity = 1100
        light.color = NSColor.white
        let lightNode = SCNNode()
        lightNode.light = light
        lightNode.position = SCNVector3(2.2, 1.6, 2.8)
        scene.rootNode.addChildNode(lightNode)

        let shadingSphere = SCNSphere(radius: 1.004)
        shadingSphere.segmentCount = 48
        let shadingMaterial = SCNMaterial()
        shadingMaterial.lightingModel = .lambert
        shadingMaterial.diffuse.contents = NSColor.white
        shadingMaterial.ambient.contents = NSColor.black
        shadingMaterial.emission.contents = NSColor.black
        shadingMaterial.blendMode = .multiply
        shadingSphere.materials = [shadingMaterial]
        globeNode.addChildNode(SCNNode(geometry: shadingSphere))

        buildPin()
        pinNode.isHidden = true
        globeNode.addChildNode(pinNode)

        let camera = SCNCamera()
        camera.fieldOfView = 32
        cameraNode.camera = camera
        cameraNode.position = SCNVector3(0, 0, cameraDistance)
        scene.rootNode.addChildNode(cameraNode)

        startIdleSpin()
    }

    private func buildPin() {
        let headMaterial = SCNMaterial()
        headMaterial.diffuse.contents = NSColor.systemRed
        headMaterial.lightingModel = .constant

        let dotMaterial = SCNMaterial()
        dotMaterial.diffuse.contents = NSColor.white
        dotMaterial.lightingModel = .constant

        let coneHeight: Float = 0.095
        let headRadius: Float = 0.05

        let cone = SCNCone(topRadius: CGFloat(headRadius), bottomRadius: 0.002, height: CGFloat(coneHeight))
        cone.materials = [headMaterial]
        let coneNode = SCNNode(geometry: cone)
        coneNode.position = SCNVector3(0, coneHeight / 2, 0)

        let head = SCNSphere(radius: CGFloat(headRadius))
        head.materials = [headMaterial]
        let headNode = SCNNode(geometry: head)
        headNode.position = SCNVector3(0, coneHeight + headRadius * 0.55, 0)

        let dot = SCNSphere(radius: CGFloat(headRadius * 0.4))
        dot.materials = [dotMaterial]
        let dotNode = SCNNode(geometry: dot)
        dotNode.position = SCNVector3(0, 0, headRadius * 0.7)
        headNode.addChildNode(dotNode)

        let ring = SCNTorus(ringRadius: CGFloat(headRadius * 1.3), pipeRadius: 0.003)
        let ringMaterial = SCNMaterial()
        ringMaterial.diffuse.contents = NSColor.systemRed
        ringMaterial.lightingModel = .constant
        ring.materials = [ringMaterial]
        let ringNode = SCNNode(geometry: ring)
        ringNode.position = SCNVector3(0, 0.001, 0)
        pinNode.addChildNode(ringNode)
        let ringPulse = SCNAction.repeatForever(SCNAction.sequence([
            SCNAction.scale(to: 1.6, duration: 0.9),
            SCNAction.fadeOpacity(to: 0, duration: 0.9),
            SCNAction.run { _ in ringNode.opacity = 1 },
            SCNAction.scale(to: 1.0, duration: 0)
        ]))
        ringNode.runAction(ringPulse)

        pinNode.addChildNode(coneNode)
        pinNode.addChildNode(headNode)
    }

    private func startIdleSpin() {
        let spin = SCNAction.repeatForever(SCNAction.rotateBy(x: 0, y: .pi * 2, z: 0, duration: 45))
        globeNode.runAction(spin, forKey: "idleSpin")
    }

    private func wireUpDragging() {
        sceneView.onDragStart = { [weak self] in
            guard let self else { return }
            isDragging = true
            globeNode.removeAction(forKey: "idleSpin")
        }
        sceneView.onDrag = { [weak self] deltaX, deltaY in
            guard let self else { return }
            let sensitivity: Float = 0.004
            let yaw = Float(deltaX) * sensitivity
            let pitch = Float(deltaY) * sensitivity

            let yawRotation = simd_quatf(angle: yaw, axis: simd_float3(0, 1, 0))
            let pitchRotation = simd_quatf(angle: pitch, axis: simd_float3(1, 0, 0))
            globeNode.simdOrientation = yawRotation * pitchRotation * globeNode.simdOrientation
        }
        sceneView.onZoom = { [weak self] delta in
            guard let self else { return }
            cameraDistance = min(max(cameraDistance + Float(delta) * 0.01, 1.35), 6.0)
            cameraNode.position = SCNVector3(0, 0, cameraDistance)
        }
    }

    func flyTo(coordinate: CLLocationCoordinate2D) {
        let latRad = Float(coordinate.latitude) * .pi / 180
        let lonRad = Float(coordinate.longitude) * .pi / 180
        let radius: Float = 1.0
        let point = simd_normalize(simd_float3(
            cos(latRad) * cos(lonRad),
            sin(latRad),
            -cos(latRad) * sin(lonRad)
        ))

        pinNode.simdPosition = point * radius
        pinNode.simdOrientation = simd_quatf(from: simd_float3(0, 1, 0), to: point)
        pinNode.isHidden = false
        pinNode.simdScale = simd_float3(repeating: 0.01)

        globeNode.removeAction(forKey: "idleSpin")
        let facing = simd_float3(0, 0, 1)
        let targetOrientation = simd_quatf(from: point, to: facing)

        SCNTransaction.begin()
        SCNTransaction.animationDuration = 1.6
        SCNTransaction.animationTimingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        globeNode.simdOrientation = targetOrientation
        SCNTransaction.commit()

        pinNode.removeAction(forKey: "drop")
        let drop = SCNAction.sequence([
            SCNAction.wait(duration: 1.0),
            SCNAction.scale(to: 1.3, duration: 0.25),
            SCNAction.scale(to: 1.0, duration: 0.15)
        ])
        drop.timingMode = .easeOut
        pinNode.runAction(drop, forKey: "drop")
    }

    private static func makeUVSphere(radius: Float, segments: Int, rings: Int, material: SCNMaterial) -> SCNGeometry {
        var vertices: [SCNVector3] = []
        var normals: [SCNVector3] = []
        var uvs: [CGPoint] = []
        var indices: [Int32] = []

        for ring in 0...rings {
            let v = Float(ring) / Float(rings)
            let latRad = (0.5 - v) * .pi
            for seg in 0...segments {
                let u = Float(seg) / Float(segments)
                let lonRad = u * 2 * .pi - .pi

                let x = radius * cos(latRad) * cos(lonRad)
                let y = radius * sin(latRad)
                let z = -radius * cos(latRad) * sin(lonRad)

                vertices.append(SCNVector3(x, y, z))
                normals.append(SCNVector3(x / radius, y / radius, z / radius))
                uvs.append(CGPoint(x: CGFloat(u), y: CGFloat(1 - v)))
            }
        }

        let perRow = segments + 1
        for ring in 0..<rings {
            for seg in 0..<segments {
                let a = Int32(ring * perRow + seg)
                let b = Int32(ring * perRow + seg + 1)
                let c = Int32((ring + 1) * perRow + seg)
                let d = Int32((ring + 1) * perRow + seg + 1)
                indices.append(contentsOf: [a, b, c, b, d, c])
            }
        }

        let geometry = SCNGeometry(
            sources: [
                SCNGeometrySource(vertices: vertices),
                SCNGeometrySource(normals: normals),
                SCNGeometrySource(textureCoordinates: uvs)
            ],
            elements: [SCNGeometryElement(indices: indices, primitiveType: .triangles)]
        )
        geometry.materials = [material]
        return geometry
    }

    private func loadRealisticTexture() {
        let path = Bundle.main.url(forResource: "earth", withExtension: "jpg")
            ?? URL(fileURLWithPath: "/nonexistent/earth.jpg")
        guard let raw = NSImage(contentsOf: path) else {
            DebugLog.log("Globe: earth texture not found at \(path.path), using grid only")
            return
        }

        guard let cgSource = raw.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return }
        let width = cgSource.width, height = cgSource.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let space = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return }
        ctx.draw(cgSource, in: CGRect(x: 0, y: 0, width: width, height: height))

        func smooth(_ edge0: Float, _ edge1: Float, _ x: Float) -> Float {
            let t = min(max((x - edge0) / (edge1 - edge0), 0), 1)
            return t * t * (3 - 2 * t)
        }
        for i in stride(from: 0, to: pixels.count, by: 4) {
            let r = Float(pixels[i]) / 255, g = Float(pixels[i + 1]) / 255, b = Float(pixels[i + 2]) / 255
            let luma = 0.3 * r + 0.55 * g + 0.15 * b

            let land = max(smooth(0.104, 0.122, r), smooth(0.125, 0.095, b - r))
            let shade = 0.62 + 0.38 * min(luma * 2.6, 1)
            let oceanR: Float = 0.015, oceanG: Float = 0.05 + 0.05 * luma, oceanB: Float = 0.11 + 0.08 * luma
            let landR: Float = 0.18 * shade, landG: Float = 0.86 * shade, landB: Float = 0.98 * shade
            pixels[i] = UInt8(min((oceanR + (landR - oceanR) * land) * 255, 255))
            pixels[i + 1] = UInt8(min((oceanG + (landG - oceanG) * land) * 255, 255))
            pixels[i + 2] = UInt8(min((oceanB + (landB - oceanB) * land) * 255, 255))
            pixels[i + 3] = 255
        }
        guard let out = ctx.makeImage() else { return }
        let tintedImage = NSImage(cgImage: out, size: raw.size)

        DispatchQueue.main.async { [weak self] in
            self?.material.emission.contents = tintedImage
        }
    }

    private static func starfieldTexture() -> NSImage {
        let size = CGSize(width: 1024, height: 1024)
        let image = NSImage(size: size)
        image.lockFocus()
        defer { image.unlockFocus() }

        NSColor(calibratedRed: 0.02, green: 0.02, blue: 0.035, alpha: 1.0).setFill()
        NSRect(origin: .zero, size: size).fill()

        var generator = SystemRandomNumberGenerator()
        for _ in 0..<420 {
            let x = CGFloat.random(in: 0...size.width, using: &generator)
            let y = CGFloat.random(in: 0...size.height, using: &generator)
            let brightness = CGFloat.random(in: 0.25...0.9, using: &generator)
            let radius = CGFloat.random(in: 0.4...1.3, using: &generator)
            NSColor(calibratedWhite: 1.0, alpha: brightness).setFill()
            NSBezierPath(ovalIn: NSRect(x: x, y: y, width: radius, height: radius)).fill()
        }
        return image
    }

    private static func gridTexture() -> NSImage {
        let size = CGSize(width: 2048, height: 1024)
        let image = NSImage(size: size)
        image.lockFocus()
        defer { image.unlockFocus() }

        guard let ctx = NSGraphicsContext.current?.cgContext else { return image }
        NSColor.black.setFill()
        NSRect(origin: .zero, size: size).fill()

        let gridColor = NSColor(calibratedRed: 0.35, green: 0.9, blue: 1.0, alpha: 1.0).cgColor
        ctx.setStrokeColor(gridColor)

        for i in 0...12 {
            let y = CGFloat(i) / 12 * size.height
            let isEquator = i == 6
            ctx.setLineWidth(isEquator ? 1.8 : 0.5)
            ctx.setAlpha(isEquator ? 0.55 : 0.16)
            ctx.move(to: CGPoint(x: 0, y: y))
            ctx.addLine(to: CGPoint(x: size.width, y: y))
            ctx.strokePath()
        }
        for i in 0...24 {
            let x = CGFloat(i) / 24 * size.width
            let isPrime = i == 12
            ctx.setLineWidth(isPrime ? 1.8 : 0.5)
            ctx.setAlpha(isPrime ? 0.55 : 0.14)
            ctx.move(to: CGPoint(x: x, y: 0))
            ctx.addLine(to: CGPoint(x: x, y: size.height))
            ctx.strokePath()
        }
        return image
    }
}

struct HolographicGlobeRepresentable: NSViewRepresentable {
    let coordinate: CLLocationCoordinate2D

    func makeNSView(context: Context) -> HolographicGlobeNSView {
        let view = HolographicGlobeNSView(frame: .zero)
        view.flyTo(coordinate: coordinate)
        return view
    }

    func updateNSView(_ view: HolographicGlobeNSView, context: Context) {
        view.flyTo(coordinate: coordinate)
    }
}

struct MapWindowView: View {
    let placeName: String
    let coordinate: CLLocationCoordinate2D
    let onClose: () -> Void

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.black
            HolographicGlobeRepresentable(coordinate: coordinate)

            VStack {
                HStack {
                    HStack(spacing: 8) {
                        Circle().fill(Color.cyan).frame(width: 7, height: 7)
                        Text(placeName.uppercased())
                            .font(.system(size: 13, weight: .semibold, design: .monospaced))
                            .foregroundColor(.cyan)
                            .tracking(1.5)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(.ultraThinMaterial, in: Capsule())

                    Spacer()

                    Text("IN PROGRESS  /  PIN POSITION IS APPROXIMATE")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundColor(.cyan.opacity(0.6))
                        .tracking(1)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(.ultraThinMaterial, in: Capsule())

                    Spacer()

                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(.white)
                            .frame(width: 28, height: 28)
                            .background(.ultraThinMaterial, in: Circle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(18)
                Spacer()
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color.cyan.opacity(0.5), lineWidth: 1.5)
        )
        .shadow(color: .cyan.opacity(0.35), radius: 30)
        .padding(24)
    }
}
