import Charts
import SwiftUI

struct EnergyCard: View {
    let report: DayReport
    let isToday: Bool
    @State private var visible = false
    @State private var drained = false
    @State private var number = 0.0
    @State private var playedDay: Date?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var levels: [Double] { report.energy.compactMap(\.value) }
    private var current: Double? { report.scores.energyCurrent }

    var body: some View {
        StatCard(title: "Energy Bank", subtitle: "MP", icon: "bolt.fill", color: Theme.energy, beast: .qilin, score: current) {
            if current != nil {
                HStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 0) {
                        BigNumber(value: current.map { _ in number })
                        Text(isToday ? "Hiện tại" : "Cuối ngày").font(.caption).foregroundStyle(Theme.muted)
                    }
                    VStack(spacing: 5) {
                        Battery(points: report.energy, drained: drained, workoutHours: workoutHours)
                        HStack {
                            ForEach(["0h", "6h", "12h", "18h", "24h"], id: \.self) { label in
                                Text(label)
                                if label != "24h" { Spacer() }
                            }
                        }
                        .font(.caption2).foregroundStyle(Theme.muted).padding(.trailing, 8)
                    }
                }
            } else {
                EmptyHint(text: String(localized: "Chưa có. Pin xuất hiện khi có nhịp tim hoặc điểm Recovery trong ngày."))
            }
        }
        .onVisible($visible)
        .task(id: StageKey(visible: visible, day: report.day, values: report.energy.map(\.value))) { await play() }
    }

    private var workoutHours: Set<Int> {
        Set(report.workouts.flatMap { w -> [Int] in
            let from = Int(w.start.timeIntervalSince(report.day) / 3600)
            let to = Int((w.end.timeIntervalSince(report.day) - 1) / 3600)
            return Array(from...max(from, to))
        })
    }

    /// Sạc tới mức buổi sáng, rồi rút dần từng giờ cho tới hiện tại.
    private func play() async {
        guard visible, let first = levels.first, let last = levels.last else { return }
        guard !reduceMotion else { (drained, number) = (true, last); return }
        guard !drained || number != last else { return }
        // Cập nhật trong cùng một ngày thì chỉ nhích tới số mới, không chạy lại từ sáng.
        if playedDay == report.day, drained { return withAnimation(Motion.settle) { number = last } }
        playedDay = report.day
        withAnimation(.spring(duration: 0.45)) { (drained, number) = (false, first) }
        try? await Task.sleep(for: .seconds(0.6))
        guard !Task.isCancelled else { return }
        drained = true
        withAnimation(.easeInOut(duration: Double(levels.count) * Battery.step + 0.3)) { number = last }
    }
}

/// Vỏ pin 24 ô, mỗi ô là một giờ, đầy theo năng lượng cuối giờ đó.
private struct Battery: View {
    static let step = 0.07
    let points: [EnergyPoint]
    let drained: Bool
    let workoutHours: Set<Int>

    private var first: Int { points.first { $0.value != nil }?.hour ?? 0 }
    private func fill(_ p: EnergyPoint) -> Double {
        guard let value = p.value else { return 0 }
        return (drained ? value : points[first].value ?? 0) / 100
    }

    var body: some View {
        HStack(spacing: 3) {
            HStack(spacing: 2) {
                ForEach(points) { p in
                    GeometryReader { geo in
                        Rectangle()
                            .fill(workoutHours.contains(p.hour) ? Theme.amber.opacity(0.4) : Theme.track.opacity(p.value == nil ? 0.5 : 1))
                        Rectangle()
                            .fill(Theme.energy)
                            .frame(height: geo.size.height * fill(p))
                            .animation(drained ? .easeOut(duration: 0.4).delay(Double(p.hour - first) * Self.step) : .spring(duration: 0.45), value: fill(p))
                            .frame(maxHeight: .infinity, alignment: .bottom)
                    }
                }
            }
            .padding(5)
            .overlay { Rectangle().strokeBorder(Theme.ink) }
            Rectangle().fill(Theme.ink).frame(width: 4, height: 20)
        }
        .frame(height: 62)
        .accessibilityHidden(true)
    }
}


extension View {
    /// Cả ngày thì chia 6 giờ; khi phóng to thì chia 30 phút.
    func hourAxis(_ domain: ClosedRange<Double> = 0...24) -> some View {
        let zoomed = domain.upperBound - domain.lowerBound < 12
        let ticks = zoomed
            ? Array(stride(from: (domain.lowerBound * 2).rounded(.up) / 2, through: domain.upperBound, by: 0.5))
            : [0, 6, 12, 18, 24]
        return chartXAxis {
            AxisMarks(values: ticks) { value in
                AxisGridLine().foregroundStyle(Theme.ink.opacity(0.08))
                AxisValueLabel(anchor: zoomed ? .top : value.index == 0 ? .topLeading : value.index == 4 ? .topTrailing : .top) {
                    let hour = value.as(Double.self) ?? 0
                    Text(zoomed ? Format.clock(hour: hour) : "\(Int(hour))h").foregroundStyle(Theme.muted)
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                AxisGridLine().foregroundStyle(Theme.ink.opacity(0.08))
                AxisValueLabel { Text("\(value.as(Int.self) ?? 0)").foregroundStyle(Theme.muted) }
            }
        }
    }
}
