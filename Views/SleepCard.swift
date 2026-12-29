import SwiftUI

struct SleepCard: View {
    let report: DayReport
    @State private var visible = false
    @State private var grown = false
    @State private var number = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    static let shown: [SleepStage] = [.deep, .rem, .core, .awake]

    var body: some View {
        StatCard(title: String(localized: "Giấc ngủ"), icon: "moon.stars.fill", color: Theme.sleep, beast: .turtle, score: report.scores.sleep) {
            if let sleep = report.sleep {
                HStack(alignment: .lastTextBaseline) {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        RollingNumber(value: number).font(.heading(size: 44, weight: .semibold).monospacedDigit())
                        Text("/100").font(.subheadline).foregroundStyle(Theme.muted)
                    }
                    .accessibilityElement()
                    .accessibilityLabel("\(Int((report.scores.sleep ?? 0).rounded())) trên 100")
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        HStack(spacing: 4) {
                            if (report.scores.sleep ?? 0) >= 80 {
                                CherryArt(form: .blossom, size: 20)
                            }
                            Text(Format.duration(sleep.asleepMinutes)).font(.headline)
                        }
                        Text("\(Format.clock(sleep.bedtime)) – \(Format.clock(sleep.wake))")
                            .font(.footnote).foregroundStyle(Theme.muted)
                    }
                    .monospacedDigit()
                }
                Hypnogram(sleep: sleep, compact: true)
                    .dynamicTypeSize(...DynamicTypeSize.large)  // nhãn trục không chồng nhau
                    .frame(height: 116)
                    .mask(alignment: .leading) {
                        Rectangle()
                            .scaleEffect(x: grown ? 1 : 0, anchor: .leading)
                            .animation(reduceMotion ? nil : .easeOut(duration: 1.2), value: grown)
                    }
                HStack {
                    ForEach(Self.shown, id: \.self) { stage in
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 5) {
                                Rectangle().fill(stage.color).frame(width: 7, height: 7)
                                Text(stage.label).foregroundStyle(Theme.muted)
                            }
                            Text(Format.hoursMinutes(sleep.minutes[stage] ?? 0)).fontWeight(.semibold).monospacedDigit()
                        }
                        .font(.footnote)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityElement(children: .combine)
                    }
                }
            } else {
                HStack(alignment: .center, spacing: 12) {
                    HandSketch(kind: .sleepMoon, size: 44)
                    EmptyHint(text: String(localized: "Chưa có. Đeo Helio Strap khi ngủ, sáng dậy mở Zepp để đồng bộ rồi kéo xuống làm mới."))
                }
            }
            Divider().overlay(Theme.line)
            labTable
            DetailLink(text: String(localized: "Xem chi tiết giấc ngủ"))
        }
        .onVisible($visible)
        // Buff đầu ngày: biểu đồ vẽ ra một lần từ lúc ngủ tới lúc dậy.
        .task(id: StageKey(visible: visible, day: report.day, values: [report.scores.sleep])) {
            guard visible else { return }
            withAnimation(reduceMotion ? nil : Motion.buff) { number = report.scores.sleep ?? 0 }
            grown = true
        }
    }

    /// Bảng kết quả kèm khoảng tham chiếu, như phiếu xét nghiệm.
    private var labTable: some View {
        let metrics = (report.sleep?.continuity.filter { !$0.reference.isAppTarget && $0.value != nil } ?? [])
        return Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
            GridRow {
                Text("Chỉ số").frame(maxWidth: .infinity, alignment: .leading)
                Text("Kết quả").gridColumnAlignment(.trailing)
                Text("Tham chiếu").gridColumnAlignment(.trailing)
                Color.clear.frame(width: 14, height: 1)
            }
            .foregroundStyle(Theme.muted)
            .accessibilityHidden(true)
            ForEach(metrics) { m in
                GridRow {
                    Text(m.name)
                    Text(m.text ?? String(localized: "Chưa có")).fontWeight(m.value == nil ? .regular : .semibold)
                        .foregroundStyle(m.value == nil ? Theme.muted : Theme.ink)
                    Text(m.reference.text).foregroundStyle(Theme.muted)
                    ZStack { if let flag = m.flag { FlagLabel(flag: flag, iconOnly: true) } }.frame(width: 14)
                }
            }
        }
        .font(.footnote)
        .monospacedDigit()
    }
}
