import Charts
import CoreTransferable
import SwiftUI
import UniformTypeIdentifiers

extension TrendMetric {
    var color: Color {
        switch self {
        case .hrv, .restingHR: Theme.recovery
        case .asleep, .regularity: Theme.sleep
        case .strain: Theme.strain
        }
    }
    func text(_ value: Double) -> String {
        switch self {
        case .hrv: "\(Format.number(value) ?? "") ms"
        case .restingHR: "\(Format.number(value) ?? "") bpm"
        case .asleep: Format.duration(value)
        case .regularity, .strain: Format.number(value) ?? ""
        }
    }
    /// Mỗi điểm đã gộp sẵn 7 đêm, nên đường nối thẳng các điểm thay vì làm mượt thêm lần nữa.
    var isWeekly: Bool { self == .regularity }
}

private let spans = [7, 28, 90]

struct TrendsView: View {
    @Environment(DashboardViewModel.self) private var model
    @AppStorage("playerName") private var playerName = "DUC"
    @AppStorage("wearableDevice") private var wearableDevice = WearableDevice.helioStrap
    @State private var span = 28
    @State private var opened: TrendMetric?
    @State private var picked: [TrendMetric: Date] = [:]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                HStack(alignment: .top, spacing: 12) {
                    statement
                    HandSketch(kind: .labChart, size: 64)
                        .padding(.top, 2)
                }
                .padding(.top, 8)
                Choice(selection: $span, options: spans.map { ($0, String(localized: "\($0) ngày")) })
                if model.isFillingHistory {
                    ProgressView("Đang đọc các ngày cũ").font(.footnote).tint(Theme.ink)
                }
                weeklyReview
                recoveryZones
                sleepHeatmap
                ForEach(TrendMetric.allCases) { block($0) }
                debt
                load
                pdfExportBlock
            }
            .padding(.horizontal, 20).padding(.vertical, 16)
        }
        .scrollIndicators(.hidden)
        .coversStatusBar()
        .background { Theme.background }
        .onChange(of: span) { picked = [:] }
        .fullScreenCover(item: $opened) { TrendLab(metric: $0, span: span) }
    }

    private var statement: some View {
        let week = Stats.mean(model.trend(.hrv, last: 7).map(\.value)), month = model.trend(.hrv, last: 28).map(\.value)
        guard let week, month.count >= 14, let base = Stats.mean(month), base > 0 else {
            return Statement(head: String(localized: "Đang gom số."), rest: String(localized: "Cần 14 đêm có HRV trong 28 ngày để so tuần này với tháng."))
        }
        let percent = Int(((week / base - 1) * 100).rounded())
        return Statement(
            head: percent == 0 ? String(localized: "HRV tuần này đi ngang.") : percent > 0 ? String(localized: "HRV tuần này cao hơn \(percent)%.") : String(localized: "HRV tuần này thấp hơn \(-percent)%."),
            rest: String(localized: "So với trung bình 28 ngày của chính bạn."))
    }

    /// Nói rõ còn thiếu bao nhiêu đêm, để khối trống không trông như hỏng.
    private var regularityWait: String {
        let need = SleepRegularity.minPairs
        let nights = model.trend(.asleep, last: SleepRegularity.scoreDays + 1).map(\.day)
        let pairs = zip(nights, nights.dropFirst()).filter { Calendar.current.date(byAdding: .day, value: 1, to: $0) == $1 }.count
        let have = String(localized: "Tám đêm gần nhất có \(nights.count) đêm có số, \(pairs)/\(need) cặp đêm liền nhau.")
        return pairs < need ? String(localized: "\(have) Đeo vòng ngủ thêm ít nhất \(need - pairs) đêm liền để có điểm đầu tiên.") : have
    }

    private func block(_ metric: TrendMetric) -> some View {
        let points = model.trend(metric, last: span)
        let cursor = picked[metric]
        let focused = cursor.flatMap { d in points.first { $0.day == d } }
        return VStack(alignment: .leading, spacing: 12) {
            Divider().overlay(Theme.ink)
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(metric.name).font(.title3.bold()).accessibilityAddTraits(.isHeader)
                    if let focused {
                        Text("\(focused.day.formatted(.dateTime.day().month(.defaultDigits).locale(Language.locale))): \(metric.text(focused.value))")
                            .font(.system(.caption, design: .monospaced)).monospacedDigit().foregroundStyle(Theme.ink)
                    }
                }
                Spacer(minLength: 8)
                if !points.isEmpty {
                    Button { opened = metric } label: { Label("Mở to", systemImage: "arrow.up.left.and.arrow.down.right").boxed() }
                        .buttonStyle(.plain).accessibilityLabel("Mở to \(metric.name)")
                }
            }
            if let mean = Stats.mean(points.map(\.value)) {
                HStack(alignment: .top) {
                    Figure(label: String(localized: "Trung bình"), value: metric.text(mean))
                    Figure(label: String(localized: "Mức thường"), value: band(metric))
                    Figure(label: String(localized: "Có số"), value: String(localized: "\(points.count)/\(metric == .strain ? span - 1 : span) ngày"))
                }
                TrendChart(metric: metric, points: points, band: Stats.band(model.trend(metric, last: 28).map(\.value)), days: model.dates(last: span), cursor: cursor)
                    .chartOverlay { proxy in
                        GeometryReader { geo in
                            Color.clear.contentShape(.rect).gesture(
                                DragGesture(minimumDistance: 0)
                                    .onChanged { g in
                                        guard let plot = proxy.plotFrame.map({ geo[$0] }),
                                              let at = proxy.value(atX: g.location.x - plot.minX, as: Date.self) else { return }
                                        picked[metric] = points.min { abs($0.day.timeIntervalSince(at) + 43_200) < abs($1.day.timeIntervalSince(at) + 43_200) }?.day
                                    }
                                    .onEnded { _ in picked[metric] = nil }
                            )
                        }
                    }
                    .frame(height: 150)
                    .sensoryFeedback(.selection, trigger: cursor)
                    .accessibilityHidden(true)
            } else {
                EmptyHint(text: metric.isWeekly ? regularityWait : String(localized: "Chưa có số đo trong \(span) ngày này."))
            }
            if metric.isWeekly {
                EmptyHint(text: String(localized: "Mỗi điểm là SRI của tám đêm tính tới hôm đó: khả năng bạn cùng ngủ hoặc cùng thức ở cùng một phút của hai ngày liền nhau. 100 là giờ giấc y hệt mỗi ngày. Sleep Score cho trọn điểm độ đều từ \(Int(Scoring.regularityRange.hi))."))
            }
        }
    }

    private var weeklyReview: some View {
        let w = model.weeklySummary
        func deltaText(_ d: Double?, _ unit: String, _ digits: Int = 0) -> String? {
            guard let d else { return nil }
            let sign = d >= 0 ? "+" : ""
            return "\(sign)\(Format.number(d, digits: digits) ?? "0")\(unit)"
        }
        return Block(title: String(localized: "Tóm tắt tuần này"), note: String(localized: "So trung bình 7 ngày gần nhất với 7 ngày liền trước (Strain bỏ hôm nay).")) {
            HStack(alignment: .top) {
                Figure(label: String(localized: "Giấc ngủ"), value: w.sleepAvg.map(Format.hoursMinutes), unit: deltaText(w.sleepDelta.map { $0 / 60 }, "h", 1) ?? String(localized: "giờ"))
                Figure(label: "HRV", value: w.hrvAvg.flatMap { Format.number($0) }, unit: deltaText(w.hrvDelta, " ms") ?? "ms")
                Figure(label: "Strain", value: w.strainAvg.flatMap { Format.number($0) }, unit: deltaText(w.strainDelta, "") ?? String(localized: "điểm"))
            }
            if w.nightsCount == 0 {
                EmptyHint(text: String(localized: "Chưa có đêm ngủ nào trong 7 ngày gần nhất."))
            }
        }
    }

    /// Phân bố vùng Hồi phục Xanh / Vàng / Đỏ trong 14 ngày gần nhất (học hỏi từ WHOOP Recovery Distribution).
    private var recoveryZones: some View {
        let scores = model.reports.compactMap(\.scores.recovery)
        let green = scores.filter { $0 >= 67 }.count
        let yellow = scores.filter { $0 >= 34 && $0 < 67 }.count
        let red = scores.filter { $0 < 34 }.count
        let total = scores.count
        var bestStreak = 0, run = 0
        for r in model.reports {
            if let s = r.scores.recovery, s >= 67 { run += 1; bestStreak = max(bestStreak, run) } else { run = 0 }
        }
        return Block(title: String(localized: "Phân bố vùng hồi phục (14 ngày)"), note: String(localized: "Xanh ≥ 67 (sẵn sàng), Vàng 34–66 (vừa sức), Đỏ < 34 (nên nghỉ).")) {
            if total > 0 {
                GeometryReader { geo in
                    HStack(spacing: 2) {
                        if green > 0 { Rectangle().fill(Theme.recovery).frame(width: geo.size.width * Double(green) / Double(total)) }
                        if yellow > 0 { Rectangle().fill(Theme.amber).frame(width: geo.size.width * Double(yellow) / Double(total)) }
                        if red > 0 { Rectangle().fill(Theme.strain).frame(width: geo.size.width * Double(red) / Double(total)) }
                    }
                }
                .frame(height: 12)
                .accessibilityLabel("\(green) ngày xanh, \(yellow) ngày vàng, \(red) ngày đỏ")
                HStack(alignment: .top) {
                    Figure(label: String(localized: "Xanh"), value: "\(green)", unit: String(localized: "ngày"))
                    Figure(label: String(localized: "Vàng"), value: "\(yellow)", unit: String(localized: "ngày"))
                    Figure(label: String(localized: "Đỏ"), value: "\(red)", unit: String(localized: "ngày"))
                    Figure(label: String(localized: "Chuỗi Xanh"), value: "\(bestStreak)", unit: String(localized: "ngày"))
                }
            } else {
                EmptyHint(text: String(localized: "Cần ít nhất \(Scoring.minBaselineDays) đêm nền để tính phân bố vùng hồi phục."))
            }
        }
    }

    /// Bản đồ ô vuông giờ ngủ/thức (20:00 → 12:00), nhìn lệch giờ ngay từ đêm đầu tiên.
    private var sleepHeatmap: some View {
        let spans = model.sleepSpans(last: min(span, 90))
        let hasAny = spans.contains { $0.bed != nil && $0.wake != nil }
        return Block(title: String(localized: "Bản đồ giờ ngủ"), note: String(localized: "Trục ngang là 20:00 đến 12:00 sáng hôm sau; mỗi hàng là một đêm, càng đậm là ngủ càng dài.")) {
            if hasAny {
                Canvas { context, size in
                    let start = -4.0 * 60, total = 16.0 * 60  // 20:00 (-240p) tới 12:00 (+720p)
                    let rowH = max(3.0, min(10.0, 180.0 / Double(max(spans.count, 1))))
                    let gap = rowH > 5 ? 1.0 : 0.5
                    for (i, s) in spans.enumerated() {
                        let y = Double(i) * rowH
                        context.fill(Path(CGRect(x: 0, y: y, width: size.width, height: max(1, rowH - gap))), with: .color(Theme.track.opacity(0.6)))
                        guard let bed = s.bed, let wake = s.wake else { continue }
                        let x1 = max(0, min(1, (bed - start) / total)) * size.width
                        let x2 = max(0, min(1, (wake - start) / total)) * size.width
                        let alpha = min(1, max(0.35, (s.asleep ?? 360) / (8 * 60)))
                        context.fill(Path(CGRect(x: x1, y: y, width: max(2, x2 - x1), height: max(1, rowH - gap))), with: .color(Theme.sleep.opacity(alpha)))
                    }
                    // Mốc 00:00 và 06:00.
                    for m in [0.0, 360.0] {
                        let x = (m - start) / total * size.width
                        context.stroke(Path { $0.move(to: CGPoint(x: x, y: 0)); $0.addLine(to: CGPoint(x: x, y: Double(spans.count) * rowH)) }, with: .color(Theme.ink.opacity(0.3)), style: StrokeStyle(lineWidth: 1, dash: [2, 2]))
                    }
                }
                .frame(height: min(190, max(60, Double(spans.count) * max(3.0, min(10.0, 180.0 / Double(max(spans.count, 1)))))))
                .accessibilityLabel("Bản đồ giờ ngủ \(spans.count) đêm")
                HStack {
                    Text("20:00")
                    Spacer()
                    Text("00:00")
                    Spacer()
                    Text("06:00")
                    Spacer()
                    Text("12:00")
                }
                .font(.system(.caption2, design: .monospaced)).foregroundStyle(Theme.muted)
            } else {
                HStack(spacing: 12) {
                    HandSketch(kind: .sleepMoon, size: 42)
                    EmptyHint(text: String(localized: "Chưa có đêm ngủ nào trong \(span) ngày này."))
                }
            }
        }
    }

    private func band(_ metric: TrendMetric) -> String? {
        Stats.band(model.trend(metric, last: 28).map(\.value)).map { b in
            metric == .asleep ? "\(Format.hoursMinutes(b.lowerBound))–\(Format.hoursMinutes(b.upperBound))" : "\(Int(b.lowerBound.rounded()))–\(Int(b.upperBound.rounded()))"
        }
    }

    private var debt: some View {
        Block(title: String(localized: "Nợ ngủ 14 ngày"), note: String(localized: "Cộng phần ngủ dưới 7 giờ 30 mỗi đêm. Đêm ngủ dài hơn thì trừ bớt. Đêm không có số thì bỏ qua.")) {
            HStack(alignment: .top) {
                Figure(label: String(localized: "Đang thiếu"), value: model.sleepDebt.map { $0.minutes < 1 ? String(localized: "Không thiếu") : Format.duration($0.minutes) })
                Figure(label: String(localized: "Có số"), value: String(localized: "\(model.trend(.asleep, last: 14).count)/14 đêm"))
            }
            if model.sleepDebt == nil { EmptyHint(text: String(localized: "Cần \(History.minNights) đêm có số.")) }
        }
    }

    private var load: some View {
        Block(title: String(localized: "Tải tập"), note: String(localized: "Strain trung bình 7 ngày so với 28 ngày, không tính hôm nay. Con số này để biết tuần này nặng hay nhẹ hơn thường lệ, không dùng để đoán chấn thương.")) {
            HStack(alignment: .top) {
                Figure(label: String(localized: "7 ngày"), value: model.trainingLoad.flatMap { Format.number($0.week) })
                Figure(label: String(localized: "28 ngày"), value: model.trainingLoad.flatMap { Format.number($0.month) })
                Figure(label: String(localized: "Chênh lệch"), value: model.trainingLoad.map { "\(($0.week / $0.month - 1).formatted(.percent.precision(.fractionLength(0)).sign(strategy: .always(includingZero: false)).locale(Language.locale)))" })
            }
            if model.trainingLoad == nil { EmptyHint(text: String(localized: "Cần ít nhất 14 ngày có Strain trong 28 ngày, trong đó 4 ngày thuộc tuần này.")) }
        }
    }

    private var pdfExportBlock: some View {
        let pdf = PDFReportFile(data: HealthReportPDF.render(
            playerName: playerName.isEmpty ? "DUC" : playerName,
            deviceLabel: wearableDevice.label,
            reports: model.reports,
            history: model.history,
            journal: model.journal,
            bodySignals: model.bodySignals,
            today: model.today,
            maxHR: model.maxHR
        ))
        return Block(title: String(localized: "Hồ sơ sức khỏe PDF (2 trang)"), note: String(localized: "Tổng hợp 28 ngày gồm HRV, bản đồ giờ ngủ, buổi tập, lệch mức quen và tác động thói quen. Xuất hoàn toàn cục bộ.")) {
            ShareLink(item: pdf, preview: SharePreview("Hồ sơ sức khỏe Helio Hub 28 ngày")) {
                Label("Xuất báo cáo PDF 28 ngày", systemImage: "doc.richtext").frame(maxWidth: .infinity).boxed(true)
            }
            .buttonStyle(.plain)
        }
    }
}

private struct PDFReportFile: Transferable {
    let data: Data
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .pdf) { $0.data }
    }
}

extension DashboardViewModel {
    func dates(last count: Int) -> ClosedRange<Date> {
        today.addingTimeInterval(-Double(count - 1) * 86_400)...today.addingTimeInterval(86_400)
    }
}

/// Chấm là từng ngày, đường là trung bình 7 ngày, dải mờ là mức thường 28 ngày.
struct TrendChart: View {
    let metric: TrendMetric
    let points: [TrendPoint]
    let band: ClosedRange<Double>?
    let days: ClosedRange<Date>
    var cursor: Date?

    /// Trung bình 7 ngày tới mỗi điểm. Ít hơn 4 ngày có số thì ngắt đường, không nối qua khoảng trống.
    static func smooth(_ points: [TrendPoint], isWeekly: Bool = false) -> [(point: TrendPoint, run: Int)] {
        var out: [(TrendPoint, Int)] = [], run = 0
        for p in points {
            if isWeekly {
                if let last = out.last, p.day.timeIntervalSince(last.0.day) > 1.5 * 86_400 { run += 1 }
                out.append((p, run))
                continue
            }
            let near = points.filter { $0.day <= p.day && p.day.timeIntervalSince($0.day) < 6.5 * 86_400 }
            guard near.count >= 4, let mean = Stats.mean(near.map(\.value)) else { run += 1; continue }
            if let last = out.last, p.day.timeIntervalSince(last.0.day) > 3.5 * 86_400 { run += 1 }
            out.append((TrendPoint(day: p.day, value: mean), run))
        }
        return out
    }

    var body: some View {
        let isDense = points.count > 40
        Chart {
            if let band {
                RectangleMark(yStart: .value("Từ", shown(band.lowerBound)), yEnd: .value("Đến", shown(band.upperBound)))
                    .foregroundStyle(metric.color.opacity(0.14))
            }
            if let cursor {
                RuleMark(x: .value("Ngày", cursor, unit: .day)).foregroundStyle(Theme.ink).lineStyle(StrokeStyle(lineWidth: 1))
            }
            ForEach(points, id: \.day) { p in
                PointMark(x: .value("Ngày", p.day, unit: .day), y: .value(metric.name, shown(p.value)))
                    .symbol(.square)
                    .foregroundStyle(p.day == cursor ? Theme.ink : metric.color.opacity(isDense ? 0.55 : 0.8))
                    .symbolSize(p.day == cursor ? 90 : isDense ? 12 : 28)
            }
            ForEach(Self.smooth(points, isWeekly: metric.isWeekly), id: \.point.day) { p in
                LineMark(x: .value("Ngày", p.point.day, unit: .day), y: .value("7 ngày", shown(p.point.value)), series: .value("Đoạn", p.run))
                    .foregroundStyle(metric.color)
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .square, lineJoin: .miter))
            }
        }
        .chartXScale(domain: days)
        .chartYScale(domain: scale)
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 5)) { value in
                AxisValueLabel {
                    Text((value.as(Date.self) ?? .now).formatted(.dateTime.day().month(.defaultDigits).locale(Language.locale))).foregroundStyle(Theme.muted).fixedSize()
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                AxisGridLine().foregroundStyle(Theme.line)
                AxisValueLabel { Text("\(Format.number(value.as(Double.self), digits: 1) ?? "")\(metric == .asleep ? "h" : "")").foregroundStyle(Theme.muted) }
            }
        }
    }

    /// Vừa khít số đo và dải thường, chừa mỗi đầu 8%.
    private var scale: ClosedRange<Double> {
        let all = (points.map(\.value) + [band?.lowerBound, band?.upperBound].compactMap { $0 }).map(shown)
        let lo = all.min() ?? 0, hi = all.max() ?? 1, pad = max((hi - lo) * 0.08, 0.5)
        return (lo - pad)...(hi + pad)
    }

    /// Trục giấc ngủ chia theo giờ cho tròn số.
    private func shown(_ value: Double) -> Double { metric == .asleep ? value / 60 : value }
}

/// Một chỉ số phủ cả màn hình, xoay ngang được, kéo để đọc từng ngày.
struct TrendLab: View {
    @State var metric: TrendMetric
    @State var span: Int
    @State private var cursor: Date?
    @Environment(DashboardViewModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.verticalSizeClass) private var height

    var body: some View {
        let isWide = height == .compact
        let points = model.trend(metric, last: span)
        let picked = points.first { $0.day == cursor }
        VStack(alignment: .leading, spacing: isWide ? 8 : 16) {
            HStack(spacing: 8) {
                icon("xmark", String(localized: "Đóng")) { dismiss() }
                ScrollView(.horizontal) {
                    HStack(spacing: 6) {
                        ForEach(TrendMetric.allCases) { m in
                            Button { (metric, cursor) = (m, nil) } label: { Text(m.name).boxed(m == metric) }
                                .buttonStyle(.plain).accessibilityAddTraits(m == metric ? .isSelected : [])
                        }
                    }
                }
                .scrollIndicators(.hidden)
                icon("rotate.right", isWide ? String(localized: "Xoay dọc") : String(localized: "Xoay ngang")) { Orientation.turn(to: isWide ? .portrait : .landscapeRight) }
            }
            let layout = isWide ? AnyLayout(HStackLayout(alignment: .bottom, spacing: 24)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 14))
            layout {
                VStack(alignment: .leading, spacing: 0) {
                    Text((picked ?? points.last).map { metric.text($0.value) } ?? String(localized: "Chưa có"))
                        .font(.system(size: isWide ? 28 : 40, weight: .semibold, design: .monospaced)).lineLimit(1).minimumScaleFactor(0.7)
                    Text((picked ?? points.last).map(caption) ?? "").font(.footnote).foregroundStyle(Theme.muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Choice(selection: $span, options: spans.map { ($0, String(localized: "\($0) ngày")) }).frame(maxWidth: isWide ? 300 : .infinity)
            }
            TrendChart(metric: metric, points: points, band: Stats.band(model.trend(metric, last: 28).map(\.value)), days: model.dates(last: span), cursor: picked?.day)
                .chartOverlay { proxy in
                    GeometryReader { geo in
                        Color.clear.contentShape(.rect).gesture(DragGesture(minimumDistance: 0).onChanged { g in
                            guard let plot = proxy.plotFrame.map({ geo[$0] }), let at = proxy.value(atX: g.location.x - plot.minX, as: Date.self) else { return }
                            // Mốc của một ngày nằm ở giữa cột, tức 12 giờ trưa.
                            cursor = points.min { abs($0.day.timeIntervalSince(at) + 43_200) < abs($1.day.timeIntervalSince(at) + 43_200) }?.day
                        })
                    }
                }
                .frame(maxHeight: .infinity)
                .accessibilityLabel("\(metric.name), \(points.count) ngày")
            Text("\(metric.isWeekly ? String(localized: "Mỗi điểm đã gộp tám đêm tính tới hôm đó") : String(localized: "Chấm là từng ngày, đường là trung bình 7 ngày")), dải mờ là mức thường của bạn trong 28 ngày. Kéo để đọc.")
                .font(.footnote).foregroundStyle(Theme.muted)
        }
        .monospacedDigit()
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, isWide ? 8 : 16).padding(.vertical, 8)
        .background { Theme.slab.ignoresSafeArea() }
        .environment(\.colorScheme, .dark)
        .persistentSystemOverlays(.hidden)
        .statusBarHidden()
        .sensoryFeedback(.selection, trigger: cursor)
        .onChange(of: span) { cursor = nil }
        .onAppear { Orientation.unlock() }
        .onDisappear { Orientation.lock() }
    }

    private func caption(_ p: TrendPoint) -> String {
        p.day.formatted(.dateTime.weekday(.wide).day().month(.defaultDigits).locale(Language.locale))
    }

    private func icon(_ name: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: name).boxed() }.buttonStyle(.plain).accessibilityLabel(label)
    }
}
