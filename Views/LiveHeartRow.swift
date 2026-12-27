import SwiftUI

/// Bật, tắt và theo dõi nhịp tim trực tiếp từ vòng.
struct LiveHeartRow: View {
    @Environment(LiveHeartMonitor.self) private var live
    @Environment(\.showsBeasts) private var showsBeasts
    @Environment(\.looks) private var looks
    @Environment(\.colorScheme) private var scheme
    @State private var visible = false
    let maxHR: Int
    /// Khi thẻ không có số lớn ở trên thì hiện BPM ngay tại đây.
    var showsNumber = false
    @State private var opensLiveHUD = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.subheadline.weight(.semibold))
                    if let detail { Text(detail).font(.footnote).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true) }
                }
                .monospacedDigit()
                Spacer(minLength: 4)
                Button { opensLiveHUD = true } label: {
                    Text("HUD").boxed()
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Mở màn hình tập trực tiếp")
                Button { live.setEnabled(!live.isEnabled) } label: {
                    Text(live.isEnabled ? "Tắt" : "Kết nối")
                        .boxed()
                }
                .buttonStyle(.plain)
                .accessibilityLabel(live.isEnabled ? "Tắt nhịp tim trực tiếp" : "Kết nối nhịp tim trực tiếp")
            }
            if live.samples.count >= 2, let last = live.samples.last { trace(last) }
        }
        .fullScreenCover(isPresented: $opensLiveHUD) {
            LiveSessionView(maxHR: maxHR)
        }
    }

    private var title: String {
        guard let bpm = live.bpm else { return String(localized: "Nhịp tim trực tiếp") }
        return showsNumber ? String(localized: "Trực tiếp: \(Int(bpm)) bpm") : String(localized: "Trực tiếp từ Helio Strap")
    }

    private var detail: String? {
        if let bpm = live.bpm { return String(localized: "\(Int((bpm / Double(maxHR) * 100).rounded()))% nhịp tối đa, 2 phút gần nhất") }
        let hint = String(localized: "Chưa có nhịp tim. Đeo vòng và bật Heart Rate Broadcast (bản cũ: Heart Rate Push) trong Zepp → Thiết bị → Helio Strap → Theo dõi sức khỏe.")
        switch live.state {
        case .off: return String(localized: "Đọc thẳng từ vòng qua Bluetooth, mỗi giây một lần.")
        case .bluetoothOff: return String(localized: "Bluetooth đang tắt. Bật lại trong Trung tâm điều khiển.")
        case .denied: return String(localized: "Chưa có quyền Bluetooth. Mở Cài đặt → Helio Hub → Bluetooth.")
        case .unsupported: return String(localized: "Máy này không có Bluetooth. Hãy thử trên iPhone.")
        case .searching: return live.isStalled ? hint : String(localized: "Đang tìm Helio Strap…")
        case .connecting, .connected: return live.isStalled ? hint : String(localized: "Đã thấy vòng, đang chờ nhịp tim…")
        }
    }

    /// Đường nhịp tim 2 phút gần nhất, trôi liên tục; rồng chạy ở đầu đường, mỗi nhịp tim một bước.
    private func trace(_ last: LiveHeartMonitor.Sample) -> some View {
        let samples = live.samples
        let bpms = samples.map(\.bpm)
        let low = bpms.min()! - 4, high = bpms.max()! + 4
        let color = Motion.zoneColor(last.bpm, maxHR: maxHR)
        let reel = BeastSprite.reel(.dragon, looks[.dragon] ?? Look(), isDark: scheme == .dark)
        return BeatTimeline(bpm: { _ in live.bpm }, active: visible) { _, phase, date in
            Canvas { context, size in
                let head = size.width - 26, top = 32.0
                func point(_ s: LiveHeartMonitor.Sample) -> CGPoint {
                    CGPoint(
                        x: head * (1 - date.timeIntervalSince(s.date) / LiveHeartMonitor.window),
                        y: top + (size.height - top - 3) * (1 - (s.bpm - low) / (high - low)))
                }
                var path = Path()
                path.addLines(samples.map(point))
                let end = point(last)
                path.addLine(to: CGPoint(x: head, y: end.y))
                context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: 2, lineJoin: .round))
                if showsBeasts {
                    reel.draw(
                        in: context, feet: CGPoint(x: head, y: end.y - 1), pixel: 2, stride: phase, lift: 5 * sin(.pi * phase))
                } else {
                    context.fill(Path(CGRect(x: head - 3, y: end.y - 3, width: 6, height: 6)), with: .color(color))
                }
            }
        }
        .frame(height: 84)
        .clipped()
        .onVisible($visible)
        .accessibilityHidden(true)
    }
}
