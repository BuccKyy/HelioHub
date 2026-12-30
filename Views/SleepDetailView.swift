import Charts
import SwiftUI

/// Bố cục theo phiếu kết quả đo giấc ngủ: kết luận, diễn biến, chỉ số kèm khoảng tham chiếu, rồi xu hướng.
struct SleepDetailView: View {
    @Environment(DashboardViewModel.self) private var model
    @State private var picked: Double?
    @State private var pickedNight: Date?

    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            if let report = model.report {
                if let sleep = report.sleep, let score = report.scores.sleep {
                    summary(sleep, score: score, breathing: report.daily.breathing)
                    night(sleep)
                    Block(title: String(localized: "Chỉ số giấc ngủ"), note: String(localized: "Vạch đậm là đêm nay, dải màu là khoảng tham chiếu.")) {
                        VStack(spacing: 20) {
                            ForEach(sleep.continuity) { m in
                                RangeRow(metric: m, color: Theme.sleep, missing: String(localized: "Nguồn không ghi giờ lên giường"))
                            }
                        }
                    }
                    architecture(sleep)
                } else {
                    EmptyHint(text: String(localized: "Chưa có giấc ngủ cho đêm này. Đeo Helio Strap khi ngủ, sáng dậy mở Zepp để đồng bộ. Bạn vẫn có thể chọn đêm khác ở biểu đồ bên dưới."))
                }
                breathing(report)
                vitals(report)
                if let sleep = report.sleep { breakdown(sleep, regularity: report.regularity) }
                nights
                schedule
                sources
            }
        }
        .detailPage(String(localized: "Giấc ngủ"), picked: $pickedNight)
        .onChange(of: model.selectedDay) { picked = nil }
    }

    // MARK: Đêm đang xem

    private func summary(_ sleep: SleepSummary, score: Double, breathing: [LabMetric]) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Statement(head: String(localized: "Giấc ngủ \(Int(score.rounded())) trên 100."), rest: findings(sleep.continuity + sleep.architecture + breathing))
            HStack(alignment: .top, spacing: 12) {
                Figure(label: String(localized: "Thời gian ngủ"), value: Format.hoursMinutes(sleep.asleepMinutes), unit: String(localized: "giờ"))
                Figure(label: String(localized: "Bắt đầu"), value: Format.clock(sleep.bedtime))
                Figure(label: String(localized: "Thức dậy"), value: Format.clock(sleep.wake))
            }
            if let report = model.report {
                Text("Nguồn: Giấc ngủ [\(report.sourceBadge("sleep"))], HRV [\(report.sourceBadge(report.hrv.isRMSSD ? "rmssd" : "hrv"))], Nhịp thở [\(report.sourceBadge("breath"))]")
                    .font(.caption.monospacedDigit()).foregroundStyle(Theme.muted)
            }
        }
    }

    private func findings(_ metrics: [LabMetric]) -> String {
        let known = metrics.filter { $0.value != nil }
        let outside = known.filter { $0.flag != .within }
        let head = String(localized: "\(known.count - outside.count) trên \(known.count) chỉ số nằm trong khoảng tham chiếu.")
        guard !outside.isEmpty else { return head }
        let list = outside.map { $0.flag == .low ? String(localized: "\($0.name) thấp") : String(localized: "\($0.name) cao") }.joined(separator: ", ")
        return String(localized: "\(head) Ngoài khoảng: \(list).")
    }

    private func night(_ sleep: SleepSummary) -> some View {
        Block(title: String(localized: "Diễn biến trong đêm"), note: readout(sleep)) {
            Hypnogram(sleep: sleep, picked: picked)
                .chartXSelection(value: $picked)
                .frame(height: 170)
            if sleep.pulse.isEmpty {
                EmptyHint(text: String(localized: "Chưa có nhịp tim trong đêm này."))
            } else {
                nightPulse(sleep)
            }
        }
    }

    private func readout(_ sleep: SleepSummary) -> String {
        guard let picked else { return String(localized: "Giai đoạn ngủ và nhịp tim trên cùng trục giờ. Chạm giữ để đọc từng thời điểm.") }
        let bpm = sleep.pulse.min { abs($0.hour - picked) < abs($1.hour - picked) }
        return [Format.clock(hour: picked), sleep.stage(at: picked)?.label, bpm.map { "\(Int($0.bpm.rounded())) bpm" }]
            .compactMap { $0 }.joined(separator: ", ")
    }

    private func nightPulse(_ sleep: SleepSummary) -> some View {
        let bpms = sleep.pulse.map(\.bpm)
        let low = sleep.pulse.min { $0.bpm < $1.bpm }!
        let range = (bpms.min()! - 4)...(bpms.max()! + 4)
        return VStack(alignment: .leading, spacing: 8) {
            Chart {
                ForEach(sleep.pulse) { m in
                    LineMark(x: .value("Giờ", m.hour), y: .value("BPM", m.bpm), series: .value("Đoạn", m.run))
                        .foregroundStyle(Theme.heart)
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                }
                .interpolationMethod(.monotone)
                PointMark(x: .value("Giờ", low.hour), y: .value("BPM", low.bpm)).foregroundStyle(Theme.ink).symbolSize(45)
                if let picked { RuleMark(x: .value("Giờ", picked)).foregroundStyle(Theme.ink.opacity(0.7)) }
            }
            .chartXScale(domain: sleep.hours)
            .chartYScale(domain: range)
            .chartXSelection(value: $picked)
            .chartXAxis { SleepAxis.hours(sleep, labels: true) }
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { value in
                    AxisGridLine().foregroundStyle(Theme.ink.opacity(0.08))
                    AxisValueLabel {
                        Text("\(value.as(Int.self) ?? 0)").foregroundStyle(Theme.muted).frame(width: SleepAxis.labelWidth, alignment: .leading)
                    }
                }
            }
            .frame(height: 120)
            .accessibilityLabel("Nhịp tim trong đêm")
            Text("Đường là trung bình mỗi 5 phút, thấp nhất \(Int(low.bpm.rounded())) bpm lúc \(Format.clock(hour: low.hour)).")
                .font(.footnote).foregroundStyle(Theme.muted)
        }
    }

    private func architecture(_ sleep: SleepSummary) -> some View {
        Block(title: String(localized: "Cấu trúc giấc ngủ"), note: String(localized: "Tỷ lệ trên thời gian ngủ thực. Thức \(sleep.awakenings) lần trong đêm.")) {
            GeometryReader { geo in
                HStack(spacing: 2) {
                    ForEach(sleep.architecture) { m in
                        Rectangle().fill(m.stage?.color ?? .clear)
                            .frame(width: max(0, geo.size.width - 4) * (m.value ?? 0) / 100)
                    }
                }
            }
            .frame(height: 18)
            .clipShape(.rect)
            .accessibilityHidden(true)
            VStack(spacing: 20) {
                ForEach(sleep.architecture) { m in
                    let stage = m.stage ?? .core
                    RangeRow(metric: m, color: stage.color, extra: Format.duration(sleep.minutes[stage, default: 0]))
                }
            }
        }
    }

    private func vitals(_ report: DayReport) -> some View {
        Block(title: String(localized: "Sinh hiệu trong đêm"), note: String(localized: "Dải mờ là mức thường của riêng bạn trong 14 ngày, chấm đậm là đêm đang xem.")) {
            VStack(spacing: 20) {
                if HealthHRV.known != .rmssd { vital("HRV (SDNN)", \.hrvAvgMs, "ms", report) }
                vital("HRV (RMSSD)", \.rmssdMs, "ms", report)
                vital(String(localized: "Nhịp tim nghỉ"), \.restingHR, "bpm", report)
                vital(String(localized: "Lệch nhiệt độ da"), \.skinTempDelta, "°C", report, digits: 1)
            }
        }
    }

    private func breathing(_ report: DayReport) -> some View {
        Block(title: String(localized: "Hô hấp")) {
            VStack(spacing: 20) {
                ForEach(report.daily.breathing) { RangeRow(metric: $0, color: Theme.sleep, missing: String(localized: "Zepp chưa gửi")) }
                vital(String(localized: "SpO₂ 14 ngày"), \.spo2Avg, "%", report, digits: 1)
                vital(String(localized: "Nhịp thở 14 ngày"), \.respiratoryRate, String(localized: "lần/phút"), report, digits: 1)
            }
        }
    }

    private func vital(
        _ label: String, _ key: KeyPath<DailySummary, Double?>, _ unit: String, _ report: DayReport, digits: Int = 0
    ) -> some View {
        TrendRow(
            label: label, unit: unit, points: model.reports.compactMap { r in r.daily[keyPath: key].map { (r.day, $0) } },
            day: report.day, days: model.days, color: Theme.sleep, digits: digits)
    }

    // MARK: Điểm số

    @ViewBuilder
    private func breakdown(_ sleep: SleepSummary, regularity: Double?) -> some View {
        if let parts = Scoring.sleepParts(sleep.minutes, regularity: regularity) {
            Block(title: String(localized: "Cách tính điểm"), note: String(localized: "Dùng mục tiêu riêng của app, không phải khoảng tham chiếu ở trên.")) {
                ScoreBar(
                    label: String(localized: "Thời lượng"), value: parts.duration, weight: Scoring.sleepWeights.duration,
                    detail: String(localized: "Ngủ \(Format.duration(sleep.asleepMinutes)). Mục tiêu 7,5 đến 8,5 giờ."))
                ScoreBar(
                    label: String(localized: "Chất lượng"), value: parts.quality, weight: Scoring.sleepWeights.quality,
                    detail: String(localized: "Thức \(Format.duration(sleep.minutes[.awake, default: 0])), trọn điểm khi không quá 30 phút. ")
                        + (Format.number(regularity).map { String(localized: "Độ đều 7 đêm \($0), trọn điểm từ 87. Hai phần tính ngang nhau.") }
                            ?? String(localized: "Chưa đủ đêm liền nhau để tính độ đều nên tạm chỉ xét phần thức.")))
                EmptyHint(text: String(localized: "Tỷ lệ ngủ sâu và REM không tính vào điểm: khi so với máy đo ở phòng ngủ, sáu thiết bị đeo chỉ khớp ở mức trung bình (Schyvens 2025). Thiết bị đeo cũng hay bỏ sót lúc thức, nên hãy nhìn xu hướng hơn là một đêm."))
            }
        }
    }

    private var sources: some View {
        Block(title: String(localized: "Nguồn và giới hạn")) {
            EmptyHint(text: String(localized: "Tham chiếu cho người lớn khỏe mạnh: hiệu suất, thức giữa giấc và thời gian vào giấc theo National Sleep Foundation 2017; tỷ lệ giai đoạn theo Merck Manual; SpO₂ và nhịp thở theo Medtronic. Thời lượng là mục tiêu của app."))
            EmptyHint(text: String(localized: "Vòng đeo ước tính giai đoạn ngủ từ nhịp tim và chuyển động, không đo sóng não như phòng khám. Số liệu để theo dõi xu hướng, không dùng để chẩn đoán. Nếu ngủ kém kéo dài hoặc SpO₂ thường xuyên dưới 95%, hãy hỏi bác sĩ."))
        }
    }

    // MARK: 14 đêm

    private var slept: [(day: Date, sleep: SleepSummary)] {
        model.reports.compactMap { r in r.sleep.map { (r.day, $0) } }
    }

    private var nights: some View {
        let slept = slept
        let mean = slept.isEmpty ? 0 : slept.reduce(0) { $0 + $1.sleep.asleepMinutes } / Double(slept.count)
        let short = slept.filter { $0.sleep.asleepMinutes < Scoring.sleepTargetHours.lo * 60 }.count
        return Block(
            title: String(localized: "14 đêm gần đây"),
            note: slept.isEmpty ? String(localized: "Chưa có đêm nào.") : String(localized: "Trung bình \(Format.duration(mean)). \(short) trên \(slept.count) đêm ngủ dưới 7,5 giờ. Chạm một cột để xem đêm đó.")
        ) {
            Chart {
                RectangleMark(yStart: .value("Từ", Scoring.sleepTargetHours.lo), yEnd: .value("Đến", Scoring.sleepTargetHours.hi))
                    .foregroundStyle(Theme.sleep.opacity(0.16))
                ForEach(slept, id: \.day) { night in
                    ForEach([SleepStage.deep, .rem, .core], id: \.self) { stage in
                        BarMark(
                            x: .value("Đêm", night.day, unit: .day), y: .value("Giờ", night.sleep.minutes[stage, default: 0] / 60),
                            width: .ratio(0.62))
                            .foregroundStyle(stage.color.opacity(night.day == model.selectedDay ? 1 : 0.42))
                            .cornerRadius(0)
                    }
                }
            }
            .dayAxis(model.days, picked: $pickedNight)
            .chartYAxis {
                AxisMarks(position: .leading, values: [0, 3, 6, 9]) { value in
                    AxisGridLine().foregroundStyle(Theme.ink.opacity(0.08))
                    AxisValueLabel { AxisText(text: "\(value.as(Int.self) ?? 0)h") }
                }
            }
            .frame(height: 180)
            HStack(spacing: 16) {
                ForEach([SleepStage.deep, .rem, .core], id: \.self) { stage in
                    LegendDot(color: stage.color, text: stage.label)
                }
                LegendDot(color: Theme.sleep.opacity(0.4), text: String(localized: "Mục tiêu"))
            }
        }
    }

    private var schedule: some View {
        let slept = slept
        let beds = slept.map { $0.sleep.hours.lowerBound }, wakes = slept.map { $0.sleep.hours.upperBound }
        let spread = ((beds.max() ?? 0) - (beds.min() ?? 0)) * 60
        let low = ((beds.min() ?? -2) - 0.5).rounded(.down), high = ((wakes.max() ?? 6) + 0.5).rounded(.up)
        let ticks = Array(stride(from: low, through: high, by: 2)).map { -$0 }
        return Block(
            title: String(localized: "Giờ ngủ và giờ dậy"),
            note: slept.count < 2 ? String(localized: "Cần ít nhất 2 đêm để so sánh.") : String(localized: "Giờ đi ngủ chênh nhau tới \(Format.duration(spread)) trong \(slept.count) đêm.")
        ) {
            Chart(slept, id: \.day) { night in
                // Đảo dấu để buổi tối nằm trên, buổi sáng nằm dưới.
                BarMark(
                    x: .value("Đêm", night.day, unit: .day),
                    yStart: .value("Ngủ", -night.sleep.hours.lowerBound), yEnd: .value("Dậy", -night.sleep.hours.upperBound),
                    width: .ratio(0.42))
                    .foregroundStyle(Theme.sleep.opacity(night.day == model.selectedDay ? 1 : 0.42))
                    .cornerRadius(0)
            }
            .dayAxis(model.days, picked: $pickedNight)
            .chartYScale(domain: -high...(-low))
            .chartYAxis {
                AxisMarks(position: .leading, values: ticks) { value in
                    AxisGridLine().foregroundStyle(Theme.ink.opacity(0.08))
                    AxisValueLabel { AxisText(text: Format.clock(hour: -(value.as(Double.self) ?? 0))) }
                }
            }
            .frame(height: 170)
            let index = SleepRegularity.index(model.reports)
            MetricRow(label: String(localized: "Độ đều đặn 14 đêm (SRI)"), value: Format.number(index), unit: String(localized: "trên 100"))
            EmptyHint(text: index == nil
                ? String(localized: "SRI cần ít nhất \(SleepRegularity.minPairs) cặp đêm liền nhau.")
                : String(localized: "SRI là khả năng bạn cùng ngủ hoặc cùng thức ở cùng một phút của hai ngày liền nhau (Phillips 2017). 100 là giờ giấc y hệt mỗi ngày. Trung vị của khoảng 60.000 người trong UK Biobank là 81 (Windred 2024), nhưng nhóm đó trung bình 63 tuổi nên chỉ để tham khảo. App chỉ xét giấc đêm, không tính ngủ trưa."))
        }
    }
}

private struct ScoreBar: View {
    let label: String
    let value: Double
    let weight: Double
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline) {
                Text(label).fontWeight(.semibold)
                Text("chiếm \(Int(weight * 100))% điểm").font(.footnote).foregroundStyle(Theme.muted)
                Spacer()
                RollingNumber(value: value).font(.headline.monospacedDigit())
            }
            .font(.subheadline)
            GeometryReader { geo in
                Rectangle().fill(Theme.track)
                Rectangle().fill(Theme.sleep).frame(width: geo.size.width * value / 100)
            }
            .frame(height: 10)
            Text(detail).font(.footnote).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}
