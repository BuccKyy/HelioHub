import SwiftUI

struct RecoveryCard: View {
    let report: DayReport
    @State private var visible = false
    @State private var shown = 0.0
    @State private var sloshing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        StatCard(title: Beast.phoenix.stat, icon: "heart.fill", color: Theme.recovery, beast: .phoenix, score: report.scores.recovery) {
            VStack(spacing: 8) {
                PixelHeart(level: shown / 100, sloshing: sloshing, color: Theme.recovery)
                HStack(spacing: 4) {
                    BigNumber(value: report.scores.recovery.map { _ in shown }, size: 34)
                    if let rec = report.scores.recovery, rec >= 67 {
                        CherryArt(form: rec >= 85 ? .golden : .single, size: 22)
                    }
                }
            }
            .frame(height: 136)
            .frame(maxWidth: .infinity)

            Spacer(minLength: 0)
            if report.scores.recovery == nil {
                EmptyHint(text: report.scores.baselineReady
                    ? String(localized: "Chưa có. Mở Zepp để đồng bộ đêm qua, rồi kéo xuống làm mới.")
                    : String(localized: "Chưa có. Cần 3 ngày HRV hoặc nhịp nghỉ từ Zepp để có mốc so sánh."))
            }
            VStack(spacing: 6) {
                metric("HRV", report.hrv.value, "ms", base: report.hrv.base)
                metric(String(localized: "Nhịp nghỉ"), report.daily.restingHR, "", base: report.rhrBaseline)
            }
        }
        .onVisible($visible)
        // Buff đầu ngày: dâng một lần, sóng sánh vài giây rồi đứng yên.
        .task(id: StageKey(visible: visible, day: report.day, values: [report.scores.recovery])) {
            guard visible else { return }
            let target = report.scores.recovery ?? 0
            guard !reduceMotion else { shown = target; return }
            guard shown != target else { return }
            sloshing = true
            withAnimation(Motion.buff) { shown = target }
            try? await Task.sleep(for: .seconds(4))
            if !Task.isCancelled { sloshing = false }
        }
    }

    /// Kèm % lệch so với đường cơ sở khi có đủ dữ liệu.
    private func metric(_ label: String, _ value: Double?, _ unit: String, base: Double?) -> some View {
        var suffix = unit
        if let value, let base, base > 0 {
            let percent = Int(((value / base - 1) * 100).rounded())
            suffix += " (\(percent > 0 ? "+" : "")\(percent)%)"
        }
        return MetricRow(label: label, value: Format.number(value), unit: suffix)
    }
}

/// Trái tim ô vuông như thanh máu trong game; số hàng được tô là mức điểm.
struct PixelHeart: View, Animatable {
    var level: Double
    var sloshing = false
    let color: Color

    var animatableData: Double {
        get { level }
        set { level = newValue }
    }

    static let rows = [
        ".XXX...XXX.", "XXXXX.XXXXX", "XXXXXXXXXXX", "XXXXXXXXXXX", "XXXXXXXXXXX",
        ".XXXXXXXXX.", "..XXXXXXX..", "...XXXXX...", "....XXX....", ".....X.....",
    ].map { $0.map { $0 == "X" } }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !sloshing)) { timeline in
            Canvas { context, size in
                let t = timeline.date.timeIntervalSinceReferenceDate
                let count = Double(Self.rows.count)
                let cell = min(size.width / 11, size.height / count)
                let gap = max(1, cell * 0.12)
                let origin = CGPoint(x: (size.width - cell * 11) / 2, y: (size.height - cell * count) / 2)
                // Gần đầy hoặc gần cạn thì sóng nhỏ lại, để mực không nói sai điểm.
                let wave = sloshing ? min(1, min(level, 1 - level) * 6) : 0
                for (y, row) in Self.rows.enumerated() {
                    for (x, isOn) in row.enumerated() where isOn {
                        let rect = CGRect(x: origin.x + Double(x) * cell, y: origin.y + Double(y) * cell, width: cell - gap, height: cell - gap)
                        let height = level * count + sin(Double(x) * 0.75 + t * 3.6) * wave
                        // Hàng ở mặt nước được tô nhạt theo phần đã đầy.
                        let filled = min(1, max(0, height - (count - 1 - Double(y))))
                        context.fill(Path(rect), with: .color(Theme.track))
                        if filled > 0 { context.fill(Path(rect), with: .color(color.opacity(filled))) }
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }
}
