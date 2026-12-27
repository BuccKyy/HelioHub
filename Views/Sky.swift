import SwiftUI

/// Bầu trời theo giờ. App không hỏi vị trí nên giờ mặt trời là cố định: mọc khoảng 6:00, lặn khoảng 18:00.
struct Sky {
    var top: SIMD3<Double>, bottom: SIMD3<Double>, sun: SIMD3<Double>
    /// Cường độ đèn chính và đèn nền của sân 3D.
    var light: Double, ambient: Double

    private static let keys: [(hour: Double, sky: Sky)] = [
        (0, night), (4.75, night),
        (6, Sky(top: [0.22, 0.24, 0.45], bottom: [0.94, 0.55, 0.38], sun: [1, 0.72, 0.52], light: 700, ambient: 380)),
        (8, day), (16, day),
        (17.75, Sky(top: [0.27, 0.20, 0.42], bottom: [0.95, 0.44, 0.27], sun: [1, 0.62, 0.40], light: 720, ambient: 380)),
        (19.25, night), (24, night),
    ]
    private static let night = Sky(top: [0.03, 0.04, 0.10], bottom: [0.10, 0.12, 0.25], sun: [0.72, 0.80, 1], light: 620, ambient: 380)
    private static let day = Sky(top: [0.20, 0.45, 0.70], bottom: [0.62, 0.80, 0.90], sun: [1, 0.98, 0.92], light: 950, ambient: 460)

    static func at(_ hour: Double) -> Sky {
        let h = min(24, max(0, hour))
        let i = max(1, keys.firstIndex { $0.hour >= h } ?? keys.count - 1)
        let (a, b) = (keys[i - 1], keys[i]), f = min(1, max(0, (h - a.hour) / (b.hour - a.hour)))
        func mix(_ x: SIMD3<Double>, _ y: SIMD3<Double>) -> SIMD3<Double> { x + (y - x) * f }
        return Sky(
            top: mix(a.sky.top, b.sky.top), bottom: mix(a.sky.bottom, b.sky.bottom), sun: mix(a.sky.sun, b.sky.sun),
            light: a.sky.light + (b.sky.light - a.sky.light) * f, ambient: a.sky.ambient + (b.sky.ambient - a.sky.ambient) * f)
    }

    /// 0 ban ngày, 1 đêm hẳn.
    static func darkness(_ hour: Double) -> Double { min(1, max(0, hour < 12 ? (6.25 - hour) / 1.5 : (hour - 17.75) / 1.5)) }
}

/// Trời vẽ bằng dải màu phẳng và ô vuông, cùng lối với linh thú.
struct SkyView: View {
    let hour: Double
    /// Độ cao của đường mặt trời đi, tính theo chiều cao khung.
    var arc = 0.38

    /// Vị trí rải rác nhưng cố định, 0–1.
    private static func scatter(_ i: Int, _ seed: Double) -> Double {
        let v = sin(Double(i + 1) * seed) * 43758.5453
        return v - v.rounded(.down)
    }

    var body: some View {
        Canvas { context, size in
            let sky = Sky.at(hour), bands = 14
            for i in 0..<bands {
                let c = sky.top + (sky.bottom - sky.top) * (Double(i) / Double(bands - 1))
                let y = size.height * Double(i) / Double(bands)
                context.fill(Path(CGRect(x: 0, y: y, width: size.width, height: size.height / Double(bands) + 1)), with: .color(Color(red: c.x, green: c.y, blue: c.z)))
            }
            let dark = Sky.darkness(hour)
            if dark > 0 {
                for i in 0..<60 {
                    let x = Self.scatter(i, 12.9898) * size.width, y = Self.scatter(i, 78.233) * size.height * 0.7
                    let side = i % 9 == 0 ? 3.0 : 2
                    context.fill(Path(CGRect(x: x, y: y, width: side, height: side)), with: .color(.white.opacity(dark * (i % 3 == 0 ? 0.9 : 0.45))))
                }
            }
            // Mặt trời đi từ trái sang phải trong 6–18 giờ, mặt trăng đi phần còn lại.
            let isDay = (6..<18).contains(hour)
            let along = isDay ? (hour - 6) / 12 : ((hour + 6).truncatingRemainder(dividingBy: 24)) / 12
            let center = CGPoint(x: size.width * (0.08 + 0.84 * along), y: size.height * (0.5 - arc * sin(.pi * along)))
            let color = isDay ? Color(red: 1, green: 0.86, blue: 0.45) : Color(red: 0.93, green: 0.94, blue: 0.98)
            let u = 5.0
            for (row, half) in [1, 2, 3, 3, 3, 2, 1].enumerated() {
                let y = center.y + (Double(row) - 3.5) * u
                // Ban đêm chỉ vẽ nửa trái cho ra trăng lưỡi liềm.
                let cells = isDay || half == 1 ? 2 * half + 1 : half
                context.fill(Path(CGRect(x: center.x - (Double(half) + 0.5) * u, y: y, width: Double(cells) * u, height: u + 0.3)), with: .color(color))
            }
            if Season.isOn {
                // Đồi tuyết và rừng thông ở chân trời.
                let base = size.height * 0.86, isDark = dark > 0.4
                for i in 0..<9 {
                    ChristmasArt.tree(
                        in: context, foot: CGPoint(x: size.width * (Double(i) + 0.3 + 0.4 * Self.scatter(i, 31.7)) / 9, y: base + 4), cell: 1.5 + 1.1 * Self.scatter(i, 5.3), lights: nil, isDark: isDark)
                }
                for x in stride(from: 0.0, to: size.width, by: 3) {
                    let y = ((base - 5 * sin(x / 31)) / 3).rounded() * 3
                    context.fill(Path(CGRect(x: x, y: y, width: 3.2, height: size.height - y)), with: .color(Color(hex: isDark ? 0x8FAED6 : 0xF1F8FD)))
                }
            }
        }
        .accessibilityHidden(true)
    }
}
