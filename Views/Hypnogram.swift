import Charts
import SwiftUI

/// Giai đoạn ngủ theo giờ: càng xuống thấp càng ngủ sâu. Trục giờ dùng chung với nhịp tim trong đêm.
struct Hypnogram: View {
    let sleep: SleepSummary
    var compact = false
    var picked: Double?

    private static let lanes: [SleepStage] = [.deep, .core, .rem, .awake]  // từ dưới lên

    private struct Block: Identifiable {
        let start: Double
        let end: Double
        let lane: Int
        let color: Color
        var id: Double { start }
    }

    private var blocks: [Block] {
        sleep.timeline.compactMap { s in
            Self.lanes.firstIndex(of: s.stage).map {
                Block(start: sleep.hour(s.start), end: sleep.hour(s.end), lane: $0, color: s.stage.color)
            }
        }
    }

    var body: some View {
        let blocks = blocks
        Chart {
            // Nét nối dọc cho thấy chuyển từ giai đoạn nào sang giai đoạn nào.
            ForEach(Array(zip(blocks, blocks.dropFirst())), id: \.1.id) { a, b in
                if abs(a.end - b.start) < 0.01 {
                    RuleMark(x: .value("Giờ", b.start), yStart: .value("Từ", Double(a.lane) + 0.5), yEnd: .value("Đến", Double(b.lane) + 0.5))
                        .foregroundStyle(Theme.ink.opacity(0.4))
                        .lineStyle(StrokeStyle(lineWidth: 1))
                }
            }
            ForEach(blocks) { b in
                RectangleMark(
                    xStart: .value("Bắt đầu", b.start), xEnd: .value("Kết thúc", b.end),
                    yStart: .value("Đáy", Double(b.lane) + 0.24), yEnd: .value("Đỉnh", Double(b.lane) + 0.76))
                    .foregroundStyle(b.color)
            }
            if let picked {
                RuleMark(x: .value("Giờ", picked)).foregroundStyle(Theme.ink.opacity(0.7))
            }
        }
        .chartXScale(domain: sleep.hours)
        .chartYScale(domain: 0...Double(Self.lanes.count))
        .chartYAxis {
            AxisMarks(position: .leading, values: Self.lanes.indices.map { Double($0) + 0.5 }) { value in
                AxisGridLine().foregroundStyle(Theme.ink.opacity(0.06))
                AxisValueLabel {
                    Text(Self.lanes[value.index].label).foregroundStyle(Theme.muted).frame(width: SleepAxis.labelWidth, alignment: .leading)
                }
            }
        }
        .chartXAxis { if compact { SleepAxis.hours(sleep, labels: true) } else { SleepAxis.hours(sleep, labels: false) } }
        .accessibilityElement()
        .accessibilityLabel("Giai đoạn ngủ theo giờ, thức \(sleep.awakenings) lần")
    }
}

/// Trục chung để hai biểu đồ trong đêm thẳng hàng với nhau.
enum SleepAxis {
    static let labelWidth = 44.0

    @AxisContentBuilder
    static func hours(_ sleep: SleepSummary, labels: Bool) -> some AxisContent {
        let first = Int(sleep.hours.lowerBound.rounded(.up)), last = Int(sleep.hours.upperBound.rounded(.down))
        AxisMarks(values: Array(stride(from: first, through: max(first, last), by: 2)).map(Double.init)) { value in
            AxisGridLine().foregroundStyle(Theme.ink.opacity(0.08))
            let hour = value.as(Double.self) ?? 0
            // Nhãn quá sát mép sẽ bị cắt, nên chỉ giữ vạch.
            if labels, hour - sleep.hours.lowerBound > 0.4, sleep.hours.upperBound - hour > 0.4 {
                AxisValueLabel(anchor: .top) {
                    Text(Format.clock(hour: hour)).foregroundStyle(Theme.muted)
                }
            }
        }
    }
}

extension SleepSummary {
    /// Giờ so với 0:00 của ngày thức dậy; âm là tối hôm trước.
    func hour(_ date: Date) -> Double { date.timeIntervalSince(Calendar.current.startOfDay(for: wake)) / 3600 }
    var hours: ClosedRange<Double> { hour(bedtime)...hour(wake) }

    func stage(at hour: Double) -> SleepStage? {
        timeline.first { self.hour($0.start) <= hour && hour < self.hour($0.end) }?.stage
    }
}
