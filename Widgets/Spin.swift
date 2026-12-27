import SwiftUI
import WidgetKit

/// Quay liên tục như kim đồng hồ. Chính màn hình chính của iOS quay, nên không cần lịch, không tốn lượt làm mới
/// và không đứng khi widget lâu chưa được cập nhật.
///
/// Đây là hiệu ứng nội bộ của WidgetKit (`_clockHandRotationEffect`), không có trong SDK công khai. Tìm nó lúc chạy:
/// bản iOS nào bỏ đi thì `make` trả nil và con vật đứng yên, app không hỏng. Không dùng được cho bản đưa lên App Store.
enum Spin {
    private struct Settings: Encodable {
        let anchor: UnitPoint, period: Double, timeZone: TimeZone
        enum Key: CodingKey { case anchor, period, timeZone }
        func encode(to encoder: Encoder) throws {
            var box = encoder.container(keyedBy: Key.self)
            try box.encode(CGPoint(x: anchor.x, y: anchor.y), forKey: .anchor)
            try box.encode(period, forKey: .period)
            try box.encode(timeZone, forKey: .timeZone)
        }
    }

    private static let type = _typeByName("9WidgetKit24_ClockHandRotationEffectV") as? any (ViewModifier & Decodable).Type
    static let isAvailable = make(period: 60, anchor: .center) != nil

    static func make(period: Double, anchor: UnitPoint) -> (any ViewModifier)? {
        guard let type, let data = try? JSONEncoder().encode(Settings(anchor: anchor, period: period, timeZone: .gmt)) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
}

extension View {
    /// Quay `turns` vòng mỗi 24 giờ quanh `anchor`.
    func spin(_ turns: Int, anchor: UnitPoint = .center) -> AnyView {
        func apply(_ modifier: some ViewModifier) -> AnyView { AnyView(self.modifier(modifier)) }
        guard turns != 0, let effect = Spin.make(period: Flight.day / Double(turns), anchor: anchor) else { return AnyView(self) }
        return apply(effect)
    }

    /// Đưa cả hình đi theo đường bay mà không xoay hình.
    func following(_ path: Flight) -> AnyView {
        path.nested.reduce(AnyView(self)) { view, link in
            let turned = view.spin(link.turns)
            return link.arm.map { AnyView(turned.offset(x: $0.x, y: $0.y)) } ?? turned
        }
    }

    /// Chỉ hiện trong một phần của mỗi vòng: một tấm che lớn quay quanh trục ở xa phía trên quét qua hình.
    /// `share` là 0.5 (nửa vòng) hoặc 0.25; `center` là thời điểm giữa lúc hiện, tính theo vòng.
    func shown(turns: Int, center: Double, share: Double, size: CGSize) -> some View {
        // Trục càng xa thì tấm che quét qua càng nhanh, lúc quay đầu không thấy hai nửa con vật.
        let radius = 4_000.0
        return mask {
            Rectangle()
                .frame(width: share == 0.5 ? radius * 2 : radius, height: radius)
                .frame(width: radius * 2, height: radius * 2, alignment: share == 0.5 ? .bottom : .bottomTrailing)
                // Quay sẵn cho tấm che chúc xuống đúng hình vào lúc `center`.
                .rotationEffect(.degrees((share == 0.5 ? 0 : 45) - center * 360))
                .spin(turns)
                .offset(y: -radius * 0.9)
                .frame(width: size.width, height: size.height)
        }
    }
}
