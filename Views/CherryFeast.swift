import SwiftUI

/// Một màn diễn trên bãi cỏ. Con nào cũng diễn được mọi kiểu; kiểu, tốc độ, số miếng cắn và cách ăn mừng đều bốc ngẫu nhiên lúc bắt đầu,
/// còn `frame(at:)` là hàm thuần theo thời gian. Độ cao tính từ mặt đất lên, đơn vị point.
struct CherryFeast {
    enum Style: CaseIterable {
        case swoop, roast, juggle, shell, chase, toss
        /// Chạy tới thì trái đã bị giật mất; đi dạo, không có cherry.
        case robbed, stroll
        static let meals: [Style] = [.swoop, .roast, .juggle, .shell, .chase, .toss]
    }
    enum Joy: CaseIterable { case hop, flip, dance, calm }
    struct Spot: Equatable { var x, y: Double }
    struct Frame {
        var x, lift: Double
        var facesLeft: Bool
        var stride = 0.0, tilt = 0.0
        /// nil khi đã ăn hết.
        var cherry: Spot?
        /// 0–1: lửa, khói, vụn và trái tim. nil thì không vẽ.
        var fire, smoke, crumbs, love: Double?
        /// Phần đã ăn, 0–1.
        var eaten = 0.0
    }
    /// Những thứ bốc thăm cho mỗi màn.
    struct Dice {
        var pace = 1.0, bites = 3, touches = 2, air = 50.0, roll = 50.0, gap = 0.3
        var joy = Joy.hop

        static func throwing(using g: inout some RandomNumberGenerator) -> Dice {
            Dice(
                pace: .random(in: 0.85...1.2, using: &g), bites: .random(in: 1...4, using: &g), touches: .random(in: 1...4, using: &g),
                air: .random(in: 42...54, using: &g), roll: .random(in: 30...80, using: &g), gap: .random(in: 0.22...0.45, using: &g),
                joy: Joy.allCases.randomElement(using: &g)!)
        }
    }

    static let ceiling = 84.0, pixel = 2.2
    private static let ground = 8.0

    let beast: Beast, style: Style, dice: Dice
    /// Chỗ đứng lúc đầu, chỗ cherry rơi và chỗ dừng chân sau cùng.
    let home, target, rest: Double
    /// So với chỗ chân chạm đất, khi mặt quay sang phải.
    let mouth, head: Spot
    private let back: Spot
    private let dir, stand, roll, arrive, lag, leaves: Double
    let biteTimes: [Double]
    /// Độ cao cherry bắt đầu rơi, ở ngoài mép trên của cảnh.
    private let sky: Double
    /// Chỗ trái rời cành; nil thì rơi thẳng từ trên trời.
    private let source: Spot?
    /// Tính theo giây thật.
    let duration: Double

    init(_ beast: Beast, style: Style, form: Int, home: Double, target wanted: Double, rest: Double, width: Double = .infinity, sky: Double = Self.ceiling + 12, source: Spot? = nil, dice: Dice = Dice()) {
        (self.beast, self.style, self.dice, self.home, self.rest, self.sky, self.source) = (beast, style, dice, home, rest, source?.y ?? sky, source)
        let rows = beast.dressedRows(form: form).map(Array.init), size = Self.pixel * (form == 0 ? 0.8 : 1)
        // Mắt ngoài cùng bên phải, vì Huyền Vũ còn có đầu rắn.
        let eye = rows.enumerated().flatMap { y, row in row.indices.filter { row[$0] == "E" }.map { (x: $0, y: y) } }.max { ($0.x, $0.y) < ($1.x, $1.y) } ?? (12, 2)
        let lips = min(rows.count - 1, eye.y + 1)
        func x(_ column: Int) -> Double { (Double(column) + 0.5 - Double(Beast.width) / 2) * size }
        func y(_ row: Int) -> Double { Double(rows.count - row + beast.legLength) * size }
        func top(_ column: Int) -> Double { y(rows.firstIndex { $0[column] != "." } ?? 0) }
        let mouth = Spot(x: x((rows[lips].lastIndex { $0 != "." } ?? eye.x) + 2), y: y(lips) - size / 2)
        let head = Spot(x: x(eye.x), y: top(eye.x)), back = Spot(x: x(6), y: top(6))
        let dir = wanted >= home ? 1.0 : -1

        // Giữ cả trái cherry lẫn chỗ nó lăn tới nằm trong khung.
        let margin = 14.0, shift = dir * (style == .shell ? mouth.x - back.x : style == .juggle ? mouth.x - head.x : 0)
        let target = min(width - margin - max(0, shift), max(margin - min(0, shift), wanted))
        let roll = style == .chase ? dir * min(dice.roll, dir > 0 ? width - margin - target : target - margin) : 0
        let stand = switch style {
        case .swoop, .toss, .chase: target + roll - dir * mouth.x
        case .robbed: target - dir * (mouth.x + 14)
        case .roast: target - dir * (mouth.x + 26)
        case .juggle: target - dir * head.x
        case .shell: target - dir * back.x
        case .stroll: home
        }
        let arrive: Double, first: Double?
        switch style {
        case .swoop: (arrive, first) = (0.95, 1.05)
        case .roast: (arrive, first) = (0.85, 1.95)
        case .juggle: (arrive, first) = (0.6, 0.6 + 0.5 * Double(dice.touches) + 0.45)
        case .shell: (arrive, first) = (0.9, 2.1)
        case .chase: (arrive, first) = (1.9, 2.05)
        case .toss: (arrive, first) = (0.85, 1.9)
        case .robbed: (arrive, first) = (1.15, nil)
        case .stroll: (arrive, first) = (0, nil)
        }
        let bites = first.map { t in (0..<dice.bites).map { t + Double($0) * dice.gap } } ?? []
        // Ở xa thì chạy lâu hơn chứ không vụt đi, và cherry chờ thêm chừng đó.
        // Trời cao hơn thì cherry cũng rơi lâu hơn, vẫn cùng một gia tốc.
        let lag = style == .stroll ? 0 : max(0, abs(stand - home) / 180 - arrive, 0.6 * (sqrt(self.sky / (Self.ceiling + 12)) * 1.05 - 1))
        let done = bites.last ?? (style == .robbed ? 1.3 : -0.1), pause = style == .stroll && dice.joy == .calm ? 0.1 : style == .swoop ? 0.25 : 0.85
        (self.mouth, self.head, self.back, self.dir, self.target, self.roll, self.stand, self.arrive, self.lag) = (mouth, head, back, dir, target, roll, stand, arrive, lag)
        biteTimes = bites.map { ($0 + lag) / dice.pace }
        leaves = done + pause
        duration = (lag + done + pause + max(0.75, abs(rest - stand) / (style == .stroll ? 24 : 90))) / dice.pace
    }

    func frame(at seconds: Double) -> Frame {
        let whole = seconds * dice.pace, t = whole - lag, end = duration * dice.pace - lag
        let first = (biteTimes.first ?? 0) * dice.pace - lag, last = biteTimes.last.map { $0 * dice.pace - lag }
        let go = arrive == 0 ? 1 : Self.ease(whole, 0, lag + arrive), out = Self.ease(t, leaves, end)
        let isLeaving = t >= leaves
        var f = Frame(x: stand + (home - stand) * (1 - go) + (rest - stand) * out, lift: 0, facesLeft: (isLeaving ? rest - stand : dir) < 0)
        f.stride = (abs(f.x - home) + 1000) / 16
        let lips = Spot(x: stand + dir * mouth.x, y: mouth.y)

        var cherry: Spot?
        switch style {
        case .swoop:
            f.lift = max(0, dice.air - mouth.y) * go * (1 - out) + 9 * sin(.pi * go) + 6 * sin(.pi * out)
            f.stride = whole * 3
            let glide = Self.ease(t, -lag, arrive), from = source?.x ?? target
            cherry = Spot(x: from + (target - from) * glide + 3 * sin(t * 7) * (1 - go), y: dice.air + (sky - dice.air) * (1 - Self.ease(t, -lag, arrive)))
        case .roast:
            cherry = Spot(x: carry(t, to: target, floor: Self.ground, at: 0.5), y: fall(t, to: Self.ground, at: 0.5, rebound: 14))
            f.fire = Self.part(t, 0.95, 1.55)
            // Trái nướng chín nảy lên đúng miệng.
            if t > 1.6 { cherry = Self.arc(from: cherry!, to: lips, Self.linear(t, 1.6, first), height: 16) }
            f.smoke = last.flatMap { Self.part(t, $0 + 0.15, $0 + 0.75) }
        case .juggle:
            let top = head.y + 7, catches = first - 0.45, q = max(0, (t - 0.6) / 0.5), phase = q - q.rounded(.down)
            cherry = Spot(x: carry(t, to: target, floor: top, at: 0.6), y: t < 0.6 ? fall(t, to: top, at: 0.6, rebound: 0) : top + 22 * 4 * phase * (1 - phase))
            if t >= catches { cherry = Self.arc(from: Spot(x: target, y: top), to: lips, Self.linear(t, catches, first), height: 14) }
            if t > 0.6, t < catches { f.lift = 4 * abs(sin(.pi * q)) }
        case .shell:
            let seat = Spot(x: target, y: back.y + 6)
            cherry = Spot(x: carry(t - 0.35, to: target, floor: seat.y, at: 0.55), y: fall(t - 0.35, to: seat.y, at: 0.55, rebound: 10))
            if t > 1.3 { cherry = Self.arc(from: seat, to: Spot(x: lips.x, y: Self.ground), Self.linear(t, 1.3, 1.8), height: 5) }
        case .chase:
            let q = Self.linear(t, 0.4, 1.7)
            cherry = Spot(x: carry(t, to: target + roll * (1 - pow(1 - q, 2)), floor: Self.ground, at: 0.5), y: fall(t, to: Self.ground, at: 0.5, rebound: 16))
        case .toss:
            cherry = Spot(x: carry(t, to: target, floor: Self.ground, at: 0.5), y: fall(t, to: Self.ground, at: 0.5, rebound: 6))
            // Hất lên trời rồi nhún mình há miệng đón.
            if t > 1 { cherry = Self.arc(from: Spot(x: target, y: Self.ground), to: lips, Self.linear(t, 1, first), height: 48) }
            f.tilt = -16 * (Self.ease(t, 1, 1.25) - Self.ease(t, first - 0.1, first))
        case .robbed:
            // Lắc đầu tiếc rẻ.
            f.tilt = 9 * sin(6 * .pi * Self.linear(t, 1.25, 1.9))
        case .stroll:
            break
        }

        if let last {
            let taken = biteTimes.filter { seconds >= $0 }
            f.eaten = Double(taken.count) / Double(biteTimes.count)
            if t < last { f.cherry = cherry }
            if let bite = taken.last {
                let since = (seconds - bite) * dice.pace
                f.crumbs = Self.part(since, 0, 0.4)
                if since < 0.24 { f.tilt = 7 * sin(since / 0.24 * 2 * .pi) }
            }
            f.love = Self.part(t, last + 0.1, last + 0.95)
        }
        if style != .swoop, style != .robbed, let joy = Self.part(t, leaves - 0.75, leaves) {
            switch dice.joy {
            case .hop: f.lift += 8 * abs(sin(2 * .pi * joy))
            case .flip:
                f.lift += 20 * 4 * joy * (1 - joy)
                f.tilt = -360 * Self.ease(joy, 0, 1)
            case .dance:
                if Int(joy * 4) % 2 == 1 { f.facesLeft.toggle() }
                f.lift += 3 * abs(sin(4 * .pi * joy))
            case .calm: break
            }
        }
        return f
    }

    var bitePoint: Spot {
        switch style {
        case .swoop: Spot(x: target, y: dice.air)
        case .shell, .chase: Spot(x: stand + dir * mouth.x, y: Self.ground)
        default: Spot(x: stand + dir * mouth.x, y: mouth.y)
        }
    }

    /// Câu kể lại dưới tiêu đề.
    var caption: String {
        let name = beast.name
        return switch style {
        case .swoop: String(localized: "\(name) sà lên đớp cherry giữa không trung.")
        case .roast: String(localized: "\(name) phun lửa nướng cherry rồi mới ăn.")
        case .juggle: String(localized: "\(name) tâng cherry bằng đầu rồi mới ăn.")
        case .shell: String(localized: "\(name) hứng cherry trên lưng rồi gặm.")
        case .chase: String(localized: "\(name) đuổi theo trái cherry đang lăn.")
        case .toss: String(localized: "\(name) hất cherry lên trời rồi há miệng đón.")
        case .robbed: String(localized: "\(name) tới chậm, cherry bị giật mất rồi.")
        case .stroll: ""
        }
    }

    static func linear(_ t: Double, _ a: Double, _ b: Double) -> Double { min(1, max(0, (t - a) / (b - a))) }
    static func ease(_ t: Double, _ a: Double, _ b: Double) -> Double { let q = linear(t, a, b); return q * q * (3 - 2 * q) }
    private static func part(_ t: Double, _ a: Double, _ b: Double) -> Double? { t >= a && t < b ? (t - a) / (b - a) : nil }
    /// Rơi từ trên khung xuống, chạm lúc `at`, nảy lên một lần rồi nằm yên.
    private func fallTime(to floor: Double, at hit: Double) -> Double { hit * sqrt((sky - floor) / (Self.ceiling + 12 - floor)) }
    /// Trái văng ngang từ cành tới `x` trong lúc rơi.
    private func carry(_ t: Double, to x: Double, floor: Double, at hit: Double) -> Double {
        guard let source else { return x }
        let length = fallTime(to: floor, at: hit)
        return source.x + (x - source.x) * Self.linear(t, hit - length, hit)
    }
    private func fall(_ t: Double, to floor: Double, at hit: Double, rebound: Double) -> Double {
        let length = fallTime(to: floor, at: hit)
        if t < hit { return floor + (sky - floor) * (1 - pow(max(0, t - hit + length) / length, 2)) }
        let q = Self.linear(t, hit, hit + 0.4)
        return floor + rebound * 4 * q * (1 - q)
    }
    private static func arc(from a: Spot, to b: Spot, _ q: Double, height: Double) -> Spot {
        Spot(x: a.x + (b.x - a.x) * q, y: a.y + (b.y - a.y) * q + height * 4 * q * (1 - q))
    }
}

/// Bãi chơi của tứ linh, trên cỏ hoặc trong làng tuyết. Chạm chỗ nào thì cherry rơi chỗ đó, một trong hai con gần nhất ra ăn theo kiểu bốc thăm.
/// Không ai chạm thì lâu lâu có con tự đi dạo, hoặc một trái tự rụng. Giữa hai màn, đồng hồ dừng hẳn để đỡ tốn pin.
struct CherryMeadow: View {
    /// nil thì mỗi lần rơi một loại bất kỳ.
    let form: CherryForm?
    enum Setting {
        /// Dải cỏ thấp trong một khung.
        case strip
        /// Cả cảnh lớn: bốn con đứng so le và thong thả đi dạo suốt.
        case snow
        /// Cherry văng ra từ tán cây; tâm tán tính theo khung hình.
        case garden(crown: CGPoint, reach: Double)
        var isScene: Bool { if case .strip = self { false } else { true } }
    }
    var setting = Setting.strip
    /// Đổi số thì thả một trái ở chỗ bất kỳ.
    var serves = 0
    /// Chỉ gọi khi người dùng thả; trái tự rụng thì không.
    let onFeed: (String) -> Void

    @Environment(\.looks) private var looks
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var acts: [Act] = []
    @State private var places = Self.scatter()
    @State private var lastStyle: CherryFeast.Style?
    @State private var width = 0.0
    @State private var height = 0.0
    @State private var visible = false
    @State private var drops = 0

    private struct Act: Identifiable {
        let id = UUID()
        let feast: CherryFeast, form: CherryForm, start: Date
    }
    private struct Place { var share: Double, facesLeft: Bool }

    /// Mỗi lần mở là một đội hình khác.
    private static func scatter() -> [Beast: Place] {
        let shares = [0.12, 0.37, 0.62, 0.86].map { $0 + .random(in: -0.05...0.05) }.shuffled()
        return Dictionary(uniqueKeysWithValues: zip(Beast.allCases, shares.map { Place(share: $0, facesLeft: .random()) }))
    }

    private static let sceneScale = 2.5 / CherryFeast.pixel
    private var scale: Double { isScene ? Self.sceneScale : 1 }
    /// Bề ngang tính theo đơn vị của `CherryFeast`.
    private var span: Double { width / scale }
    private func ground(_ beast: Beast, _ height: Double) -> Double {
        isScene ? (height - 20 + Double(Beast.allCases.firstIndex(of: beast)!) * 5) / scale : height - 3
    }

    private var shadow: Color {
        switch setting {
        case .strip: Theme.ink.opacity(0.16)
        case .snow: Color(hex: 0x6E93B5).opacity(0.45)
        case .garden: Color(hex: 0x1E3A1C).opacity(0.35)
        }
    }
    private func act(_ beast: Beast) -> Act? { acts.first { $0.feast.beast == beast } }
    /// Chỗ con vật đang ở, kể cả khi đang đi dạo dở.
    private func spot(_ beast: Beast) -> Double {
        act(beast).map { $0.feast.frame(at: Date().timeIntervalSince($0.start)).x } ?? span * (places[beast]?.share ?? 0.5)
    }
    private func image(_ beast: Beast, _ pose: Int) -> Image {
        Image(uiImage: BeastSprite.image(beast, looks[beast] ?? Look(), stride: Double(pose) / 12, facesLeft: false, isDark: scheme == .dark)).interpolation(.none)
    }

    var body: some View {
        // Chỉ dựng đủ 12 dáng cho con đang diễn.
        let reels = Dictionary(uniqueKeysWithValues: Beast.allCases.map { b in
            (b, (0..<(acts.contains { $0.feast.beast == b } ? 12 : 1)).map { image(b, $0) })
        })
        TimelineView(.animation(minimumInterval: 1 / 40, paused: acts.isEmpty || !visible)) { timeline in
            Canvas { context, size in
                if !isScene { drawGrass(context, size: size, ground: size.height - 3) }
                var context = context
                context.scaleBy(x: scale, y: scale)
                for beast in Beast.allCases {
                    let act = act(beast), ground = ground(beast, size.height)
                    let f = act.map { $0.feast.frame(at: max(0, timeline.date.timeIntervalSince($0.start))) }
                        ?? .init(x: span * (places[beast]?.share ?? 0.5), lift: 0, facesLeft: places[beast]?.facesLeft ?? false)
                    drawBeast(context, reels[beast]!, f, ground: ground)
                    if let act { drawFeast(context, act, f, ground: ground) }
                }
            } symbols: {
                ForEach(CherryForm.allCases) { CherryArt(form: $0, size: 24).tag($0) }
            }
        }
        .frame(height: isScene ? nil : CherryFeast.ceiling)
        .clipped()
        .onGeometryChange(for: CGSize.self) { $0.size } action: { (width, height) = ($0.width, $0.height) }
        .onVisible($visible)
        .contentShape(.rect)
        .onTapGesture { serve(at: $0.x / scale) }
        .onChange(of: serves) { serve(at: nil) }
        .task(id: visible && !reduceMotion) { await idle() }
        .sensoryFeedback(.impact(weight: .light), trigger: isScene ? 0 : drops)
        .accessibilityElement()
        .accessibilityLabel("Thả cherry cho tứ linh")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { serve(at: nil) }
    }

    // MARK: Bốc thăm

    /// Đang đi dạo thì vẫn gọi ra ăn được.
    private var isScene: Bool { setting.isScene }
    private var free: [Beast] { Beast.allCases.filter { act($0).map { $0.feast.style == .stroll } ?? true } }

    private func serve(at x: Double?) {
        guard let caption = drop(at: x) else { return }
        drops += 1
        onFeed(caption)
    }

    /// Lâu lâu có chuyện xảy ra dù không ai chạm.
    private func idle() async {
        guard visible, !reduceMotion else { return }
        while true {
            try? await Task.sleep(for: .seconds(.random(in: isScene ? 0.4...2 : 2.5...6)))
            guard !Task.isCancelled else { return }
            let still = Beast.allCases.filter { act($0) == nil }
            guard still.count > (isScene ? 1 : 3), width > 0, !ProcessInfo.processInfo.isLowPowerModeEnabled else { continue }
            if Int.random(in: 0..<(isScene ? 9 : 4)) == 0 {
                _ = drop(at: nil)
            } else {
                for beast in still.shuffled().prefix(.random(in: 1...2)) { play(beast, .stroll, target: spot(beast)) }
            }
        }
    }

    /// Trả về câu kể, hoặc nil khi cả bốn con đều đang bận.
    private func drop(at x: Double?) -> String? {
        guard width > 0 else { return nil }
        let x = x ?? .random(in: 20...max(21, span - 20))
        let near = free.sorted { abs(spot($0) - x) < abs(spot($1) - x) }.prefix(2).shuffled()
        guard let eater = near.first else { return nil }
        let style = CherryFeast.Style.meals.filter { $0 != lastStyle }.randomElement()!
        lastStyle = style
        // Một phần sáu số lần, con thứ hai cũng nhắm trái đó nhưng tới chậm.
        if style == .swoop, near.count > 1 { play(near[1], .robbed, target: x) }
        return play(eater, style, target: x)
    }

    @discardableResult
    private func play(_ beast: Beast, _ style: CherryFeast.Style, target: Double) -> String {
        var generator = SystemRandomNumberGenerator()
        var source: CherryFeast.Spot?
        if case let .garden(crown, reach) = setting {
            source = .init(x: (crown.x + .random(in: -reach...reach)) / scale, y: ground(beast, height) - (crown.y + .random(in: -reach...reach) * 0.5) / scale)
        }
        let feast = CherryFeast(
            beast, style: style, form: (looks[beast] ?? Look()).form, home: spot(beast), target: target, rest: openSpot(for: beast, near: target), width: span, sky: isScene ? 215 : CherryFeast.ceiling + 12, source: source,
            dice: .throwing(using: &generator))
        guard !reduceMotion else { return feast.caption }
        let act = Act(feast: feast, form: form ?? [.single, .twin, .cluster, .golden].randomElement()!, start: Date())
        acts.removeAll { $0.feast.beast == beast }  // bỏ dở cuộc dạo
        acts.append(act)
        Task {
            try? await Task.sleep(for: .seconds(feast.duration))
            guard acts.contains(where: { $0.id == act.id }) else { return }
            places[beast] = Place(share: feast.rest / span, facesLeft: feast.frame(at: feast.duration).facesLeft)
            acts.removeAll { $0.id == act.id }
        }
        return feast.caption
    }

    /// Chỗ nghỉ tiếp theo: bốc vài chỗ quanh đó, lấy chỗ xa những con khác nhất.
    private func openSpot(for beast: Beast, near x: Double) -> Double {
        let others = Beast.allCases.filter { $0 != beast }.map { act($0)?.feast.rest ?? spot($0) }
        let options = (0..<6).map { _ in min(span - 24, max(24, x + .random(in: -120...120))) }
        return options.max { a, b in others.map { abs($0 - a) }.min()! < others.map { abs($0 - b) }.min()! }!
    }

    // MARK: Vẽ

    private func drawGrass(_ context: GraphicsContext, size: CGSize, ground: Double) {
        var blades = Path()
        blades.move(to: CGPoint(x: 0, y: ground))
        blades.addLine(to: CGPoint(x: size.width, y: ground))
        for i in 0..<Int(size.width / 23) {
            let x = Double(i) * 23 + Double(i * 7 % 11), tall = 3 + Double(i * 5 % 4)
            for lean in [-2.5, 0, 2.5] {
                blades.move(to: CGPoint(x: x, y: ground))
                blades.addLine(to: CGPoint(x: x + lean, y: ground - tall))
            }
        }
        context.stroke(blades, with: .color(Theme.recovery.opacity(0.6)), lineWidth: 1)
    }

    private func drawBeast(_ context: GraphicsContext, _ reel: [Image], _ f: CherryFeast.Frame, ground: Double) {
        let p = CherryFeast.pixel, shade = 26 - f.lift * 0.3
        context.fill(Path(CGRect(x: f.x - shade / 2, y: ground - 1, width: shade, height: 2)), with: .color(shadow))
        var c = context
        c.translateBy(x: f.x, y: ground - f.lift)
        c.scaleBy(x: f.facesLeft ? -1 : 1, y: 1)
        // Xoay quanh giữa thân, để lộn vòng không quẹt chân.
        c.translateBy(x: 0, y: -7 * p)
        c.rotate(by: .degrees(f.tilt))
        c.translateBy(x: 0, y: 7 * p)
        let pose = Int((f.stride - f.stride.rounded(.down)) * Double(reel.count)) % reel.count
        c.draw(reel[pose], in: CGRect(x: -10 * p, y: -16 * p, width: 20 * p, height: 16 * p))
    }

    private func drawFeast(_ context: GraphicsContext, _ act: Act, _ f: CherryFeast.Frame, ground: Double) {
        let feast = act.feast, away = f.facesLeft ? 1.0 : -1.0
        func square(_ x: Double, _ height: Double, _ side: Double, _ color: Color) {
            context.fill(Path(CGRect(x: x - side / 2, y: ground - height - side / 2, width: side, height: side)), with: .color(color))
        }
        if let cherry = f.cherry, let art = context.resolveSymbol(id: act.form) {
            var c = context
            c.translateBy(x: cherry.x, y: ground - cherry.y)
            // Mỗi miếng cắn khoét một vết tròn ở phía miệng.
            for i in 0..<Int(f.eaten * 4) {
                c.clip(to: Path(ellipseIn: CGRect(x: away * (10 - Double(i) * 6) - 7, y: -6 + Double(i) * 5 - 4, width: 14, height: 14)), options: .inverse)
            }
            c.draw(art, at: .zero)
        }
        let lips = CherryFeast.Spot(x: f.x - away * feast.mouth.x, y: f.lift + feast.mouth.y)
        if let fire = f.fire, let cherry = f.cherry {
            let reach = min(1, fire * 3), fade = min(1, (1 - fire) * 4)
            for i in 0..<14 {
                let q = (Double(i) / 14 + fire * 3).truncatingRemainder(dividingBy: 1)
                guard q < reach else { continue }
                let wobble = sin(Double(i) * 2.4 + fire * 30) * (1 + 5 * q)
                square(lips.x + (cherry.x - lips.x) * q, lips.y + (cherry.y - lips.y) * q + wobble, 3 + 3 * q, [Theme.amber, Theme.strain, Theme.heart][i % 3].opacity(fade))
            }
        }
        if let smoke = f.smoke {
            for i in 0..<4 { square(lips.x - away * Double(i) * 2, lips.y + smoke * (12 + Double(i) * 6), 3 + 2 * smoke, Theme.muted.opacity(0.7 * (1 - smoke))) }
        }
        if let crumbs = f.crumbs {
            for i in 0..<9 {
                let a = Double(i) * 0.7, reach = 5 + crumbs * (9 + Double(i % 3) * 4)
                square(feast.bitePoint.x + cos(a) * reach, feast.bitePoint.y + sin(a) * reach - 12 * crumbs * crumbs, 3 * (1 - crumbs) + 0.8, Theme.heart.opacity(1 - crumbs))
            }
        }
        if let love = f.love {
            // Trái tim điểm ảnh bay lên từ đầu.
            for (y, row) in [".X.X.", "XXXXX", ".XXX.", "..X.."].enumerated() {
                for (x, cell) in row.enumerated() where cell == "X" {
                    square(f.x - away * feast.head.x + Double(x - 2) * 2, f.lift + feast.head.y + 12 + love * 12 - Double(y) * 2, 2.1, Theme.heart.opacity(min(1, (1 - love) * 2.5)))
                }
            }
        }
    }
}
