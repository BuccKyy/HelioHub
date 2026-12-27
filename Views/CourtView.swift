import SceneKit
import SwiftUI

/// Chiếu lại một buổi tập trên sân 3D. Rồng phun lửa theo vùng nhịp tim thật của từng phút.
struct CourtView: View {
    let workout: WorkoutEntry
    let samples: [HeartRatePoint]
    let maxHR: Int
    @State private var progress = 0.0
    @State private var isPlaying = true
    @Environment(\.looks) private var looks
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Environment(\.verticalSizeClass) private var height

    private static let seconds = 45.0

    init?(workout: WorkoutEntry, report: DayReport, maxHR: Int) {
        let samples = report.heartRate.filter { $0.date >= workout.start && $0.date <= workout.end }
        guard samples.count >= 2, workout.minutes > 0 else { return nil }
        (self.workout, self.samples, self.maxHR) = (workout, samples, maxHR)
    }

    /// Nối thẳng giữa hai mẫu kề nhau.
    static func bpm(in samples: [HeartRatePoint], at date: Date) -> Double {
        guard let next = samples.firstIndex(where: { $0.date > date }) else { return samples.last?.bpm ?? 0 }
        guard next > 0 else { return samples[0].bpm }
        let (a, b) = (samples[next - 1], samples[next])
        return a.bpm + (b.bpm - a.bpm) * date.timeIntervalSince(a.date) / b.date.timeIntervalSince(a.date)
    }

    /// 0 khi dưới vùng 1, 5 khi từ 90% nhịp tối đa.
    static func zone(_ bpm: Double, maxHR: Int) -> Int {
        Scoring.zones.firstIndex { bpm >= $0.pct * Double(maxHR) }.map { 5 - $0 } ?? 0
    }

    /// Vị trí (0–1) của mẫu nhịp tim cao nhất trong buổi tập.
    private var peakProgress: Double {
        guard let peak = samples.max(by: { $0.bpm < $1.bpm }), workout.minutes > 0 else { return 0 }
        return min(1, max(0, peak.date.timeIntervalSince(workout.start) / (workout.minutes * 60)))
    }

    /// Số phút ở mỗi vùng (V1…V5) trong riêng buổi tập này.
    private var zoneCounts: [Double] {
        guard let summary = HeartSummary(samples: samples, day: workout.start, wake: nil, workouts: [], maxHR: Double(maxHR)) else {
            return Array(repeating: 0, count: 5)
        }
        return summary.zoneMinutes.reversed()
    }

    var body: some View {
        let now = workout.start.addingTimeInterval(progress * workout.minutes * 60)
        let bpm = Self.bpm(in: samples, at: now), zone = Self.zone(bpm, maxHR: maxHR)
        let hour = now.timeIntervalSince(Calendar.current.startOfDay(for: now)) / 3600
        VStack(spacing: 10) {
            HStack(alignment: .center, spacing: 12) {
                Button { dismiss() } label: { Image(systemName: "xmark").boxed() }.accessibilityLabel("Đóng")
                VStack(alignment: .leading, spacing: 1) {
                    Text(workout.kind.label).font(.headline)
                    Text("Phút \(Int(progress * workout.minutes)) trên \(Int(workout.minutes.rounded()))").font(.footnote).foregroundStyle(Theme.muted)
                }
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 1) {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text("\(Int(bpm.rounded()))").font(.system(size: 30, weight: .semibold, design: .monospaced)).foregroundStyle(Motion.zoneColor(bpm, maxHR: maxHR))
                        Text("bpm").font(.footnote).foregroundStyle(Theme.muted)
                    }
                    Text(zone == 0 ? "Dưới vùng 1" : "Vùng \(zone), \(["", String(localized: "khói nhẹ"), String(localized: "lửa nhỏ"), String(localized: "lửa vừa"), String(localized: "lửa lớn"), String(localized: "bão lửa")][zone])").font(.footnote)
                }
            }
            .monospacedDigit()
            ZStack {
                SkyView(hour: hour)
                CourtStage(hour: (hour * 4).rounded() / 4, bpm: bpm, zone: zone, hasBall: workout.kind == .basketball, looks: looks, isWide: height == .compact, isPlaying: isPlaying)
                    .accessibilityElement()
                    .accessibilityLabel("Tứ linh trên sân, Rồng phun lửa theo vùng nhịp tim")
            }
            .doubleFrame()
            HStack(spacing: 10) {
                Button {
                    if progress >= 1 { progress = 0 }
                    isPlaying.toggle()
                } label: { Image(systemName: isPlaying ? "pause.fill" : "play.fill").boxed(isPlaying) }
                    .accessibilityLabel(isPlaying ? "Dừng" : "Chiếu")
                strip
                Button {
                    isPlaying = false
                    progress = peakProgress
                } label: { Text("Đỉnh").font(.caption.bold()).boxed() }
                    .accessibilityLabel("Nhảy tới nhịp tim cao nhất")
            }
            HStack(spacing: 10) {
                ForEach(0..<5, id: \.self) { i in
                    Text("V\(i + 1) \(Int(zoneCounts[i].rounded()))p")
                        .foregroundStyle(zone == i + 1 ? Theme.ink : Theme.muted)
                }
                Spacer(minLength: 0)
            }
            .font(.system(.caption2, design: .monospaced)).monospacedDigit()
            Text("Nhịp tim là số thật, chiếu nhanh gấp \(Int((workout.minutes * 60 / Self.seconds).rounded())) lần. \(workout.kind == .basketball ? String(localized: "Cú ném chỉ để minh họa, vòng không đếm bóng.") : String(localized: "Đường chạy chỉ để minh họa."))")
                .font(.footnote).foregroundStyle(Theme.muted).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16).padding(.vertical, 8)
        .foregroundStyle(Theme.ink)
        .background { Theme.slab.ignoresSafeArea() }
        .environment(\.colorScheme, .dark)
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .onAppear {
            Orientation.unlock()
            if reduceMotion { isPlaying = false }
        }
        .onDisappear { Orientation.lock() }
        .task(id: isPlaying) {
            var last = Date()
            while isPlaying, !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1.0 / 30))
                let date = Date()
                progress = min(1, progress + date.timeIntervalSince(last) / Self.seconds)
                last = date
                if progress >= 1 { isPlaying = false }
            }
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: zone) { old, new in new > old && new >= 4 }
    }

    /// Nhịp tim cả buổi, tô theo vùng; kéo để tua.
    private var strip: some View {
        GeometryReader { geo in
            Canvas { context, size in
                let low = (samples.map(\.bpm).min() ?? 0) - 4, high = (samples.map(\.bpm).max() ?? 1) + 2, count = Int(size.width / 4)
                for i in 0..<count {
                    let share = (Double(i) + 0.5) / Double(count)
                    let bpm = Self.bpm(in: samples, at: workout.start.addingTimeInterval(share * workout.minutes * 60))
                    let h = max(2, (bpm - low) / (high - low) * size.height)
                    context.fill(
                        Path(CGRect(x: Double(i) * 4, y: size.height - h, width: 3, height: h)),
                        with: .color(Motion.zoneColor(bpm, maxHR: maxHR).opacity(share <= progress ? 1 : 0.35)))
                }
                context.fill(Path(CGRect(x: min(size.width - 2, progress * size.width), y: 0, width: 2, height: size.height)), with: .color(Theme.ink))
            }
            .contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 0).onChanged { progress = min(1, max(0, $0.location.x / geo.size.width)) })
        }
        .frame(height: 44)
        .accessibilityElement()
        .accessibilityLabel("Vị trí trong buổi tập")
        .accessibilityValue("\(Int(progress * 100))%")
        .accessibilityAdjustableAction { progress = min(1, max(0, progress + ($0 == .increment ? 0.05 : -0.05))) }
    }
}

private struct CourtStage: UIViewRepresentable {
    let hour: Double
    let bpm: Double
    let zone: Int
    let hasBall: Bool
    let looks: [Beast: Look]
    let isWide: Bool
    let isPlaying: Bool

    func makeCoordinator() -> CourtScene { CourtScene(hasBall: hasBall, looks: looks) }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.scene = context.coordinator.scene
        view.delegate = context.coordinator
        view.backgroundColor = .clear
        view.antialiasingMode = .multisampling2X
        view.preferredFramesPerSecond = 60
        return view
    }

    func updateUIView(_ view: SCNView, context: Context) {
        context.coordinator.update(bpm: bpm, zone: zone, hour: hour)
        context.coordinator.frame(isWide: isWide)
        if view.rendersContinuously != isPlaying {
            view.rendersContinuously = isPlaying
            view.isPlaying = isPlaying
            view.scene?.isPaused = !isPlaying
        }
    }

    static func dismantleUIView(_ view: SCNView, coordinator: CourtScene) { view.isPlaying = false }
}

final class CourtScene: NSObject, SCNSceneRendererDelegate {
    let scene = SCNScene()
    private let hasBall: Bool
    private let runners: [StageScene.Runner]
    private let ball = SCNNode(), fireNode = SCNNode(), glow = SCNNode(), orbit = SCNNode()
    private let fire = SCNParticleSystem()
    private let sun = SCNNode(), ambient = SCNNode(), camera = SCNNode()

    private let lock = NSLock()
    private var bpm = 60.0, zone = 0
    private var last: TimeInterval?
    private var phase = 0.0, angle = 0.0, beats = 0
    private var shot: (start: TimeInterval, from: SIMD3<Double>)?

    private static let rim = SIMD3<Double>(0, 3.05, -3.35)

    init(hasBall: Bool, looks: [Beast: Look]) {
        self.hasBall = hasBall
        // Rồng đứng đầu vì là con giữ bóng.
        runners = [Beast.dragon, .phoenix, .qilin, .turtle].map { StageScene.makeRunner($0, looks[$0] ?? Look()) }
        super.init()
        build()
        pose(time: 0)
    }

    private func build() {
        camera.camera = SCNCamera()
        camera.position = SCNVector3(0, 5.6, 11.5)
        camera.look(at: SCNVector3(0, 1.3, -0.4))
        orbit.addChildNode(camera)
        scene.rootNode.addChildNode(orbit)

        ambient.light = SCNLight()
        ambient.light?.type = .ambient
        scene.rootNode.addChildNode(ambient)
        sun.light = SCNLight()
        sun.light?.type = .directional
        sun.light?.castsShadow = true
        sun.light?.shadowMapSize = CGSize(width: 1024, height: 1024)
        sun.light?.shadowColor = UIColor.black.withAlphaComponent(0.5)
        sun.light?.orthographicScale = 9
        sun.position = SCNVector3(5, 10, 6)
        sun.look(at: SCNVector3Zero)
        scene.rootNode.addChildNode(sun)

        let floor = SCNNode(geometry: SCNPlane(width: 13, height: 10))
        floor.eulerAngles.x = -.pi / 2
        floor.geometry?.firstMaterial?.lightingModel = .lambert
        floor.geometry?.firstMaterial?.diffuse.contents = Self.wood(lines: hasBall)
        floor.geometry?.firstMaterial?.diffuse.magnificationFilter = .nearest
        scene.rootNode.addChildNode(floor)

        for r in runners { scene.rootNode.addChildNode(r.node) }
        if hasBall { buildHoop() }

        fire.birthRate = 0
        fire.particleLifeSpan = 0.55
        fire.particleLifeSpanVariation = 0.25
        fire.emittingDirection = SCNVector3(1, 0.1, 0)
        fire.spreadingAngle = 13
        fire.particleVelocity = 3.6
        fire.particleVelocityVariation = 1.4
        fire.acceleration = SCNVector3(0, 1.6, 0)
        fire.particleSize = 0.09
        fire.particleSizeVariation = 0.05
        fire.particleColor = UIColor(red: 1, green: 0.45, blue: 0.1, alpha: 1)
        fire.particleColorVariation = SCNVector4(0.09, 0.1, 0.2, 0)
        fire.particleImage = StageScene.square
        fire.blendMode = .additive
        fire.isLightingEnabled = false
        let scale = 0.12 * [0.75, 1, 1.1, 1.25][runners[0].look.form]
        fireNode.position = SCNVector3(8 * scale, 6 * scale, 0)
        fireNode.addParticleSystem(fire)
        glow.light = SCNLight()
        glow.light?.type = .omni
        glow.light?.color = UIColor(red: 1, green: 0.5, blue: 0.2, alpha: 1)
        glow.light?.intensity = 0
        glow.light?.attenuationEndDistance = 5
        glow.position = SCNVector3(0.8, 0.3, 0)
        fireNode.addChildNode(glow)
        runners[0].tilt.parent?.addChildNode(fireNode)
    }

    private func block(_ size: SIMD3<Double>, _ color: UIColor, at p: SIMD3<Double>, in parent: SCNNode? = nil) {
        let box = SCNBox(width: size.x, height: size.y, length: size.z, chamferRadius: 0)
        box.firstMaterial?.lightingModel = .lambert
        box.firstMaterial?.diffuse.contents = color
        let node = SCNNode(geometry: box)
        node.position = SCNVector3(p.x, p.y, p.z)
        (parent ?? scene.rootNode).addChildNode(node)
    }

    private func buildHoop() {
        let red = UIColor(red: 0.85, green: 0.3, blue: 0.16, alpha: 1), white = UIColor(white: 0.93, alpha: 1), gray = UIColor(white: 0.3, alpha: 1)
        let rim = Self.rim
        block([0.2, 3.2, 0.2], gray, at: [0, 1.6, -4.6])
        block([0.16, 0.16, 0.7], gray, at: [0, 3.2, -4.3])
        block([2.1, 1.35, 0.1], white, at: [0, 3.6, -3.95])
        for (size, x, y) in [([0.75, 0.07, 0.04], 0.0, 3.35), ([0.75, 0.07, 0.04], 0, 3.85), ([0.07, 0.57, 0.04], -0.36, 3.6), ([0.07, 0.57, 0.04], 0.36, 3.6)] as [(SIMD3<Double>, Double, Double)] {
            block(size, red, at: [x, y, -3.88])
        }
        // Vành và lưới bằng khối nhỏ.
        for i in 0..<12 {
            let a = Double(i) * .pi / 6
            block([0.13, 0.08, 0.13], red, at: rim + [cos(a) * 0.42, 0, sin(a) * 0.42])
            if i % 2 == 0 {
                for k in 1...3 { block([0.045, 0.14, 0.045], white, at: rim + [cos(a) * (0.42 - 0.05 * Double(k)), -0.17 * Double(k), sin(a) * (0.42 - 0.05 * Double(k))]) }
            }
        }
        // Bóng tròn ghép từ khối.
        let orange = UIColor(red: 0.92, green: 0.5, blue: 0.18, alpha: 1), seam = UIColor(red: 0.35, green: 0.16, blue: 0.08, alpha: 1), u = 0.085
        for x in -2...2 {
            for y in -2...2 {
                for z in -2...2 where (4...6).contains(x * x + y * y + z * z) {
                    block([u, u, u], x == 0 || y == 0 ? seam : orange, at: SIMD3(Double(x), Double(y), Double(z)) * u, in: ball)
                }
            }
        }
        scene.rootNode.addChildNode(ball)
    }

    /// Mặt sân vẽ thô 208 × 160 điểm để ra nét vuông như linh thú. Rổ ở mép trên.
    private static func wood(lines: Bool) -> UIImage {
        let size = CGSize(width: 208, height: 160), format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { r in
            let c = r.cgContext
            c.setShouldAntialias(false)
            for row in 0..<20 {
                for col in 0..<5 {
                    let tone = 0.52 + 0.05 * Double((row * 7 + col * 3) % 4) / 3
                    c.setFillColor(UIColor(red: tone, green: tone * 0.7, blue: tone * 0.45, alpha: 1).cgColor)
                    c.fill(CGRect(x: col * 52 - (row % 2) * 26, y: row * 8, width: 52, height: 8))
                }
                c.fill(CGRect(x: 234, y: row * 8, width: 0, height: 8))
            }
            guard lines else { return }
            c.setFillColor(UIColor(red: 0.62, green: 0.25, blue: 0.18, alpha: 1).cgColor)
            c.fill(CGRect(x: 78, y: 8, width: 52, height: 66))
            c.setStrokeColor(UIColor(white: 0.93, alpha: 1).cgColor)
            c.setLineWidth(2)
            c.stroke(CGRect(x: 6, y: 8, width: 196, height: 146))
            c.stroke(CGRect(x: 78, y: 8, width: 52, height: 66))
            c.strokeEllipse(in: CGRect(x: 82, y: 52, width: 44, height: 44))
            c.addArc(center: CGPoint(x: 104, y: 26), radius: 88, startAngle: 0, endAngle: .pi, clockwise: false)
            c.strokePath()
        }
    }

    /// Nằm ngang thì lấy khung theo chiều cao, đứng dọc thì theo bề ngang, để sân luôn vừa khít.
    func frame(isWide: Bool) {
        camera.camera?.projectionDirection = isWide ? .vertical : .horizontal
        camera.camera?.fieldOfView = isWide ? 34 : 50
    }

    func update(bpm: Double, zone: Int, hour: Double) {
        lock.withLock { (self.bpm, self.zone) = (bpm, zone) }
        let sky = Sky.at(hour)
        sun.light?.intensity = sky.light
        sun.light?.color = UIColor(red: sky.sun.x, green: sky.sun.y, blue: sky.sun.z, alpha: 1)
        ambient.light?.intensity = sky.ambient
    }

    func renderer(_ renderer: any SCNSceneRenderer, updateAtTime time: TimeInterval) {
        let dt = last.map { min(0.1, max(0, time - $0)) } ?? 0
        last = time
        lock.withLock {
            phase += dt * bpm / 60
            angle += dt * (0.2 + 0.16 * Double(zone))
            if phase >= 1 {
                phase.formTruncatingRemainder(dividingBy: 1)
                beats += 1
                if hasBall, shot == nil, beats % 10 == 0 { shot = (time, hand(0.5)) }
            }
            pose(time: time)
        }
    }

    private static func path(_ a: Double, _ scale: Double) -> SIMD2<Double> { [3.9 * cos(a) * scale, 0.9 + (2.2 * sin(a) + 0.5 * sin(3 * a)) * scale] }
    private static func heading(_ a: Double, _ scale: Double) -> Double {
        let d = path(a + 0.01, scale) - path(a, scale)
        return atan2(d.y, d.x)
    }

    /// Bóng nảy cạnh Rồng, chạm đất giữa hai nhịp tim.
    private func hand(_ phase: Double) -> SIMD3<Double> {
        let p = Self.path(angle, 1), h = Self.heading(angle, 1)
        return [p.x + 0.8 * cos(h) - 0.75 * sin(h), 0.2 + 1.0 * abs(cos(.pi * phase)), p.y + 0.8 * sin(h) + 0.75 * cos(h)]
    }

    private func pose(time: TimeInterval) {
        orbit.eulerAngles.y = Float(0.16 * sin(time * 0.35))
        let effort = Double(zone) / 5
        for (i, r) in runners.enumerated() {
            let a = angle - Double(i) * 1.55, scale = i == 0 ? 1 : 0.8
            let p = Self.path(a, scale)
            var height = (0.15 + 0.35 * effort) * 4 * phase * (1 - phase)
            if i == 0, let shot, time - shot.start < 0.6 { height += 1.2 * sin(.pi * (time - shot.start) / 0.6) }
            r.node.position = SCNVector3(p.x, height, p.y)
            r.node.eulerAngles.y = Float(-Self.heading(a, scale))
            r.tilt.eulerAngles.z = Float(0.18 * cos(.pi * phase))
            r.aura.eulerAngles.y = Float(time * 1.3)
            for leg in r.legs { leg.node.eulerAngles.z = Float(0.75 * sin(2 * .pi * (phase + leg.phase))) }
            for w in r.wings { w.node.eulerAngles.x = -w.side * Float(0.2 + 0.7 * cos(4 * .pi * phase)) }
        }
        fire.birthRate = [0, 8, 40, 120, 260, 480][zone]
        fire.particleVelocity = 2.4 + 0.5 * CGFloat(zone)
        glow.light?.intensity = zone < 2 ? 0 : CGFloat(150 * zone) * CGFloat(0.8 + 0.2 * sin(time * 23))

        guard hasBall else { return }
        var at = hand(phase)
        if let shot {
            let t = time - shot.start
            if t < 0.95 {
                let q = t / 0.95
                at = shot.from + (Self.rim - shot.from) * q
                at.y += 1.7 * 4 * q * (1 - q)
            } else if t < 1.4 {
                let q = (t - 0.95) / 0.45
                at = [Self.rim.x, Self.rim.y + (0.2 - Self.rim.y) * q * q, Self.rim.z]
            } else if t < 1.95 {
                let q = (t - 1.4) / 0.55
                let from = SIMD3<Double>(Self.rim.x, 0.2, Self.rim.z)
                at = from + (at - from) * q
                at.y += 0.8 * 4 * q * (1 - q)
            } else {
                self.shot = nil
            }
        }
        ball.position = SCNVector3(at.x, at.y, at.z)
        ball.eulerAngles.x = Float(time * 7)
    }
}
