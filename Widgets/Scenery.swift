import SwiftUI
import WidgetKit

/// Nơi ở của linh thú trên widget.
enum Habitat: Hashable {
    /// Biển mây của Phụng, đại dương của Rồng, đồng cỏ của Lân, bãi biển của Quy và của cả bốn con.
    case clouds, ocean, meadow, shore

    init(_ beasts: [Beast]) {
        switch beasts.count == 1 ? beasts[0] : .turtle {
        case .phoenix: self = .clouds
        case .dragon: self = .ocean
        case .qilin: self = .meadow
        case .turtle: self = .shore
        }
    }
    var hasSea: Bool { self == .ocean || self == .shore }
}

/// Bảng màu một buổi. Các dải trời và biển xếp từ trên xuống.
struct Palette {
    let sky, sea: [UInt32]
    private(set) var foam, cloud, cloudShade, hill, sand, sandShade, grass, grassShade, sun: UInt32

    init(_ light: Daylight) {
        switch light {
        case .dawn:
            sky = [0x9CC4EE, 0xB9CDEE, 0xDCCFE6, 0xF7CFD0, 0xFFDDB8]
            sea = [0x7FB9D6, 0x62A5CB, 0x4A90BC]
            (foam, cloud, cloudShade, hill) = (0xFFF1E6, 0xFFF4EE, 0xF3CBD0, 0xA79BC6)
            (sand, sandShade, grass, grassShade, sun) = (0xF7DDB4, 0xE3BE8C, 0xA9D488, 0x7FB56C, 0xFFF0A8)
        case .morning:
            sky = [0xA3DCF7, 0xB7E5F8, 0xCBEDF7, 0xDFF4F2, 0xF3F9E2]
            sea = [0x86D6DC, 0x62C3D2, 0x47AEC6]
            (foam, cloud, cloudShade, hill) = (0xFAFFFC, 0xFFFFFF, 0xD6ECEF, 0x9CCBD3)
            (sand, sandShade, grass, grassShade, sun) = (0xFCEFC6, 0xE9D29A, 0xB8E689, 0x86CB6E, 0xFFF08A)
        case .noon:
            sky = [0x4FB0F5, 0x67BDF8, 0x82CAFA, 0x9FD8FC, 0xBFE7FE]
            sea = [0x2CC4CE, 0x14A9C4, 0x0D8DBB]
            (foam, cloud, cloudShade, hill) = (0xF4FDFF, 0xFFFFFF, 0xC3E0F5, 0x6BA9D3)
            (sand, sandShade, grass, grassShade, sun) = (0xFFE08E, 0xEBBE62, 0x86D35A, 0x57B045, 0xFFE03A)
        case .afternoon:
            sky = [0x92C6E6, 0xB2D3DF, 0xD3DECF, 0xF0E3B4, 0xFFDF94]
            sea = [0x7CBDB9, 0x559FAE, 0x3E86A0]
            (foam, cloud, cloudShade, hill) = (0xFFF6D8, 0xFFF7E0, 0xF0D9A8, 0x9DAE9F)
            (sand, sandShade, grass, grassShade, sun) = (0xF8D488, 0xDEAA5C, 0xC0CF62, 0x8FAF4B, 0xFFCB45)
        case .dusk:
            sky = [0xB9A2DC, 0xDDA5CB, 0xF7AFAE, 0xFFC08F, 0xFFD88A]
            sea = [0xE79C94, 0xB983AC, 0x8C74AE]
            (foam, cloud, cloudShade, hill) = (0xFFE7C9, 0xFFE3D3, 0xF2A9A6, 0x9A6FA3)
            (sand, sandShade, grass, grassShade, sun) = (0xF9CD97, 0xDDA06F, 0xC9C878, 0x9BA45C, 0xFFF3B0)
        case .night:
            sky = [0x1F3F7D, 0x28508F, 0x3463A2, 0x4478B3, 0x5A8FC2]
            sea = [0x2C6A9C, 0x225A8B, 0x1B4B7A]
            (foam, cloud, cloudShade, hill) = (0xA9D6F0, 0x7FA3D1, 0x5E84B8, 0x2D5089)
            (sand, sandShade, grass, grassShade, sun) = (0x33507F, 0x456697, 0x24606A, 0x37808A, 0xFFF6D0)
        }
        if Season.isOn {
            // Cát và cỏ thành tuyết, mang màu nắng của từng buổi.
            (sand, sandShade) = switch light {
            case .dawn: (0xFBEDF1, 0xDCC5D6)
            case .morning, .noon: (0xF8FCFF, 0xC6DCEB)
            case .afternoon: (0xFFF6E2, 0xE3D0AE)
            case .dusk: (0xFDE3D6, 0xDDABB4)
            case .night: (0x3D5C92, 0x6484B8)
            }
            (grass, grassShade) = (sand, sandShade)
        }
    }
}

/// Các mảnh cảnh vẽ sẵn ở độ phân giải thấp, phóng to không làm mịn cho cùng kiểu điểm ảnh với linh thú.
/// Dùng lại một ảnh cho cả lịch để lịch nhẹ.
@MainActor
private enum Tiles {
    enum Kind: Hashable { case backdrop(horizon: Int, land: Int), stars, cloud(Int), wave(Int), front, orb, boat, forest, tree(Int), sleigh, snow(near: Int) }
    struct Key: Hashable { let kind: Kind, habitat: Habitat, light: Daylight, width, height: Int; var isFestive = Season.isOn }
    /// Một điểm ảnh của cảnh rộng bấy nhiêu điểm trên màn hình.
    static let cell = 3.0
    private static var cache: [Key: UIImage] = [:]

    static func image(_ key: Key) -> UIImage {
        if let made = cache[key] { return made }
        let renderer = ImageRenderer(
            content: Canvas { context, _ in draw(key, in: context) }.frame(width: Double(key.width), height: Double(key.height)))
        renderer.scale = 1
        let image = renderer.uiImage ?? UIImage()
        cache[key] = image
        return image
    }

    private static func noise(_ i: Int) -> Double {
        let value = sin(Double(i) * 12.9898) * 43758.5453
        return value - value.rounded(.down)
    }

    private static func draw(_ key: Key, in context: GraphicsContext) {
        let palette = Palette(key.light), width = key.width, height = key.height
        func fill(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ color: UInt32) {
            context.fill(Path(CGRect(x: x, y: y, width: w, height: h)), with: .color(Color(hex: color)))
        }
        /// Các dải màu, mép dải rải ca rô cho chuyển mềm.
        func bands(_ colors: [UInt32], from top: Int, to bottom: Int) {
            for (i, color) in colors.enumerated() {
                let y = top + (bottom - top) * i / colors.count
                fill(0, y, width, bottom - y, color)
                if i > 0 { for x in stride(from: 0, to: width, by: 2) { fill(x, y - 1, 1, 1, color) } }
            }
        }
        switch key.kind {
        case let .backdrop(horizon, land):
            bands(palette.sky, from: 0, to: horizon)
            if key.habitat.hasSea {
                bands(palette.sea, from: horizon, to: height)
                for i in 0..<width / 5 {
                    fill(Int(noise(i) * Double(width)), horizon + 1 + Int(noise(i + 90) * Double(max(1, land - horizon - 2))), 2 + i % 3, 1, palette.foam)
                }
            }
            switch key.habitat {
            case .ocean: break
            case .shore:
                for x in 0..<width {
                    let y = land + Int((sin(Double(x) / 9) * 1.2).rounded())
                    fill(x, y, 1, height - y, palette.sand)
                    fill(x, y, 1, 1, palette.sandShade)
                }
                for i in 0..<width / 4 {
                    fill(Int(noise(i + 7) * Double(width)), land + 3 + Int(noise(i + 40) * Double(max(1, height - land - 3))), 1 + i % 2, 1, palette.sandShade)
                }
            case .meadow:
                for x in 0..<width {
                    let far = land - 7 + Int((sin(Double(x) / 8 + 1) * 3).rounded()), near = land + Int((sin(Double(x) / 13) * 1.4).rounded())
                    fill(x, far, 1, height - far, palette.grassShade)
                    fill(x, near, 1, height - near, palette.grass)
                }
                for i in 0..<width / 3 {
                    let x = Int(noise(i + 3) * Double(width)), y = land + 2 + Int(noise(i + 60) * Double(max(1, height - land - 3)))
                    if i % 3 == 0 {
                        fill(x, y, 1, 1, [0xFFFFFF, 0xFF8FA8, 0xFFD84D][i / 3 % 3])
                    } else {
                        fill(x, y, 1, 2, palette.grassShade)
                    }
                }
            case .clouds:
                for x in 0..<width {
                    let far = land - 5 - Int(abs(sin(Double(x) / 7 + 0.8)) * 5), near = land + 2 - Int(abs(sin(Double(x) / 5)) * 4)
                    fill(x, far, 1, height - far, palette.cloudShade)
                    fill(x, near, 1, height - near, palette.cloud)
                }
            }
        case .stars:
            for i in 0..<width * height / 50 {
                let x = Int(noise(i) * Double(width)), y = Int(noise(i + 200) * Double(height))
                fill(x, y, 1, 1, 0xFFFBE0)
            }
        case let .cloud(shape):
            let puffs = [[(4, 3, 14, 3), (7, 1, 7, 2), (9, 0, 3, 1), (1, 5, 20, 2)], [(3, 2, 9, 2), (5, 0, 4, 2), (0, 4, 15, 2)]][shape]
            for (x, y, w, h) in puffs { fill(x, y, w, h, palette.cloud) }
            fill(puffs.last!.0 + 1, puffs.last!.1 + 1, puffs.last!.2 - 2, 1, palette.cloudShade)
        case let .wave(row):
            for x in 0..<width where sin(Double(x + row * 5) / 2.6) > 0.1 {
                fill(x, sin(Double(x + row * 5) / 2.6) > 0.8 ? 0 : 1, 1, 1, palette.foam)
            }
        case .front:
            for x in 0..<width {
                let y = 2 - Int((sin(Double(x) / 3.2) * 1.6).rounded())
                fill(x, y, 1, height - y, palette.sea[1])
                fill(x, y, 1, 1, palette.foam)
            }
        case .orb:
            for y in 0..<height {
                let dy = Double(y) + 0.5 - Double(height) / 2, half = Int((sqrt(max(0, pow(Double(height) / 2, 2) - dy * dy))).rounded())
                fill(width / 2 - half, y, half * 2, 1, palette.sun)
            }
            if key.light == .night { for (x, y, w) in [(2, 3, 2), (5, 5, 2), (3, 7, 1)] { fill(x, y, w, 1, 0xDCD3A8) } }
        case .forest:
            for i in 0..<width / 9 {
                ChristmasArt.tree(in: context, foot: CGPoint(x: Double(i * 9 + 3 + Int(noise(i + 5) * 5)), y: Double(height)), cell: noise(i) > 0.5 ? 1 : 0.7, lights: nil, isDark: key.light == .night)
            }
        case let .tree(lights):
            ChristmasArt.tree(in: context, foot: CGPoint(x: Double(width / 2) + 0.5, y: Double(height)), cell: 1, lights: lights, isDark: key.light == .night)
        case .sleigh:
            ChristmasArt.draw(ChristmasArt.sleigh, in: context, foot: CGPoint(x: 0, y: height), cell: 1)
        case let .snow(near):
            // Rải đều theo diện tích của vành ngoài; phần gần tâm không bao giờ lọt vào khung.
            let far = Double(width) / 2, inner = Double(near)
            for i in 0..<Int((far * far - inner * inner) * .pi / 60) {
                let angle = noise(i) * 2 * .pi, reach = sqrt(inner * inner + (far * far - inner * inner) * noise(i + 4_000))
                context.fill(
                    Path(CGRect(x: (far + cos(angle) * reach).rounded(.down), y: (far + sin(angle) * reach).rounded(.down), width: 1, height: 1)),
                    with: .color(.white.opacity(i % 3 == 0 ? 0.6 : 0.95)))
            }
        case .boat:
            for y in 0..<5 { fill(5, y, y + 1, 1, 0xFFFFFF) }
            fill(4, 0, 1, 6, 0x7A4A32)
            fill(0, 6, 11, 1, 0xC8553D)
            fill(1, 7, 9, 1, 0x9C3F30)
        }
    }
}

/// Trời, biển, đất phía sau linh thú. Mây, sóng, tuyết do iOS tự quay (`Spin`) nên không cần lịch.
struct Scenery: View {
    let entry: HelioEntry
    let habitat: Habitat
    let size: CGSize
    /// Mép trên của mặt đất.
    let land: Double

    private var light: Daylight { Daylight(entry.date) }
    private var horizon: Double { habitat.hasSea ? land * 0.68 : land }

    var body: some View {
        let cell = Tiles.cell
        let width = Int((size.width / cell).rounded(.up)), height = Int((size.height / cell).rounded(.up))
        ZStack(alignment: .topLeading) {
            tile(.backdrop(horizon: Int(horizon / cell), land: Int(land / cell)), width, height)
            if light == .night {
                tile(.stars, width, Int(horizon * 0.8 / cell)).opacity(0.8)
            }
            orb
            ForEach(0..<3) { i in
                tile(.cloud(i % 2), 22, 7)
                    .following(moving(.swing(width: (size.width - 40) / 2, turns: [240, 190, 150][i], phase: Double(i) * 0.33)))
                    .offset(x: size.width / 2 - 33, y: horizon * [0.42, 0.2, 0.62][i])
            }
            HourBars(hours: entry.snapshot?.hours ?? [], maxHR: entry.snapshot?.maxHR ?? 192, tint: Color(hex: Palette(light).hill))
                .frame(width: size.width, height: horizon * 0.42)
                .offset(y: horizon * 0.58 - (habitat.hasSea ? 0 : 8))
                .opacity(habitat == .meadow || habitat == .clouds ? 0.6 : 0.8)
            if Season.isOn, habitat != .ocean, !entry.isCalm { sleigh }
            if habitat.hasSea { sea(width) }
            if !habitat.hasSea {
                // Đất che chân dãy núi nhịp tim.
                tile(.backdrop(horizon: Int(horizon / cell), land: Int(land / cell)), width, height)
                    .mask(alignment: .bottom) { Rectangle().frame(height: size.height - land + 12) }
            }
            if Season.isOn { christmas(width) }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .clipped()
        .accessibilityHidden(true)
    }

    /// Tiết kiệm pin hoặc giảm chuyển động thì cảnh đứng yên.
    private func moving(_ path: Flight) -> Flight {
        guard entry.isCalm else { return path }
        let rest = path.position(at: 0)
        return Flight(arms: [.init(x: rest.x, y: rest.y, turns: 0)])
    }

    /// Xe trượt bay vòng cung qua trời: gắn trên một vòng tròn lớn có tâm ở phía dưới widget, 90 giây một vòng.
    private var sleigh: some View {
        let radius = 420.0
        return tile(.sleigh, 31, 9)
            .scaleEffect(0.62)
            .frame(width: radius * 2, height: radius * 2, alignment: .top)
            .spin(960)
            .offset(x: size.width / 2 - radius, y: horizon * 0.16)
            .frame(width: size.width, height: land, alignment: .topLeading)
    }

    @ViewBuilder private func christmas(_ width: Int) -> some View {
        if habitat == .meadow {
            tile(.forest, width, 17).offset(y: land - 51)
        }
        if habitat == .shore || habitat == .meadow {
            ZStack {
                // Cây bên dưới luôn đặc, chỉ bộ đèn bên trên sáng tắt.
                tile(.tree(0), 17, 19)
                if !entry.isCalm {
                    tile(.tree(2), 17, 19).shown(turns: 43_200, center: 0, share: 0.5, size: CGSize(width: 51, height: 57))
                }
            }
            .offset(x: size.width - 66, y: land - 45)
        }
        // Tuyết nằm trên một bánh xe lớn có tâm ở bên trái widget nên qua khung là rơi xuống, hơi xiên như có gió.
        let near = 200.0, side = Int((near + size.width) * 2 / Tiles.cell)
        tile(.snow(near: Int(near / Tiles.cell)), side, side)
            .spin(entry.isCalm ? 0 : 1_080)
            .offset(x: -near - Double(side) * Tiles.cell / 2, y: (land - Double(side) * Tiles.cell) / 2)
            // Dừng ở mặt đất: chấm trắng cạnh con số trông như dấu thập phân.
            .frame(width: size.width, height: land + 6, alignment: .topLeading)
            .clipped()
    }

    private var orb: some View {
        let progress = Daylight.progress(entry.date)
        return tile(.orb, 10, 10)
            .offset(x: 16 + (size.width - 62) * progress, y: horizon * (0.62 - 0.42 * sin(progress * .pi)))
    }

    @ViewBuilder private func sea(_ width: Int) -> some View {
        let depth = land - horizon
        tile(.boat, 11, 8)
            .following(moving(.swing(width: size.width * 0.35, turns: 480, phase: 0.1) + .swing(height: 1.5, turns: 21_600, phase: 0)))
            .offset(x: size.width / 2 - 16, y: horizon - 17)
        ForEach(0..<3) { row in
            tile(.wave(row), width + 16, 2)
                .following(moving(.swing(width: row & 1 == 0 ? 10 : -10, turns: 18_000 - row * 1_700, phase: 0)))
                .offset(x: -24, y: horizon + depth * (0.25 + 0.27 * Double(row)))
                .opacity(0.45 + 0.15 * Double(row))
        }
        if habitat == .ocean {
            tile(.front, width + 16, Int((size.height - land) / Tiles.cell) + 6)
                .following(moving(.swing(width: 11, turns: 16_200, phase: 0.2) + .swing(height: 2, turns: 21_600, phase: 0)))
                .offset(x: -24, y: land - 6)
        } else {
            // Sóng vỗ vào bờ rồi rút ra.
            tile(.wave(0), width + 16, 2)
                .following(moving(.swing(height: 4, turns: 18_000, phase: 0)))
                .offset(x: -24, y: land - 5)
        }
    }

    private func tile(_ kind: Tiles.Kind, _ width: Int, _ height: Int) -> some View {
        Image(uiImage: Tiles.image(.init(kind: kind, habitat: habitat, light: light, width: width, height: height)))
            .resizable().interpolation(.none)
            .frame(width: Double(width) * Tiles.cell, height: Double(height) * Tiles.cell)
    }
}

/// Chữ và linh thú lấy màu theo buổi của cảnh chứ không theo chế độ tối của máy.
/// iOS bỏ nền (màn hình chính nhuộm màu, StandBy) thì cảnh cũng ẩn và mọi thứ theo máy như cũ.
struct SceneLight: ViewModifier {
    let date: Date
    @Environment(\.colorScheme) private var scheme
    @Environment(\.showsWidgetContainerBackground) private var hasBackground

    func body(content: Content) -> some View {
        content
            .foregroundStyle(Theme.ink)
            .environment(\.colorScheme, !hasBackground ? scheme : Daylight(date) == .night ? .dark : .light)
    }
}
