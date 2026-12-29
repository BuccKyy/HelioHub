import SwiftUI

/// Màn hình chào hỏi ngắn khi mở app: một linh thú ngẫu nhiên xuất hiện chào theo khung giờ trước khi vào màn hình chính.
struct BeastGreetingView: View {
    let beast: Beast
    let look: Look
    let onDismiss: () -> Void

    @AppStorage("playerName") private var playerName = ""
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var startedAt = Date()
    @State private var lineIndex = Int.random(in: 0..<3)
    @State private var cherryForm = CherryForm.allCases.randomElement() ?? .twin

    private static let duration = 3.2

    private var hour: Double {
        let comps = Calendar.current.dateComponents([.hour, .minute], from: startedAt)
        return Double(comps.hour ?? 9) + Double(comps.minute ?? 0) / 60.0
    }

    private var timeGreeting: String {
        let name = playerName.trimmingCharacters(in: .whitespacesAndNewlines)
        let who = name.isEmpty ? String(localized: "bạn") : name
        return Season.isOn ? Season.greeting(startedAt, name: who) : Self.hello(startedAt, name: who)
    }

    static func hello(_ date: Date, name who: String) -> String {
        switch Calendar.current.component(.hour, from: date) {
        case 5..<11: return String(localized: "Chào buổi sáng, \(who).")
        case 11..<14: return String(localized: "Chào buổi trưa, \(who).")
        case 14..<18: return String(localized: "Chào buổi chiều, \(who).")
        case 18..<22: return String(localized: "Chào buổi tối, \(who).")
        default: return String(localized: "Khuya rồi đấy, \(who).")
        }
    }

    private var message: String {
        let h = Calendar.current.component(.hour, from: startedAt)
        if h >= 22 || h < 5 {
            switch beast {
            case .turtle: return String(localized: "Đến giờ nghỉ rồi. Lên giường sớm để giấc ngủ sâu giữ nhịp cho ngày mai nhé.")
            case .phoenix: return String(localized: "Đêm nay ngủ đủ giấc nhé — tôi sẽ chấm điểm HRV và hồi phục sáng mai cho bạn.")
            case .dragon: return String(localized: "Hôm nay chiến đấu đủ rồi, hạ nhiệt để cơ thể nạp lại sức bền thôi.")
            case .qilin: return String(localized: "Giữ nhịp thở chậm lại trước khi ngủ, sáng mai lại tràn đầy năng lượng.")
            }
        }
        let lines: [String] = switch beast {
        case .phoenix: [
            String(localized: "Cơ thể hôm nay thấy sao? Vào xem HRV và điểm hồi phục nào."),
            String(localized: "Hồi phục kỹ thì bước ra sân mới bùng nổ bền bỉ được."),
            String(localized: "Tôi đã sẵn sàng đọc nhịp tim nghỉ và mức nền sáng nay cùng bạn."),
        ]
        case .dragon: [
            String(localized: "Sẵn sàng ra sân chưa? Vào kiểm tra ngân sách Vận động hôm nay nhé."),
            String(localized: "Giữ cường độ thông minh — mạnh mẽ nhưng không để quá tải bất ngờ."),
            String(localized: "Mỗi buổi tập đều ghi dấu nhịp tim. Hôm nay ta nhắm mức nào đây?"),
        ]
        case .qilin: [
            String(localized: "Năng lượng hôm nay đang chờ bạn dẫn nhịp. Mở sổ theo dõi thôi!"),
            String(localized: "Nhịp sống đều đặn là sức mạnh bền nhất — cùng xem chỉ số hiện tại."),
            String(localized: "Từng bước chân và nhịp tim hôm nay đều được ghi lại rõ ràng trên máy."),
        ]
        case .turtle: [
            String(localized: "Đêm qua ngủ có sâu không? Vào xem bản đồ giấc ngủ và độ đều SRI nhé."),
            String(localized: "Ngủ đều giờ là bí kíp hồi phục tốt nhất của bạn đấy."),
            String(localized: "Giấc ngủ chất lượng nuôi cả ngày dài — cùng kiểm tra kết quả đêm qua nào."),
        ]
        }
        return lines[lineIndex % lines.count]
    }

    var body: some View {
        ZStack {
            Theme.background
            VStack(spacing: 20) {
                if Season.isOn { KnitBand(pattern: .hem).padding(.horizontal, -20).padding(.top, -20) }
                HStack(spacing: 8) {
                    CherryArt(form: cherryForm, size: 32)
                    GlyphScrambleText("GREET // \(beast.name.uppercased()) · \(Format.clock(startedAt))")
                        .font(.system(size: 11, weight: .semibold).monospacedDigit())
                        .foregroundStyle(Theme.muted)
                    Spacer()
                    Text(beast.stat.uppercased())
                        .font(.system(size: 11, weight: .bold).monospacedDigit())
                        .foregroundStyle(beast.body)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .overlay { Rectangle().strokeBorder(beast.body.opacity(0.7), lineWidth: 1) }
                }

                ZStack {
                    SkyView(hour: hour)
                    FlyingBeastHero(beast: beast, look: look, hour: hour, isPlaying: !reduceMotion)
                    if Season.isOn { Snowfall(color: .white, count: 60) }
                }
                .environment(\.colorScheme, .dark)
                .frame(height: 260)
                .doubleFrame()

                VStack(alignment: .leading, spacing: 8) {
                    Text(timeGreeting)
                        .font(.heading(.title2, weight: .bold))
                        .foregroundStyle(Theme.ink)
                    Text(message)
                        .font(.subheadline)
                        .foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                VStack(spacing: 8) {
                    GeometryReader { geo in
                        // Chỉ thanh này cần vẽ theo thời gian; bọc cả màn hình thì cảnh 3D bị dựng lại ở mọi khung.
                        TimelineView(.animation(minimumInterval: 1.0 / 24, paused: reduceMotion)) { timeline in
                            let progress = min(1, max(0, timeline.date.timeIntervalSince(startedAt)) / Self.duration)
                            Rectangle().fill(Theme.track)
                            Rectangle().fill(Theme.ink).frame(width: geo.size.width * progress)
                        }
                    }
                    .frame(height: 3)
                    HStack {
                        Text("Chạm bất kỳ đâu để vào")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(Theme.muted)
                        Spacer()
                        Text("Vào ngay →")
                            .font(.system(.caption, weight: .bold).monospacedDigit())
                            .foregroundStyle(Theme.ink)
                    }
                }
            }
            .padding(24)
            .background { Theme.paper }
            .doubleFrame()
            .padding(.horizontal, 22)
        }
        .contentShape(.rect)
        .onTapGesture(perform: onDismiss)
        .task {
            try? await Task.sleep(for: .seconds(Self.duration))
            if !Task.isCancelled { onDismiss() }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Chạm để vào màn hình chính")
    }
}
