import SwiftUI

/// Tuyết rơi. Core Animation tự rắc tuyết nên app không phải vẽ lại khung nào.
struct Snowfall: View {
    var color = UIColor { $0.userInterfaceStyle == .dark ? UIColor(Color(hex: 0x3C6256)) : UIColor(Color(hex: 0xCFE0EA)) }
    var count = 38
    var side = 3.5
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if !reduceMotion, !ProcessInfo.processInfo.isLowPowerModeEnabled {
            CoreLoop(key: "snow") { scatter($0, $1, $2) }
        }
    }

    /// Hai tấm tuyết xa và gần trượt xuống, tấm nào cũng nối liền hai bản nên lặp lại không thấy vết.
    /// Không dùng `CAEmitterLayer`: nó không theo đồng hồ của `CoreLoop`, luôn bắt màn hình vẽ 60 khung/giây.
    private func scatter(_ layer: CALayer, _ size: CGSize, _ traits: UITraitCollection) {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        for sheet in 0..<2 {
            let tile = UIGraphicsImageRenderer(size: size, format: format).image { context in
                color.resolvedColor(with: traits).setFill()
                for i in 0..<count / 2 {
                    let seed = i + sheet * 500, edge = side * (sheet == 0 ? 0.7 : 1.15)
                    context.fill(CGRect(
                        x: ChristmasArt.noise(seed + 71) * size.width, y: ChristmasArt.noise(seed) * (size.height - edge), width: edge, height: edge))
                }
            }.cgImage
            let fall = CABasicAnimation(keyPath: "transform.translation"), slide = CALayer()
            for copy in 0..<2 {
                let part = CALayer()
                part.frame = CGRect(x: 0, y: -size.height * Double(copy), width: size.width, height: size.height)
                part.contents = tile
                slide.addSublayer(part)
            }
            fall.toValue = CGSize(width: 0, height: size.height)
            slide.loop(fall, every: size.height / (sheet == 0 ? 18 : 30))
            layer.addSublayer(slide)
        }
        layer.masksToBounds = true
    }
}

/// Dây đèn mắc trên thanh tab.
struct LightString: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.periodic(from: .now, by: reduceMotion ? 3600 : 0.9)) { timeline in
            let tick = Int(timeline.date.timeIntervalSinceReferenceDate / 0.9)
            Canvas { context, size in
                let span = size.width / 8
                func y(_ x: Double) -> Double { 2 + 7 * sin(x.truncatingRemainder(dividingBy: span) / span * .pi) }
                var wire = Path()
                wire.move(to: CGPoint(x: 0, y: y(0)))
                for x in stride(from: 0.0, through: size.width, by: 3) { wire.addLine(to: CGPoint(x: x, y: y(x))) }
                context.stroke(wire, with: .color(Theme.recovery), lineWidth: 1.5)
                for i in 0..<24 {
                    let x = (Double(i) + 0.5) * size.width / 24, isLit = (i + tick) % 3 != 0
                    let color = Color(hex: [0xF2B632, 0xD7323F, 0x3E9BD1, 0x3F9C67][i % 4])
                    context.fill(Path(CGRect(x: x - 1, y: y(x), width: 2, height: 2)), with: .color(Theme.ink))
                    context.fill(Path(CGRect(x: x - 2.5, y: y(x) + 2, width: 5, height: 6)), with: .color(color.opacity(isLit ? 1 : 0.35)))
                }
            }
        }
        .frame(height: 18)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Làng tuyết ở đầu trang Home: trời theo giờ thật, tứ linh dạo quanh cây thông, xe trượt bay ngang. Chạm thì cả đàn nhảy và đèn đổi màu.
struct ChristmasScene: View {
    @AppStorage("playerName") private var playerName = ""
    @Environment(\.showsBeasts) private var showsBeasts
    @Environment(\.looks) private var looks
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var visible = false
    @State private var taps = 0
    @State private var isFast = false

    static let height = 236.0

    private var hour: Double {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: Date())
        return Double(parts.hour ?? 9) + Double(parts.minute ?? 0) / 60
    }

    var body: some View {
        let isDark = Sky.darkness(hour) > 0.4
        VStack(spacing: 0) {
            ZStack(alignment: .topLeading) {
                SkyView(hour: hour, arc: 0.14)
                sleigh
                // Phong cảnh đứng yên chỉ vẽ một lần; cây thông vẽ lại khi đèn đổi; khói và linh thú do Core Animation chạy.
                Canvas { context, size in drawLand(context, size, isDark) }
                TimelineView(.animation(minimumInterval: isFast ? 0.12 : 0.7, paused: !visible || reduceMotion)) { timeline in
                    let lights = Int(timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 100_000) * (isFast ? 8 : 1.4)) + taps
                    Canvas { context, size in drawTree(context, size, lights, isDark) }
                }
                life
                Snowfall(color: .white.withAlphaComponent(0.92), count: 60, side: 2.5)
                let name = playerName.trimmingCharacters(in: .whitespacesAndNewlines)
                Text(Season.greeting(Date(), name: name.isEmpty ? String(localized: "bạn") : name))
                    .font(.system(.title2, design: .serif, weight: .bold))
                    .foregroundStyle(.white)
                    .shadow(color: Color(hex: 0x10243F).opacity(0.55), radius: 5, y: 2)
                    .padding(.horizontal, 18).padding(.top, 14)
            }
            .frame(height: Self.height)
            .clipped()
            .contentShape(.rect)
            .onTapGesture {
                taps += 1
                isFast = true
            }
            .sensoryFeedback(.impact(weight: .light), trigger: taps)
            .accessibilityAddTraits(.isButton)
            .accessibilityHint("Chạm để linh thú nhảy lên và đổi đèn cây thông")
            KnitBand(pattern: .hem)
        }
        .onVisible($visible)
        .task(id: taps) {
            guard taps > 0, (try? await Task.sleep(for: .seconds(2.5))) != nil else { return }
            isFast = false
        }
    }

    /// Xe trượt bay ngang trời mỗi 34 giây, do Core Animation dời.
    @ViewBuilder private var sleigh: some View {
        if !reduceMotion {
            CoreLoop(key: "sleigh") { layer, size, _ in
                let sprite = CALayer(), fly = CABasicAnimation(keyPath: "position.x")
                sprite.contents = Self.sleighImage?.cgImage
                sprite.magnificationFilter = .nearest
                sprite.frame = CGRect(x: -100, y: 56, width: 31 * 2.4, height: 10 * 2.4)
                fly.fromValue = -60
                fly.toValue = size.width + 260
                sprite.loop(fly, every: 34)
                layer.addSublayer(sprite)
            }
        }
    }
    private static let sleighImage = {
        let renderer = ImageRenderer(
            content: Canvas { context, size in ChristmasArt.draw(ChristmasArt.sleigh, in: context, foot: CGPoint(x: 0, y: size.height), cell: 1) }.frame(width: 31, height: 10))
        renderer.scale = 4
        return renderer.uiImage
    }()

    private static func ground(_ size: CGSize) -> Double { size.height - 34 }
    private static let chimneys = [(0.2, -8.0), (0.38, -12)]

    private func drawLand(_ context: GraphicsContext, _ size: CGSize, _ isDark: Bool) {
        let cell = 3.0, ground = Self.ground(size)
        /// Đồi tuyết từng cột vuông.
        func hill(_ base: Double, _ swing: Double, _ length: Double, _ shift: Double, _ hex: UInt32, _ crest: UInt32) {
            for x in stride(from: 0.0, to: size.width, by: cell) {
                let y = ((base - swing * sin(x / length + shift)) / cell).rounded() * cell
                context.fill(Path(CGRect(x: x, y: y, width: cell + 0.2, height: size.height - y)), with: .color(Color(hex: hex)))
                context.fill(Path(CGRect(x: x, y: y, width: cell + 0.2, height: cell)), with: .color(Color(hex: crest)))
            }
        }
        hill(ground - 44, 14, 46, 0.6, isDark ? 0x4A6A9C : 0xBCD5E8, isDark ? 0x6485B5 : 0xDCEBF5)
        for (x, scale) in [(0.03, 1.8), (0.12, 2.3), (0.5, 1.7), (0.57, 2.2), (0.93, 1.9)] {
            ChristmasArt.tree(in: context, foot: CGPoint(x: size.width * x, y: ground - 22), cell: scale, lights: nil, isDark: isDark)
        }
        hill(ground - 16, 6, 34, 2.4, isDark ? 0x6F8FBF : 0xDDEAF4, isDark ? 0x8FAED6 : 0xF7FCFF)
        for (x, y) in Self.chimneys {
            ChristmasArt.draw(ChristmasArt.house, in: context, foot: CGPoint(x: size.width * x, y: ground + y), cell: 3)
        }
        hill(ground, 2.5, 26, 0, isDark ? 0xB9CDE6 : 0xF8FCFF, isDark ? 0xDCE9F7 : 0xFFFFFF)
    }

    private func drawTree(_ context: GraphicsContext, _ size: CGSize, _ lights: Int, _ isDark: Bool) {
        let ground = Self.ground(size)
        ChristmasArt.tree(in: context, foot: CGPoint(x: size.width * 0.78, y: ground + 8), cell: 6.6, lights: lights, isDark: isDark)
        // Quà dưới gốc cây.
        for (x, w, box, bow) in [(0.655, 18.0, 0xC8283A, 0xFFF6E6), (0.71, 13, 0x2F6FA8, 0xF2C14E), (0.86, 20, 0x2F7D55, 0xF2545B)] as [(Double, Double, UInt32, UInt32)] {
            let left = size.width * x, top = ground + 14 - w * 0.8
            context.fill(Path(CGRect(x: left, y: top, width: w, height: w * 0.8)), with: .color(Color(hex: box)))
            context.fill(Path(CGRect(x: left + w / 2 - 1.5, y: top, width: 3, height: w * 0.8)), with: .color(Color(hex: bow)))
            context.fill(Path(CGRect(x: left + w / 2 - 4.5, y: top - 3, width: 9, height: 3)), with: .color(Color(hex: bow)))
        }
        ChristmasArt.draw(ChristmasArt.snowman, in: context, foot: CGPoint(x: size.width * 0.05, y: ground + 12), cell: 3)
    }

    /// Khói bếp và tứ linh đi dạo.
    private var life: some View {
        let isDark = scheme == .dark, beasts = showsBeasts ? Beast.allCases : [], looks = beasts.map { self.looks[$0] ?? Look() }
        return CoreLoop(
            key: "\(looks.map { "\($0.form)\($0.hasAura)" }) \(isDark)", speed: visible && !reduceMotion ? 1 : 0, pokes: taps,
            poke: { BeastSprite.leap(in: $0, height: 46) }
        ) { layer, size, _ in
            let ground = Self.ground(size)
            for (x, y) in Self.chimneys {
                for i in 0..<4 {
                    let puff = CALayer(), rise = CABasicAnimation(keyPath: "transform.translation.y"), fade = CABasicAnimation(keyPath: "opacity")
                    puff.frame = CGRect(x: size.width * x + 31 + Double(i % 2) * 3, y: ground + y - 38, width: 5, height: 5)
                    puff.backgroundColor = UIColor.white.cgColor
                    rise.toValue = -30
                    (fade.fromValue, fade.toValue) = (0.7, 0)
                    puff.loop(rise, every: 5.5, offset: 5.5 * Double(i) / 4)
                    puff.loop(fade, every: 5.5, offset: 5.5 * Double(i) / 4)
                    layer.addSublayer(puff)
                }
            }
            let hour = Date().timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600)
            for (i, beast) in beasts.enumerated() {
                let speed = [17.0, 21, 19, 9][i]
                let body = BeastSprite.layer(beast, looks[i], isDark: isDark, pixel: 2.5, stepsPerSecond: speed / 15) { abs(sin($0 * 2 * .pi)) * 1.5 }
                layer.addSublayer(BeastSprite.roam(
                    body, from: 30, to: size.width - 30, y: ground + 14 + Double(i) * 5, speed: speed, start: hour * speed + Double(i) * 190,
                    shadow: UIColor(Color(hex: 0x6E93B5).opacity(0.45))))
            }
        }
    }
}

extension Theme {
    static var background: some View {
        ZStack {
            paper.ignoresSafeArea()
            if Season.isOn { Snowfall().ignoresSafeArea() }
            PaperGrain()
        }
    }
}
