import Charts
import SwiftUI

struct HeartDetailView: View {
    @Environment(DashboardViewModel.self) private var model
    @State private var picked: Double?
    @State private var pickedDay: Date?
    @State private var court: WorkoutEntry?
    @State private var comparing: WorkoutEntry?
    @Environment(\.showsBeasts) private var showsBeasts

    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            if let report = model.report {
                if let heart = report.heart {
                    summary(report, heart)
                    dayChart(report, heart)
                    zones(heart)
                    hourly(heart)
                    ForEach(report.workouts) { workout($0, report) }
                    night(report, heart)
                } else {
                    EmptyHint(text: String(localized: "Chưa có nhịp tim cho ngày này. Mở Zepp để đồng bộ. Bạn vẫn có thể chọn ngày khác ở biểu đồ bên dưới."))
                }
                history
                trends(report)
                sources
            }
        }
        .detailPage(String(localized: "Nhịp tim"), picked: $pickedDay)
        .fullScreenCover(item: $court) { w in
            if let report = model.report { CourtView(workout: w, report: report, maxHR: model.maxHR) }
        }
        .sheet(item: $comparing) { w in
            if let report = model.report {
                WorkoutCompareSheet(current: (w, report), candidates: peerWorkouts(for: w), maxHR: model.maxHR)
            }
        }
        .onChange(of: model.selectedDay) { picked = nil }
    }

    // MARK: Ngày đang xem

    private func summary(_ report: DayReport, _ heart: HeartSummary) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            if let resting = report.daily.restingHR {
                Statement(head: String(localized: "Nhịp tim nghỉ \(Int(resting.rounded())) bpm."), rest: restingNote(resting, baseline: report.rhrBaseline))
            } else {
                Statement(head: String(localized: "Chưa có nhịp tim nghỉ."))
            }
            HStack(alignment: .top, spacing: 12) {
                Figure(label: String(localized: "Thấp nhất, \(Format.clock(heart.low.date))"), value: Format.number(heart.low.bpm), unit: "bpm")
                Figure(label: String(localized: "Trung bình"), value: Format.number(heart.mean), unit: "bpm")
                Figure(label: String(localized: "Cao nhất, \(Format.clock(heart.peak.date))"), value: Format.number(heart.peak.bpm), unit: "bpm")
            }
            if let coverage = report.heartCoverage {
                Text("Vòng có nhịp tim trong \(Int((coverage * 100).rounded()))% thời gian đã qua của ngày, \(report.heartRate.count) mẫu.")
                    .font(.footnote).monospacedDigit().foregroundStyle(Theme.muted)
            }
        }
    }

    private func restingNote(_ resting: Double, baseline: Double?) -> String {
        guard let baseline else { return String(localized: "Cần ít nhất 3 ngày để so với mức nền của bạn.") }
        let gap = Int(resting.rounded()) - Int(baseline.rounded())
        let base = Int(baseline.rounded())
        return gap == 0 ? String(localized: "Bằng mức nền của bạn.") : gap > 0 ? String(localized: "Cao hơn mức nền \(gap) nhịp (\(base) bpm).") : String(localized: "Thấp hơn mức nền \(-gap) nhịp (\(base) bpm).")
    }

    private func dayChart(_ report: DayReport, _ heart: HeartSummary) -> some View {
        let mark = picked.flatMap { x in report.pulse.min { abs($0.hour - x) < abs($1.hour - x) } }
        let note = mark.map { String(localized: "\(Format.clock(hour: $0.hour)), \(Int($0.bpm.rounded())) bpm, \(share($0.bpm)) nhịp tối đa") }
        return Block(title: String(localized: "Diễn biến trong ngày"), note: note ?? String(localized: "Dải cam là buổi tập. Chạm giữ để đọc từng thời điểm."), lab: .heart) {
            Chart {
                ForEach(report.workouts) { w in
                    RectangleMark(xStart: .value("Bắt đầu", hour(w.start, report)), xEnd: .value("Kết thúc", hour(w.end, report)))
                        .foregroundStyle(Theme.amber.opacity(0.18))
                }
                ForEach(report.pulse) { m in
                    LineMark(x: .value("Giờ", m.hour), y: .value("BPM", m.bpm), series: .value("Đoạn", m.run))
                        .foregroundStyle(Theme.heart)
                        .lineStyle(StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                }
                if let resting = report.daily.restingHR {
                    RuleMark(y: .value("Nghỉ", resting)).foregroundStyle(Theme.ink.opacity(0.45))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                }
                if let mark {
                    RuleMark(x: .value("Giờ", mark.hour)).foregroundStyle(Theme.ink.opacity(0.5))
                    PointMark(x: .value("Giờ", mark.hour), y: .value("BPM", mark.bpm)).foregroundStyle(Theme.ink).symbolSize(60)
                }
            }
            .chartXScale(domain: 0...24)
            .chartYScale(domain: heart.axis)
            .chartXSelection(value: $picked)
            .hourAxis()
            .frame(height: 220)
            .accessibilityLabel("Nhịp tim theo giờ")
            if report.daily.restingHR != nil {
                Text("Đường đứt là nhịp tim nghỉ.").font(.footnote).foregroundStyle(Theme.muted)
            }
        }
    }

    private func share(_ bpm: Double) -> String { "\(Int((bpm / Double(model.maxHR) * 100).rounded()))%" }
    private func hour(_ date: Date, _ report: DayReport) -> Double { min(24, date.timeIntervalSince(report.day) / 3600) }

    // MARK: Vùng nhịp tim

    private static let zoneNames = [String(localized: "Tối đa"), String(localized: "Nặng"), String(localized: "Vừa"), String(localized: "Nhẹ"), String(localized: "Rất nhẹ")]

    private func zones(_ heart: HeartSummary) -> some View {
        let most = max(1, heart.zoneMinutes.max() ?? 1)
        return Block(
            title: String(localized: "Thời gian trong từng vùng"),
            note: String(localized: "Theo nhịp tối đa \(model.maxHR) bpm, chỉnh trong Cài đặt. Vùng càng cao, Strain tăng càng nhanh.")
        ) {
            VStack(spacing: 14) {
                ForEach(Scoring.zones.indices, id: \.self) { i in
                    let minutes = heart.zoneMinutes[i]
                    let floor = Scoring.zones[i].pct * Double(model.maxHR)
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Vùng \(5 - i)").font(.subheadline.weight(.semibold))
                            Text(Self.zoneNames[i]).font(.footnote).foregroundStyle(Theme.muted)
                        }
                        .frame(width: 66, alignment: .leading)
                        GeometryReader { geo in
                            Rectangle().fill(Theme.track)
                            Rectangle().fill(Motion.zoneColor(floor, maxHR: model.maxHR)).frame(width: geo.size.width * minutes / most)
                        }
                        .frame(height: 10)
                        .clipShape(.rect)
                        VStack(alignment: .trailing, spacing: 1) {
                            Text(Format.duration(minutes)).font(.subheadline.weight(.semibold))
                            Text(range(i)).font(.footnote).foregroundStyle(Theme.muted)
                        }
                        .frame(width: 104, alignment: .trailing)
                    }
                    .monospacedDigit()
                    .lineLimit(1)
                    .accessibilityElement(children: .combine)
                }
            }
            Text("Dưới vùng 1: \(Format.duration(heart.belowZones)).").font(.footnote).monospacedDigit().foregroundStyle(Theme.muted)
        }
    }

    private func range(_ i: Int) -> String {
        func floor(_ i: Int) -> Int { Int((Scoring.zones[i].pct * Double(model.maxHR)).rounded(.up)) }
        return i == 0 ? String(localized: "từ \(floor(0)) bpm") : "\(floor(i))–\(floor(i - 1) - 1) bpm"
    }

    private func hourly(_ heart: HeartSummary) -> some View {
        Block(title: String(localized: "Dao động theo giờ"), note: String(localized: "Mỗi cột đi từ nhịp thấp nhất đến cao nhất; chấm mực đen là trung bình có trọng số thời gian.")) {
            Chart(heart.hours) { h in
                BarMark(
                    x: .value("Giờ", Double(h.hour) + 0.5),
                    yStart: .value("Thấp", h.low - 0.5), yEnd: .value("Cao", h.high + 0.5), width: 7)
                    .foregroundStyle(Theme.heart)
                    .cornerRadius(0)
                PointMark(x: .value("Giờ", Double(h.hour) + 0.5), y: .value("Trung bình", h.mean))
                    .symbol(.square)
                    .symbolSize(20)
                    .foregroundStyle(Theme.ink)
            }
            .chartXScale(domain: 0...24)
            .chartYScale(domain: heart.axis)
            .hourAxis()
            .frame(height: 160)
            .accessibilityLabel("Khoảng nhịp tim theo giờ")
        }
    }

    // MARK: Buổi tập và ban đêm

    private func workout(_ w: WorkoutEntry, _ report: DayReport) -> some View {
        let start = hour(w.start, report), end = hour(w.end, report)
        let marks = report.pulse.filter { $0.hour >= start && $0.hour <= end }
        let bpms = marks.map(\.bpm)
        return Block(title: w.kind.label, note: "\(Format.clock(w.start)) – \(Format.clock(w.end)), \(Format.duration(w.minutes))") {
            HStack(alignment: .top, spacing: 12) {
                Figure(label: String(localized: "Trung bình"), value: Format.number(w.avgHR), unit: "bpm")
                Figure(label: String(localized: "Cao nhất"), value: Format.number(w.maxHR), unit: "bpm")
                Figure(label: String(localized: "So nhịp tối đa"), value: w.maxHR.map(share))
            }
            HStack(spacing: 8) {
                if showsBeasts, CourtView(workout: w, report: report, maxHR: model.maxHR) != nil {
                    Button { court = w } label: { Label("Chiếu lại 3D", systemImage: "play.fill").boxed() }.buttonStyle(.plain)
                }
                if !peerWorkouts(for: w).isEmpty {
                    Button { comparing = w } label: { Label("So sánh", systemImage: "arrow.left.arrow.right").boxed() }.buttonStyle(.plain)
                }
                LabButton(signal: .heart, initialWindow: max(0, start - 0.05)...min(24, end + 0.05))
            }
            if let low = bpms.min(), let high = bpms.max(), marks.count >= 2 {
                Chart(marks) { m in
                    LineMark(x: .value("Giờ", m.hour), y: .value("BPM", m.bpm), series: .value("Đoạn", m.run))
                        .foregroundStyle(Theme.heart)
                        .lineStyle(StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
                }
                .chartXScale(domain: start...end)
                .chartYScale(domain: (low - 5)...(high + 5))
                .hourAxis(start...end)
                .frame(height: 150)
                .accessibilityLabel("Nhịp tim trong buổi \(w.kind.label)")
            }
            if let drop = report.heartRateRecovery(w) {
                VStack(spacing: 10) {
                    MetricRow(label: String(localized: "Lúc kết thúc"), value: Format.number(drop.end), unit: "bpm")
                    MetricRow(label: String(localized: "Đã hạ sau 1 phút"), value: Format.number(drop.one), unit: "bpm")
                    MetricRow(label: String(localized: "Đã hạ sau 2 phút"), value: Format.number(drop.two), unit: "bpm")
                }
                EmptyHint(text: String(localized: "Tim hạ càng nhanh sau khi dừng thì thường là thể lực càng tốt. Bấm kết thúc ngay lúc ngừng tập thì số mới đúng; thả lỏng xong mới bấm thì số sẽ thấp. Chỉ nên so các buổi của bạn với nhau."))
            }
            MuscularRPERow(workoutID: w.id)
        }
    }

    @ViewBuilder
    private func night(_ report: DayReport, _ heart: HeartSummary) -> some View {
        if let sleep = report.sleep, let mean = sleep.meanBPM {
            let stages = report.stageHeart
            let drop = heart.awakeMean.map { (1 - mean / $0) * 100 }
            Block(title: String(localized: "Khi ngủ và khi thức"), note: String(localized: "Lúc thức tính từ khi dậy tới 21:00, không gồm buổi tập."), lab: .night) {
                HStack(alignment: .top, spacing: 12) {
                    Figure(label: String(localized: "Khi ngủ"), value: Format.number(mean), unit: "bpm")
                    Figure(label: String(localized: "Khi thức"), value: Format.number(heart.awakeMean), unit: "bpm")
                    Figure(label: String(localized: "Chênh lệch"), value: drop.map { "\($0 >= 0 ? "−" : "+")\(Int(abs($0).rounded()))%" })
                }
                VStack(spacing: 10) {
                    ForEach([SleepStage.deep, .core, .rem], id: \.self) { stage in
                        MetricRow(label: String(localized: "Trong lúc \(stage.label)"), value: Format.number(stages[stage], digits: 1), unit: "bpm")
                    }
                    MetricRow(label: String(localized: "Nửa giờ thấp nhất"), value: Format.number(report.nightLow?.bpm, digits: 1), unit: "bpm")
                }
                if let low = report.nightLow {
                    EmptyHint(text: String(localized: "Chạm đáy lúc \(Format.clock(low.start)), sau \(Format.duration(max(0, low.start.timeIntervalSince(sleep.bedtime) / 60))) kể từ khi lên giường. So số này với nhịp nghỉ Zepp gửi (\(Format.number(report.daily.restingHR) ?? String(localized: "chưa có"))) để kiểm tra chéo."))
                }
            }
        }
    }

    // MARK: 14 ngày

    private var history: some View {
        let known = model.reports.filter { $0.heart != nil }
        let top = known.compactMap(\.peakHR).max() ?? 120
        let bottom = min(40, (known.compactMap { $0.heart?.low.bpm }.min() ?? 44) - 4)
        return Block(title: String(localized: "14 ngày gần đây"), note: known.isEmpty ? String(localized: "Chưa có ngày nào.") : String(localized: "Cột là khoảng thấp nhất đến cao nhất, chấm đậm là nhịp tim nghỉ. Chạm một cột để xem ngày đó.")) {
            Chart(known) { r in
                if let heart = r.heart {
                    BarMark(
                        x: .value("Ngày", r.day, unit: .day),
                        yStart: .value("Thấp", heart.low.bpm), yEnd: .value("Cao", heart.peak.bpm), width: .ratio(0.42))
                        .foregroundStyle(Theme.heart.opacity(r.day == model.selectedDay ? 1 : 0.4))
                        .cornerRadius(0)
                }
                if let resting = r.daily.restingHR {
                    PointMark(x: .value("Ngày", r.day, unit: .day), y: .value("Nghỉ", resting))
                        .foregroundStyle(Theme.ink).symbolSize(26)
                }
            }
            .dayAxis(model.days, picked: $pickedDay)
            .chartYScale(domain: bottom...(top + 10))
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                    AxisGridLine().foregroundStyle(Theme.ink.opacity(0.08))
                    AxisValueLabel { AxisText(text: "\(value.as(Int.self) ?? 0)") }
                }
            }
            .frame(height: 180)
            .accessibilityLabel("Khoảng nhịp tim 14 ngày")
        }
    }

    private func trends(_ report: DayReport) -> some View {
        Block(title: String(localized: "Xu hướng hồi phục của tim"), note: String(localized: "Dải mờ là mức thường của riêng bạn trong 14 ngày. Nhịp nghỉ tăng cùng lúc HRV giảm thường là dấu hiệu cơ thể đang mệt.")) {
            VStack(spacing: 20) {
                trend(String(localized: "Nhịp tim nghỉ"), \.restingHR, "bpm", report)
                trend("HRV", \.hrvAvgMs, "ms", report)
            }
        }
    }

    private func trend(_ label: String, _ key: KeyPath<DailySummary, Double?>, _ unit: String, _ report: DayReport) -> some View {
        TrendRow(
            label: label, unit: unit, points: model.reports.compactMap { r in r.daily[keyPath: key].map { (r.day, $0) } },
            day: report.day, days: model.days, color: Theme.heart)
    }

    private var sources: some View {
        Block(title: String(localized: "Nguồn và giới hạn")) {
            EmptyHint(text: String(localized: "Nhịp tim nghỉ của người lớn thường từ 60 đến 100 bpm; người tập luyện nhiều có thể gần 40 bpm (Mayo Clinic). So với mức nền của chính bạn sẽ hữu ích hơn."))
            EmptyHint(text: String(localized: "Vòng đeo đo bằng ánh sáng, không phải điện tâm đồ, và có thể đọc sai khi dây lỏng. Số liệu không dùng để chẩn đoán. Nếu đau ngực, ngất hoặc tim đập bất thường, hãy đi khám ngay."))
        }
    }

    /// Các buổi tập cùng môn trong 14 ngày gần nhất để so sánh trực tiếp.
    private func peerWorkouts(for target: WorkoutEntry) -> [(workout: WorkoutEntry, report: DayReport)] {
        model.reports.reversed().flatMap { r in
            r.workouts.reversed().compactMap { w in
                (w.id != target.id && w.kind == target.kind) ? (w, r) : nil
            }
        }
    }
}

/// So sánh 2 buổi tập cùng môn: phân bố 5 vùng nhịp tim, nhịp TB/đỉnh và HRR 1 phút sau tập.
private struct WorkoutCompareSheet: View {
    let current: (workout: WorkoutEntry, report: DayReport)
    let candidates: [(workout: WorkoutEntry, report: DayReport)]
    let maxHR: Int
    @Environment(\.dismiss) private var dismiss
    @State private var selectedIndex = 0

    private var peer: (workout: WorkoutEntry, report: DayReport) {
        candidates[min(selectedIndex, max(0, candidates.count - 1))]
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Statement(head: String(localized: "So sánh \(current.workout.kind.label)."), rest: String(localized: "Đối chiếu nhịp tim, 5 vùng cường độ và tốc độ hạ nhịp sau tập."))
                    if candidates.count > 1 {
                        ScrollView(.horizontal) {
                            HStack(spacing: -1) {
                                ForEach(candidates.indices, id: \.self) { i in
                                    let d = candidates[i].workout.start
                                    Button { selectedIndex = i } label: {
                                        Text(d.formatted(.dateTime.day().month(.defaultDigits).locale(Language.locale)))
                                            .boxed(selectedIndex == i)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .scrollIndicators(.hidden)
                    }
                    compareMetrics
                    compareZones
                    EmptyHint(text: String(localized: "Nhịp trung bình thấp hơn ở cùng thời lượng hoặc HRR 1 phút cao hơn thường cho thấy tim mạch đáp ứng tốt hơn. Chỉ nên so các buổi cùng cường độ chơi."))
                }
                .padding(20)
            }
            .background { Theme.background }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Xong") { dismiss() }.fontWeight(.semibold)
                }
            }
        }
    }

    private var compareMetrics: some View {
        let a = current.workout, b = peer.workout
        let hrrA = current.report.heartRateRecovery(a)?.one
        let hrrB = peer.report.heartRateRecovery(b)?.one
        let labelA = a.start.formatted(.dateTime.day().month(.defaultDigits).locale(Language.locale))
        let labelB = b.start.formatted(.dateTime.day().month(.defaultDigits).locale(Language.locale))
        return EditorialSection(title: String(localized: "Chỉ số buổi tập"), subtitle: "\(labelA) vs \(labelB)") {
            compareRow(String(localized: "Thời lượng"), a: Format.duration(a.minutes), b: Format.duration(b.minutes), delta: deltaText(a.minutes - b.minutes, unit: "p"))
            compareRow(String(localized: "Nhịp TB"), a: Format.number(a.avgHR).map { "\($0)" }, b: Format.number(b.avgHR).map { "\($0)" }, delta: deltaText(diff(a.avgHR, b.avgHR), unit: "bpm"))
            compareRow(String(localized: "Nhịp đỉnh"), a: Format.number(a.maxHR).map { "\($0)" }, b: Format.number(b.maxHR).map { "\($0)" }, delta: deltaText(diff(a.maxHR, b.maxHR), unit: "bpm"))
            compareRow(String(localized: "HRR 1 phút"), a: Format.number(hrrA).map { "−\($0)" }, b: Format.number(hrrB).map { "−\($0)" }, delta: deltaText(diff(hrrA, hrrB), unit: "bpm"))
            compareRow(String(localized: "Năng lượng"), a: Format.number(a.activeCalories).map { "\($0)" }, b: Format.number(b.activeCalories).map { "\($0)" }, delta: deltaText(diff(a.activeCalories, b.activeCalories), unit: "kcal"))
        }
    }

    private var compareZones: some View {
        let zA = zoneMinutes(for: current.workout, in: current.report)
        let zB = zoneMinutes(for: peer.workout, in: peer.report)
        let peak = max(1, (zA + zB).max() ?? 1)
        let labelA = current.workout.start.formatted(.dateTime.day().month(.defaultDigits).locale(Language.locale))
        let labelB = peer.workout.start.formatted(.dateTime.day().month(.defaultDigits).locale(Language.locale))
        return EditorialSection(title: String(localized: "Phân bố 5 vùng nhịp tim"), subtitle: String(localized: "Đậm: \(labelA) · Mờ: \(labelB)")) {
            VStack(spacing: 12) {
                ForEach(Scoring.zones.indices, id: \.self) { i in
                    let color = Motion.zoneColor(Scoring.zones[i].pct * Double(maxHR), maxHR: maxHR)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Vùng \(5 - i)").font(.caption.weight(.semibold))
                            Spacer()
                            Text("\(Format.duration(zA[i])) vs \(Format.duration(zB[i]))")
                                .font(.system(.caption, design: .monospaced)).monospacedDigit().foregroundStyle(Theme.muted)
                        }
                        GeometryReader { geo in
                            VStack(alignment: .leading, spacing: 2) {
                                Rectangle().fill(color).frame(width: max(2, geo.size.width * zA[i] / peak), height: 6)
                                Rectangle().fill(color.opacity(0.38)).frame(width: max(2, geo.size.width * zB[i] / peak), height: 6)
                            }
                        }
                        .frame(height: 14)
                    }
                }
            }
        }
    }

    private func compareRow(_ label: String, a: String?, b: String?, delta: String?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(label).font(.footnote).foregroundStyle(Theme.muted)
            Spacer(minLength: 4)
            Text(a ?? String(localized: "Chưa có")).font(.system(.footnote, design: .monospaced, weight: .bold))
            Text("vs").font(.caption2).foregroundStyle(Theme.muted)
            Text(b ?? String(localized: "Chưa có")).font(.system(.footnote, design: .monospaced)).foregroundStyle(Theme.muted)
            if let delta {
                Text(delta)
                    .font(.system(.caption2, design: .monospaced, weight: .semibold))
                    .padding(.horizontal, 5).padding(.vertical, 2)
                    .overlay { Rectangle().strokeBorder(Theme.line) }
            }
        }
        .monospacedDigit()
    }

    private func diff(_ a: Double?, _ b: Double?) -> Double? {
        guard let a, let b else { return nil }
        return a - b
    }

    private func deltaText(_ value: Double?, unit: String) -> String? {
        guard let value else { return nil }
        let rounded = Int(value.rounded())
        if rounded == 0 { return "0 \(unit)" }
        return "\(rounded > 0 ? "+" : "−")\(abs(rounded)) \(unit)"
    }

    private func zoneMinutes(for workout: WorkoutEntry, in report: DayReport) -> [Double] {
        let samples = report.heartRate.filter { $0.date >= workout.start && $0.date <= workout.end }
        guard samples.count >= 2 else { return Array(repeating: 0, count: Scoring.zones.count) }
        var totals = Array(repeating: 0.0, count: Scoring.zones.count)
        for i in 0..<(samples.count - 1) {
            let dt = min(180, max(0, samples[i + 1].date.timeIntervalSince(samples[i].date))) / 60
            let pct = samples[i].bpm / Double(maxHR)
            if let idx = Scoring.zones.firstIndex(where: { pct >= $0.pct }) {
                totals[idx] += dt
            }
        }
        return totals
    }
}

/// Chấm nhanh độ mỏi cơ bắp RPE 1–10 sau buổi tập (tách biệt với tải tim mạch từ nhịp tim, lưu cục bộ trên máy).
struct MuscularRPERow: View {
    let workoutID: String
    @State private var rpe: Int?

    private static let key = "workoutRPE.v1"

    init(workoutID: String) {
        self.workoutID = workoutID
        let saved = (UserDefaults.standard.dictionary(forKey: Self.key) as? [String: Int])?[workoutID]
        _rpe = State(initialValue: saved)
    }

    private var band: String {
        guard let rpe else { return String(localized: "Chưa chấm") }
        switch rpe {
        case 1...3: return String(localized: "Nhẹ (\(rpe)/10)")
        case 4...6: return String(localized: "Vừa (\(rpe)/10)")
        case 7...8: return String(localized: "Nặng (\(rpe)/10)")
        default: return String(localized: "Cực đại (\(rpe)/10)")
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Tải cơ bắp (RPE)").font(.footnote.weight(.semibold))
                Spacer()
                Text(band)
                    .font(.system(.caption, design: .monospaced, weight: .semibold))
                    .foregroundStyle(rpe == nil ? Theme.muted : (rpe! >= 7 ? Theme.strain : Theme.ink))
            }
            HStack(spacing: -1) {
                ForEach(1...10, id: \.self) { level in
                    let isOn = rpe == level
                    Button { set(isOn ? nil : level) } label: {
                        Text("\(level)")
                            .font(.system(.caption2, design: .monospaced, weight: isOn ? .bold : .regular))
                            .frame(maxWidth: .infinity, minHeight: 36)
                            .foregroundStyle(isOn ? Theme.paper : Theme.ink)
                            .background(isOn ? Theme.ink : .clear)
                            .overlay { Rectangle().strokeBorder(isOn ? Theme.ink : Theme.line) }
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Độ mỏi cơ \(level) trên 10")
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
            .sensoryFeedback(.selection, trigger: rpe)
        }
        .padding(.top, 4)
    }

    private func set(_ value: Int?) {
        rpe = value
        var dict = (UserDefaults.standard.dictionary(forKey: Self.key) as? [String: Int]) ?? [:]
        dict[workoutID] = value
        UserDefaults.standard.set(dict, forKey: Self.key)
    }
}
