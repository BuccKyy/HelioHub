import SceneKit
import SwiftUI

/// Vị trí đang chiếu trong buổi tập, dùng chung cho sa bàn, số trên màn hình và dải kéo.
@MainActor @Observable
final class SessionPlayer {
    var progress = 0.0
    var isPlaying = true
    /// nil: máy quay tự đổi giữa toàn cảnh và cận cảnh.
    var isClose: Bool?
    /// Tăng mỗi khi người dùng tự nhảy tới một chỗ, để cảnh 3D biết mà theo.
    private(set) var seeks = 0

    func seek(_ to: Double) {
        progress = min(1, max(0, to))
        seeks += 1
    }
}

/// Sa bàn 3D của một buổi tập. Vòng cột là nhịp tim thật; giữa vòng, linh thú chơi đúng môn đó.
/// Động tác chỉ minh họa môn tập (`Moves`), vòng không ghi từng động tác. Nhịp nhanh hay chậm theo nhịp tim.
/// Vòng quay để thời điểm đang chiếu luôn nằm trước mặt; vuốt ngang để xoay, tức là tua.
struct Diorama: UIViewRepresentable {
    let session: TrainingSession
    let maxHR: Int
    let looks: [Beast: Look]
    let showsBeasts: Bool
    let isActive: Bool
    /// Khung thấp trong danh sách thì đứng gần và không nhận vuốt.
    var isCompact = false
    let player: SessionPlayer

    func makeCoordinator() -> DioramaScene {
        DioramaScene(session: session, maxHR: Double(maxHR), looks: looks, showsBeasts: showsBeasts)
    }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView(), scene = context.coordinator
        view.delegate = scene
        view.backgroundColor = .clear
        view.antialiasingMode = .multisampling2X
        view.preferredFramesPerSecond = 30
        scene.frame(isCompact: isCompact)
        scene.onProgress = { [player] in player.progress = $0 }
        scene.onSeek = { [player] in player.seek($0) }
        if !isCompact {
            let pan = UIPanGestureRecognizer(target: scene, action: #selector(DioramaScene.panned))
            pan.delegate = scene
            view.addGestureRecognizer(pan)
        }
        return view
    }

    func updateUIView(_ view: SCNView, context: Context) {
        let scene = context.coordinator
        scene.sync(progress: player.progress, seeks: player.seeks, isPlaying: player.isPlaying, isClose: player.isClose)
        // iOS 27 vẫn vẽ một cảnh đã dừng, nên khuất màn hình thì tháo hẳn cảnh ra.
        let shown = isActive ? scene.scene : nil
        if view.scene !== shown { view.scene = shown }
        let moves = isActive && !UIAccessibility.isReduceMotionEnabled
        if view.rendersContinuously != moves {
            scene.wake()
            view.rendersContinuously = moves
            view.isPlaying = moves
        }
    }

    static func dismantleUIView(_ view: SCNView, coordinator: DioramaScene) {
        view.isPlaying = false
        view.scene = nil
    }
}

final class DioramaScene: NSObject, SCNSceneRendererDelegate, UIGestureRecognizerDelegate {
    static let columns = 84
    static let seconds = 42.0
    private static let radius = 4.7, tallest = 2.9
    /// Góc của một cột; chừa một khe làm vạch xuất phát.
    private static let step = 2 * Double.pi / Double(columns + 4)
    /// Rồng luôn chạy ở mép gần người xem, lệch phải một chút để không che sân giữa.
    private static let front = Double.pi / 2 - 0.82

    let scene = SCNScene()
    var onProgress: @MainActor (Double) -> Void = { _ in }
    var onSeek: @MainActor (Double) -> Void = { _ in }

    private let bars: [Double?]
    private let peakIndex: Int?
    private let heights: [Double]
    private let maxHR: Double

    private let turntable = SCNNode(), stage = SCNNode(), camera = SCNNode(), orbit = SCNNode()
    private var pillars: [SCNNode] = []
    private var lit: [[SCNMaterial]] = []
    private var litCount = -1, isGrown = false
    private var scout: StageScene.Runner?
    private let marker = SCNNode()
    private let fire = SCNParticleSystem()

    // Các mảnh cử động của từng môn.
    private let arena: Arena
    private var lead: AthleteRig?, mate: AthleteRig?
    private let ball = SCNNode(), bar = SCNNode(), belt = SCNNode(), hoop = SCNNode(), net = SCNNode(), floats = SCNNode(), puffNode = SCNNode()
    private var wheels: [SCNNode] = [], cranks: [SCNNode] = [], waves: [SCNNode] = [], ropes: [SCNNode] = []
    private let puffs = SCNParticleSystem()
    private var lastBall = Point.zero, focus = Point.zero
    private static let floor = 0.3

    // Đọc trên luồng vẽ, ghi trên luồng chính.
    private let lock = NSLock()
    private var progress = 0.0, seeks = 0, isPlaying = true
    private var shown = 0.0
    private var last: TimeInterval?, born: TimeInterval?, reported: TimeInterval = 0
    private var phase = 0.0, clock = 0.0
    private var grabbed = 0.0
    private var wide: (eye: Point, look: Point, fov: Double) = ([0, 7.6, 13.6], [0, 1.6, 0.2], 43)
    private var isClose: Bool?, close = 0.0

    init(session: TrainingSession, maxHR: Double, looks: [Beast: Look], showsBeasts: Bool) {
        let ring = HeartRing(session, count: Self.columns)
        (bars, peakIndex) = (ring.bars, ring.peakIndex)
        (self.maxHR, arena) = (maxHR, Arena(session.entry.kind))
        heights = ring.bars.map { $0.map { HeartRing.height($0, maxHR: maxHR) * Self.tallest } ?? 0.05 }
        super.init()
        buildLights(hour: session.entry.start)
        buildRing()
        if showsBeasts {
            let dragon = makeBeast(.dragon, looks)
            scene.rootNode.addChildNode(dragon.node)
            scout = dragon
            addFire(to: dragon)
        } else {
            marker.addChildNode(box([0.4, 0.4, 0.4], Self.white))
            marker.childNodes[0].eulerAngles = SCNVector3(Float.pi / 4, 0, Float.pi / 4)
            scene.rootNode.addChildNode(marker)
        }
        buildStage(looks: looks, showsBeasts: showsBeasts)
        pose(time: 0)
    }

    // MARK: Dựng cảnh

    private static let white = UIColor(white: 0.93, alpha: 1), gray = UIColor(white: 0.34, alpha: 1)
    private static let red = UIColor(red: 0.85, green: 0.3, blue: 0.16, alpha: 1)

    private static func matte(_ color: UIColor, glow: CGFloat = 0) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .lambert
        m.diffuse.contents = color
        if glow > 0 {
            m.emission.contents = color
            m.emission.intensity = glow
        }
        return m
    }

    private func box(_ size: SIMD3<Double>, _ color: UIColor, at p: SIMD3<Double> = .zero) -> SCNNode {
        let shape = SCNBox(width: size.x, height: size.y, length: size.z, chamferRadius: 0)
        shape.materials = [Self.matte(color)]
        let node = SCNNode(geometry: shape)
        node.position = SCNVector3(p.x, p.y, p.z)
        return node
    }

    private func buildLights(hour date: Date) {
        camera.camera = SCNCamera()
        camera.camera?.projectionDirection = .horizontal
        orbit.addChildNode(camera)
        scene.rootNode.addChildNode(orbit)

        let hour = date.timeIntervalSince(Calendar.current.startOfDay(for: date)) / 3600, sky = Sky.at(hour)
        let ambient = SCNNode(), sun = SCNNode()
        ambient.light = SCNLight()
        ambient.light?.type = .ambient
        ambient.light?.intensity = max(380, sky.ambient)
        sun.light = SCNLight()
        sun.light?.type = .directional
        sun.light?.intensity = max(700, sky.light)
        sun.light?.color = UIColor(red: sky.sun.x, green: sky.sun.y, blue: sky.sun.z, alpha: 1)
        sun.light?.castsShadow = true
        sun.light?.shadowMapSize = CGSize(width: 1024, height: 1024)
        sun.light?.shadowColor = UIColor.black.withAlphaComponent(0.5)
        sun.light?.orthographicScale = 10
        sun.position = SCNVector3(5, 11, 7)
        sun.look(at: SCNVector3Zero)
        scene.rootNode.addChildNode(ambient)
        scene.rootNode.addChildNode(sun)
        scene.rootNode.addChildNode(turntable)
    }

    private func buildRing() {
        // Cột đã qua sáng, cột chưa tới tối: nhìn là biết đang ở đâu trong buổi.
        let colors = [0.5, 0.7, 0.9].map { StageScene.dark(Motion.zoneColor($0 * maxHR, maxHR: Int(maxHR))) }
        lit = colors.map { color in
            var (r, g, b) = (CGFloat(0), CGFloat(0), CGFloat(0))
            color.getRed(&r, green: &g, blue: &b, alpha: nil)
            return [Self.matte(UIColor(red: r * 0.55, green: g * 0.55, blue: b * 0.55, alpha: 1)), Self.matte(color, glow: 0.22)]
        }
        let width = 2 * .pi * (Self.radius + 0.5) / Double(Self.columns + 4) * 0.84
        for i in 0..<Self.columns {
            let a = Double(i + 2) * Self.step
            let shape = SCNBox(width: width, height: 1, length: 1, chamferRadius: 0)
            shape.materials = [bars[i] == nil ? Self.matte(Self.gray) : lit[band(i)][0]]
            let node = SCNNode(geometry: shape)
            node.position = SCNVector3(cos(a) * Self.radius, 0, sin(a) * Self.radius)
            node.eulerAngles.y = Float(-a + .pi / 2)
            turntable.addChildNode(node)
            pillars.append(node)
        }
        if let peakIndex {
            let flag = SCNNode(), a = Double(peakIndex + 2) * Self.step
            flag.addChildNode(box([0.07, 1.1, 0.07], Self.white, at: [0, 0.55, 0]))
            flag.addChildNode(box([0.5, 0.32, 0.05], Self.red, at: [0.28, 0.92, 0]))
            flag.position = SCNVector3(cos(a) * (Self.radius + 0.3), heights[peakIndex], sin(a) * (Self.radius + 0.3))
            flag.eulerAngles.y = Float(-a + .pi / 2)
            turntable.addChildNode(flag)
        }
    }

    private func band(_ i: Int) -> Int {
        let share = (bars[i] ?? 0) / maxHR
        return share >= 0.8 ? 2 : share >= 0.6 ? 1 : 0
    }

    /// Bỏ đuôi hạt và hào quang: trên sa bàn nhỏ chúng che mất động tác.
    private func makeBeast(_ beast: Beast, _ looks: [Beast: Look]) -> StageScene.Runner {
        let runner = StageScene.makeRunner(beast, looks[beast] ?? Look())
        runner.node.enumerateChildNodes { node, _ in node.removeAllParticleSystems() }
        runner.aura.isHidden = true
        // Nhỏ hơn vận động viên, chạy bên mép phải để không che sân.
        runner.node.simdScale *= 0.75
        return runner
    }

    private func addFire(to runner: StageScene.Runner) {
        fire.birthRate = 0
        fire.particleLifeSpan = 0.5
        fire.particleLifeSpanVariation = 0.2
        fire.emittingDirection = SCNVector3(1, 0.1, 0)
        fire.spreadingAngle = 14
        fire.particleVelocity = 2.2
        fire.particleVelocityVariation = 0.8
        fire.acceleration = SCNVector3(0, 1.6, 0)
        fire.particleSize = 0.08
        fire.particleSizeVariation = 0.04
        fire.particleColor = UIColor(red: 1, green: 0.45, blue: 0.1, alpha: 1)
        fire.particleColorVariation = SCNVector4(0.09, 0.1, 0.2, 0)
        fire.particleImage = StageScene.square
        fire.blendMode = .additive
        fire.isLightingEnabled = false
        let scale = StageScene.voxel * [0.75, 1, 1.1, 1.25][runner.look.form], mouth = SCNNode()
        mouth.position = SCNVector3(8 * scale, 6 * scale, 0)
        mouth.addParticleSystem(fire)
        runner.node.addChildNode(mouth)
    }

    // MARK: Sân của từng môn

    private func add(_ size: SIMD3<Double>, _ color: UIColor, at p: SIMD3<Double> = .zero, to parent: SCNNode? = nil) {
        (parent ?? stage).addChildNode(box(size, color, at: p))
    }

    private func buildStage(looks: [Beast: Look], showsBeasts: Bool) {
        scene.rootNode.addChildNode(stage)
        stage.position.y = Float(Self.floor)
        let ground: UIColor, pair: (Beast, Beast), kit: AthleteRig.Kit
        let navy = UIColor(red: 0.16, green: 0.2, blue: 0.34, alpha: 1), black = UIColor(white: 0.12, alpha: 1), orange = UIColor(red: 0.95, green: 0.5, blue: 0.16, alpha: 1)
        switch arena {
        case .court: (ground, pair, kit) = (UIColor(red: 0.66, green: 0.44, blue: 0.26, alpha: 1), (.qilin, .phoenix), .init(shirt: Self.red, shorts: Self.red, shoes: black))
        case .goal: (ground, pair, kit) = (UIColor(red: 0.25, green: 0.5, blue: 0.27, alpha: 1), (.qilin, .turtle), .init(shirt: Self.red, shorts: navy, shoes: black))
        case .rally: (ground, pair, kit) = (UIColor(red: 0.18, green: 0.46, blue: 0.4, alpha: 1), (.qilin, .phoenix), .init(shirt: Self.red, shorts: navy, shoes: orange))
        case .road, .bike: (ground, pair, kit) = (UIColor(red: 0.3, green: 0.46, blue: 0.3, alpha: 1), (.qilin, .phoenix), .init(shirt: Self.red, shorts: black, shoes: orange))
        case .pool: (ground, pair, kit) = (UIColor(red: 0.16, green: 0.42, blue: 0.62, alpha: 1), (.turtle, .qilin), .init(shirt: navy, shorts: Self.red, shoes: navy, isBare: true))
        case .gym: (ground, pair, kit) = (UIColor(white: 0.25, alpha: 1), (.qilin, .turtle), .init(shirt: Self.red, shorts: black, shoes: orange))
        case .bag: (ground, pair, kit) = (UIColor(red: 0.4, green: 0.18, blue: 0.18, alpha: 1), (.qilin, .turtle), .init(shirt: navy, shorts: Self.red, shoes: black, gloves: Self.red, isBare: true))
        case .circuit, .rope, .mat: (ground, pair, kit) = (UIColor(red: 0.34, green: 0.33, blue: 0.5, alpha: 1), (.qilin, .phoenix), .init(shirt: Self.red, shorts: navy, shoes: orange))
        }
        // Sàn tròn ghép từ thanh vuông, cùng chất khối với linh thú.
        var (h, s, b) = (CGFloat(0), CGFloat(0), CGFloat(0))
        ground.getHue(&h, saturation: &s, brightness: &b, alpha: nil)
        for k in -14...14 {
            let z = Double(k) * 0.27, half = sqrt(max(0, 3.95 * 3.95 - z * z))
            let tone = UIColor(hue: h, saturation: s, brightness: b * [1, 0.93, 0.97][(k + 15) % 3], alpha: 1)
            add([(half * 2 / 0.27).rounded() * 0.27, Self.floor, 0.27], tone, at: [0, -Self.floor / 2, z])
        }
        if showsBeasts {
            let other = AthleteRig.Kit(shirt: UIColor(red: 0.9, green: 0.88, blue: 0.82, alpha: 1), shorts: kit.isBare ? navy : UIColor(white: 0.8, alpha: 1), shoes: kit.shoes, gloves: kit.gloves, isBare: kit.isBare)
            lead = AthleteRig(pair.0, looks[pair.0] ?? Look(), kit: kit)
            mate = AthleteRig(pair.1, looks[pair.1] ?? Look(), kit: other)
            for r in [lead, mate].compactMap({ $0 }) { stage.addChildNode(r.node) }
        }
        switch arena {
        case .court: buildCourt()
        case .goal: buildGoal()
        case .rally(let hasRacket): buildNet(hasRacket: hasRacket)
        case .road: buildRoad()
        case .bike: buildRoad(); buildBikes()
        case .pool: buildPool()
        case .gym: buildGym()
        case .rope: buildRopes()
        case .mat, .circuit: buildMats()
        case .bag: buildBag()
        }
        puffs.birthRate = 0
        puffs.particleLifeSpan = 0.5
        puffs.particleLifeSpanVariation = 0.2
        puffs.spreadingAngle = 65
        puffs.emittingDirection = SCNVector3(0, 1, 0)
        puffs.particleVelocity = arena == .pool ? 2.2 : 0.9
        puffs.particleVelocityVariation = 0.6
        puffs.acceleration = SCNVector3(0, arena == .pool ? -6 : -1, 0)
        puffs.particleSize = arena == .pool ? 0.06 : 0.05
        puffs.particleColor = arena == .pool ? UIColor(red: 0.85, green: 0.95, blue: 1, alpha: 1) : UIColor(white: 0.85, alpha: 0.7)
        puffs.particleImage = StageScene.square
        puffs.isLightingEnabled = false
        puffs.isLocal = false
        puffNode.addParticleSystem(puffs)
        stage.addChildNode(puffNode)
    }

    private func buildCourt() {
        let rim = Moves.rim
        // Vạch sân: khu vực hình thang, vòng ném phạt và vạch ba điểm.
        for z in [-0.95, 0.95] { add([2.4, 0.02, 0.05], Self.white, at: [2.1, 0.01, z]) }
        add([0.05, 0.02, 1.9], Self.white, at: [0.9, 0.01, 0])
        for i in 0..<22 {
            let a = .pi / 2 + .pi * (Double(i) + 0.5) / 22
            add([0.16, 0.02, 0.05], Self.white, at: [0.9 + 0.75 * cos(a), 0.012, 0.75 * sin(a)])
            stage.childNodes.last?.eulerAngles.y = Float(-a + .pi / 2)
            add([0.4, 0.02, 0.05], Self.white, at: [2.3 + 3.1 * cos(a), 0.012, 3.1 * sin(a)])
            stage.childNodes.last?.eulerAngles.y = Float(-a + .pi / 2)
        }
        add([0.24, 4.1, 0.24], Self.gray, at: [3.5, 2.05, 0])
        add([0.5, 1.6, 0.4], navyPad, at: [3.42, 0.8, 0])
        add([0.75, 0.16, 0.16], Self.gray, at: [3.15, 3.95, 0])
        add([0.08, 1.45, 2.3], Self.white, at: [2.84, 3.95, 0], to: hoop)
        for (size, y, z) in [
            (SIMD3(0.03, 0.07, 0.8), 3.6, 0.0), (SIMD3(0.03, 0.07, 0.8), 4.15, 0), (SIMD3(0.03, 0.6, 0.07), 3.88, -0.4), (SIMD3(0.03, 0.6, 0.07), 3.88, 0.4),
        ] { add(size, Self.red, at: [2.785, y, z], to: hoop) }
        for i in 0..<16 {
            let a = Double(i) * .pi / 8
            add([0.12, 0.07, 0.12], Self.red, at: rim + [cos(a) * 0.38, 0, sin(a) * 0.38], to: hoop)
        }
        add([0.16, 0.1, 0.3], Self.red, at: [2.72, 3.33, 0], to: hoop)
        // Lưới đan chéo, thắt dần xuống; cả cụm co giãn khi bóng lọt qua.
        for i in 0..<12 {
            for k in 0..<5 {
                let a = (Double(i) + (k.isMultiple(of: 2) ? 0 : 0.5)) * .pi / 6, r = 0.37 - 0.036 * Double(k)
                add([0.035, 0.12, 0.035], Self.white, at: [cos(a) * r, -0.09 - 0.11 * Double(k), sin(a) * r], to: net)
            }
        }
        net.simdPosition = SIMD3<Float>(rim)
        hoop.addChildNode(net)
        stage.addChildNode(hoop)
        buildBall(size: 0.24, skin: UIColor(red: 0.92, green: 0.5, blue: 0.18, alpha: 1), seam: UIColor(red: 0.35, green: 0.16, blue: 0.08, alpha: 1))
    }
    private var navyPad: UIColor { UIColor(red: 0.16, green: 0.24, blue: 0.44, alpha: 1) }

    /// Bóng tròn ghép từ khối, có rãnh.
    private func buildBall(size: Double, skin: UIColor, seam: UIColor) {
        let u = size / 2.6
        for x in -2...2 {
            for y in -2...2 {
                for z in -2...2 where (4...6).contains(x * x + y * y + z * z) {
                    add([u, u, u], x == 0 || y == 0 ? seam : skin, at: SIMD3(Double(x), Double(y), Double(z)) * u, to: ball)
                }
            }
        }
        stage.addChildNode(ball)
    }

    private func buildGoal() {
        for i in 0..<16 {
            let a = Double(i) * .pi / 8 + .pi / 16
            add([0.32, 0.02, 0.05], Self.white, at: [-0.6 + 0.85 * cos(a), 0.01, 0.85 * sin(a)])
            stage.childNodes.last?.eulerAngles.y = Float(-a + .pi / 2)
        }
        add([0.05, 0.02, 5.2], Self.white, at: [2.7, 0.01, 0])
        for z in [-1.7, 1.7] { add([0.12, 2.3, 0.12], Self.white, at: [2.75, 1.15, z]) }
        add([0.12, 0.12, 3.52], Self.white, at: [2.75, 2.3, 0])
        for k in -6...6 { add([0.03, 2.25, 0.03], UIColor(white: 0.75, alpha: 1), at: [0, 1.12, Double(k) * 0.28], to: net) }
        for k in 0..<8 { add([0.03, 0.03, 3.4], UIColor(white: 0.75, alpha: 1), at: [0, 0.14 + 0.3 * Double(k), 0], to: net) }
        for z in [-1.7, 1.7] { for k in 0..<3 { add([0.55, 0.03, 0.03], UIColor(white: 0.75, alpha: 1), at: [3.02, 0.6 + 0.8 * Double(k), z]) } }
        net.position.x = 3.32
        stage.addChildNode(net)
        buildBall(size: 0.22, skin: Self.white, seam: UIColor(white: 0.16, alpha: 1))
    }

    private func buildNet(hasRacket: Bool) {
        let top = hasRacket ? 1.55 : 2.25
        for (x, w, d) in [(-3.0, 0.05, 4.4), (3.0, 0.05, 4.4)] { add([w, 0.02, d], Self.white, at: [x, 0.01, 0]) }
        for z in [-1.75, 1.75] { add([6.0, 0.02, 0.05], Self.white, at: [0, 0.01, z]) }
        for x in [-1.2, 1.2] { add([0.05, 0.02, 3.5], Self.white, at: [x, 0.01, 0]) }
        for z in [-1.95, 1.95] { add([0.12, top + 0.05, 0.12], Self.gray, at: [0, top / 2, z]) }
        add([0.05, 0.09, 3.8], Self.white, at: [0, top, 0])
        for k in 1..<6 { add([0.02, 0.02, 3.8], UIColor(white: 0.7, alpha: 1), at: [0, top - 0.13 * Double(k), 0]) }
        for k in -13...13 { add([0.02, 0.66, 0.02], UIColor(white: 0.7, alpha: 1), at: [0, top - 0.33, Double(k) * 0.14]) }
        guard hasRacket else { return buildBall(size: 0.23, skin: UIColor(red: 0.96, green: 0.82, blue: 0.3, alpha: 1), seam: Self.white) }
        // Quả cầu: đầu bấc tròn, lông xòe ra phía sau (−x trong hệ của cầu).
        add([0.12, 0.12, 0.12], UIColor(red: 0.85, green: 0.3, blue: 0.2, alpha: 1), at: [0.05, 0, 0], to: ball)
        for i in 0..<8 {
            let a = Double(i) * .pi / 4
            for k in 0..<3 {
                let r = 0.05 + 0.035 * Double(k)
                add([0.08, 0.04, 0.04], Self.white, at: [-0.04 - 0.07 * Double(k), r * cos(a), r * sin(a)], to: ball)
            }
        }
        ball.scale = SCNVector3(1.35, 1.35, 1.35)
        stage.addChildNode(ball)
        for r in [lead, mate].compactMap({ $0 }) {
            add([0.05, 0.42, 0.05], UIColor(white: 0.16, alpha: 1), at: [0, 0.2, 0], to: r.racket)
            for i in 0..<14 {
                let a = Double(i) * .pi / 7
                add([0.07, 0.07, 0.04], Self.red, at: [0.0, 0.66 + 0.26 * sin(a), 0.2 * cos(a)], to: r.racket)
            }
            for k in -2...2 {
                add([0.012, 0.48, 0.012], Self.white, at: [0, 0.66, Double(k) * 0.07], to: r.racket)
                add([0.012, 0.012, 0.38], Self.white, at: [0, 0.66 + Double(k) * 0.09, 0], to: r.racket)
            }
        }
    }

    /// Đường chạy cuốn về phía sau; cây và cột mốc trôi theo quãng đường.
    private func buildRoad() {
        let isRoad = arena == .bike, half = 3.45
        add([half * 2, 0.04, 2.5], isRoad ? UIColor(white: 0.3, alpha: 1) : UIColor(red: 0.68, green: 0.3, blue: 0.22, alpha: 1), at: [0, 0.01, 0.2])
        for z in [-1.02, 1.42] { add([half * 2, 0.02, 0.06], Self.white, at: [0, 0.04, z]) }
        for i in 0..<8 { add([0.5, 0.02, 0.07], Self.white, at: [Double(i) * 0.9, 0.04, 0.2], to: belt) }
        for i in 0..<4 {
            let tree = SCNNode(), leaf = UIColor(red: 0.2, green: 0.42 + 0.04 * Double(i % 3), blue: 0.26, alpha: 1)
            add([0.2, 0.8, 0.2], UIColor(red: 0.42, green: 0.28, blue: 0.18, alpha: 1), at: [0, 0.4, 0], to: tree)
            for k in 0..<4 {
                let w = 1.15 - 0.27 * Double(k)
                add([w, 0.4, w], leaf, at: [0, 0.95 + 0.4 * Double(k), 0], to: tree)
            }
            if i == 2 {
                // Cột mốc bên đường.
                add([0.14, 0.8, 0.4], Self.white, at: [0.75, 0.4, 0.5], to: tree)
                add([0.15, 0.2, 0.41], Self.red, at: [0.75, 0.72, 0.5], to: tree)
            }
            tree.position = SCNVector3(Double(i) * 1.8, 0, -1.95)
            belt.addChildNode(tree)
        }
        for i in 0..<6 {
            let bush = SCNNode()
            add([0.36, 0.2, 0.28], UIColor(red: 0.26, green: 0.5, blue: 0.24, alpha: 1), at: [0, 0.1, 0], to: bush)
            add([0.1, 0.1, 0.1], i.isMultiple(of: 2) ? UIColor(red: 0.95, green: 0.76, blue: 0.3, alpha: 1) : Self.red, at: [0.08, 0.24, 0.05], to: bush)
            bush.position = SCNVector3(Double(i) * 1.2 + 0.3, 0, i.isMultiple(of: 2) ? 1.75 : 2.05)
            belt.addChildNode(bush)
        }
        stage.addChildNode(belt)
    }

    private func buildBikes() {
        for (i, color) in [Self.red, UIColor(red: 0.2, green: 0.46, blue: 0.72, alpha: 1)].enumerated() {
            let bike = SCNNode(), dark = UIColor(white: 0.12, alpha: 1)
            func tube(_ a: Point, _ b: Point, _ w: Double = 0.075, _ c: UIColor? = nil, to parent: SCNNode? = nil) {
                let n = box([w, simd_length(b - a), w], c ?? color)
                n.simdPosition = SIMD3<Float>((a + b) / 2)
                n.simdOrientation = simd_quatf(from: [0, 1, 0], to: simd_normalize(SIMD3<Float>(b - a)))
                (parent ?? bike).addChildNode(n)
            }
            let rear = Point(-0.72, 0.46, 0), front = Point(0.92, 0.46, 0), crank = Moves.crank, seat = Moves.saddle - Point(0, 0.12, 0), stem = Point(0.6, 1.2, 0)
            for (a, b) in [(crank, seat), (crank, stem), (seat, stem), (rear, crank), (rear, seat)] { tube(a, b) }
            tube(stem, front); tube(stem, Point(0.6, 1.4, 0), 0.06, dark)
            tube(Point(0.6, 1.4, -0.32), Point(0.6, 1.4, 0.32), 0.06, dark)
            add([0.4, 0.08, 0.17], dark, at: Moves.saddle - Point(0, 0.06, 0), to: bike)
            for hub in [rear, front] {
                let wheel = SCNNode()
                for k in 0..<20 {
                    let a = Double(k) * .pi / 10
                    let tire = box([0.09, 0.16, 0.08], dark, at: [cos(a) * 0.42, sin(a) * 0.42, 0])
                    tire.eulerAngles.z = Float(a)
                    wheel.addChildNode(tire)
                }
                for k in 0..<4 {
                    let spoke = box([0.8, 0.018, 0.018], Self.white)
                    spoke.eulerAngles.z = Float(Double(k) * .pi / 4)
                    wheel.addChildNode(spoke)
                }
                wheel.simdPosition = SIMD3<Float>(hub)
                bike.addChildNode(wheel)
                wheels.append(wheel)
            }
            let pedals = SCNNode()
            for side in [0, 1] {
                let s = side == 0 ? 1.0 : -1.0
                add([Moves.crankLength, 0.05, 0.04], Self.white, at: [s * Moves.crankLength / 2, 0, s * 0.09], to: pedals)
                add([0.16, 0.04, 0.14], dark, at: [s * Moves.crankLength, 0, s * 0.17], to: pedals)
            }
            pedals.simdPosition = SIMD3<Float>(crank)
            bike.addChildNode(pedals)
            cranks.append(pedals)
            // Xe là con của người đạp nên lắc theo người.
            (i == 0 ? lead : mate)?.node.addChildNode(bike)
        }
    }

    private func buildPool() {
        for k in -11...11 {
            let z = Double(k) * 0.32, half = sqrt(max(0, 3.75 * 3.75 - z * z))
            let wave = box([half * 2, 0.6, 0.31], UIColor(red: 0.24 + 0.03 * Double((k + 12) % 3), green: 0.62, blue: 0.84, alpha: 1), at: [0, 0.3, z])
            wave.geometry?.firstMaterial?.transparency = 0.78
            wave.castsShadow = false
            stage.addChildNode(wave)
            waves.append(wave)
        }
        for z in [-1.65, -0.05, 1.55] {
            for k in -8...8 where Double(k) * 0.4 * Double(k) * 0.4 + z * z < 12 { add([0.24, 0.13, 0.13], k.isMultiple(of: 2) ? Self.red : Self.white, at: [Double(k) * 0.4, 0.64, z], to: floats) }
        }
        stage.addChildNode(floats)
    }

    private func buildGym() {
        let steel = UIColor(white: 0.62, alpha: 1), rubber = UIColor(white: 0.12, alpha: 1), blue = UIColor(red: 0.2, green: 0.4, blue: 0.68, alpha: 1)
        let nodes = Moves.stations.map { s in
            let n = SCNNode()
            n.simdPosition = SIMD3<Float>(s.at)
            n.eulerAngles.y = Float(s.yaw)
            stage.addChildNode(n)
            return n
        }
        // Xà đơn.
        add([0.07, 0.07, 2.0], steel, at: [0, Moves.highBar, 0], to: nodes[0])
        for z in [-1.0, 1.0] { add([0.12, Moves.highBar + 0.05, 0.12], Self.red, at: [0, Moves.highBar / 2, z], to: nodes[0]); add([0.9, 0.08, 0.16], rubber, at: [0, 0.04, z], to: nodes[0]) }
        // Thảm chống đẩy.
        add([2.3, 0.05, 1.15], blue, at: [-0.15, 0.02, 0], to: nodes[1])
        // Xà kép.
        for z in [-0.42, 0.42] {
            add([1.5, 0.07, 0.07], steel, at: [0, Moves.dipBar, z], to: nodes[2])
            for x in [-0.65, 0.65] { add([0.09, Moves.dipBar, 0.09], Self.red, at: [x, Moves.dipBar / 2, z], to: nodes[2]) }
        }
        // Tạ đòn trên sàn cao su.
        add([1.5, 0.05, 2.6], rubber, at: [0.1, 0.02, 0], to: nodes[3])
        add([0.055, 0.055, 2.5], steel, to: bar)
        for side in [-1.0, 1.0] {
            for (z, r, color) in [(0.82, 0.33, Self.red), (0.93, 0.28, blue), (1.02, 0.2, UIColor(red: 0.85, green: 0.66, blue: 0.2, alpha: 1))] {
                // Ba khối chồng lệch cho bánh tạ có dáng tròn.
                for turn in 0..<3 {
                    let plate = box([r * 1.75, r * 1.0, 0.09], color, at: [0, 0, side * z])
                    plate.eulerAngles.z = Float(Double(turn) * .pi / 3)
                    bar.addChildNode(plate)
                }
            }
        }
        nodes[3].addChildNode(bar)
    }

    private func buildRopes() {
        for _ in 0..<2 {
            let rope = SCNNode()
            for i in 0..<34 { add([0.07, 0.07, 0.13], i.isMultiple(of: 2) ? Self.red : Self.white, to: rope) }
            ropes.append(rope)
        }
        lead?.node.addChildNode(ropes[0])
        mate?.node.addChildNode(ropes[1])
        buildMats()
    }

    private func buildMats() {
        for (f, color) in [(Moves.pairUp(0, Moves.mat).lead, UIColor(red: 0.2, green: 0.52, blue: 0.56, alpha: 1)), (Moves.pairUp(0, Moves.mat).mate!, UIColor(red: 0.74, green: 0.5, blue: 0.24, alpha: 1))] {
            let mat = box([2.7, 0.05, 1.3], color, at: f.at + [0, 0.01, 0])
            mat.eulerAngles.y = Float(f.yaw)
            stage.addChildNode(mat)
        }
    }

    private func buildBag() {
        // Võ đài: bốn cột góc và dây.
        for (x, z) in [(-2.5, -2.3), (2.5, -2.3)] { add([0.16, 1.7, 0.16], x < 0 ? Self.red : navyPad, at: [x, 0.85, z]) }
        for k in 0..<3 { add([5, 0.05, 0.05], [Self.red, Self.white, navyPad][k], at: [0, 0.55 + 0.45 * Double(k), -2.3]) }
        add([0.16, 3.9, 0.16], Self.gray, at: [2.1, 1.95, 0.25])
        add([1.5, 0.14, 0.14], Self.gray, at: [1.4, 3.85, 0.25])
        for i in 0..<5 { add([0.05, 0.1, 0.05], Self.white, at: [0, -0.1 - 0.17 * Double(i), 0], to: bar) }
        let leather = UIColor(red: 0.55, green: 0.16, blue: 0.13, alpha: 1)
        for turn in 0..<3 {
            let part = box([0.62, 1.75, 0.36], leather, at: [0, -1.85, 0])
            part.eulerAngles.y = Float(Double(turn) * .pi / 3)
            let band = box([0.64, 0.12, 0.375], Self.white, at: [0, -1.35, 0])
            band.eulerAngles.y = part.eulerAngles.y
            bar.addChildNode(part); bar.addChildNode(band)
        }
        bar.position = SCNVector3(1.0, 3.78, 0.25)
        stage.addChildNode(bar)
    }

    // MARK: Điều khiển

    func frame(isCompact: Bool) {
        wide = isCompact ? ([0, 7.0, 12.4], [0, 1.6, 0.2], 46) : ([0, 7.6, 13.6], [0, 1.6, 0.2], 43)
        shoot(time: 0, age: 0)
    }

    private func shoot(time: TimeInterval, age: TimeInterval) {
        let shift = (age - 6).truncatingRemainder(dividingBy: 17), target = (isClose ?? (age > 6 && shift < 10)) ? 1.0 : 0
        close += (target - close) * 0.07
        let k = smooth(close), body = focus + Point(0, Self.floor, 0)
        // Cận cảnh: đi theo vận động viên, nhưng môn có đối thủ hay khung thành thì lấy cả hai phía.
        let (center, follow, distance): (Point, Double, Double) = switch arena {
        case .court: ([0.75, 0, 0], 0.55, 8.2)
        case .goal: ([1.1, 0, 0], 0.4, 9.0)
        case .rally: ([0, 0.35, 0], 0.08, 9.4)
        case .gym, .circuit, .rope, .mat: ([0.25, 0, 0], 0.35, 8.4)
        case .pool: ([0.1, -0.5, 0.2], 0.6, 6.2)
        case .road, .bike, .bag: ([0.1, 0, 0], 0.5, 7.4)
        }
        let aim = center * (1 - follow) + body * follow
        let eye = simd_mix(wide.eye, aim + Point(0.2, 4.0, distance), Point(repeating: k))
        let look = simd_mix(wide.look, aim + Point(0, 1.55, 0), Point(repeating: k))
        camera.simdPosition = SIMD3<Float>(eye)
        camera.simdLook(at: SIMD3<Float>(look))
        camera.camera?.fieldOfView = lerp(wide.fov, 42, k)
        orbit.eulerAngles.y = Float((0.1 + 0.12 * k) * sin(time * 0.4))
        // Rồng chạy ngay trước ống kính nên nhường chỗ khi quay cận.
        scout?.node.opacity = 1 - min(1, k * 1.6)
        marker.opacity = 1 - min(1, k * 1.6)
        // Cột ở mép gần che mất sân nên tan hẳn, cột phía sau giữ làm phông.
        let turn = Double(turntable.eulerAngles.y)
        for (i, pillar) in pillars.enumerated() where k > 0.001 || pillar.opacity < 1 {
            let near = smooth((sin(Double(i + 2) * Self.step - turn) + 0.15) / 0.3)
            pillar.opacity = 1 - k * near
        }
    }

    /// `isClose` nil thì máy quay tự luân phiên toàn cảnh và cận cảnh.
    func sync(progress: Double, seeks: Int, isPlaying: Bool, isClose: Bool?) {
        lock.withLock {
            self.isClose = isClose
            if seeks != self.seeks { (self.seeks, self.progress) = (seeks, progress) }
            self.isPlaying = isPlaying
        }
        if UIAccessibility.isReduceMotionEnabled { lock.withLock { shown = self.progress; pose(time: 100) } }
    }

    /// Cảnh vừa được lắp lại: quên mốc giờ cũ để không nhảy một đoạn dài.
    func wake() { lock.withLock { last = nil } }

    func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
        guard let pan = g as? UIPanGestureRecognizer else { return true }
        let v = pan.velocity(in: pan.view)
        return abs(v.x) > abs(v.y)  // vuốt dọc để dành cho trang cuộn
    }

    @MainActor @objc func panned(_ g: UIPanGestureRecognizer) {
        if g.state == .began { grabbed = lock.withLock { progress } }
        let width = max(1, g.view?.bounds.width ?? 1)
        onSeek(grabbed - g.translation(in: g.view).x / width * 0.4)
    }

    func renderer(_ renderer: any SCNSceneRenderer, updateAtTime time: TimeInterval) {
        lock.withLock {
            let dt = last.map { min(0.1, max(0, time - $0)) } ?? 0
            last = time
            if born == nil { born = time }
            if isPlaying, time - born! > 1.3 {
                progress += dt / Self.seconds
                if progress >= 1 { progress = 0 }
                if time - reported > 0.1 {
                    reported = time
                    let now = progress, report = onProgress
                    DispatchQueue.main.async { MainActor.assumeIsolated { report(now) } }
                }
            }
            // Nhảy xa thì vòng quay tới nơi chứ không giật; hết buổi quay về đầu theo đường ngắn.
            shown += (progress - shown) * min(1, dt * 9)
            let effort = effort(at: shown)
            phase += dt * (0.7 + 1.5 * effort)
            // Động tác nhanh dần theo nhịp tim, nhưng luôn gần tốc độ ngoài đời.
            clock += dt * (0.8 + 0.4 * effort)
            pose(time: time)
        }
    }

    #if DEBUG
    var eye: SCNNode { camera }
    /// Dựng một khung đứng yên để chụp kiểm tra.
    func preview(clock: Double, isClose: Bool) {
        (self.clock, self.isClose, close, born, shown) = (clock, isClose, isClose ? 1 : 0, 0, 0.4)
        for back in stride(from: 0.4, through: 0, by: -0.02) { self.clock = max(0, clock - back); pose(time: 100 - back) }
    }
    #endif

    /// 0–1 theo phần trăm nhịp tối đa tại chỗ đang chiếu.
    private func effort(at p: Double) -> Double {
        let i = min(Self.columns - 1, max(0, Int(p * Double(Self.columns))))
        return bars[i].map { min(1, max(0, ($0 / maxHR - 0.5) / 0.5)) } ?? 0
    }

    private func pose(time: TimeInterval) {
        let age = born.map { time - $0 } ?? (UIAccessibility.isReduceMotionEnabled ? 100 : 0)
        let place = shown * Double(Self.columns), here = min(Self.columns - 1, max(0, Int(place)))
        for (i, node) in pillars.enumerated() where !isGrown {
            // Mở trang: cột mọc lần lượt quanh vòng.
            let t = min(1, max(0, (age - Double(i) * 0.013) / 0.55)), grow = 1 - pow(1 - t, 3)
            let h = max(0.03, heights[i] * grow)
            node.scale.y = Float(h)
            node.position.y = Float(h / 2)
        }
        isGrown = age > 2.2
        if here != litCount {
            litCount = here
            for (i, node) in pillars.enumerated() where bars[i] != nil { node.geometry?.firstMaterial = lit[band(i)][i <= here ? 1 : 0] }
        }
        turntable.eulerAngles.y = Float((place + 1.5) * Self.step - Self.front)
        shoot(time: time, age: age)

        let next = min(Self.columns - 1, here + 1), mix = place - Double(here)
        let top = heights[here] + (heights[next] - heights[here]) * min(1, max(0, mix))
        let x = cos(Self.front) * Self.radius, z = sin(Self.front) * Self.radius
        let effort = effort(at: shown), hop = phase.truncatingRemainder(dividingBy: 1)
        if let scout {
            scout.node.position = SCNVector3(x, top + 0.16 * 4 * hop * (1 - hop), z)
            scout.node.eulerAngles.y = Float(-(Self.front + .pi / 2)) + .pi * 2
            scout.tilt.eulerAngles.z = Float(0.12 * cos(.pi * hop) + atan2(heights[next] - heights[here], 1.4))
            gallop(scout, hop)
            let zone = CourtView.zone((bars[here] ?? 0), maxHR: Int(maxHR))
            fire.birthRate = isPlaying && close < 0.3 ? [0, 0, 20, 70, 190, 380][zone] : 0
        }
        marker.position = SCNVector3(x, top + 0.6 + 0.1 * sin(time * 3), z)
        marker.eulerAngles.y = Float(time)
        play(time: time, effort: effort)
    }

    private func gallop(_ r: StageScene.Runner, _ hop: Double, swing: Double = 0.75) {
        for leg in r.legs { leg.node.eulerAngles.z = Float(swing * sin(2 * .pi * (hop + leg.phase))) }
        for w in r.wings { w.node.eulerAngles.x = -w.side * Float(0.2 + 0.6 * cos(2 * .pi * hop)) }
    }

    /// Đặt người và dụng cụ theo động tác của môn.
    private func play(time: TimeInterval, effort: Double) {
        let act = arena.act(clock, effort: effort)
        lead?.apply(act.lead, effort: effort)
        if let figure = act.mate { mate?.apply(figure, effort: effort * 0.8) }
        mate?.node.isHidden = act.mate == nil
        focus += (SIMD3<Double>(act.lead.at.x, act.lead.at.y * 0.5, act.lead.at.z) - focus) * 0.12

        if let at = act.ball {
            let moved = at - lastBall
            ball.simdPosition = SIMD3<Float>(at)
            if arena == .rally(hasRacket: true) {
                // Đầu cầu luôn hướng theo đường bay.
                if simd_length(moved) > 0.004 { ball.simdOrientation = simd_quatf(from: [1, 0, 0], to: simd_normalize(SIMD3<Float>(moved) + [0.0001, 0, 0.0001])) }
            } else {
                ball.eulerAngles.z = Float(-act.spin)
            }
            lastBall = at
        }
        puffs.birthRate = act.puff == nil ? 0 : arena == .pool ? 170 : 90
        if let puff = act.puff { puffNode.simdPosition = SIMD3<Float>(puff) }

        switch arena {
        case .court:
            net.scale = SCNVector3(1 - 0.18 * act.net, 1 + 0.3 * act.net * abs(sin(time * 16)), 1 - 0.18 * act.net)
            hoop.position.y = Float(-0.05 * act.net * sin(time * 30))
        case .goal: net.position.x = Float(3.32 + 0.3 * act.net * abs(cos(time * 9)))
        case .road, .bike:
            for (i, piece) in belt.childNodes.enumerated() {
                let base = i < 8 ? Double(i) * 0.9 : i < 12 ? Double(i - 8) * 1.8 : Double(i - 12) * 1.2 + 0.3
                var x = (base - act.travel).truncatingRemainder(dividingBy: 7.2)
                if x < 0 { x += 7.2 }
                // Sàn tròn nên càng xa tâm thì đoạn đường càng ngắn; ở mép thì thu nhỏ để không hiện ra đột ngột.
                let half = sqrt(max(0.5, 3.8 * 3.8 - Double(piece.position.z * piece.position.z))), at = x - 3.6
                let edge = Float(min(1, max(0.001, (half - abs(at)) / 0.6)))
                piece.position.x = Float(at)
                piece.scale = SCNVector3(edge, edge, edge)
            }
            for (i, wheel) in wheels.enumerated() { wheel.eulerAngles.z = Float(-(i < 2 ? act.travel : act.travel * 0.96) / 0.46) }
            for (i, pedal) in cranks.enumerated() { pedal.eulerAngles.z = Float(-(i == 0 ? act.turn : act.mateTurn)) }
        case .pool:
            for (i, w) in waves.enumerated() { w.position.y = Float(0.3 + 0.045 * sin(time * 2.4 + Double(i) * 0.8)) }
            for (i, f) in floats.childNodes.enumerated() { f.position.y = Float(0.64 + 0.04 * sin(time * 2.4 + Double(i) * 0.5)) }
        case .gym: if let at = act.bar { bar.simdPosition = SIMD3<Float>(at) }
        case .bag: bar.eulerAngles = SCNVector3(0, 0, Float(act.turn))
        case .rope:
            for (rope, f, turn) in [(ropes[0], act.lead, act.turn), (ropes[1], act.mate ?? act.lead, act.mateTurn)] {
                let a = f.pose.arm(0).end, b = f.pose.arm(1).end
                for (i, piece) in rope.childNodes.enumerated() {
                    // Dây võng thành vòng lớn từ tay này sang tay kia, quay quanh trục hai bàn tay.
                    let u = (Double(i) + 0.5) / Double(rope.childNodes.count), bulge = pow(sin(.pi * u), 0.6)
                    let center = a + (b - a) * u, down = -cos(turn), r = (down < 0 ? 0.96 : 2.15) * bulge
                    piece.simdPosition = SIMD3<Float>(center + Point(sin(turn) * 1.2 * bulge, down * r, (0.5 - u) * 0.5 * bulge))
                }
            }
        case .rally, .mat, .circuit: break
        }
    }
}
