import SwiftUI

/// Hình điểm ảnh Giáng sinh, dùng chung cho app và widget.
enum ChristmasArt {
    static let bulbs: [UInt32] = [0xFFD84D, 0xF2545B, 0x6CC5F0, 0xFFFFFF, 0xF59BC1]

    static func noise(_ i: Int) -> Double {
        let value = sin(Double(i) * 12.9898) * 43758.5453
        return value - value.rounded(.down)
    }

    private static func color(_ c: Character) -> UInt32? {
        switch c {
        case "R": 0xC8283A
        case "D": 0x8E1626
        case "W": 0xFFFFFF
        case "w": 0xC9DDEC
        case "S": 0xF1C6A0
        case "N": 0x8A5A3B
        case "K": 0x1D2A28
        case "Y": 0xF2C14E
        case "O": 0xF08A3C
        case "G": 0x2F7D55
        case "B": 0x7A4A32
        default: nil
        }
    }

    /// `foot` là góc dưới bên trái.
    static func draw(_ rows: [String], in context: GraphicsContext, foot: CGPoint, cell: Double) {
        for (r, row) in rows.enumerated() {
            for (x, c) in row.enumerated() {
                guard let hex = color(c) else { continue }
                context.fill(
                    Path(CGRect(x: foot.x + Double(x) * cell, y: foot.y - Double(rows.count - r) * cell, width: cell + 0.2, height: cell + 0.2)),
                    with: .color(Color(hex: hex)))
            }
        }
    }

    static let snowman = [
        "...KKKK...",
        "...KKKK...",
        "..KKKKKK..",
        "...WWWW...",
        "...KWKWO..",
        "...WWWw...",
        "..RRRRRR..",
        "N.WWKWwR.N",
        ".NWWWWwwN.",
        ".WWWKWWww.",
        ".WWWWWWww.",
        "..WWWWww..",
    ]
    /// Xe trượt của ông già Noel và hai con tuần lộc, bay sang phải.
    static let sleigh = [
        "...R...............N.N......N.N",
        "..RRW..............NNN......NNN",
        "..WWW..............NNK......NNR",
        "B.SWW...R......NNNNNN...NNNNNN.",
        "BBRRRR.RR.YYYYYNNNNNYYYYNNNNN..",
        "RRRRRRRRR......N.N.N....N.N.N..",
        ".RRRRRRR......N..N.....N..N....",
        "..Y...Y..Y.....................",
        ".YYYYYYYY......................",
    ]
    static let house = [
        "..........DD..",
        "......W...DD..",
        "....WWWWW.DD..",
        "...WWWWWWWDD..",
        "..WWWWWWWWWW..",
        ".WWWWWWWWWWWW.",
        "WwwwwwwwwwwwwW",
        ".BBBBBBBBBBBB.",
        ".BYYBBBBBYYBB.",
        ".BYYBBDDBYYBB.",
        ".BBBBBDDBBBBB.",
        ".BBBBBDDBBBBB.",
    ]

    /// Cây thông bốn tầng. `lights` là nấc đèn; nil thì là thông rừng không trang trí.
    static func tree(in context: GraphicsContext, foot: CGPoint, cell: Double, lights: Int?, isDark: Bool) {
        func fill(_ x: Int, _ y: Int, _ w: Int, _ hex: UInt32) {
            context.fill(
                Path(CGRect(x: foot.x + (Double(x) - 0.5) * cell, y: foot.y - Double(y + 1) * cell, width: Double(w) * cell + 0.2, height: cell + 0.2)),
                with: .color(Color(hex: hex)))
        }
        for y in 0..<2 { fill(-1, y, 3, 0x7A4A32) }
        let tiers = [7, 6, 5, 4, 5, 4, 3, 2, 3, 2, 1, 0]
        for (i, half) in tiers.enumerated() {
            let y = i + 2, isTop = i == tiers.count - 1 || tiers[i + 1] > half
            fill(-half, y, half * 2 + 1, isDark ? 0x1F5C48 : 0x2F7D55)
            fill(1, y, half, isDark ? 0x184A3A : 0x256847)
            // Tuyết đọng ở đầu cành.
            if i % 4 == 0 { fill(-half, y, 2, 0xFFFFFF); fill(half - 1, y, 2, 0xD9E8F2) }
            if isTop, half > 0 { fill(-half, y, half, 0xFFFFFF) }
            if let lights, half > 1, i % 2 == 1 {
                for x in stride(from: -half + 1, through: half - 1, by: 2) {
                    fill(x, y, 1, bulbs[(x + 20 + i + lights) % bulbs.count])
                }
            }
        }
        if lights != nil {
            fill(0, 16, 1, 0xFFE45C)
            fill(-1, 15, 3, 0xFFE45C)
            fill(0, 14, 1, 0xFFE45C)
        }
    }
}

/// Dải len dệt kiểu Bắc Âu; mỗi mũi đan là một chữ V.
struct KnitBand: View {
    enum Pattern { case hem, trim }
    let pattern: Pattern
    var stitch = 4.0

    private static let hem = [
        "CCCCCCCCCCCCCCCC",
        "RRRRRRRRRRRRRRRR",
        "RRRRCRRRRCRRCRRC",
        "RRRCCCRRRRCRCRCR",
        "RRCCCCCRRCCCCCCC",
        "RRRCCCRRRRCRCRCR",
        "RRCCCCCRRCRRCRRC",
        "RCCCCCCCRRRRRRRR",
        "RRRRCRRRGRGRGRGR",
        "RRRRRRRRRRRRRRRR",
        "CCCCCCCCCCCCCCCC",
    ]
    private static let trim = ["RRRR", "RCRG", "CRCR", "RRRR"]

    private var rows: [String] { pattern == .hem ? Self.hem : Self.trim }

    var body: some View {
        Canvas { context, size in
            let tile = rows.map(Array.init), columns = Int(size.width / stitch) + 1, h = stitch
            for (r, row) in tile.enumerated() {
                for x in 0..<columns {
                    let hex: UInt32 = switch row[x % row.count] {
                    case "C": 0xFFF6E6
                    case "G": 0x7CC29A
                    default: 0xB3202E
                    }
                    let left = Double(x) * stitch, top = Double(r) * h, mid = left + stitch / 2
                    context.fill(Path(CGRect(x: left, y: top, width: stitch, height: h)), with: .color(Color(hex: hex).opacity(0.82)))
                    var v = Path()
                    v.addLines([.init(x: left, y: top), .init(x: mid, y: top + h * 0.55), .init(x: mid, y: top + h), .init(x: left, y: top + h * 0.45)])
                    v.closeSubpath()
                    v.addLines([.init(x: left + stitch, y: top), .init(x: mid, y: top + h * 0.55), .init(x: mid, y: top + h), .init(x: left + stitch, y: top + h * 0.45)])
                    v.closeSubpath()
                    context.fill(v, with: .color(Color(hex: hex)))
                }
            }
        }
        .frame(height: Double(rows.count) * stitch)
        .accessibilityHidden(true)
    }
}

/// Tuyết đọng trên mép khung, từng cụm chứ không phủ kín.
struct SnowCap: View {
    var body: some View {
        Canvas { context, size in
            guard size.width > 90 else { return }
            let cell = 3.0, columns = Int(size.width / cell), seed = Int(size.width)
            for x in 0..<columns {
                let wave = sin(Double(x + seed) / 5.5) + 0.7 * sin(Double(x + seed) / 2.3)
                let edge = min(x, columns - 1 - x) < 9 ? 1.0 : 0
                let up = Int((wave + edge * 0.9 + 0.2).rounded())
                guard up > 0 else { continue }
                let left = Double(x) * cell, base = size.height - 4
                context.fill(Path(CGRect(x: left, y: base - Double(up) * cell, width: cell + 0.2, height: Double(up) * cell)), with: .color(Color(light: 0xBFD8E7, dark: 0xF4FAFF)))
                let drip = up > 1 && ChristmasArt.noise(x + seed) > 0.45 ? 2.0 : 1
                context.fill(Path(CGRect(x: left, y: base, width: cell + 0.2, height: drip * 2)), with: .color(Color(light: 0x86AEC8, dark: 0xA9C6DA)))
            }
        }
        .frame(height: 16)
        .offset(y: -12)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
