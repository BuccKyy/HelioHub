import SwiftUI
import WidgetKit

// Cách làm widget chuyển động:
// - Chuyển động đều (bay, đi, vỗ cánh, mây, sóng, tuyết) do `Spin` lo: iOS tự quay, không cần lịch.
// - Chỉ cú nhảy khi chạm mới dùng hoạt ảnh lúc đổi lịch. Mỗi thuộc tính chỉ đi một chiều trong một lần đổi,
//   nên nhảy lên rồi rơi xuống phải cộng hai lần dời ngược chiều, lệch giờ nhau, có `geometryGroup()` xen giữa.

/// Nhảy lên rồi rơi xuống mỗi khi `count` đổi.
private struct Leap: ViewModifier {
    let count: Int
    let height: Double

    func body(content: Content) -> some View {
        // Hai nửa của một đường parabol, nối nhau ở đỉnh không gãy tốc độ.
        let up = Animation.timingCurve(1 / 3, 2 / 3, 2 / 3, 1, duration: 0.45)
        let down = Animation.timingCurve(1 / 3, 0, 2 / 3, 1 / 3, duration: 0.45).delay(0.45)
        // Hai lần dời luôn triệt tiêu nhau; lần chẵn và lần lẻ đổi vai để không phải quay về số 0.
        let isOdd = count & 1 == 1
        content
            .offset(y: isOdd ? -height : 0)
            .animation(isOdd ? up : down, value: count)
            .geometryGroup()
            .offset(y: isOdd ? height : 0)
            .animation(isOdd ? down : up, value: count)
            .geometryGroup()
    }
}

/// Một con bước chân, vỗ cánh tại chỗ và tự quay đầu theo hướng đi.
private struct Sprite: View {
    let beast: Beast
    let entry: HelioEntry
    let pixel: Double
    @Environment(\.widgetRenderingMode) private var mode
    @Environment(\.colorScheme) private var scheme

    /// Bốn dáng là đủ một chu kỳ bước chân và vỗ cánh.
    private static let poses = 4

    var body: some View {
        let look = entry.snapshot?.growth?.look(beast, today: entry.date) ?? Look()
        let gait = Gait(beast), size = CGSize(width: 20 * pixel, height: 16 * pixel)
        func image(_ pose: Int, left: Bool) -> some View {
            Image(uiImage: BeastSprite.image(
                beast, look, stride: Double(pose) / Double(Self.poses), facesLeft: left, isFlat: mode != .fullColor, isDark: scheme == .dark))
                .resizable().interpolation(.none)
                .frame(width: size.width, height: size.height)
        }
        return ZStack {
            if entry.isCalm {
                image(0, left: false)
            } else {
                ForEach([false, true], id: \.self) { left in
                    ZStack {
                        ForEach(0..<Self.poses, id: \.self) { pose in
                            image(pose, left: left).shown(turns: gait.steps, center: Double(pose) / Double(Self.poses), share: 0.25, size: size)
                        }
                    }
                    .shown(turns: gait.across, center: (left ? 0.25 : 0.75) - gait.phase, share: 0.5, size: size)
                }
            }
        }
        .frame(width: size.width, height: size.height)
        .widgetAccentable()
    }
}

/// Linh thú trên màn hình khóa: chỗ hẹp nên chỉ bước và nhún tại chỗ.
struct Critter: View {
    let beast: Beast
    let entry: HelioEntry
    let pixel: Double

    var body: some View {
        Sprite(beast: beast, entry: entry, pixel: pixel)
            .following(entry.isCalm ? Flight() : .swing(height: 1.2, turns: 43_200, phase: Gait(beast).phase))
            .frame(width: 18 * pixel, height: 14 * pixel, alignment: .bottom)
    }
}

/// Một khoảng trời mở: núi phía xa là nhịp tim từng giờ, linh thú bay nhảy tự do phía trước. Chạm vào thì cả đàn nhảy lên.
struct Sky: View {
    let entry: HelioEntry
    let beasts: [Beast]
    let pixel: Double
    /// Phần dưới cùng dành cho chữ.
    let ground: Double
    @Environment(\.showsWidgetContainerBackground) private var hasBackground

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            ZStack(alignment: .topLeading) {
                if hasBackground {
                    Scenery(entry: entry, habitat: Habitat(beasts), size: size, land: size.height - ground - 18)
                }
                ForEach(beasts) { Flyer(beast: $0, entry: entry, pixel: pixel, size: CGSize(width: size.width, height: size.height - ground)) }
                Button(intent: PokeBeasts()) { Color.clear.frame(width: size.width, height: size.height - ground).contentShape(.rect) }
                    .buttonStyle(.plain)
                    .accessibilityLabel(beasts.count == 1 ? "Chọc \(beasts[0].name)" : "Chọc cả đàn")
            }
        }
    }
}

private struct Flyer: View {
    let beast: Beast
    let entry: HelioEntry
    let pixel: Double
    /// Khoảng trời, không gồm phần chữ.
    let size: CGSize

    var body: some View {
        let gait = Gait(beast), width = 20 * pixel, height = 16 * pixel
        // Con ở gần đứng thấp hơn.
        let floor = size.height - 10 + 8 * gait.depth, x = (size.width - width) / 2, y = floor - height
        let reach = (size.width - width * gait.scale - 8) / 2
        let (path, lift) = gait.flight(reach: reach, rise: y - 4, hop: height * 0.16)
        // Nắng xiên thì bóng dài ra và ngả về phía ngược mặt trời; giữa trưa thì nằm ngay dưới chân.
        let slant = Daylight.progress(entry.date) - 0.5
        ZStack(alignment: .topLeading) {
            Rectangle().fill(Theme.ink.opacity(gait.sky == nil ? 0.18 : 0.12))
                .frame(width: width * (0.45 + 0.4 * abs(slant)), height: 2.5)
                .following(entry.isCalm ? Flight() : gait.stroll(reach: reach))
                .offset(x: x + width * (0.275 - 0.2 * abs(slant) + 0.5 * slant), y: floor)
            Sprite(beast: beast, entry: entry, pixel: pixel * gait.scale)
                .frame(width: width, height: height, alignment: .bottom)
                .following(entry.isCalm ? Flight(arms: [.init(x: path.position(at: 0).x, y: 0, turns: 0)]) : path)
                .modifier(Leap(count: entry.pokes, height: size.height * 0.22))
                .offset(x: x, y: y - lift)
                .accessibilityHidden(true)
        }
    }
}
