import SwiftUI

/// Cây cherry của người dùng. Mỗi ngày đã hái trong 3 tuần gần nhất là một trái; cây lớn theo tổng số ngày đã hái và không bao giờ nhỏ lại.
/// Tọa độ tính từ gốc cây: x sang phải, y lên trên, đơn vị point.
struct CherryTree: Equatable {
    struct Blob: Equatable { let x, y, r: Double }
    let stage: Int
    let fruits: [CherryFeast.Spot]
    /// 0–1: tán càng nhiều hoa khi càng nhiều ngày đã hái, đủ 7 là kín.
    let bloom: Double

    static let mostFruits = 21

    init(total: Int, recent: Int) {
        stage = total >= 30 ? 3 : total >= 10 ? 2 : total >= 3 ? 1 : 0
        bloom = min(1, Double(recent) / 7)
        // Bốc chỗ theo một thứ tự cố định, nên thêm ngày mới thì các trái cũ vẫn ở nguyên chỗ.
        let blobs = Self.canopies[stage]
        var spots: [CherryFeast.Spot] = []
        var i = 0
        while spots.count < min(recent, Self.mostFruits), i < 4000 {
            let blob = blobs[i % blobs.count], a = ChristmasArt.noise(i * 3 + 11) * 2 * .pi, far = blob.r * 0.8 * sqrt(ChristmasArt.noise(i * 7 + 5))
            let spot = CherryFeast.Spot(x: blob.x + far * cos(a), y: blob.y + far * sin(a)), gap = i < 1500 ? 15.0 : i < 3000 ? 10 : 0
            if spots.allSatisfy({ hypot($0.x - spot.x, $0.y - spot.y) >= gap }) { spots.append(spot) }
            i += 1
        }
        fruits = spots
    }

    var canopy: [Blob] { Self.canopies[stage] }
    var trunk: (width: Double, height: Double) { [(6, 62), (9, 72), (14, 84), (20, 88)][stage] }
    func covers(_ spot: CherryFeast.Spot) -> Bool { canopy.contains { hypot($0.x - spot.x, $0.y - spot.y) <= $0.r } }

    private static let canopies: [[Blob]] = [
        [Blob(x: 0, y: 78, r: 21), Blob(x: -15, y: 66, r: 14), Blob(x: 14, y: 68, r: 14)],
        [Blob(x: 0, y: 96, r: 29), Blob(x: -26, y: 78, r: 21), Blob(x: 25, y: 81, r: 21)],
        [Blob(x: 0, y: 112, r: 35), Blob(x: -37, y: 90, r: 27), Blob(x: 35, y: 93, r: 27), Blob(x: 0, y: 86, r: 25)],
        [Blob(x: 0, y: 124, r: 39), Blob(x: -48, y: 100, r: 31), Blob(x: 46, y: 103, r: 31), Blob(x: -20, y: 92, r: 27), Blob(x: 22, y: 90, r: 27), Blob(x: -70, y: 82, r: 17)],
    ]
}

/// Màu của vườn đổi liền mạch theo giờ: ngả theo màu chân trời, tối dần về đêm.
private struct GardenLight {
    let hour: Double
    private var dark: Double { Sky.darkness(hour) }
    var isNight: Bool { dark > 0.4 }

    func callAsFunction(_ hex: UInt32) -> Color {
        let base = SIMD3(Double(hex >> 16 & 255), Double(hex >> 8 & 255), Double(hex & 255)) / 255, air = Sky.at(hour).bottom, haze = 0.14 + 0.2 * dark
        let c = base * (1 - 0.5 * dark) * (1 - haze) + air * haze
        return Color(red: c.x, green: c.y, blue: c.z)
    }
}

/// Đồi, hàng cherry xa, hàng rào và thảm cỏ. Đứng yên nên chỉ vẽ một lần.
struct GardenLand: View {
    let hour: Double
    var isTet = false
    static func ground(_ size: CGSize) -> Double { size.height - 34 }

    var body: some View {
        Canvas { context, size in
            let light = GardenLight(hour: hour), ground = Self.ground(size), cell = 3.0
            func box(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ hex: UInt32) {
                context.fill(Path(CGRect(x: x, y: y, width: w + 0.2, height: h + 0.2)), with: .color(light(hex)))
            }
            func hill(_ base: Double, _ swing: Double, _ length: Double, _ shift: Double, _ hex: UInt32, _ crest: UInt32) {
                for x in stride(from: 0.0, to: size.width, by: cell) {
                    let y = ((base - swing * sin(x / length + shift)) / cell).rounded() * cell
                    box(x, y, cell, size.height - y, hex)
                    box(x, y, cell, cell, crest)
                }
            }
            hill(ground - 52, 12, 62, 2.2, 0x8DB3A0, 0xA5C5B0)
            hill(ground - 34, 9, 48, 0.4, 0x8FB878, 0xA9CC8C)
            // Hàng cherry xa đang nở hoa.
            for i in 0..<9 {
                let x = size.width * (Double(i) + 0.5) / 9 + 10 * ChristmasArt.noise(i), foot = ground - 24, half = 3 + Int(ChristmasArt.noise(i + 40) * 2)
                box(x - 1.5, foot - 9, 3, 11, 0x7A5644)
                for (row, w) in [half - 1, half, half, half - 2].enumerated() {
                    // Tết thì mai vàng nở xen giữa hàng cherry.
                    let petals: [UInt32] = isTet && i % 2 == 0 ? [0xD99A1E, 0xF0B429, 0xF9CB45, 0xFDE38A] : [0xD98CA6, 0xE8A3B8, 0xF2BDCB, 0xF9D5DD]
                    box(x - Double(w) * cell, foot - 9 - Double(row + 1) * cell, Double(w) * 2 * cell, cell, petals[row])
                }
            }
            hill(ground - 14, 5, 36, 1.4, 0x7DAC63, 0x9AC67A)
            // Hàng rào gỗ.
            let rail = ground - 9
            for y in [rail - 9, rail - 3] { box(0, y, size.width, 2.5, 0xB98C62) }
            for x in stride(from: 9.0, to: size.width, by: 27) {
                box(x, rail - 14, 5, 18, 0xC99B6E)
                box(x + 3.5, rail - 14, 1.5, 18, 0x9A6F4B)
            }
            hill(ground, 2.5, 27, 0, 0x6B9C50, 0x8CBD68)
            // Cỏ và hoa dại.
            for i in 0..<46 {
                let x = ChristmasArt.noise(i + 300) * size.width, y = ground + 6 + ChristmasArt.noise(i + 900) * 26
                if i % 4 == 0 {
                    box(x, y, 3, 3, [0xFFFFFF, 0xF5C451, 0xF2A7BC][i / 4 % 3])
                } else {
                    box(x, y - 3, 2, 5, 0x558541)
                    box(x + 3, y - 1, 2, 3, 0x558541)
                }
            }
            if isTet { drawPole(context, size, box) }
        }
        .accessibilityHidden(true)
    }

    /// Cây nêu giữa vườn, hai dây đèn lồng rủ sang mép trái và sang cây cherry. Đèn tự sáng nên không tối theo trời.
    private func drawPole(_ context: GraphicsContext, _ size: CGSize, _ box: (Double, Double, Double, Double, UInt32) -> Void) {
        let ground = Self.ground(size), x = size.width * 0.33, top = 72.0
        for y in stride(from: top, to: ground + 4, by: 3) { box(x, y, 3, 3, Int(y - top) % 24 == 0 ? 0x5F7A35 : 0x93AE55) }
        for (i, w) in [3.0, 9, 15, 9].enumerated() { box(x + 1.5 - w / 2, top - 9 + Double(i) * 3, w, 3, 0x7FA04A) }
        for (from, to, sag) in [(CGPoint(x: x, y: top + 6), CGPoint(x: -14, y: top + 16), 20.0), (CGPoint(x: x, y: top + 6), CGPoint(x: size.width * 0.68, y: ground - 74), 22)] {
            func rope(_ q: Double) -> CGPoint { CGPoint(x: from.x + (to.x - from.x) * q, y: from.y + (to.y - from.y) * q + 4 * sag * q * (1 - q)) }
            for k in 0..<60 { let p = rope(Double(k) / 60); box(p.x, p.y, 2, 1.5, 0x8A5A3A) }
            for q in [0.22, 0.48, 0.74] {
                let p = rope(q)
                for (dx, dy, w, h, hex) in [(-2.0, 1.0, 4.0, 2.0, 0xF5C451 as UInt32), (-5, 3, 10, 9, 0xD9252F), (-3, 3, 2, 9, 0xF4574F), (-6, 5, 12, 5, 0xD9252F), (-1, 5, 2, 5, 0xFFD968), (-2, 12, 4, 2, 0xF5C451), (-0.5, 14, 1, 5, 0xF5C451)] {
                    context.fill(Path(CGRect(x: p.x + dx, y: p.y + dy, width: w, height: h)), with: .color(Color(hex: hex)))
                }
            }
        }
    }
}

/// Vẽ cây; gốc cây ở giữa cạnh dưới khung.
struct CherryTreeView: View {
    let tree: CherryTree
    let hour: Double
    var isTet = false
    static let size = CGSize(width: 200, height: 172)

    var body: some View {
        Canvas { context, size in
            let light = GardenLight(hour: hour), cell = 4.0
            func box(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ hex: UInt32) {
                context.fill(Path(CGRect(x: size.width / 2 + x, y: size.height - y - h, width: w + 0.2, height: h + 0.2)), with: .color(light(hex)))
            }
            // Thân bè ra ở gốc, cành vươn tới từng cụm lá.
            let (w, tall) = tree.trunk
            box(-w * 0.9, 0, w * 1.8, 5, 0x6B4636)
            box(-w / 2, 0, w, tall, 0x7A5140)
            box(w / 2 - w * 0.35, 0, w * 0.35, tall, 0x5C3A2D)
            for blob in tree.canopy where abs(blob.x) > 6 {
                for step in 0..<12 {
                    let q = Double(step) / 11, from = tall * 0.55
                    box((blob.x * q / 3).rounded() * 3 - 2, from + (blob.y - from) * q * q, max(3, w * 0.4), 6, 0x6B4636)
                }
            }
            for y in stride(from: 40.0, to: size.height, by: cell) {
                for x in stride(from: -size.width / 2, to: size.width / 2, by: cell) {
                    let id = Int(x / cell) * 131 + Int(y / cell) * 57 + 9000, grain = ChristmasArt.noise(id), cx = x + cell / 2, cy = y + cell / 2
                    // Cụm nào phủ sâu nhất thì quyết định sáng tối của ô.
                    guard let near = tree.canopy.map({ b in (depth: b.r - hypot(b.x - cx, b.y - cy) + grain * 3 - 1.5, tone: (cy - b.y - 0.6 * (cx - b.x)) / b.r) }).max(by: { $0.depth < $1.depth }),
                        near.depth > 0 else { continue }
                    let shade = near.tone + (grain - 0.5) * 0.5
                    let isFlower = ChristmasArt.noise(id + 7) < 0.12 + 0.5 * tree.bloom
                    box(x, y, cell, cell, isFlower ? (shade > 0.35 ? 0xFBDDE4 : shade > -0.3 ? 0xF2B3C4 : 0xD98CA6) : (shade > 0.4 ? 0x8FBF62 : shade > -0.25 ? 0x679A48 : 0x47753A))
                }
            }
            for (i, f) in tree.fruits.enumerated() {
                let twin = i % 3 == 1
                box(f.x, f.y + 3, 1.5, 6, 0x3F5E2C)
                box(f.x - 4, f.y - 4, 8, 8, 0xC4243A)
                box(f.x - 3, f.y - 5, 6, 10, 0xD9304A)
                box(f.x - 2, f.y + 1, 2, 2, 0xFFE3E8)
                if twin { box(f.x + 5, f.y - 7, 6, 7, 0xC4243A); box(f.x + 6, f.y - 2, 1.5, 1.5, 0xFFE3E8) }
            }
            guard isTet else { return }
            // Bao lì xì treo dưới từng cụm lá, bánh chưng đặt cạnh gốc; tô sáng hơn cảnh để đêm vẫn thấy.
            func bright(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ hex: UInt32) {
                context.fill(Path(CGRect(x: size.width / 2 + x, y: size.height - y - h, width: w, height: h)), with: .color(Color(hex: hex)))
            }
            for blob in tree.canopy where abs(blob.x) > 6 {
                let y = blob.y - blob.r * 0.75
                bright(blob.x, y - 8, 1, 10, 0xF5C451)
                bright(blob.x - 4, y - 20, 9, 13, 0xD9252F)
                bright(blob.x - 4, y - 10, 9, 3, 0xA9151F)
                bright(blob.x - 1, y - 15, 3, 3, 0xFFD968)
            }
            for x in [w + 5, w + 20] {
                bright(x, 0, 13, 13, 0x1F4A26)
                bright(x + 1, 1, 11, 11, 0x35703A)
                for k in [3.0, 8] {
                    bright(x + k, 0, 1.5, 13, 0xF0E2B0)
                    bright(x, k, 13, 1.5, 0xF0E2B0)
                }
            }
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .accessibilityHidden(true)
    }
}

/// Vườn cherry ở đầu trang Home, ngoài mùa Giáng sinh. Trời theo giờ thật; chạm thì cây rung, cherry văng xuống cho tứ linh ăn
/// và hôm nay được tính là đã hái.
struct CherryGarden: View {
    @AppStorage("playerName") private var playerName = ""
    @AppStorage("cherryDays.v1") private var rawDays = ""
    @Environment(\.showsBeasts) private var showsBeasts
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(Season.key, store: Shared.defaults) private var festive = true
    @State private var visible = false
    @State private var width = 0.0
    @State private var taps = 0
    @State private var story: String?
    /// Lời chúc trong bao lì xì, được nói trước câu kể chuyện của tứ linh.
    @State private var wish: String?
    @State private var ripening = 0.0

    private static let height = 204.0
    private var foot: CGPoint { CGPoint(x: width * 0.68, y: Self.height - 25) }

    var body: some View {
        let now = Date(), parts = Calendar.current.dateComponents([.hour, .minute], from: now)
        let hour = Double(parts.hour ?? 9) + Double(parts.minute ?? 0) / 60
        let isPicked = CherryDays.hasToday(rawDays), recent = CherryDays.recent(rawDays), total = CherryDays.total(rawDays)
        let tree = CherryTree(total: total, recent: recent)
        let tet = Season.daysToTet(now, isAllowed: festive)
        ZStack(alignment: .topLeading) {
            SkyView(hour: hour, arc: 0.24)
            // Pháo hoa từ tối giao thừa tới hết mùng 3.
            if let tet, (-2...1).contains(tet), hour >= 18 || (hour < 5 && tet < 1) { fireworks }
            GardenLand(hour: hour, isTet: tet != nil)
            CherryTreeView(tree: tree, hour: hour, isTet: tet != nil)
                .overlay {
                    // Trái của hôm nay vừa chín thì lóe sáng.
                    if ripening > 0, let new = tree.fruits.last {
                        CherrySparkles(progress: ripening).frame(width: 60, height: 60)
                            .position(x: CherryTreeView.size.width / 2 + new.x, y: CherryTreeView.size.height - new.y)
                    }
                }
                .keyframeAnimator(initialValue: 0.0, trigger: reduceMotion ? 0 : taps) { view, angle in
                    view.rotationEffect(.degrees(angle), anchor: .bottom)
                } keyframes: { _ in
                    KeyframeTrack {
                        for swing in [2.6, -2, 1.3, -0.7, 0] { CubicKeyframe(swing, duration: 0.11) }
                    }
                }
                .position(x: foot.x, y: foot.y - CherryTreeView.size.height / 2)
            air(Daylight(now))
            if showsBeasts {
                let crown = tree.canopy[0]
                CherryMeadow(form: nil, setting: .garden(crown: CGPoint(x: foot.x + crown.x, y: foot.y - crown.y), reach: crown.r * 0.7)) { line in
                    story = line
                    pick()
                }
            }
            let name = playerName.trimmingCharacters(in: .whitespacesAndNewlines), who = name.isEmpty ? String(localized: "bạn") : name
            VStack(alignment: .leading, spacing: 3) {
                Text(tet.map { Season.tetGreeting($0, name: who) } ?? BeastGreetingView.hello(now, name: who)).font(.heading(.title2, weight: .bold))
                Text(wish ?? story ?? (isPicked ? String(localized: "Đã hái \(recent) trái trong 3 tuần qua.") : recent == 0 && total > 0 ? String(localized: "Vườn vẫn đợi bạn. Chạm để hái cherry hôm nay.") : String(localized: "Chạm vào vườn để hái cherry hôm nay.")))
                    .font(.footnote.weight(.semibold))
                    .contentTransition(.opacity)
            }
            .foregroundStyle(.white)
            .shadow(color: Color(hex: 0x10243F).opacity(0.6), radius: 5, y: 2)
            .padding(.horizontal, 18).padding(.top, 14)
            .allowsHitTesting(false)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { pick() }
            .animation(.easeOut(duration: 0.25), value: wish ?? story)
        }
        .frame(height: Self.height)
        .clipped()
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.ink).frame(height: 1) }
        .onGeometryChange(for: Double.self) { $0.size.width } action: { width = $0 }
        .contentShape(.rect)
        .simultaneousGesture(TapGesture().onEnded {
            taps += 1
            pick()
        })
        .sensoryFeedback(.impact(weight: .medium), trigger: taps)
        .onVisible($visible)
        .task(id: wish) {
            guard wish != nil, (try? await Task.sleep(for: .seconds(5))) != nil else { return }
            wish = nil
        }
        .task(id: story) {
            guard story != nil, (try? await Task.sleep(for: .seconds(5))) != nil else { return }
            story = nil
        }
    }

    private func pick() {
        guard !CherryDays.hasToday(rawDays) else { return }
        rawDays = CherryDays.markingToday(rawDays)
        // Trái đầu tiên của ngày Tết thì mở bao lì xì.
        if Season.daysToTet(Date(), isAllowed: festive) != nil { wish = Season.tetWishes.randomElement() }
        guard !reduceMotion else { return }
        ripening = 0.01
        withAnimation(.easeOut(duration: 0.9)) { ripening = 1 } completion: { ripening = 0 }
    }

    private var fireworks: some View {
        CoreLoop(key: "fireworks", speed: visible && !reduceMotion ? 1 : 0) { layer, size, _ in
            for (i, hex) in ([0xFF6B6B, 0xFFD968, 0x8BE0FF, 0xFF9AD5] as [UInt32]).enumerated() {
                let center = CGPoint(x: size.width * (0.14 + 0.24 * Double(i)), y: 74 + 26 * ChristmasArt.noise(i + 70))
                for k in 0..<20 {
                    let spark = CALayer(), fly = CAKeyframeAnimation(keyPath: "position"), fade = CAKeyframeAnimation(keyPath: "opacity")
                    let a = Double(k % 10) / 10 * 2 * .pi + (k < 10 ? 0 : 0.31), far = k < 10 ? 34.0 : 19
                    func at(_ q: Double) -> CGPoint { CGPoint(x: center.x + far * q * cos(a), y: center.y + far * q * sin(a) + 12 * q * q) }
                    // Nổ trong một phần tư đầu của vòng 6 giây, còn lại tối.
                    fly.values = [at(0), at(0.7), at(1), at(1.1), at(1.1)]
                    fly.keyTimes = [0, 0.06, 0.14, 0.24, 1]
                    fade.values = [0, 1, 1, 0, 0]
                    fade.keyTimes = [0, 0.01, 0.12, 0.24, 1]
                    spark.bounds = CGRect(x: 0, y: 0, width: 3, height: 3)
                    spark.position = center
                    spark.opacity = 0
                    spark.backgroundColor = UIColor(Color(hex: k < 10 ? hex : 0xFFF3C4)).cgColor
                    spark.loop(fly, every: 6, offset: Double(i) * 1.7)
                    spark.loop(fade, every: 6, offset: Double(i) * 1.7)
                    layer.addSublayer(spark)
                }
            }
        }
        .allowsHitTesting(false)
    }

    /// Cánh hoa bay cả ngày; ban ngày có bướm, chập tối và đêm có đom đóm.
    @ViewBuilder private func air(_ part: Daylight) -> some View {
        Snowfall(color: UIColor(Color(hex: 0xF9CBD6)).withAlphaComponent(0.85), count: 14, side: 3)
        let isDim = part == .dusk || part == .night || part == .dawn
        CoreLoop(key: isDim ? "fireflies" : "butterflies", speed: visible && !reduceMotion ? 1 : 0) { layer, size, _ in
            for i in 0..<(isDim ? 9 : 3) {
                let mover = CALayer(), drift = CAKeyframeAnimation(keyPath: "position"), seed = i * 17 + 60
                let center = CGPoint(x: size.width * (0.06 + 0.88 * ChristmasArt.noise(seed)), y: size.height * (0.45 + 0.38 * ChristmasArt.noise(seed + 1)))
                let (rx, ry) = isDim ? (16.0, 9.0) : (46.0, 17.0)
                drift.values = (0...24).map { k in
                    let a = Double(k) / 24 * 2 * .pi
                    return CGPoint(x: center.x + rx * sin(a), y: center.y + ry * sin(2 * a + Double(i)))
                }
                mover.position = center
                mover.loop(drift, every: isDim ? 9 + Double(i) : 13 + Double(i) * 3, offset: Double(i) * 2.3)
                if isDim {
                    let glow = CAKeyframeAnimation(keyPath: "opacity")
                    glow.values = [0.1, 1, 0.1]
                    mover.bounds = CGRect(x: 0, y: 0, width: 3, height: 3)
                    mover.backgroundColor = UIColor(Color(hex: 0xFFE98A)).cgColor
                    mover.loop(glow, every: 2.2 + Double(i % 4) * 0.5, offset: Double(i) * 0.7)
                } else {
                    let color = UIColor(Color(hex: [0xFFF3C4, 0xF7A6BC, 0xBFE3F5][i])).cgColor
                    for side in [-1.0, 1] {
                        let wing = CALayer(), flap = CAKeyframeAnimation(keyPath: "transform.scale.x")
                        wing.anchorPoint = CGPoint(x: side < 0 ? 1 : 0, y: 0.5)
                        wing.frame = CGRect(x: side < 0 ? -4 : 0, y: -2.5, width: 4, height: 5)
                        wing.backgroundColor = color
                        flap.values = [1, 0.25, 1]
                        wing.loop(flap, every: 0.36)
                        mover.addSublayer(wing)
                    }
                }
                layer.addSublayer(mover)
            }
        }
        .allowsHitTesting(false)
    }
}

private struct CherrySparkles: View, Animatable {
    var progress: Double
    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        Canvas { ctx, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let ruby = Color(light: 0xC92A3E, dark: 0xEE4C62)
            for i in 0..<8 {
                let a = Double(i) * .pi / 4.0 + 0.2
                let r = 8.0 + progress * 16.0
                let pt = CGPoint(x: center.x + cos(a) * r, y: center.y + sin(a) * r)
                let s = max(0.5, (1.0 - progress) * 4.0)
                ctx.fill(Path(CGRect(x: pt.x - s / 2, y: pt.y - s / 2, width: s, height: s)), with: .color(ruby.opacity(1.0 - progress)))
            }
        }
        .allowsHitTesting(false)
    }
}
