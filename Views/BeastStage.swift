import CoreMotion
import SceneKit
import SwiftUI

/// Sân 3D: tim khối vuông đập theo BPM, mỗi nhịp đẩy một đợt sóng qua nền gạch, tứ linh chạy quanh và đáp đất đúng nhịp.
struct BeastStage: UIViewRepresentable {
    /// nil thì tim đứng yên và linh thú nghỉ.
    let bpm: Double?
    let maxHR: Int
    let scores: [Beast: Double]
    let looks: [Beast: Look]
    /// Giờ của con số đang hiện, để trời và đèn đổi theo.
    let hour: Double
    let strain: Double?
    /// Vừa phá kỷ lục thì cả đàn cùng nhảy.
    let celebrates: Bool
    let isPlaying: Bool
    /// Đổi số thì thả một trái cherry xuống sân.
    var treats = 0
    let onTap: (Beast) -> Void

    func makeCoordinator() -> StageScene { StageScene() }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.scene = context.coordinator.scene
        view.delegate = context.coordinator
        view.backgroundColor = .clear
        view.antialiasingMode = .multisampling2X
        view.preferredFramesPerSecond = 60
        context.coordinator.attach(to: view)
        return view
    }

    func updateUIView(_ view: SCNView, context: Context) {
        let stage = context.coordinator
        stage.onTap = onTap
        stage.update(bpm: bpm, color: bpm.map { Motion.zoneColor($0, maxHR: maxHR) } ?? Theme.muted, scores: scores)
        stage.dress(looks)
        stage.setSky(hour, strain: strain)
        stage.celebrate(celebrates)
        if isPlaying { stage.serve(treats) }
        // Cuộn khuất thì nghỉ hẳn. Khi Giảm chuyển động, sân vẫn phải nhận vuốt để xoay nên không nghỉ.
        let rests = !isPlaying && !UIAccessibility.isReduceMotionEnabled
        stage.scene.isPaused = rests
        stage.rest(rests)
        // iOS 27 vẫn vẽ một cảnh đã dừng, nên tháo cảnh ra khỏi khung.
        let shown = rests ? nil : stage.scene
        if view.scene !== shown { view.scene = shown }
        view.preferredFramesPerSecond = ProcessInfo.processInfo.isLowPowerModeEnabled ? 30 : 60
        if view.rendersContinuously != isPlaying {
            view.rendersContinuously = isPlaying
            view.isPlaying = isPlaying
            stage.setMotion(isPlaying)
        }
    }

    static func dismantleUIView(_ view: SCNView, coordinator: StageScene) {
        view.isPlaying = false
        coordinator.setMotion(false)
    }
}

final class StageScene: NSObject, SCNSceneRendererDelegate, UIGestureRecognizerDelegate {
    final class Runner {
        let beast: Beast
        let look: Look
        let aura = SCNNode()
        let node = SCNNode()  // vị trí và hướng chạy
        let tilt = SCNNode()  // chúi, ngẩng và lộn vòng
        var legs: [(node: SCNNode, phase: Double)] = []
        var wings: [(node: SCNNode, side: Float)] = []
        var vigor = 0.0
        var leapStart: TimeInterval?

        init(_ beast: Beast, _ look: Look) { (self.beast, self.look) = (beast, look) }
    }

    let scene = SCNScene()
    var onTap: (Beast) -> Void = { _ in }

    private let orbit = SCNNode()
    private let cameraNode = SCNNode()
    private let heart = SCNNode()
    private let heartMaterial = SCNMaterial()
    private let floor: SCNGeometry
    private let sun = SCNNode(), ambient = SCNNode()
    private let embers = SCNParticleSystem()
    private var shownHour: Double?
    private var isCelebrating = false
    private var treats: [Treat] = []
    private var served: Int?
    private var runners: [Runner] = []
    private let motion = CMMotionManager()
    private var isResting = false
    private weak var view: SCNView?

    // Đọc trên luồng vẽ, ghi trên luồng chính. Khóa giữ cho hai bên không chen nhau.
    private let lock = NSLock()
    private var bpm: Double?
    private var yaw = 0.35, yawSpeed = 0.0, lean = SIMD2<Double>(0, 0)
    private var zoomDistance: Float = 15.0

    private var last: TimeInterval?
    private var phase = 0.0, angle = 0.0, beats = 0
    private var ages = SIMD3<Float>(9, 9, 9)

    private static let radius = 4.3
    static let voxel = 0.12

    override init() {
        floor = Self.makeFloor()
        super.init()
        build()
        pose(time: 0)
    }

    // MARK: Dựng cảnh

    private func build() {
        cameraNode.camera = SCNCamera()
        cameraNode.camera?.fieldOfView = 36
        cameraNode.position = SCNVector3(0, 7.2, 15)
        cameraNode.look(at: SCNVector3(0, 1.5, 0))
        orbit.addChildNode(cameraNode)
        scene.rootNode.addChildNode(orbit)

        ambient.light = SCNLight()
        ambient.light?.type = .ambient
        ambient.light?.intensity = 420
        scene.rootNode.addChildNode(ambient)

        sun.light = SCNLight()
        sun.light?.type = .directional
        sun.light?.intensity = 900
        sun.light?.castsShadow = true
        sun.light?.shadowMapSize = CGSize(width: 1024, height: 1024)
        sun.light?.shadowColor = UIColor.black.withAlphaComponent(0.55)
        sun.light?.orthographicScale = 9
        sun.position = SCNVector3(5, 10, 7)
        sun.look(at: SCNVector3Zero)
        scene.rootNode.addChildNode(sun)

        // Đèn viền phía sau tạo khối 3D nổi bật khi linh thú bay lượn qua khung hình.
        let rim = SCNNode()
        rim.light = SCNLight()
        rim.light?.type = .directional
        rim.light?.intensity = 420
        rim.light?.color = UIColor(red: 0.78, green: 0.86, blue: 1.0, alpha: 1)
        rim.position = SCNVector3(-6, 6, -9)
        rim.look(at: SCNVector3(0, 2.2, 0))
        scene.rootNode.addChildNode(rim)

        let tiles = SCNNode(geometry: floor)
        tiles.position = SCNVector3(-0.48, 0, -0.48)  // viên gạch giữa nằm đúng dưới tim
        scene.rootNode.addChildNode(tiles)

        heartMaterial.lightingModel = .lambert
        let cells = PixelHeart.rows.enumerated().flatMap { y, row in
            row.enumerated().filter(\.element).flatMap { x, _ -> [(SIMD3<Int>, Character)] in
                // Giữa dày, mép mỏng, để tim phồng lên như thật.
                let depth = [0, 1, 1, 2, 2, 2, 2, 2, 1, 1, 0][x] - (y > 6 ? 1 : 0)
                return (-max(0, depth)...max(0, depth)).map { (SIMD3(x, 9 - y, $0), "B") }
            }
        }
        let shape = SCNNode(geometry: Self.mesh(cells) { _ in heartMaterial })
        shape.position = SCNVector3(-5.5, -5, -0.5)
        heart.addChildNode(shape)
        heart.position = SCNVector3(0, 2.7, 0)
        scene.rootNode.addChildNode(heart)

        embers.birthRate = 0
        embers.emitterShape = SCNBox(width: 11, height: 0.1, length: 11, chamferRadius: 0)
        embers.birthLocation = .volume
        embers.particleLifeSpan = 2.4
        embers.particleLifeSpanVariation = 1
        embers.emittingDirection = SCNVector3(0, 1, 0)
        embers.spreadingAngle = 14
        embers.particleVelocity = 1.5
        embers.particleVelocityVariation = 0.8
        embers.particleSize = 0.05
        embers.particleSizeVariation = 0.03
        embers.particleColor = UIColor(red: 1, green: 0.5, blue: 0.15, alpha: 1)
        embers.particleColorVariation = SCNVector4(0.06, 0.1, 0.1, 0)
        embers.particleImage = Self.square
        embers.blendMode = .additive
        embers.isLightingEnabled = false
        let ground = SCNNode()
        ground.addParticleSystem(embers)
        scene.rootNode.addChildNode(ground)

        if Season.isOn { addChristmas() }

        runners = Beast.allCases.map { Self.makeRunner($0, Look()) }
        for r in runners { scene.rootNode.addChildNode(r.node) }
    }

    /// Tuyết rơi trên sân, một cây thông có đèn và hai cây thông rừng.
    private func addChristmas() {
        let snow = SCNParticleSystem()
        snow.birthRate = 55
        snow.warmupDuration = 6
        snow.emitterShape = SCNBox(width: 18, height: 0.1, length: 18, chamferRadius: 0)
        snow.birthLocation = .volume
        snow.particleLifeSpan = 7
        snow.emittingDirection = SCNVector3(0, -1, 0)
        snow.spreadingAngle = 12
        snow.particleVelocity = 1.3
        snow.particleVelocityVariation = 0.5
        snow.particleSize = 0.05
        snow.particleSizeVariation = 0.03
        snow.particleColor = .white
        snow.particleImage = Self.square
        snow.isLightingEnabled = false
        let clouds = SCNNode()
        clouds.position = SCNVector3(0, 8.5, 0)
        clouds.addParticleSystem(snow)
        scene.rootNode.addChildNode(clouds)

        for (x, z, scale, isLit) in [(-4.4, -5.2, 0.34, true), (5.6, -4.2, 0.2, false), (-6.8, -1.6, 0.17, false)] as [(Float, Float, Float, Bool)] {
            let tree = Self.makeTree(isLit: isLit)
            tree.position = SCNVector3(x, 0, z)
            tree.scale = SCNVector3(scale, scale, scale)
            scene.rootNode.addChildNode(tree)
        }
    }

    private static func makeTree(isLit: Bool) -> SCNNode {
        var materials: [Character: SCNMaterial] = [:]
        func material(_ c: Character) -> SCNMaterial {
            if let made = materials[c] { return made }
            let made = SCNMaterial(), hex: UInt32 = ["T": 0x7A4A32, "G": 0x2F7D55, "S": 0xF4FAFF, "Y": 0xFFE45C, "0": 0xFFC52E, "1": 0xF2333F, "2": 0x4FB8F0][c] ?? 0xFFFFFF
            made.lightingModel = .lambert
            made.diffuse.contents = UIColor(Color(hex: hex))
            if "Y012".contains(c) { made.emission.contents = made.diffuse.contents }
            materials[c] = made
            return made
        }
        var cells: [(SIMD3<Int>, Character)] = [(SIMD3(0, 0, 0), "T"), (SIMD3(0, 1, 0), "T")]
        for (i, reach) in [4, 3, 2, 3, 2, 1, 2, 1, 0].enumerated() {
            for x in -reach...reach {
                for z in -reach...reach where abs(x) + abs(z) <= reach + reach / 2 {
                    let isEdge = abs(x) + abs(z) >= reach, mark = (x * 3 + z * 5 + i * 2 + 60) % 7
                    let c: Character = !isEdge ? "G" : isLit && mark < 3 ? ["0", "1", "2"][mark] : mark == 5 || (!isLit && mark == 3) ? "S" : "G"
                    cells.append((SIMD3(x, i + 2, z), c))
                }
            }
        }
        if isLit { cells += [(SIMD3(0, 11, 0), "Y"), (SIMD3(0, 12, 0), "Y"), (SIMD3(-1, 12, 0), "Y"), (SIMD3(1, 12, 0), "Y"), (SIMD3(0, 13, 0), "Y")] }
        let node = SCNNode(geometry: mesh(cells, material: material))
        for (i, c) in ["0", "1", "2"].enumerated() {
            guard let bulb = materials[Character(c)] else { continue }
            let blink = CABasicAnimation(keyPath: "emission.intensity")
            blink.fromValue = 1
            blink.toValue = 0.1
            blink.duration = 0.9
            blink.timeOffset = Double(i) * 0.6
            blink.autoreverses = true
            blink.repeatCount = .infinity
            bulb.addAnimation(SCNAnimation(caAnimation: blink), forKey: "blink")
        }
        return node
    }

    /// Hạt vuông, vì hạt mặc định của SceneKit là đốm tròn mờ.
    static let square = UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8)).image { c in
        UIColor.white.setFill()
        c.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
    }

    /// Đèn theo giờ; Strain từ 60 trở lên thì có tàn lửa bay lên từ sân.
    func setSky(_ hour: Double, strain: Double?) {
        embers.birthRate = strain.map { $0 >= 60 ? CGFloat($0 - 45) : 0 } ?? 0
        guard shownHour != hour else { return }
        shownHour = hour
        let sky = Sky.at(hour)
        sun.light?.intensity = sky.light
        sun.light?.color = UIColor(red: sky.sun.x, green: sky.sun.y, blue: sky.sun.z, alpha: 1)
        ambient.light?.intensity = sky.ambient
    }

    func celebrate(_ on: Bool) {
        defer { isCelebrating = on }
        guard on, !isCelebrating else { return }
        lock.withLock { for r in runners { r.leapStart = -1 } }
        runners.forEach(burst)
    }

    /// Dựng lại những con vừa đổi dạng hoặc đổi hào quang.
    func dress(_ looks: [Beast: Look]) {
        lock.withLock {
            for (i, old) in runners.enumerated() {
                let look = looks[old.beast] ?? Look()
                guard look != old.look else { continue }
                let new = Self.makeRunner(old.beast, look)
                new.vigor = old.vigor
                old.node.removeFromParentNode()
                scene.rootNode.addChildNode(new.node)
                runners[i] = new
            }
        }
    }

    /// Một con đứng riêng cho trang tiến hóa.
    fileprivate static func statue(_ beast: Beast, _ look: Look) -> SCNNode {
        let runner = makeRunner(beast, look)
        runner.aura.runAction(.repeatForever(.rotateBy(x: 0, y: 2 * .pi, z: 0, duration: 5)))
        for w in runner.wings {
            w.node.eulerAngles.x = -w.side * 0.1
            let up = SCNAction.rotateBy(x: CGFloat(-w.side) * 0.6, y: 0, z: 0, duration: 0.6)
            up.timingMode = .easeInEaseOut
            w.node.runAction(.repeatForever(.sequence([up, up.reversed()])))
        }
        return runner.node
    }

    static func makeRunner(_ beast: Beast, _ look: Look) -> Runner {
        let runner = Runner(beast, look)
        var materials: [Character: SCNMaterial] = [:]
        func material(_ c: Character) -> SCNMaterial {
            if let m = materials[c] { return m }
            let m = SCNMaterial()
            m.lightingModel = .lambert
            m.diffuse.contents = dark(beast.color(c))
            // Vàng của thần thú tự phát sáng.
            if c == "G", look.form == 3 {
                m.emission.contents = m.diffuse.contents
                m.emission.intensity = 0.45
            }
            materials[c] = m
            return m
        }
        let (rows, legs) = (beast.dressedRows(form: look.form), beast.legLength)
        var body: [(SIMD3<Int>, Character)] = []
        for (r, row) in rows.enumerated() {
            for (x, c) in row.enumerated() where c != "." {
                let y = rows.count - 1 - r + legs
                let half = beast == .turtle ? (c == "L" || c == "E" ? 2 : max(1, 4 - abs(x - 6) / 2)) : c == "G" ? 1 : c == "A" ? 3 : 2
                for z in -half...half {
                    if c == "E" { body.append((SIMD3(x, y, z), abs(z) == half ? "E" : beast == .turtle ? "L" : "B")) }
                    // Sừng và mào của rồng mọc thành cặp hai bên đầu.
                    else if beast == .dragon, c == "G", r == 0, z == 0 { continue }
                    else { body.append((SIMD3(x, y, z), c)) }
                }
            }
        }
        let model = SCNNode(geometry: mesh(body, material: material))

        for leg in beast.legs {
            for side in [-1, 1] {
                let cells = (0..<legs).flatMap { i in
                    [0, 1].flatMap { x in [0, 1].map { z in (SIMD3(x, -1 - i, z), Character(i == legs - 1 ? "G" : "D")) } }
                }
                let node = SCNNode(geometry: mesh(cells, material: material))
                node.position = SCNVector3(Float(leg.x), Float(legs), side > 0 ? 1 : -2)
                model.addChildNode(node)
                runner.legs.append((node, leg.phase + (side > 0 ? 0 : 0.12)))
            }
        }
        if beast.hasWings(form: look.form) {
            for side in [-1, 1] {
                let cells = (0..<6).flatMap { out in
                    (0..<(5 - out / 2)).map { x in (SIMD3(x, 0, side > 0 ? out : -1 - out), Character(out > 3 ? "G" : out > 1 ? "D" : "B")) }
                }
                let node = SCNNode(geometry: mesh(cells, material: material))
                node.position = SCNVector3(5, Float(legs + 3), side > 0 ? 3 : -2)
                model.addChildNode(node)
                runner.wings.append((node, Float(side)))
            }
        }
        model.position = SCNVector3(-8, -4, -0.5)
        runner.tilt.addChildNode(model)
        let size = voxel * [0.75, 1, 1.1, 1.25][look.form]
        runner.tilt.scale = SCNVector3(size, size, size)
        runner.tilt.position.y = Float(4 * size)
        runner.node.addChildNode(runner.tilt)
        if look.hasAura {
            let glow = SCNMaterial()
            glow.lightingModel = .constant
            glow.diffuse.contents = dark(beast.color("G"))
            let bit = SCNBox(width: size, height: size, length: size, chamferRadius: 0)
            bit.materials = [glow]
            for i in 0..<14 {
                let a = Double(i) * .pi / 7, node = SCNNode(geometry: bit)
                node.position = SCNVector3(Float(cos(a) * 10 * size), Float(Double([2, 6, 4, 9][i % 4]) * size), Float(sin(a) * 10 * size))
                node.castsShadow = false
                runner.aura.addChildNode(node)
            }
            runner.node.addChildNode(runner.aura)
        }
        // Dải hạt vuông mảnh bám đuôi khi linh thú bay lượn trong không gian 3D.
        let trail = SCNParticleSystem()
        trail.birthRate = (beast == .phoenix || beast == .dragon) ? 28 : 16
        trail.particleLifeSpan = 0.62
        trail.particleLifeSpanVariation = 0.18
        trail.particleSize = 0.055
        trail.particleSizeVariation = 0.02
        trail.particleColor = dark(beast.color(look.form >= 2 ? "G" : "B")).withAlphaComponent(0.75)
        trail.particleImage = square
        trail.blendMode = .additive
        trail.isLightingEnabled = false
        trail.isLocal = false
        trail.spreadingAngle = 12
        trail.particleVelocity = 0.15
        let tailAnchor = SCNNode()
        tailAnchor.position = SCNVector3(0, Float(4 * size), 0)
        tailAnchor.addParticleSystem(trail)
        runner.node.addChildNode(tailAnchor)
        runner.node.name = beast.rawValue
        return runner
    }

    static func dark(_ color: Color) -> UIColor {
        UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark))
    }

    /// Ghép các ô thành một lưới, bỏ những mặt bị ô bên cạnh che.
    static func mesh(_ cells: [(SIMD3<Int>, Character)], size: Float = 1, material: (Character) -> SCNMaterial) -> SCNGeometry {
        let taken = Set(cells.map(\.0))
        let faces: [(n: SIMD3<Int>, corners: [SIMD3<Float>])] = [
            (SIMD3(1, 0, 0), [SIMD3(1, 0, 0), SIMD3(1, 1, 0), SIMD3(1, 1, 1), SIMD3(1, 0, 1)]),
            (SIMD3(-1, 0, 0), [SIMD3(0, 0, 1), SIMD3(0, 1, 1), SIMD3(0, 1, 0), SIMD3(0, 0, 0)]),
            (SIMD3(0, 1, 0), [SIMD3(0, 1, 1), SIMD3(1, 1, 1), SIMD3(1, 1, 0), SIMD3(0, 1, 0)]),
            (SIMD3(0, -1, 0), [SIMD3(0, 0, 0), SIMD3(1, 0, 0), SIMD3(1, 0, 1), SIMD3(0, 0, 1)]),
            (SIMD3(0, 0, 1), [SIMD3(0, 0, 1), SIMD3(1, 0, 1), SIMD3(1, 1, 1), SIMD3(0, 1, 1)]),
            (SIMD3(0, 0, -1), [SIMD3(1, 0, 0), SIMD3(0, 0, 0), SIMD3(0, 1, 0), SIMD3(1, 1, 0)]),
        ]
        var points: [SCNVector3] = [], normals: [SCNVector3] = []
        var indices: [Character: [UInt32]] = [:]
        for (cell, c) in cells {
            for f in faces where size < 1 || !taken.contains(cell &+ f.n) {
                let base = UInt32(points.count)
                for k in f.corners {
                    let p = SIMD3<Float>(cell) + k * size
                    points.append(SCNVector3(p.x, p.y, p.z))
                    normals.append(SCNVector3(Float(f.n.x), Float(f.n.y), Float(f.n.z)))
                }
                indices[c, default: []] += [base, base + 1, base + 2, base, base + 2, base + 3]
            }
        }
        let kinds = indices.keys.sorted()
        let geometry = SCNGeometry(
            sources: [SCNGeometrySource(vertices: points), SCNGeometrySource(normals: normals)],
            elements: kinds.map { SCNGeometryElement(indices: indices[$0]!, primitiveType: .triangles) })
        geometry.materials = kinds.map(material)
        return geometry
    }

    /// Nền là một lưới duy nhất; card đồ họa tự nâng từng viên gạch theo sóng nên rất nhẹ.
    private static func makeFloor() -> SCNGeometry {
        let material = SCNMaterial()
        material.lightingModel = .lambert
        material.diffuse.contents = UIColor(Color(hex: Season.isOn ? 0xD3E2EE : 0x2B2A27))
        let reach = 8
        var cells: [(SIMD3<Int>, Character)] = []
        for x in -reach...reach {
            for z in -reach...reach where x * x + z * z <= 70 { cells.append((SIMD3(x, -1, z), "B")) }
        }
        let geometry = mesh(cells, size: 0.96) { _ in material }
        let modifiers: [SCNShaderModifierEntryPoint: String] = [
            .geometry: """
            #pragma arguments
            float3 ages;
            #pragma varyings
            float lift;
            #pragma body
            float r = length(floor(_geometry.position.xz + 0.001));
            float h = 0.0;
            for (int i = 0; i < 3; i++) {
                float d = r - ages[i] * 9.0;
                h += exp(-d * d * 0.7) * exp(-ages[i] * 1.5);
            }
            _geometry.position.y += h * 0.6;
            out.lift = h;
            """,
            .surface: """
            #pragma arguments
            float3 glow;
            #pragma varyings
            float lift;
            #pragma body
            _surface.emission.rgb += glow * in.lift * in.lift * 0.55;
            """,
        ]
        geometry.shaderModifiers = modifiers
        geometry.setValue(SCNVector3(9, 9, 9), forKey: "ages")
        geometry.setValue(SCNVector3(0, 0, 0), forKey: "glow")
        return geometry
    }

    // MARK: Điều khiển

    func attach(to view: SCNView) {
        self.view = view
        view.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped)))
        let pan = UIPanGestureRecognizer(target: self, action: #selector(panned))
        pan.delegate = self
        view.addGestureRecognizer(pan)
        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(pinched))
        view.addGestureRecognizer(pinch)
    }

    @objc private func pinched(_ g: UIPinchGestureRecognizer) {
        let scale = Float(g.scale)
        g.scale = 1.0
        lock.withLock {
            zoomDistance = max(9.5, min(20.5, zoomDistance / max(0.5, scale)))
        }
    }

    func update(bpm: Double?, color: Color, scores: [Beast: Double]) {
        let tint = Self.dark(color)
        lock.withLock {
            self.bpm = bpm
            for r in runners { r.vigor = (scores[r.beast] ?? 0) / 100 }
        }
        guard heartMaterial.diffuse.contents as? UIColor != tint else { return }
        heartMaterial.diffuse.contents = tint
        heartMaterial.emission.contents = tint
        heartMaterial.emission.intensity = 0.12
        var (r, g, b) = (CGFloat(0), CGFloat(0), CGFloat(0))
        tint.getRed(&r, green: &g, blue: &b, alpha: nil)
        floor.setValue(SCNVector3(Float(r), Float(g), Float(b)), forKey: "glow")
    }

    /// Nghiêng máy thì góc nhìn nghiêng theo.
    /// `updateAtTime` dời linh thú, cảnh đổi thì SceneKit lại vẽ khung kế tiếp: không chặn ở đây thì vòng này chạy mãi dù sân đã khuất.
    func rest(_ on: Bool) { lock.withLock { isResting = on } }

    func setMotion(_ on: Bool) {
        last = nil
        guard on, motion.isDeviceMotionAvailable else { return motion.stopDeviceMotionUpdates() }
        motion.deviceMotionUpdateInterval = 1 / 30
        motion.startDeviceMotionUpdates(to: .main) { [weak self] data, _ in
            guard let self, let g = data?.gravity else { return }
            lock.withLock { self.lean += (SIMD2(g.x, g.z) - self.lean) * 0.12 }
        }
    }

    /// Chỉ nhận vuốt ngang, để vuốt dọc vẫn cuộn trang.
    func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
        guard let pan = g as? UIPanGestureRecognizer else { return true }
        let v = pan.velocity(in: pan.view)
        return abs(v.x) > abs(v.y) * 1.3
    }

    @objc private func panned(_ g: UIPanGestureRecognizer) {
        let x = g.translation(in: g.view).x
        g.setTranslation(.zero, in: g.view)
        lock.withLock {
            yaw -= x * 0.008
            yawSpeed = g.state == .ended ? -g.velocity(in: g.view).x * 0.008 : 0
        }
    }

    @objc private func tapped(_ g: UITapGestureRecognizer) {
        guard let view, view.isPlaying else { return }
        // Lấy con gần ngón tay nhất, vì chúng nhỏ và đang chạy.
        let at = g.location(in: view)
        let near = runners.map { r -> (Runner, Double) in
            let p = view.projectPoint(r.node.presentation.worldPosition)
            return (r, hypot(Double(p.x) - at.x, Double(p.y) - 14 - at.y))
        }.min { $0.1 < $1.1 }
        guard let near, near.1 < 60 else { return }
        lock.withLock { near.0.leapStart = -1 }  // luồng vẽ sẽ ghi giờ bắt đầu
        burst(near.0)
        onTap(near.0.beast)
    }

    private func burst(_ runner: Runner) {
        var at = runner.node.presentation.position
        at.y += 0.8
        burst(at: at, color: Self.dark(runner.beast.body), count: 16, reach: 1)
    }

    private func burst(at position: SCNVector3, color: UIColor, count: Int, reach scale: Double) {
        let box = SCNBox(width: 0.16, height: 0.16, length: 0.16, chamferRadius: 0)
        box.firstMaterial?.lightingModel = .constant
        box.firstMaterial?.diffuse.contents = color
        for _ in 0..<count {
            let bit = SCNNode(geometry: box)
            bit.position = position
            scene.rootNode.addChildNode(bit)
            let a = Double.random(in: 0..<(2 * .pi)), reach = Double.random(in: 0.8...2) * scale
            let out = SCNAction.moveBy(x: cos(a) * reach, y: Double.random(in: 0.8...2.4) * scale, z: sin(a) * reach, duration: 0.7)
            out.timingMode = .easeOut
            bit.runAction(.sequence([
                .group([out, .rotateBy(x: 4, y: 5, z: 3, duration: 0.7), .sequence([.wait(duration: 0.35), .scale(to: 0, duration: 0.35)])]),
                .removeFromParentNode(),
            ]))
        }
    }

    // MARK: Cherry

    private struct Treat {
        let node: SCNNode, eater: Int, spot: SIMD2<Double>
        /// Chỗ đứng ăn và hướng nhìn, chốt lúc thả để con vật không xoay khi đang ăn.
        let stand: SIMD2<Double>, heading: Double
        /// Bốc thăm lúc thả: ăn dưới đất hay lơ lửng, cắn lúc nào, nhanh chậm, có lộn vòng ăn mừng không.
        let height = Bool.random() ? 0 : Double.random(in: 1.2...2.4)
        let pace = Double.random(in: 0.85...1.2)
        let bites: [Double] = (0..<Int.random(in: 1...3)).map { 1.75 + Double($0) * 0.35 }
        let flips = Bool.random()
        var start: TimeInterval?
        var taken = 0
        var leaves: Double { bites.last! + 0.25 }
        var length: Double { leaves + 0.9 }
    }
    /// Lúc một trái tự rụng tiếp theo.
    private var nextWindfall: TimeInterval?

    /// Trái cherry khối vuông còn lại sau 0, 1 và 2 miếng cắn; phía bị cắn quay về -x.
    private static let cherryShapes: [SCNGeometry] = (0...2).map { eaten in
        var cells: [(SIMD3<Int>, Character)] = []
        for x in -3...3 {
            for y in -3...3 {
                for z in -3...3 where x * x + y * y + z * z <= 12 {
                    let gone = eaten > 0 && (x + 4) * (x + 4) + (y - 1) * (y - 1) + z * z <= (eaten == 1 ? 11 : 27)
                    if !gone { cells.append((SIMD3(x, y, z), y == 2 && x == 1 && z > 0 ? "W" : "R")) }
                }
            }
        }
        for y in 4...7 { cells.append((SIMD3(y > 5 ? 1 : 0, y, 0), "S")) }
        for x in 2...4 { cells.append((SIMD3(x, 7, 0), "S")) }
        cells.append((SIMD3(3, 8, 0), "S"))
        return mesh(cells) { c in
            let m = SCNMaterial()
            m.lightingModel = .lambert
            m.diffuse.contents = c == "R" ? UIColor(red: 0.86, green: 0.13, blue: 0.22, alpha: 1) : c == "S" ? UIColor(red: 0.45, green: 0.62, blue: 0.3, alpha: 1) : .white
            return m
        }
    }

    /// Thả một trái ở phía trước sân; một con bất kỳ đang rảnh sẽ rời đội hình ra ăn.
    func serve(_ count: Int) {
        defer { served = count }
        guard let served, count != served else { return }
        lock.withLock { dropTreat() }
    }

    private func dropTreat() {
        guard let eater = runners.indices.filter({ i in !treats.contains { $0.eater == i } }).randomElement() else { return }
        let a = yaw + Double.random(in: -1...1), spot = SIMD2(sin(a), cos(a)) * Double.random(in: 2.3...3.4)
        let from = SIMD2(Double(runners[eater].node.position.x), Double(runners[eater].node.position.z)), way = spot - from
        let toward = way / max(0.01, hypot(way.x, way.y)), size = Double(runners[eater].tilt.scale.x)
        let node = SCNNode(geometry: Self.cherryShapes[0]), heading = atan2(-toward.y, toward.x)
        node.scale = SCNVector3(0.13, 0.13, 0.13)
        node.position = SCNVector3(Float(spot.x), 9, Float(spot.y))
        node.eulerAngles.y = Float(heading)
        scene.rootNode.addChildNode(node)
        treats.append(Treat(node: node, eater: eater, spot: spot, stand: spot - toward * (0.3 + 7 * size), heading: heading))
    }

    /// Trái rơi, nảy, bị cắn dần; con ăn được kéo khỏi quỹ đạo tới chỗ trái rồi trả về.
    private func feed(time: TimeInterval) {
        if time - (nextWindfall ?? time) > 0 { if treats.isEmpty { dropTreat() }; nextWindfall = nil }
        if nextWindfall == nil, time > 0 { nextWindfall = time + .random(in: 9...22) }
        for i in treats.indices.reversed() {
            let start = treats[i].start ?? time
            treats[i].start = start
            let treat = treats[i], t = (time - start) * treat.pace, r = runners[treat.eater]
            let floor = max(0, lift(at: hypot(treat.spot.x, treat.spot.y))) + treat.height, bounce = CherryFeast.linear(t, 0.65, 1.1)
            let drop = t < 0.65 ? 7.5 * (1 - pow(t / 0.65, 2)) : 1.1 * 4 * bounce * (1 - bounce)
            treat.node.position.y = Float(0.45 + floor + drop)

            let bites = treat.bites.filter { t >= $0 }.count
            if bites != treat.taken {
                treats[i].taken = bites
                burst(at: treat.node.position, color: UIColor(red: 0.9, green: 0.16, blue: 0.25, alpha: 1), count: 7, reach: 0.5)
                if bites < treat.bites.count { treat.node.geometry = Self.cherryShapes[bites] } else { treat.node.isHidden = true }
            }

            let pull = Float(CherryFeast.ease(t, 0.45, 1.5) * (1 - CherryFeast.ease(t, treat.leaves, treat.length)))
            let turn = CherryFeast.ease(t, 0.35, 0.95) * (1 - CherryFeast.ease(t, treat.leaves, treat.leaves + 0.6))
            let p = r.node.position
            r.node.position = SCNVector3(p.x + (Float(treat.stand.x) - p.x) * pull, p.y + (Float(floor) + 0.05 - p.y) * pull, p.z + (Float(treat.stand.y) - p.z) * pull)
            let off = (treat.heading - Double(r.node.eulerAngles.y)).remainder(dividingBy: 2 * .pi)
            r.node.eulerAngles.y += Float(off * turn)
            // Đứng ăn thì thân thẳng lại, mỗi miếng gật đầu một cái.
            let nod = treat.bites.reduce(0.0) { $0 + 0.3 * exp(-pow((t - $1) / 0.09, 2)) }
            r.tilt.eulerAngles.x *= 1 - pull
            r.tilt.eulerAngles.z = r.tilt.eulerAngles.z * (1 - pull) - Float(nod)

            if t >= treat.length {
                treat.node.removeFromParentNode()
                treats.remove(at: i)
                if treat.flips { r.leapStart = time }  // ăn xong lộn một vòng
            }
        }
    }

    // MARK: Mỗi khung hình

    func renderer(_ renderer: any SCNSceneRenderer, updateAtTime time: TimeInterval) {
        if lock.withLock({ isResting }) { return }
        let dt = last.map { min(0.1, max(0, time - $0)) } ?? 0
        last = time
        lock.withLock {
            ages += Float(dt)
            if let bpm {
                phase += dt * bpm / 60
                angle += dt * bpm / 60 * 0.3
                if phase >= 1 {
                    phase.formTruncatingRemainder(dividingBy: 1)
                    beats += 1
                    ages = SIMD3(0, ages.x, ages.y)
                    // Lần lượt từng con lộn vòng, bốn nhịp một lần.
                    if beats % 4 == 0 { runners[beats / 4 % runners.count].leapStart = time }
                }
            }
            yaw += yawSpeed * dt
            yawSpeed *= exp(-3 * dt)
            pose(time: time)
        }
    }

    private func pose(time: TimeInterval) {
        orbit.eulerAngles = SCNVector3(Float(max(-0.12, min(0.12, lean.y * 0.12 + 0.06))), Float(yaw + lean.x * 0.35), 0)
        let k = zoomDistance / 15.0
        cameraNode.position = SCNVector3(0, 7.2 * k, 15.0 * k)
        floor.setValue(SCNVector3(ages.x, ages.y, ages.z), forKey: "ages")

        let isRunning = bpm != nil
        let swell = Float(1 + (isRunning ? 0.2 * Motion.beat(phase) : 0)) * 0.27
        heart.scale = SCNVector3(swell, swell, swell)
        heart.eulerAngles.y = Float(yaw + 0.45 * sin(time * 0.6))  // luôn quay mặt về phía người xem
        heart.position.y = 2.7 + 0.12 * Float(sin(time * 1.3))

        // Đang ăn thì khỏi nhào lộn.
        for treat in treats { runners[treat.eater].leapStart = nil }
        for (i, r) in runners.enumerated() {
            let t = time
            let baseTheta = angle + Double(i) * .pi / 2
            // Quỹ đạo bay 3D dạng xoắn + lượn sóng: mỗi linh thú có tầng độ cao và nhịp lượn riêng.
            let radialWave: Double
            let targetY: Double
            let verticalVel: Double
            let bankAmount: Double
            let speedScale: Double

            switch r.beast {
            case .phoenix:
                speedScale = 1.15
                let a = baseTheta * speedScale
                radialWave = 4.35 + 0.85 * sin(t * 0.75 + 0.5)
                targetY = 3.15 + 1.05 * sin(t * 1.15 + 0.3) + 0.35 * r.vigor
                verticalVel = 1.05 * 1.15 * cos(t * 1.15 + 0.3)
                bankAmount = 0.32 + 0.14 * cos(t * 0.75 + 0.5)
                let x = radialWave * cos(a), z = radialWave * sin(a)
                applyFlight(r, time: t, x: x, y: targetY, z: z, theta: a, vy: verticalVel, bank: bankAmount, isRunning: isRunning, isAerial: true)
            case .dragon:
                speedScale = 1.0
                let a = baseTheta * speedScale
                radialWave = 4.55 + 0.95 * cos(t * 0.62 + 1.4)
                targetY = 2.65 + 1.25 * sin(t * 0.95 + 2.1) + 0.35 * r.vigor
                verticalVel = 1.25 * 0.95 * cos(t * 0.95 + 2.1)
                bankAmount = 0.34 - 0.14 * sin(t * 0.62 + 1.4)
                let x = radialWave * cos(a), z = radialWave * sin(a)
                applyFlight(r, time: t, x: x, y: targetY, z: z, theta: a, vy: verticalVel, bank: bankAmount, isRunning: isRunning, isAerial: true)
            case .qilin:
                speedScale = 0.92
                let a = baseTheta * speedScale
                radialWave = 3.9 + 0.55 * sin(t * 0.85 + 3.0)
                let bounce = isRunning ? (0.45 + 0.55 * r.vigor) * 4 * phase * (1 - phase) : 0.18 * (1 + sin(t * 1.8))
                targetY = 1.15 + 0.65 * sin(t * 1.1 + 1.0) + bounce
                verticalVel = 0.65 * 1.1 * cos(t * 1.1 + 1.0)
                bankAmount = 0.22
                let x = radialWave * cos(a), z = radialWave * sin(a)
                applyFlight(r, time: t, x: x, y: targetY, z: z, theta: a, vy: verticalVel, bank: bankAmount, isRunning: isRunning, isAerial: false)
            case .turtle:
                speedScale = 0.78
                let a = baseTheta * speedScale
                radialWave = 3.55 + 0.35 * cos(t * 0.55)
                let ground = lift(at: radialWave)
                targetY = max(ground + 0.55, 0.75 + 0.45 * sin(t * 0.85 + 4.2))
                verticalVel = 0.45 * 0.85 * cos(t * 0.85 + 4.2)
                bankAmount = 0.14
                let x = radialWave * cos(a), z = radialWave * sin(a)
                applyFlight(r, time: t, x: x, y: targetY, z: z, theta: a, vy: verticalVel, bank: bankAmount, isRunning: isRunning, isAerial: false)
            }
        }
        feed(time: time)
    }

    private func applyFlight(
        _ r: Runner, time: TimeInterval, x: Double, y: Double, z: Double,
        theta: Double, vy: Double, bank: Double, isRunning: Bool, isAerial: Bool
    ) {
        var height = y
        // Chúi mũi theo hướng bay lên/xuống tự nhiên
        var pitch = max(-0.42, min(0.42, vy * 0.24))
        var roll = isRunning ? bank : bank * 0.45
        let swing = isRunning ? (isAerial ? 0.32 : 0.72) : 0.12

        if let start = r.leapStart {
            if start < 0 { r.leapStart = time }
            let q = start < 0 ? 0 : (time - start) / 0.85
            if q >= 1 {
                r.leapStart = nil
            } else {
                height += 1.55 * 4 * q * (1 - q)
                pitch += 2 * .pi * q * q * (3 - 2 * q)
                roll += 0.35 * sin(.pi * q)
            }
        }
        r.node.position = SCNVector3(Float(x), Float(height), Float(z))
        r.node.eulerAngles.y = Float(-(theta + .pi / 2))
        r.tilt.eulerAngles = SCNVector3(Float(roll), 0, Float(pitch))
        r.aura.eulerAngles.y = Float(time * 1.45)
        for leg in r.legs { leg.node.eulerAngles.z = Float(swing * sin(2 * .pi * (phase + leg.phase))) }
        // Vỗ cánh mạnh hơn khi đang bay lên, dang rộng lướt gió khi đang hạ độ cao
        let climbBoost = vy > 0 ? 0.28 : -0.18
        let flapSpeed = isRunning ? (vy > 0 ? 4.5 : 2.5) : 1.5
        let flap = Float((0.68 + climbBoost) * cos(flapSpeed * .pi * (isRunning ? phase : time * 0.45))) + 0.18
        for w in r.wings { w.node.eulerAngles.x = -w.side * flap }
    }

    /// Cùng công thức với sóng trên nền, để linh thú không lún vào gạch.
    private func lift(at r: Double) -> Double {
        [ages.x, ages.y, ages.z].reduce(0) { sum, age in
            let d = r - Double(age) * 9
            return sum + exp(-d * d * 0.7) * exp(-Double(age) * 1.5)
        } * 0.6 - 0.04
    }
}

/// Một linh thú đứng xoay chậm; kéo ngang để xem quanh, vuốt dọc vẫn cuộn trang.
struct BeastStatue: UIViewRepresentable {
    let beast: Beast
    let look: Look
    let isPlaying: Bool

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var shown: (Beast, Look)?
        let turntable = SCNNode()

        func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            guard let v = (g as? UIPanGestureRecognizer)?.velocity(in: g.view) else { return true }
            return abs(v.x) > abs(v.y) * 1.3
        }
        @objc func panned(_ g: UIPanGestureRecognizer) {
            turntable.eulerAngles.y += Float(g.translation(in: g.view).x * 0.012)
            g.setTranslation(.zero, in: g.view)
        }
    }
    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.backgroundColor = .clear
        view.antialiasingMode = .multisampling2X
        let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.panned))
        pan.delegate = context.coordinator
        view.addGestureRecognizer(pan)
        return view
    }

    func updateUIView(_ view: SCNView, context: Context) {
        if context.coordinator.shown.map({ $0 != (beast, look) }) ?? true {
            context.coordinator.shown = (beast, look)
            let scene = SCNScene()
            let camera = SCNNode()
            camera.camera = SCNCamera()
            camera.camera?.fieldOfView = 32
            camera.position = SCNVector3(0, 2.1, 5.6)
            camera.look(at: SCNVector3(0, 0.85, 0))
            scene.rootNode.addChildNode(camera)
            for (type, intensity) in [(SCNLight.LightType.ambient, 450.0), (.directional, 850)] {
                let node = SCNNode()
                node.light = SCNLight()
                node.light?.type = type
                node.light?.intensity = intensity
                node.position = SCNVector3(3, 5, 4)
                node.look(at: SCNVector3Zero)
                scene.rootNode.addChildNode(node)
            }
            let statue = StageScene.statue(beast, look)
            statue.eulerAngles.y = -0.5
            statue.runAction(.repeatForever(.rotateBy(x: 0, y: 2 * .pi, z: 0, duration: 12)))
            let turntable = context.coordinator.turntable
            turntable.childNodes.forEach { $0.removeFromParentNode() }
            turntable.addChildNode(statue)
            scene.rootNode.addChildNode(turntable)
            view.scene = scene
            view.pointOfView = camera
        }
        view.scene?.isPaused = !isPlaying
        view.isPlaying = isPlaying
    }
}

/// Cảnh 3D linh thú bay lượn hình số 8 quanh màn hình (dùng cho màn hình chào hỏi khi mở app).
struct FlyingBeastHero: UIViewRepresentable {
    let beast: Beast
    let look: Look
    let hour: Double
    let isPlaying: Bool

    final class Coordinator: NSObject, SCNSceneRendererDelegate {
        let scene = SCNScene()
        var runner: StageScene.Runner?
        let cameraOrbit = SCNNode()
        private var startTime: TimeInterval?

        func setup(beast: Beast, look: Look, hour: Double) {
            scene.rootNode.childNodes.forEach { $0.removeFromParentNode() }
            let cam = SCNNode()
            cam.camera = SCNCamera()
            cam.camera?.fieldOfView = 38
            cam.position = SCNVector3(0, 1.8, 7.2)
            cam.look(at: SCNVector3(0, 0.8, 0))
            cameraOrbit.eulerAngles = SCNVector3Zero
            cameraOrbit.childNodes.forEach { $0.removeFromParentNode() }
            cameraOrbit.addChildNode(cam)
            scene.rootNode.addChildNode(cameraOrbit)

            let sky = Sky.at(hour)
            let ambient = SCNNode()
            ambient.light = SCNLight()
            ambient.light?.type = .ambient
            ambient.light?.intensity = max(480, sky.ambient)
            scene.rootNode.addChildNode(ambient)

            let key = SCNNode()
            key.light = SCNLight()
            key.light?.type = .directional
            key.light?.intensity = max(850, sky.light)
            key.light?.color = UIColor(red: sky.sun.x, green: sky.sun.y, blue: sky.sun.z, alpha: 1)
            key.position = SCNVector3(4, 7, 6)
            key.look(at: SCNVector3Zero)
            scene.rootNode.addChildNode(key)

            let rim = SCNNode()
            rim.light = SCNLight()
            rim.light?.type = .directional
            rim.light?.intensity = 460
            rim.light?.color = UIColor(red: 0.82, green: 0.9, blue: 1.0, alpha: 1)
            rim.position = SCNVector3(-5, 4, -6)
            rim.look(at: SCNVector3Zero)
            scene.rootNode.addChildNode(rim)

            let r = StageScene.makeRunner(beast, look)
            r.node.scale = SCNVector3(1.25, 1.25, 1.25)
            scene.rootNode.addChildNode(r.node)
            self.runner = r
            self.startTime = nil
            pose(t: 0)
        }

        func renderer(_ renderer: any SCNSceneRenderer, updateAtTime time: TimeInterval) {
            if startTime == nil { startTime = time }
            let t = time - (startTime ?? time)
            pose(t: t)
        }

        private func pose(t: TimeInterval) {
            guard let r = runner else { return }
            // Lượn hình số 8 mượt trong không gian 3D (Lissajous) + nghiêng cánh theo khúc cua.
            let omega = 1.45
            let x = 2.05 * sin(t * omega)
            let z = 1.35 * sin(t * omega * 2) * 0.65
            let y = 0.95 + 0.55 * cos(t * omega * 1.2)

            let vx = 2.05 * omega * cos(t * omega)
            let vz = 1.35 * 0.65 * omega * 2 * cos(t * omega * 2)
            let vy = -0.55 * omega * 1.2 * sin(t * omega * 1.2)

            let heading = atan2(-vz, vx)
            let pitch = max(-0.38, min(0.38, vy * 0.28))
            let bank = max(-0.42, min(0.42, -cos(t * omega * 2) * 0.36))

            r.node.position = SCNVector3(Float(x), Float(y), Float(z))
            r.node.eulerAngles.y = Float(heading)
            r.tilt.eulerAngles = SCNVector3(Float(bank), 0, Float(pitch))
            r.aura.eulerAngles.y = Float(t * 2.0)

            let flap = Float(0.75 * cos(t * 10.5)) + 0.15
            for w in r.wings { w.node.eulerAngles.x = -w.side * flap }
            for leg in r.legs { leg.node.eulerAngles.z = Float(0.45 * sin(t * 8.0 + leg.phase * .pi * 2)) }

            // Camera xoay nhẹ theo để tạo chiều sâu điện ảnh.
            cameraOrbit.eulerAngles.y = Float(0.18 * sin(t * 0.65))
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.scene = context.coordinator.scene
        view.delegate = context.coordinator
        view.backgroundColor = .clear
        view.antialiasingMode = .multisampling2X
        view.preferredFramesPerSecond = 60
        context.coordinator.setup(beast: beast, look: look, hour: hour)
        return view
    }

    func updateUIView(_ view: SCNView, context: Context) {
        view.rendersContinuously = isPlaying
        view.isPlaying = isPlaying
    }

    static func dismantleUIView(_ view: SCNView, coordinator: Coordinator) {
        view.isPlaying = false
    }
}
