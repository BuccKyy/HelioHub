import SwiftUI

/// Cả app dùng hai font, đều không chân: `heading` cho chữ và số cỡ lớn, font hệ thống mặc định cho mọi thứ còn lại.
extension Font {
    static func heading(_ style: TextStyle, weight: Weight = .regular) -> Font { .system(style, design: .rounded, weight: weight) }
    static func heading(size: CGFloat, weight: Weight = .regular) -> Font { .system(size: size, weight: weight, design: .rounded) }
}

/// Bố cục biên tập giấy ngà ấm (sáng, anarlog.so) + espresso tối (reverseapi.dev).
/// Khung hai nét góc vuông như ký tự ╔═╗ trong terminal là dấu riêng của app. Không bo góc, không chuyển màu.
enum Theme {
    /// Một bộ màu nền và mực. Màu của các chỉ số không đổi theo mùa vì chúng mang nghĩa.
    private struct Outfit { let paper, ink, muted, track, line, slab, frame: Color }
    private static let plain = Outfit(
        paper: Color(light: 0xF5F0E3, dark: 0x14110E), ink: Color(light: 0x181613, dark: 0xFAF3E8), muted: Color(light: 0x5E564C, dark: 0xB3AAA0),
        track: Color(light: 0xE6DFCE, dark: 0x2A241E), line: Color(light: 0xCEC5B2, dark: 0x3D352D), slab: Color(hex: 0x0E0C0A),
        frame: Color(light: 0x181613, dark: 0xFAF3E8))
    /// Giáng sinh: giấy tuyết, mực xanh thông, khung đỏ mận.
    private static let christmas = Outfit(
        paper: Color(light: 0xF5F9FA, dark: 0x0C211C), ink: Color(light: 0x14302A, dark: 0xFBF5E9), muted: Color(light: 0x4C625B, dark: 0xAEC2B8),
        track: Color(light: 0xDCE7E6, dark: 0x19372F), line: Color(light: 0xBCCECB, dark: 0x2E5045), slab: Color(hex: 0x103229),
        frame: Color(light: 0xB3202E, dark: 0xE25563))
    private static var outfit: Outfit { Season.isOn ? christmas : plain }

    static var paper: Color { outfit.paper }
    static var ink: Color { outfit.ink }
    static var muted: Color { outfit.muted }
    static var track: Color { outfit.track }
    static var line: Color { outfit.line }
    /// Khối sẫm giữ nguyên ở cả hai chế độ; nội dung bên trong luôn dùng màu của chế độ tối.
    static var slab: Color { outfit.slab }
    /// Nét ngoài của khung đôi.
    static var frame: Color { outfit.frame }

    static let recovery = Color(light: 0x4E6D35, dark: 0x9DBB73)
    static let strain = Color(light: 0xAE4D2B, dark: 0xE08A6A)  // cũng là màu báo lỗi
    static let sleep = Color(light: 0x5B56A6, dark: 0xA5A0E6)
    static let energy = Color(light: 0x2F6FA8, dark: 0x74ACDE)
    static let heart = Color(light: 0xB03A66, dark: 0xF47BA8)
    static let amber = Color(light: 0x8F5B0D, dark: 0xE5B254)   // buổi tập, cảnh báo
}

enum Appearance: String, CaseIterable {
    case light, dark, system
    var scheme: ColorScheme? {
        switch self {
        case .light: .light
        case .dark: .dark
        case .system: nil
        }
    }
    var label: String {
        switch self {
        case .light: String(localized: "Sáng")
        case .dark: String(localized: "Tối")
        case .system: String(localized: "Theo máy")
        }
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { UIColor(Color(hex: $0.userInterfaceStyle == .dark ? dark : light)) })
    }
}

extension View {
    /// Hai nét song song, góc vuông.
    func doubleFrame() -> some View {
        overlay {
            ZStack {
                Rectangle().strokeBorder(Theme.frame)
                Rectangle().inset(by: 3).strokeBorder(Theme.ink)
            }
            .allowsHitTesting(false)
        }
        .overlay(alignment: .top) { if Season.isOn { SnowCap() } }
    }

    /// Che dải đồng hồ để nội dung cuộn không chồng lên nó.
    func coversStatusBar() -> some View {
        safeAreaInset(edge: .top, spacing: 0) {
            Group {
                if Season.isOn { KnitBand(pattern: .trim, stitch: 4) } else { Color.clear.frame(height: 0) }
            }
            .background(Theme.paper, ignoresSafeAreaEdges: .top)
        }
    }

    /// Hình dáng chung của mọi nút: khung một nét, đảo màu khi đang bật.
    func boxed(_ isOn: Bool = false) -> some View {
        font(.footnote.weight(.semibold))
            .lineLimit(1)
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .foregroundStyle(isOn ? Theme.paper : Theme.ink)
            .background(isOn ? Theme.ink : .clear)
            .overlay { Rectangle().strokeBorder(Theme.ink) }
            .contentShape(.rect)
    }
}

/// Câu kết luận: vế đầu chữ có chân đậm kiểu biên tập, phần còn lại chữ có chân nghiêng nhẹ tạo nhịp đọc.
struct Statement: View {
    let head: String
    var rest = ""
    var body: some View {
        (Text(head).font(.heading(.title, weight: .bold)) + Text(rest.isEmpty ? "" : " " + rest).font(.heading(.title)))
            .tracking(-0.4)
            .lineSpacing(3)
            .foregroundStyle(Theme.ink)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}

extension DayReport {
    /// Kết luận của ngày, chỉ nói những gì có số liệu.
    func statement(isToday: Bool) -> (head: String, rest: String) {
        var parts: [String] = []
        if let sleep { parts.append(isToday ? String(localized: "Đêm qua ngủ \(Format.duration(sleep.asleepMinutes)).") : String(localized: "Đêm đó ngủ \(Format.duration(sleep.asleepMinutes)).")) }
        if let value = hrv.value, let base = hrv.base, base > 0 {
            let percent = Int(((value / base - 1) * 100).rounded())
            parts.append(percent == 0 ? String(localized: "HRV ngang mức nền.") : percent > 0 ? String(localized: "HRV cao hơn mức nền \(percent)%.") : String(localized: "HRV thấp hơn mức nền \(-percent)%."))
        }
        if let strain = scores.strain { parts.append(isToday ? String(localized: "Vận động đang ở \(Int(strain.rounded())).") : String(localized: "Vận động đạt \(Int(strain.rounded())).")) }
        let head = scores.recovery.map { String(localized: "Hồi phục \(Int($0.rounded())) trên 100.") } ?? String(localized: "Chưa có điểm hồi phục.")
        return (head, parts.isEmpty ? String(localized: "Đeo vòng khi ngủ rồi đồng bộ để có kết quả sáng hôm sau.") : parts.joined(separator: " "))
    }
}

extension SleepStage {
    var label: String {
        switch self {
        case .deep: String(localized: "Sâu")
        case .rem: "REM"
        case .core: String(localized: "Nông")
        case .awake: String(localized: "Thức")
        case .inBed: String(localized: "Trên giường")
        }
    }
    /// Bảng màu đã kiểm tra tương phản và mù màu trên cả hai nền.
    var color: Color {
        switch self {
        case .deep: Color(light: 0x3049B5, dark: 0x4F6BED)
        case .rem: Color(light: 0xA963DD, dark: 0xB07CE8)
        case .core: Color(light: 0x0A8F7A, dark: 0x1FA3B8)
        case .awake: Color(light: 0xB8720F, dark: 0xC98A3A)
        case .inBed: Theme.muted
        }
    }
}

extension WorkoutKind {
    var label: String {
        switch self {
        case .basketball: String(localized: "Bóng rổ")
        case .running: String(localized: "Chạy bộ")
        case .walking: String(localized: "Đi bộ")
        case .cycling: String(localized: "Đạp xe")
        case .swimming: String(localized: "Bơi")
        case .strength: "Calisthenics"
        // Tên môn là danh tính đã lưu bằng tiếng Việt; chỉ dịch khi hiện ra.
        case .sport(let name), .other(let name): String(localized: String.LocalizationValue(name))
        }
    }
    var icon: String {
        switch self {
        case .basketball: "basketball.fill"
        case .running: "figure.run"
        case .strength: "figure.strengthtraining.traditional"
        case .walking: "figure.walk"
        case .cycling: "figure.outdoor.cycle"
        case .swimming: "figure.pool.swim"
        case .sport: "sportscourt.fill"
        case .other: "figure.mixed.cardio"
        }
    }
}

/// Số hiển thị; nil luôn thành "Chưa có", không bao giờ là 0 giả.
enum Format {
    static func number(_ value: Double?, digits: Int = 0) -> String? {
        value.map { $0.formatted(.number.precision(.fractionLength(0...digits)).locale(Language.locale)) }
    }
    static func duration(_ minutes: Double) -> String {
        let total = Int(minutes.rounded())
        return total < 60 ? String(localized: "\(total) phút") : String(localized: "\(total / 60) giờ \(total % 60) phút")
    }
    static func hoursMinutes(_ minutes: Double) -> String {
        let total = Int(minutes.rounded())
        return String(format: "%d:%02d", total / 60, total % 60)
    }
    static func clock(_ date: Date) -> String {
        date.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits).locale(Language.locale))
    }
    static func clock(hour: Double) -> String {
        let total = Int((hour * 60).rounded())
        // Giờ âm là tối hôm trước; 24 giữ nguyên để trục cả ngày kết thúc ở 24:00.
        let wrapped = total < 0 ? total + 1440 : total
        return String(format: "%02d:%02d", wrapped / 60, wrapped % 60)
    }
}

/// Khung chung của mọi mục. Tiêu đề nằm ngay trên nét viền, như cửa sổ trong terminal.
struct StatCard<Content: View>: View {
    let title: String
    var subtitle = ""
    var icon: String?
    var color = Theme.ink
    /// Khối đen, dành cho đúng một mục trên màn hình.
    var isSlab = false
    /// Linh thú đi trên nét viền dưới, và điểm quyết định nó khỏe hay mệt.
    var beast: Beast?
    var score: Double?
    @Environment(\.showsBeasts) private var showsBeasts
    @ViewBuilder let content: Content

    var body: some View {
        if isSlab {
            framed.padding(8).background(Theme.slab).environment(\.colorScheme, .dark)
        } else {
            framed
        }
    }

    private var framed: some View {
        VStack(alignment: .leading, spacing: 14) { content }
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 16).padding(.top, 22).padding(.bottom, walker == nil ? 16 : BeastWalk.height + 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .overlay(alignment: .bottom) {
                if let walker { BeastWalk(beast: walker, score: score).padding(.horizontal, 10).padding(.bottom, 4) }
            }
            .doubleFrame()
            .contentShape(.rect)  // chạm khoảng trống trong thẻ cũng mở được
            .overlay(alignment: .top) {
                HStack(spacing: 0) {
                    onBorder {
                        if let icon { Image(systemName: icon).accessibilityHidden(true).foregroundStyle(color) }
                        Text(title).fontWeight(.bold)
                    }
                    .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 8)
                    if !subtitle.isEmpty { onBorder { Text(subtitle).font(.footnote).monospacedDigit().foregroundStyle(Theme.muted) } }
                }
                .padding(.horizontal, 12)
                .alignmentGuide(.top) { $0[VerticalAlignment.center] - 2 }
            }
            .padding(.top, isSlab ? 10 : 8)
    }

    private var walker: Beast? { showsBeasts ? beast : nil }

    /// Đè lên giữa hai nét viền; nền cùng màu để ngắt nét ở hai bên chữ.
    private func onBorder(@ViewBuilder _ label: () -> some View) -> some View {
        HStack(spacing: 6, content: label)
            .font(.subheadline)
            .lineLimit(1)
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 6)
            .background(isSlab ? Theme.slab : Theme.paper)
    }
}

struct MetricRow: View {
    let label: String
    let value: String?
    var unit = ""

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(label).foregroundStyle(Theme.muted)
            Spacer(minLength: 4)
            if let value {
                Text(value).fontWeight(.semibold).monospacedDigit()
                if !unit.isEmpty { Text(unit).foregroundStyle(Theme.muted) }
            } else {
                Text("Chưa có").foregroundStyle(Theme.muted)
            }
        }
        .font(.footnote)
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }
}

struct BigNumber: View {
    let value: Double?
    var size: CGFloat = 44

    var body: some View {
        Group {
            if let value { RollingNumber(value: value) } else { Text("–") }
        }
            .font(.heading(size: size, weight: .semibold).monospacedDigit())
            .foregroundStyle(value == nil ? Theme.muted : Theme.ink)
            .accessibilityLabel(value.map { String(Int($0.rounded())) } ?? String(localized: "Chưa có"))
    }
}

struct EmptyHint: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(Theme.muted)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Khối biên tập thoáng (không đóng khung đôi), dùng cho các mục phụ để màn hình có điểm nhấn và khoảng thở.
struct EditorialSection<Content: View>: View {
    let title: String
    var subtitle = ""
    var icon: String?
    var color = Theme.ink
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if Season.isOn { KnitBand(pattern: .trim, stitch: 3) } else { Rectangle().fill(Theme.ink).frame(height: 1) }
            HStack(spacing: 6) {
                if let icon { Image(systemName: icon).accessibilityHidden(true).foregroundStyle(color) }
                Text(title).font(.subheadline.weight(.bold))
                Spacer(minLength: 8)
                if !subtitle.isEmpty {
                    Text(subtitle).font(.caption).monospacedDigit().foregroundStyle(Theme.muted)
                }
            }
            .accessibilityAddTraits(.isHeader)
            content
        }
        .foregroundStyle(Theme.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Hạt giấy mịn rất nhẹ tạo cảm giác giấy in ấn (anarlog.so), không tốn pin vì vẽ tĩnh.
struct PaperGrain: View {
    var body: some View {
        Canvas { ctx, size in
            let step: CGFloat = 28
            var seed: UInt64 = 0x5EED_CAFE
            var y: CGFloat = 0
            while y < size.height {
                var x: CGFloat = 0
                while x < size.width {
                    seed = seed &* 6364136223846793005 &+ 1442695040888963407
                    let ox = CGFloat((seed >> 16) & 0xFF) / 255.0 * step
                    let oy = CGFloat((seed >> 24) & 0xFF) / 255.0 * step
                    let alpha = Double((seed >> 32) & 0xF) / 15.0 * 0.035 + 0.01
                    ctx.fill(Path(CGRect(x: x + ox, y: y + oy, width: 1.2, height: 1.2)), with: .color(Theme.ink.opacity(alpha)))
                    x += step
                }
                y += step
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
