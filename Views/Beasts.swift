import SwiftUI

/// Tứ linh, mỗi con giữ một chỉ số. Một hình điểm ảnh dùng cho cả bản 2D trên thẻ lẫn bản khối 3D.
enum Beast: String, CaseIterable, Identifiable, Sendable {
    case phoenix, dragon, qilin, turtle
    var id: String { rawValue }

    var name: String {
        switch self {
        case .phoenix: String(localized: "Phụng")
        case .dragon: String(localized: "Rồng")
        case .qilin: String(localized: "Lân")
        case .turtle: String(localized: "Quy")
        }
    }

    var stat: String {
        switch self {
        case .phoenix: "Recovery"
        case .dragon: "Strain"
        case .qilin: "Energy"
        case .turtle: "Sleep"
        }
    }

    func score(in report: DayReport?) -> Double? {
        guard let s = report?.scores else { return nil }
        return switch self {
        case .phoenix: s.recovery
        case .dragon: s.strain
        case .qilin: s.energyCurrent
        case .turtle: s.sleep
        }
    }

    struct Leg { let x: Int; let phase: Double }
    var legs: [Leg] {
        switch self {
        case .phoenix: [Leg(x: 6, phase: 0)]
        case .dragon: [Leg(x: 3, phase: 0), Leg(x: 8, phase: 0.35)]
        case .qilin: [Leg(x: 2, phase: 0), Leg(x: 9, phase: 0.35)]
        case .turtle: [Leg(x: 2, phase: 0), Leg(x: 9, phase: 0.5)]
        }
    }
    var legLength: Int { self == .qilin ? 3 : 2 }

    func color(_ c: Character) -> Color {
        switch c {
        case "B": body
        case "D": shade
        case "L": Color(light: 0xC9B79A, dark: 0xF0E4CC)
        case "G": Color(light: 0xC98A1E, dark: 0xF2C14E)
        case "A": Color(light: 0x8A8880, dark: 0xDCD9CF)
        case "R": Color(light: 0xC8283A, dark: 0xE0404F)  // mũ Giáng sinh
        case "W": Color(light: 0xFFFFFF, dark: 0xFFFFFF)
        default: Color(light: 0x141413, dark: 0x0F0F0E)
        }
    }
    var body: Color {
        switch self {
        case .phoenix: Theme.recovery
        case .dragon: Theme.strain
        case .qilin: Theme.energy
        case .turtle: Theme.sleep
        }
    }
    private var shade: Color {
        switch self {
        case .phoenix: Color(light: 0x3C5427, dark: 0x6E8F48)
        case .dragon: Color(light: 0x86361B, dark: 0xB55B3C)
        case .qilin: Color(light: 0x1F4E79, dark: 0x4580B4)
        case .turtle: Color(light: 0x3F3B7C, dark: 0x726CBE)
        }
    }
}

extension Beast {
    static let width = 16

    /// Màn hình khóa chỉ có một màu, nên phân biệt các phần bằng độ đậm.
    private func flat(_ c: Character) -> Color {
        switch c {
        case "B": .white.opacity(0.75)
        case "D", "R": .white.opacity(0.45)
        case "E": .clear
        default: .white
        }
    }

    /// Vẽ một khung hình 2D. `stride` 0–1 là một bước; `feet` là chỗ chân chạm đất, ở giữa thân.
    /// `tint` tô cả con một màu, dùng cho bóng của dạng chưa đạt.
    func draw(
        in context: GraphicsContext, look: Look, feet: CGPoint, pixel size: Double, stride: Double, facingLeft: Bool = false, lift: Double = 0,
        isFlat: Bool = false, tint: Color? = nil
    ) {
        func color(_ ch: Character) -> Color { tint ?? (isFlat ? flat(ch) : self.color(ch)) }
        let rows = dressedRows(form: look.form), pixel = look.form == 0 ? size * 0.8 : size
        var c = context
        c.translateBy(x: feet.x, y: feet.y - lift)
        c.scaleBy(x: facingLeft ? -1 : 1, y: 1)
        func fill(_ x: Double, _ y: Double, _ color: Color, height: Double = 1) {
            // Nới một chút để không hở khe giữa hai ô.
            c.fill(
                Path(CGRect(x: (x - Double(Self.width) / 2) * pixel, y: -y * pixel, width: pixel + 0.2, height: pixel * height + 0.2)),
                with: .color(color))
        }
        for leg in legs {
            for (side, tint) in [(0.5, "D"), (0, "B")] as [(Double, Character)] {
                let swing = sin((stride + leg.phase + side) * 2 * .pi)
                for i in 0..<legLength {
                    let isFoot = i == 0
                    fill(Double(leg.x) + side + swing * (isFoot ? 1.2 : 0.5), Double(i + 1) + max(0, swing) * 0.6, color(isFoot ? "G" : tint))
                }
            }
        }
        for (r, row) in rows.enumerated() {
            for (x, ch) in row.enumerated() where ch != "." {
                fill(Double(x), Double(rows.count - r + legLength), color(ch))
            }
        }
        if hasWings(form: look.form) {
            let flap = sin(stride * 2 * .pi)
            for i in 0..<4 {
                fill(Double(4 + i), Double(legLength + 4) + flap * Double(4 - i) * 0.9, color(i == 0 ? "G" : "D"), height: 1.6)
            }
        }
        if look.hasAura {
            // Đốm sáng bốc lên hai bên thân.
            for i in 0..<6 {
                let rise = (stride * 0.4 + Double(i) * 0.37).truncatingRemainder(dividingBy: 1)
                fill([0, 14, 3, 15, 1, 12][i], 1 + rise * Double(rows.count + legLength - 1), color("G").opacity(1 - rise))
            }
        }
    }
}

/// Mỗi dáng của linh thú vẽ sẵn một lần thành ảnh nhỏ. Vẽ lại hàng trăm ô vuông ở mọi khung hình rất tốn pin,
/// còn trong widget thì làm lịch nặng hàng chục MB.
@MainActor
enum BeastSprite {
    /// Ảnh rộng 20 ô, cao 16 ô; chân chạm giữa cạnh dưới.
    static let size = CGSize(width: 20, height: 16)
    private struct Key: Hashable { let beast: Beast, form: Int, hasAura: Bool, stride: Double, facesLeft, isFlat, isDark: Bool; var isFestive = Season.isOn }
    private static var cache: [Key: UIImage] = [:]

    static func image(_ beast: Beast, _ look: Look, stride: Double, facesLeft: Bool, isFlat: Bool = false, isDark: Bool) -> UIImage {
        let key = Key(beast: beast, form: look.form, hasAura: look.hasAura, stride: stride, facesLeft: facesLeft, isFlat: isFlat, isDark: isDark)
        if let made = cache[key] { return made }
        let renderer = ImageRenderer(
            content: Canvas { context, _ in
                beast.draw(in: context, look: look, feet: CGPoint(x: 10, y: 16), pixel: 1, stride: stride, facingLeft: facesLeft, isFlat: isFlat)
            }
            .frame(width: size.width, height: size.height)
            .environment(\.colorScheme, isDark ? .dark : .light))
        renderer.scale = 8
        let image = renderer.uiImage ?? UIImage()
        cache[key] = image
        return image
    }

    /// Con vật bước tại chỗ bằng Core Animation. Gốc tọa độ của lớp là chỗ chân chạm đất.
    /// `hop` là độ cao theo bước (tính bằng số bước), lặp lại sau `cycle` bước.
    static func layer(_ beast: Beast, _ look: Look, isDark: Bool, pixel: Double, stepsPerSecond: Double, cycle: Int = 1, hop: (Double) -> Double = { _ in 0 }) -> CALayer {
        let body = CALayer(), poses = 12
        body.name = Self.bodyName
        body.anchorPoint = CGPoint(x: 0.5, y: 1)
        body.bounds = CGRect(x: 0, y: 0, width: 20 * pixel, height: 16 * pixel)
        body.magnificationFilter = .nearest
        let frames = (0..<poses).compactMap { image(beast, look, stride: Double($0) / Double(poses), facesLeft: false, isDark: isDark).cgImage }
        body.contents = frames.first
        let walk = CAKeyframeAnimation(keyPath: "contents")
        walk.values = frames
        walk.calculationMode = .discrete
        body.loop(walk, every: 1 / stepsPerSecond)
        let bounce = CAKeyframeAnimation(keyPath: "transform.translation.y"), samples = cycle * 12
        bounce.values = (0...samples).map { -hop(Double($0) / 12) }
        body.loop(bounce, every: Double(cycle) / stepsPerSecond)
        return body
    }
    private static let bodyName = "beast"

    /// Cho con vật đi qua lại từ `from` tới `to`, quay đầu ở hai mép. `start` là quãng đã đi lúc bắt đầu.
    static func roam(_ body: CALayer, from: Double, to: Double, y: Double, speed: Double, start: Double = 0, shadow: UIColor? = nil) -> CALayer {
        let mover = CALayer(), span = max(1, to - from), lap = 2 * span / speed
        mover.position = CGPoint(x: from, y: y)
        if let shadow {
            let shade = CALayer()
            shade.frame = CGRect(x: -13, y: -1, width: 26, height: 2.5)
            shade.backgroundColor = shadow.cgColor
            mover.addSublayer(shade)
        }
        let go = CAKeyframeAnimation(keyPath: "position.x"), turn = CAKeyframeAnimation(keyPath: "transform.scale.x")
        go.values = [from, to, from]
        mover.loop(go, every: lap, offset: start / speed)
        turn.values = [1, -1]
        turn.calculationMode = .discrete
        body.loop(turn, every: lap, offset: start / speed)
        mover.addSublayer(body)
        return mover
    }

    /// Mọi con trong `layer` nhảy lên một cái, lần lượt cách nhau một chút.
    static func leap(in layer: CALayer, height: Double) {
        let bodies = (layer.sublayers ?? []).flatMap { $0.sublayers ?? [] }.filter { $0.name == bodyName }
        for (i, body) in bodies.enumerated() {
            let jump = CAKeyframeAnimation(keyPath: "position.y")
            jump.values = (0...16).map { -height * sin(Double($0) / 16 * .pi) }
            jump.isAdditive = true
            jump.duration = 0.8
            jump.beginTime = body.convertTime(CACurrentMediaTime(), from: nil) + Double(i) * 0.09  // giờ riêng của lớp, do `CoreLoop` đếm
            body.add(jump, forKey: "leap")
        }
    }

    /// Đủ dáng của một chu kỳ, để `Canvas` chỉ việc dán ảnh.
    struct Reel {
        fileprivate let right, left: [Image]

        func draw(in context: GraphicsContext, feet: CGPoint, pixel: Double, stride: Double, facingLeft: Bool = false, lift: Double = 0) {
            let images = facingLeft ? left : right
            let phase = stride - stride.rounded(.down)
            context.draw(
                images[Int(phase * Double(images.count)) % images.count],
                in: CGRect(x: feet.x - 10 * pixel, y: feet.y - lift - 16 * pixel, width: 20 * pixel, height: 16 * pixel))
        }
    }

    static func reel(_ beast: Beast, _ look: Look, isDark: Bool, poses: Int = 12) -> Reel {
        func images(_ left: Bool) -> [Image] {
            (0..<poses).map { Image(uiImage: image(beast, look, stride: Double($0) / Double(poses), facesLeft: left, isDark: isDark)).interpolation(.none) }
        }
        return Reel(right: images(false), left: images(true))
    }
}

extension CALayer {
    /// Lặp mãi, kể cả sau khi app xuống nền rồi quay lại.
    func loop(_ animation: CAAnimation, every duration: Double, offset: Double = 0) {
        animation.duration = duration
        animation.repeatCount = .infinity
        animation.timeOffset = offset.truncatingRemainder(dividingBy: duration)
        animation.isRemovedOnCompletion = false
        add(animation, forKey: nil)
    }
}

extension EnvironmentValues {
    @Entry var showsBeasts = true
    @Entry var looks: [Beast: Look] = [:]
}

/// Linh thú đi qua đi lại trên nét viền dưới của thẻ. Điểm càng cao đi càng nhanh; khi có nhịp tim trực tiếp thì bước theo nhịp tim.
struct BeastWalk: View {
    let beast: Beast
    let score: Double?
    @State private var visible = false
    @Environment(LiveHeartMonitor.self) private var live
    @Environment(\.looks) private var looks
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let height = 40.0
    private static let pixel = 2.0

    var body: some View {
        let vigor = (score ?? 0) / 100
        let slow = beast == .turtle ? 0.55 : 1
        // Trực tiếp: hai bước mỗi nhịp tim.
        let rate = live.bpm.map { $0 / 60 } ?? (0.7 + 1.2 * vigor) * slow
        let look = looks[beast] ?? Look(), isDark = scheme == .dark
        // Con mệt nhảy thấp. Làm tròn để điểm nhích chút ít không phải dựng lại.
        let spring = (vigor * 10).rounded() / 10
        CoreLoop(key: "\(beast) \(look.form) \(look.hasAura) \(isDark) \(Season.isOn) \(spring)", speed: visible && !reduceMotion ? rate : 0) { layer, size, _ in
            let margin = Double(Beast.width) * Self.pixel / 2
            // Dựng cho một bước mỗi giây; `speed` nhân lên theo điểm hoặc nhịp tim. Cứ sáu bước thì nhảy một cái.
            let body = BeastSprite.layer(beast, look, isDark: isDark, pixel: Self.pixel, stepsPerSecond: 1, cycle: 6) { step in
                (step > 5 ? sin((step - 5) * .pi) * (4 + 9 * spring) : abs(sin(step * .pi * 2)) * 1.2) * slow
            }
            layer.addSublayer(BeastSprite.roam(body, from: margin, to: size.width - margin, y: size.height, speed: 17 * slow))
        }
        .frame(height: Self.height)
        .onVisible($visible)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

extension View {
    /// Thẻ ngả ra sau khi trôi qua mép màn hình.
    func depthScroll() -> some View { modifier(DepthScroll()) }
    /// Lật thẻ quanh trục dọc khi đổi ngày.
    func flips(on trigger: some Equatable, order: Int) -> some View { modifier(Flip(trigger: trigger, order: order)) }
}

private struct DepthScroll: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func body(content: Content) -> some View {
        let strength = reduceMotion ? 0.0 : 1
        content.scrollTransition(.interactive, axis: .vertical) { view, phase in
            view
                .rotation3DEffect(.degrees(-28 * phase.value * strength), axis: (1, 0, 0), anchor: phase.value < 0 ? .bottom : .top, perspective: 0.6)
                .scaleEffect(1 - 0.06 * abs(phase.value) * strength)
        }
    }
}

private struct Flip<Trigger: Equatable>: ViewModifier {
    let trigger: Trigger
    let order: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func body(content: Content) -> some View {
        content.keyframeAnimator(initialValue: 0.0, trigger: trigger) { view, angle in
            view.rotation3DEffect(.degrees(reduceMotion ? 0 : angle), axis: (0, 1, 0), perspective: 0.5)
        } keyframes: { _ in
            KeyframeTrack {
                MoveKeyframe(-82)
                LinearKeyframe(-82, duration: 0.07 * Double(order) + 0.01)
                SpringKeyframe(0, duration: 0.8, spring: .init(duration: 0.6, bounce: 0.3))
            }
        }
    }
}
