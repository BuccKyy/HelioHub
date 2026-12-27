import SwiftUI

/// Phòng đo: một tín hiệu phủ cả màn hình, xoay ngang được, chụm để phóng, kéo để đọc từng mẫu.
enum LabSignal: String, CaseIterable, Identifiable {
    case heart, night, sleep, breathing, spo2, hrv, rmssd, skinTemp, energy
    var id: String { rawValue }

    var title: String {
        switch self {
        case .heart: String(localized: "Nhịp tim")
        case .night: String(localized: "Toàn đêm")
        case .sleep: String(localized: "Giấc ngủ")
        case .breathing: String(localized: "Nhịp thở")
        case .spo2: "SpO₂"
        case .hrv: "HRV (SDNN)"
        case .rmssd: "RMSSD"
        case .skinTemp: String(localized: "Nhiệt độ da")
        case .energy: "Energy"
        }
    }
    var unit: String {
        switch self {
        case .heart: "bpm"
        case .breathing: String(localized: "lần/phút")
        case .spo2: "%"
        case .hrv, .rmssd: "ms"
        case .skinTemp: "°C"
        case .energy: "MP"
        case .sleep, .night: ""
        }
    }
    var digits: Int {
        switch self {
        case .breathing, .skinTemp: 1
        default: 0
        }
    }
    var color: Color {
        switch self {
        case .heart: Theme.heart
        case .sleep, .night, .breathing: Theme.sleep
        case .spo2, .energy: Theme.energy
        case .hrv, .rmssd: Theme.recovery
        case .skinTemp: Theme.amber
        }
    }
    /// Hai mẫu cách nhau quá số giờ này thì không nối, để đường không vẽ ra số chưa từng đo.
    var maxGap: Double {
        switch self {
        case .heart, .breathing, .skinTemp: 10.0 / 60
        case .spo2: 0.5
        case .hrv, .rmssd: 0  // quá thưa, chỉ chấm
        case .energy: 1.5
        case .sleep, .night: 0
        }
    }
    var sourceKey: String {
        switch self {
        case .heart: "heart"
        case .sleep, .night: "sleep"
        case .breathing: "breath"
        case .spo2: "spo2"
        case .hrv: "hrv"
        case .rmssd: "rmssd"
        case .skinTemp: "skinTemp"
        case .energy: "heart"
        }
    }
    /// Đọc theo giai đoạn ngủ tại con trỏ, không theo một đường số.
    var isStaged: Bool { self == .sleep || self == .night }
    var method: String {
        switch self {
        case .night: String(localized: "Mọi tín hiệu trong đêm trên cùng một trục giờ, theo lối trình bày của bản ghi giấc ngủ ở phòng khám. Mỗi làn có thang riêng, số nhỏ bên trái là thấp nhất và cao nhất của phần đang xem. Hãy tìm chỗ nhiều làn cùng đổi một lúc: nhịp tim và nhịp thở thường chậm và đều khi Deep, dao động nhiều hơn khi REM, và nhịp tim hay vọt lên khi thức. Phòng khám còn đo sóng não, mắt và cơ; vòng không đo được những thứ đó.")
        case .heart: String(localized: "Từng mẫu nhịp tim gốc, không làm mượt. Vòng đo khoảng mỗi phút một lần, lúc tập dày hơn. Trung bình tính theo thời gian nên lúc đo dày không bị tính nhiều hơn. Vạch Z1–Z5 là 50, 60, 70, 80 và 90% nhịp tối đa trong Cài đặt.")
        case .sleep: String(localized: "Giai đoạn ngủ do Zepp ước tính từ nhịp tim và chuyển động, không đo sóng não. Core gồm N1 và N2, Deep là N3. App lấy giấc chính của đêm: các đoạn cách nhau dưới 2 giờ được gộp làm một.")
        case .breathing: String(localized: "Số lần thở mỗi phút trong lúc ngủ, vòng suy ra từ sóng mạch. Tham chiếu lúc nghỉ của người lớn là 12–20. Đáng chú ý là khi trung bình đêm lệch hẳn so với mức thường của bạn.")
        case .spo2: String(localized: "Độ bão hòa oxy đo bằng ánh sáng ở bắp tay, khoảng 5 phút một lần. Một điểm thấp lẻ loi thường do vòng xê dịch. Chỉ tính các mẫu trong lúc ngủ.")
        case .hrv: String(localized: "SDNN: độ lệch chuẩn của khoảng cách giữa các nhịp tim. Vòng chỉ ghi vài lần mỗi đêm nên app chấm từng điểm, không nối. Khi vòng đã có đủ RMSSD thì Recovery dùng RMSSD thay cho các số ở đây.")
        case .rmssd: String(localized: "RMSSD (loại 73 từ vòng): thước đo HRV ngắn hạn ổn định hơn SDNN (Munoz 2015). Recovery tự chuyển sang RMSSD khi có ít nhất 7 đêm nền cùng loại.")
        case .skinTemp: String(localized: "Nhiệt độ da từng phút trong lúc ngủ (loại 46 từ vòng hoặc nhiệt độ cổ tay Apple Health). Hãy nhìn xu hướng lệch so với nền 28 đêm của chính bạn thay vì con số tuyệt đối.")
        case .energy: String(localized: "Chỉ số riêng của app, không phải phép đo. Bắt đầu bằng Recovery lúc dậy, rồi giảm theo thời gian thức, nhịp tim cao hơn lúc nghỉ và số phút tập.")
        }
    }
}

struct LabPoint: Equatable {
    let x: Double  // giờ, tính từ 0:00 của ngày đang xem; âm là tối hôm trước
    let y: Double
}

/// Thống kê của đúng phần đang hiện trên màn hình.
struct LabStats: Equatable {
    var mean = 0.0, deviation = 0.0, low = 0.0, high = 0.0, count = 0
    var median = 0.0, p10 = 0.0, p90 = 0.0, cv = 0.0
    /// Phút giữa hai mẫu, lấy trung vị.
    var interval: Double?

    init?(_ points: [LabPoint], timeWeighted: Bool) {
        let sortedY = points.map(\.y).sorted()
        guard let low = sortedY.first, let high = sortedY.last else { return nil }
        (self.low, self.high, count) = (low, high, points.count)
        let gaps = zip(points, points.dropFirst()).map { ($1.x - $0.x) * 60 }
        // Cùng cách tính với `Scoring.sampleMinutes`, để số ở đây khớp với trang chi tiết.
        let weights = timeWeighted ? gaps.map { min($0, Scoring.maxSampleMinutes) } + [1] : points.map { _ in 1 }
        let total = weights.reduce(0, +)
        mean = zip(points, weights).reduce(0) { $0 + $1.0.y * $1.1 } / total
        let average = mean
        deviation = sqrt(zip(points, weights).reduce(0) { $0 + pow($1.0.y - average, 2) * $1.1 } / total)
        cv = average > 0 ? (deviation / average) * 100 : 0
        func percentile(_ p: Double) -> Double {
            let idx = p * Double(sortedY.count - 1)
            let lo = Int(idx.rounded(.down)), hi = Int(idx.rounded(.up))
            return sortedY[lo] + (sortedY[hi] - sortedY[lo]) * (idx - Double(lo))
        }
        median = percentile(0.5)
        p10 = percentile(0.1)
        p90 = percentile(0.9)
        interval = gaps.isEmpty ? nil : gaps.sorted()[gaps.count / 2]
    }
}

extension DayReport {
    private func hour(_ date: Date) -> Double { date.timeIntervalSince(day) / 3600 }

    func labPoints(_ signal: LabSignal) -> [LabPoint] {
        func vital(_ key: Vital) -> [LabPoint] { (vitals[key] ?? []).map { LabPoint(x: hour($0.date), y: $0.value) } }
        return switch signal {
        case .heart: heartRate.map { LabPoint(x: hour($0.date), y: $0.bpm) }
        case .sleep, .night: []
        case .breathing: vital(.breathing)
        case .spo2: vital(.spo2)
        case .hrv: vital(.hrv)
        case .rmssd: vital(.rmssd)
        case .skinTemp: vital(.temperature)
        case .energy: energy.compactMap { p in p.value.map { LabPoint(x: min(Double(p.hour + 1), elapsed / 60), y: $0) } }  // giờ đang chạy thì dừng ở bây giờ
        }
    }

    /// Mẫu trong lúc ngủ, gồm cả nhịp tim trước nửa đêm vốn thuộc ngày hôm trước.
    func nightPoints(_ signal: LabSignal) -> [LabPoint] {
        signal == .heart ? (sleep?.heartRate ?? []).map { LabPoint(x: hour($0.date), y: $0.bpm) } : labPoints(signal)
    }

    /// Số đo trong đêm gần `hour` nhất; nil khi mẫu gần nhất cách quá xa.
    func labValue(_ signal: LabSignal, at hour: Double) -> Double? {
        nightPoints(signal).min { abs($0.x - hour) < abs($1.x - hour) }.flatMap { abs($0.x - hour) <= max(signal.maxGap, 0.1) ? $0.y : nil }
    }

    func labRange(_ signal: LabSignal) -> ClosedRange<Double> {
        signal == .heart || signal == .energy ? 0...24 : hour(night.lowerBound)...hour(night.upperBound)
    }
}

/// Nút "Mở to" đặt cạnh biểu đồ.
struct LabButton: View {
    let signal: LabSignal
    var initialWindow: ClosedRange<Double>? = nil
    @State private var isOpen = false

    var body: some View {
        Button { isOpen = true } label: {
            Label("Mở to", systemImage: "arrow.up.left.and.arrow.down.right").boxed()
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Mở to \(signal.title)")
        .fullScreenCover(isPresented: $isOpen) { LabView(signal: signal, initialWindow: initialWindow) }
    }
}

struct LabView: View {
    @State var signal: LabSignal
    var initialWindow: ClosedRange<Double>? = nil
    @State private var window: ClosedRange<Double>?
    @State private var pinchFrom: ClosedRange<Double>?
    @State private var cursor: Double?
    @State private var showsMethod = false
    @State private var isPlaying = false
    @State private var showsPrevious = false
    @State private var showsRaw = false
    @Environment(\.looks) private var looks
    @Environment(\.showsBeasts) private var showsBeasts
    @Environment(DashboardViewModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.verticalSizeClass) private var height

    private var isWide: Bool { height == .compact }

    var body: some View {
        VStack(alignment: .leading, spacing: isWide ? 6 : 14) {
            bar
            if let report = model.report {
                let range = report.labRange(signal), shown = window ?? range
                let points = report.labPoints(signal)
                let visible = points.filter { shown.contains($0.x) }
                let isEmpty = signal.isStaged ? report.sleep == nil : points.isEmpty
                if isWide {
                    HStack(alignment: .top, spacing: 24) { reading(report, points, shown); Spacer(minLength: 0); stats(report, visible, shown) }
                } else {
                    reading(report, points, shown)
                    stats(report, visible, shown)
                }
                if showsMethod {
                    ScrollView { Text(signal.method).font(.body).lineSpacing(4).frame(maxWidth: 640, alignment: .leading) }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                } else if isEmpty {
                    EmptyHint(text: signal == .energy || signal == .heart ? String(localized: "Chưa có số đo cho ngày này.") : String(localized: "Chưa có số đo cho đêm này. Đeo vòng khi ngủ rồi mở Zepp để đồng bộ."))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                } else {
                    if signal == .night { nightEventBar(report) }
                    plot(report, points, visible, shown, range)
                    overview(report, points, shown, range)
                }
            }
        }
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, isWide ? 8 : 16).padding(.vertical, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background { Theme.slab.ignoresSafeArea() }
        .environment(\.colorScheme, .dark)
        .persistentSystemOverlays(.hidden)
        .statusBarHidden()
        .onAppear {
            if window == nil, let initialWindow { window = initialWindow }
            Orientation.unlock()
        }
        .onDisappear { Orientation.lock() }
        .onChange(of: signal) { (window, cursor, isPlaying) = (nil, nil, false) }
        .onChange(of: model.selectedDay) { (window, cursor, isPlaying) = (nil, nil, false) }
        .task(id: isPlaying) { await play() }
        .sheet(isPresented: $showsRaw) {
            if let report = model.report {
                let shown = window ?? report.labRange(signal)
                RawSamplesSheet(signal: signal, report: report, visible: report.labPoints(signal).filter { shown.contains($0.x) })
            }
        }
    }

    // MARK: Thanh trên

    private var bar: some View {
        HStack(spacing: 8) {
            icon("xmark", String(localized: "Đóng")) { dismiss() }
            ScrollViewReader { proxy in
                ScrollView(.horizontal) {
                    HStack(spacing: 6) {
                        ForEach(LabSignal.allCases) { s in
                            Button { signal = s } label: { Text(s.title).boxed(s == signal) }
                                .buttonStyle(.plain)
                                .accessibilityAddTraits(s == signal ? .isSelected : [])
                        }
                    }
                }
                .scrollIndicators(.hidden)
                .onAppear { proxy.scrollTo(signal.id) }
            }
            if signal == .night, model.report?.sleep != nil {
                icon(isPlaying ? "pause.fill" : "play.fill", isPlaying ? String(localized: "Dừng") : String(localized: "Chiếu lại cả đêm"), isOn: isPlaying) { isPlaying.toggle() }
            }
            if !signal.isStaged, previousReport != nil {
                icon("square.2.layers.3d", showsPrevious ? String(localized: "Ẩn ngày trước") : String(localized: "So với ngày trước"), isOn: showsPrevious) { showsPrevious.toggle() }
            }
            if !signal.isStaged {
                icon("list.bullet.rectangle", String(localized: "Bảng mẫu gốc"), isOn: showsRaw) { showsRaw = true }
            }
            icon("questionmark", showsMethod ? String(localized: "Ẩn cách đo") : String(localized: "Cách đo"), isOn: showsMethod) { showsMethod.toggle() }
            icon("rotate.right", isWide ? String(localized: "Xoay dọc") : String(localized: "Xoay ngang")) { Orientation.turn(to: isWide ? .portrait : .landscapeRight) }
        }
    }

    private func icon(_ name: String, _ label: String, isOn: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: name).boxed(isOn) }
            .buttonStyle(.plain)
            .accessibilityLabel(label)
    }

    // MARK: Con số

    private func nearest(_ points: [LabPoint]) -> LabPoint? {
        cursor.flatMap { x in points.min { abs($0.x - x) < abs($1.x - x) } }
    }

    private func reading(_ report: DayReport, _ points: [LabPoint], _ shown: ClosedRange<Double>) -> some View {
        let point = nearest(points)
        let stage = cursor.flatMap { report.sleep?.stage(at: $0) }
        let value = signal.isStaged ? stage?.label : (point ?? points.last).flatMap { Format.number($0.y, digits: signal.digits) }
        // Toàn đêm cần nhiều chiều cao, nên khi nằm ngang thì con số và chú thích đứng chung một dòng.
        let layout = isWide && signal == .night ? AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 14)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
        return layout {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(value ?? (signal.isStaged ? String(localized: "Kéo để đọc") : String(localized: "Chưa có")))
                    .font(.system(size: isWide ? 28 : 44, weight: .semibold, design: .monospaced))
                Text(signal.unit).font(.subheadline).foregroundStyle(Theme.muted)
            }
            Text(caption(report, point, last: points.last, stage: stage)).font(.footnote).monospacedDigit().foregroundStyle(Theme.muted)
        }
        .lineLimit(1)
        .fixedSize(horizontal: isWide, vertical: true)
    }

    private func caption(_ report: DayReport, _ point: LabPoint?, last: LabPoint?, stage: SleepStage?) -> String {
        let day = report.day.formatted(.dateTime.day().month(.twoDigits).locale(Language.locale))
        guard let cursor else {
            return last.map { String(localized: "Mẫu cuối, \(Format.clock(hour: $0.x)) ngày \(day)") } ?? String(localized: "Đêm rạng sáng \(day)")
        }
        var parts = [Format.clock(hour: point?.x ?? cursor)]
        if signal == .heart, let point {
            let share = point.y / Double(model.maxHR)
            let zone = Scoring.zones.firstIndex { share >= $0.pct }.map { "Z\(5 - $0)" }
            parts.append([String(localized: "\(Int((share * 100).rounded()))% tối đa"), zone].compactMap { $0 }.joined(separator: " "))
        }
        if signal == .night {
            parts += Self.lanes.compactMap { s in report.labValue(s, at: cursor).map { "\(number($0, digits: s.digits)) \(s.unit)" } }
        }
        if !signal.isStaged, let stage { parts.append(stage.label) }
        if showsPrevious, !signal.isStaged, let point, let prev = previousReport {
            let prevPts = prev.labPoints(signal)
            if let other = prevPts.min(by: { abs($0.x - point.x) < abs($1.x - point.x) }), abs(other.x - point.x) <= max(signal.maxGap, 0.25) {
                let d = point.y - other.y
                let sign = d >= 0 ? "+" : ""
                parts.append(String(localized: "Hôm trước \(number(other.y)) (\(sign)\(number(d)))"))
            }
        }
        return parts.joined(separator: ", ")
    }

    @ViewBuilder
    private func stats(_ report: DayReport, _ visible: [LabPoint], _ shown: ClosedRange<Double>) -> some View {
        HStack(alignment: .top, spacing: 18) {
            if signal.isStaged, let sleep = report.sleep {
                ForEach([SleepStage.awake, .rem, .core, .deep], id: \.self) { stage in
                    stat(stage.label, Format.hoursMinutes(minutes(stage, sleep, in: shown)), color: stage.color)
                }
            } else if let s = LabStats(visible, timeWeighted: signal == .heart) {
                stat(String(localized: "Trung bình"), number(s.mean))
                stat(String(localized: "Trung vị"), number(s.median))
                stat(String(localized: "Thấp – cao"), "\(number(s.low)) – \(number(s.high))")
                stat(String(localized: "Số mẫu"), "\(s.count)")
                if isWide {
                    stat("P10–P90", "\(number(s.p10))–\(number(s.p90))")
                    stat("CV", "\(number(s.cv, digits: 1))%")
                    if signal != .energy, let gap = s.interval { stat(String(localized: "Cách nhau"), String(localized: "\(number(gap, digits: 0))p")) }
                }
            }
        }
    }

    private func number(_ value: Double, digits: Int? = nil) -> String { Format.number(value, digits: digits ?? signal.digits) ?? "" }

    private func minutes(_ stage: SleepStage, _ sleep: SleepSummary, in shown: ClosedRange<Double>) -> Double {
        sleep.timeline.filter { $0.stage == stage }.reduce(0) {
            $0 + max(0, min(shown.upperBound, sleep.hour($1.end)) - max(shown.lowerBound, sleep.hour($1.start))) * 60
        }
    }

    private func stat(_ label: String, _ value: String, color: Color? = nil) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                if let color { Rectangle().fill(color).frame(width: 8, height: 8) }
                Text(label).foregroundStyle(Theme.muted)
            }
            .font(.caption)
            Text(value).font(.system(.subheadline, design: .monospaced, weight: .semibold))
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .accessibilityElement(children: .combine)
    }

    // MARK: Biểu đồ

    private static let left = 38.0, bottom = 20.0, strip = 10.0

    private func plot(
        _ report: DayReport, _ points: [LabPoint], _ visible: [LabPoint], _ shown: ClosedRange<Double>, _ range: ClosedRange<Double>
    ) -> some View {
        GeometryReader { geo in
            let width = geo.size.width - Self.left
            Canvas { context, size in draw(context, size, report, points, visible, shown) }
                .contentShape(.rect)
                .gesture(
                    DragGesture(minimumDistance: 0).onChanged { g in
                        guard pinchFrom == nil else { return }
                        isPlaying = false
                        let share = min(1, max(0, (g.location.x - Self.left) / width))
                        let x = shown.lowerBound + share * (shown.upperBound - shown.lowerBound)
                        cursor = signal.isStaged ? x : visible.min { abs($0.x - x) < abs($1.x - x) }?.x
                    }
                )
                .simultaneousGesture(
                    MagnifyGesture()
                        .onChanged { g in
                            let from = pinchFrom ?? shown
                            pinchFrom = from
                            zoom(from, by: g.magnification, at: (g.startAnchor.x * geo.size.width - Self.left) / width, in: range)
                        }
                        .onEnded { _ in pinchFrom = nil }
                )
        }
        .sensoryFeedback(trigger: cursor) { _, _ in isPlaying ? nil : .selection }
        .accessibilityElement()
        .accessibilityLabel("Biểu đồ \(signal.title)")
        .accessibilityValue(nearest(points).map { "\(Format.clock(hour: $0.x)), \(number($0.y)) \(signal.unit)" } ?? "")
        .accessibilityAdjustableAction { direction in
            let now = points.firstIndex { $0.x == cursor } ?? points.count - 1
            let next = now + (direction == .increment ? 1 : -1)
            if points.indices.contains(next) { cursor = points[next].x }
        }
    }

    private func zoom(_ from: ClosedRange<Double>, by scale: Double, at anchor: Double, in range: ClosedRange<Double>) {
        let full = range.upperBound - range.lowerBound, old = from.upperBound - from.lowerBound
        let new = min(full, max(min(0.25, full), old / max(scale, 0.01)))
        let share = min(1, max(0, anchor))
        place(from.lowerBound + share * (old - new), length: new, in: range)
    }

    private func place(_ start: Double, length: Double, in range: ClosedRange<Double>) {
        let start = min(range.upperBound - length, max(range.lowerBound, start))
        window = length >= range.upperBound - range.lowerBound - 0.001 ? nil : start...(start + length)
    }

    /// Cả dải ở dưới cùng; kéo khung sáng để đi dọc theo thời gian.
    private func overview(_ report: DayReport, _ points: [LabPoint], _ shown: ClosedRange<Double>, _ range: ClosedRange<Double>) -> some View {
        let full = range.upperBound - range.lowerBound, length = shown.upperBound - shown.lowerBound
        return HStack(spacing: 8) {
            GeometryReader { geo in
                Canvas { context, size in
                    let x = { (h: Double) in (h - range.lowerBound) / full * size.width }
                    if signal.isStaged, let sleep = report.sleep {
                        for s in sleep.timeline {
                            context.fill(Path(CGRect(x: x(sleep.hour(s.start)), y: 6, width: x(sleep.hour(s.end)) - x(sleep.hour(s.start)), height: size.height - 12)), with: .color(s.stage.color))
                        }
                    } else if let low = points.map(\.y).min(), let high = points.map(\.y).max() {
                        let y = { (v: Double) in size.height - 5 - (v - low) / max(0.1, high - low) * (size.height - 10) }
                        trace(context, points, x, y, width: 1)
                    }
                    let frame = CGRect(x: x(shown.lowerBound), y: 0, width: x(shown.upperBound) - x(shown.lowerBound), height: size.height)
                    var outside = Path(CGRect(origin: .zero, size: size))
                    outside.addRect(frame)
                    context.fill(outside, with: .color(Theme.slab.opacity(0.65)), style: FillStyle(eoFill: true))
                    context.stroke(Path(frame.insetBy(dx: 0.5, dy: 0.5)), with: .color(Theme.ink))
                }
                .contentShape(.rect)
                .gesture(DragGesture(minimumDistance: 0).onChanged { g in
                    place(range.lowerBound + g.location.x / geo.size.width * full - length / 2, length: length, in: range)
                })
            }
            .accessibilityHidden(true)
            icon("minus", String(localized: "Thu nhỏ")) { zoom(shown, by: 0.5, at: 0.5, in: range) }
            icon("plus", String(localized: "Phóng to")) { zoom(shown, by: 2, at: anchor(shown), in: range) }
        }
        .frame(height: 44)
    }

    /// Nút + phóng vào chỗ con trỏ đang đứng.
    private func anchor(_ shown: ClosedRange<Double>) -> Double {
        guard let cursor, shown.contains(cursor) else { return 0.5 }
        return (cursor - shown.lowerBound) / (shown.upperBound - shown.lowerBound)
    }

    private var previousReport: DayReport? {
        guard let current = model.report,
              let idx = model.reports.firstIndex(where: { $0.id == current.id }),
              idx > 0 else { return nil }
        let prev = model.reports[idx - 1]
        return prev.labPoints(signal).isEmpty ? nil : prev
    }

    private func trace(_ context: GraphicsContext, _ points: [LabPoint], _ x: (Double) -> Double, _ y: (Double) -> Double, width: Double, as other: LabSignal? = nil, dashed: Bool = false) {
        let signal = other ?? signal
        var line = Path(), last: LabPoint?
        for p in points {
            let at = CGPoint(x: x(p.x), y: y(p.y))
            if let last, p.x - last.x <= signal.maxGap { line.addLine(to: at) } else { line.move(to: at) }
            last = p
        }
        let color = dashed ? signal.color.opacity(0.45) : signal.color
        let style = dashed ? StrokeStyle(lineWidth: width, lineJoin: .round, dash: [4, 4]) : StrokeStyle(lineWidth: width, lineJoin: .round)
        context.stroke(line, with: .color(color), style: style)
        if signal.maxGap == 0, !dashed {
            for p in points { context.fill(Path(CGRect(x: x(p.x) - 2.5, y: y(p.y) - 2.5, width: 5, height: 5)), with: .color(signal.color)) }
        }
    }

    // MARK: Toàn đêm

    private static let lanes: [LabSignal] = [.heart, .breathing, .spo2, .hrv, .rmssd, .skinTemp]
    private static let stages: [SleepStage] = [.awake, .rem, .core, .deep]

    /// Thanh nhảy nhanh tới các sự kiện đáng chú ý trong đêm (đáy 30p, đỉnh tim, thức lâu nhất, SpO₂ thấp nhất).
    @ViewBuilder
    private func nightEventBar(_ report: DayReport) -> some View {
        let events = nightEvents(report)
        if !events.isEmpty {
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    ForEach(events, id: \.label) { ev in
                        Button {
                            isPlaying = false
                            cursor = ev.hour
                        } label: {
                            Text("\(ev.label) \(Format.clock(hour: ev.hour))")
                                .font(.system(.caption2, design: .monospaced)).monospacedDigit()
                                .boxed(cursor.map { abs($0 - ev.hour) < 0.08 } ?? false)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
    }

    private func nightEvents(_ report: DayReport) -> [(label: String, hour: Double)] {
        var out: [(String, Double)] = []
        if let low = report.nightLow {
            out.append((String(localized: "Đáy 30p \(Int(low.bpm.rounded()))"), low.start.timeIntervalSince(report.day) / 3600))
        }
        if let peak = report.nightPoints(.heart).max(by: { $0.y < $1.y }) {
            out.append((String(localized: "Đỉnh \(Int(peak.y.rounded()))"), peak.x))
        }
        if let sleep = report.sleep,
           let awake = sleep.timeline.filter({ $0.stage == .awake }).max(by: { $0.end.timeIntervalSince($0.start) < $1.end.timeIntervalSince($1.start) }) {
            out.append((String(localized: "Thức lâu"), sleep.hour(awake.start)))
        }
        if let lowSp = report.nightPoints(.spo2).min(by: { $0.y < $1.y }) {
            out.append(("SpO₂ \(Int(lowSp.y.rounded()))%", lowSp.x))
        }
        return out
    }

    /// Con trỏ đi hết phần đang xem trong 24 giây.
    private func play() async {
        guard isPlaying, let report = model.report else { return }
        let shown = window ?? report.labRange(.night), length = shown.upperBound - shown.lowerBound
        let from = cursor.flatMap { shown.contains($0) && $0 < shown.upperBound - length * 0.02 ? $0 : nil } ?? shown.lowerBound
        let start = Date()
        while !Task.isCancelled {
            let x = from + Date().timeIntervalSince(start) / 24 * length
            cursor = min(x, shown.upperBound)
            if x >= shown.upperBound { isPlaying = false }
            try? await Task.sleep(for: .seconds(1.0 / 30))
        }
    }

    private func drawNight(
        _ context: GraphicsContext, _ plot: GraphicsContext, _ area: CGRect, _ x: (Double) -> Double, _ report: DayReport, _ shown: ClosedRange<Double>
    ) {
        guard let sleep = report.sleep else { return }
        let small = Font.system(size: 11, design: .monospaced)
        let lanes = Self.lanes.map { ($0, report.nightPoints($0).filter { shown.contains($0.x) }) }.filter { !$0.1.isEmpty }
        // Giai đoạn ngủ cao gấp rưỡi một làn thường.
        let unit = area.height / (Double(lanes.count) + 1.5), row = unit * 1.5 / 4
        for (i, stage) in Self.stages.enumerated() {
            context.draw(Text(stage.label).font(.system(size: 10, design: .monospaced)).foregroundStyle(Theme.muted), at: CGPoint(x: 0, y: area.minY + (Double(i) + 0.5) * row), anchor: .leading)
        }
        for s in sleep.timeline {
            guard let i = Self.stages.firstIndex(of: s.stage) else { continue }
            let a = x(sleep.hour(s.start)), b = x(sleep.hour(s.end))
            plot.fill(Path(CGRect(x: a, y: area.minY + Double(i) * row + 1, width: max(1, b - a), height: row - 2)), with: .color(s.stage.color))
        }
        for (i, lane) in lanes.enumerated() {
            let (signal, points) = lane
            let top = area.minY + unit * (1.5 + Double(i)), low = points.map(\.y).min()!, high = points.map(\.y).max()!
            let y = { (v: Double) in top + unit - 6 - (high > low ? (v - low) / (high - low) : 0.5) * (unit - 12) }
            context.stroke(Path { $0.move(to: CGPoint(x: area.minX, y: top)); $0.addLine(to: CGPoint(x: area.maxX, y: top)) }, with: .color(Theme.ink.opacity(0.25)))
            for v in high > low ? [low, high] : [low] {
                context.draw(Text(number(v, digits: signal.digits)).font(small).foregroundStyle(Theme.muted), at: CGPoint(x: area.minX - 6, y: y(v)), anchor: .trailing)
            }
            trace(plot, points, x, y, width: 1.4, as: signal)
            // Lót nền mờ: tên làn đọc được mà đường bên dưới vẫn còn thấy.
            let name = context.resolve(Text("\(signal.title), \(signal.unit)").font(.system(size: 11, weight: .semibold)).foregroundStyle(signal.color))
            let box = CGRect(origin: CGPoint(x: area.minX + 1, y: top + 1), size: name.measure(in: area.size)).insetBy(dx: -3, dy: 0).offsetBy(dx: 3, dy: 0)
            context.fill(Path(box), with: .color(Theme.slab.opacity(0.4)))
            context.draw(name, at: CGPoint(x: box.minX + 3, y: box.minY), anchor: .topLeading)
            if let cursor, shown.contains(cursor), let value = report.labValue(signal, at: cursor) {
                plot.fill(Path(CGRect(x: x(cursor) - 3, y: y(min(high, max(low, value))) - 3, width: 6, height: 6)), with: .color(Theme.ink))
            }
        }
        // Quy bơi theo độ sâu của giấc ngủ, lượn dần khi đổi giai đoạn.
        if showsBeasts, let cursor, shown.contains(cursor) {
            let depths = stride(from: -0.06, through: 0.06, by: 0.02).compactMap { d in sleep.stage(at: cursor + d).flatMap(Self.stages.firstIndex) }
            if !depths.isEmpty {
                let depth = Double(depths.reduce(0, +)) / Double(depths.count)
                Beast.turtle.draw(
                    in: plot, look: looks[.turtle] ?? Look(), feet: CGPoint(x: x(cursor), y: area.minY + (depth + 0.5) * row + 9), pixel: 2, stride: cursor * 12)
            }
        }
    }

    static func step(_ span: Double, count: Double, choices: [Double]) -> Double { choices.first { span / $0 <= count } ?? choices.last! }

    private func draw(
        _ context: GraphicsContext, _ size: CGSize, _ report: DayReport, _ points: [LabPoint], _ visible: [LabPoint], _ shown: ClosedRange<Double>
    ) {
        let head = signal == .night ? 0 : Self.strip + 6
        let area = CGRect(x: Self.left, y: head, width: size.width - Self.left, height: size.height - Self.bottom - head)
        let span = shown.upperBound - shown.lowerBound
        let x = { (h: Double) in area.minX + (h - shown.lowerBound) / span * area.width }
        let small = Font.system(size: 11, design: .monospaced)
        func label(_ text: String, _ point: CGPoint, _ anchor: UnitPoint, _ color: Color = Theme.muted) {
            context.draw(Text(text).font(small).foregroundStyle(color), at: point, anchor: anchor)
        }
        func horizontal(_ y: Double, _ color: Color, dash: [CGFloat] = []) {
            context.stroke(Path { $0.move(to: CGPoint(x: area.minX, y: y)); $0.addLine(to: CGPoint(x: area.maxX, y: y)) }, with: .color(color), style: StrokeStyle(lineWidth: 1, dash: dash))
        }

        // Lưới giờ, ô nhỏ như giấy điện tim.
        let step = Self.step(span, count: size.width / 70, choices: [1.0 / 12, 1.0 / 6, 0.25, 0.5, 1, 2, 3, 6])
        var tick = (shown.lowerBound / (step / 5)).rounded(.up)
        while tick * step / 5 <= shown.upperBound {
            let h = tick * step / 5, isMajor = Int(tick.rounded()) % 5 == 0
            context.stroke(Path { $0.move(to: CGPoint(x: x(h), y: area.minY)); $0.addLine(to: CGPoint(x: x(h), y: area.maxY)) }, with: .color(signal.color.opacity(isMajor ? 0.28 : 0.1)))
            if isMajor {
                let anchor: UnitPoint = x(h) > area.maxX - 20 ? .topTrailing : .top
                label(Format.clock(hour: h), CGPoint(x: min(area.maxX, x(h)), y: area.maxY + 5), anchor)
            }
            tick += 1
        }

        var plot = context
        plot.clip(to: Path(CGRect(x: area.minX, y: 0, width: area.width, height: size.height)))
        for w in report.workouts where signal == .heart || signal == .energy {
            let a = x(w.start.timeIntervalSince(report.day) / 3600), b = x(w.end.timeIntervalSince(report.day) / 3600)
            plot.fill(Path(CGRect(x: a, y: area.minY, width: b - a, height: area.height)), with: .color(Theme.amber.opacity(0.16)))
        }

        if signal == .night {
            drawNight(context, plot, area, x, report, shown)
        } else if signal == .sleep {
            guard let sleep = report.sleep else { return }
            let lanes: [SleepStage] = [.awake, .rem, .core, .deep]
            let lane = area.height / Double(lanes.count)
            for (i, stage) in lanes.enumerated() {
                label(stage.label, CGPoint(x: 0, y: area.minY + (Double(i) + 0.5) * lane), .leading)
                horizontal(area.minY + Double(i + 1) * lane, Theme.ink.opacity(0.12))
                for s in sleep.timeline where s.stage == stage {
                    let a = x(sleep.hour(s.start)), b = x(sleep.hour(s.end))
                    plot.fill(Path(CGRect(x: a, y: area.minY + Double(i) * lane + lane * 0.18, width: max(1, b - a), height: lane * 0.64)), with: .color(stage.color))
                }
            }
        } else {
            // Trục dọc ôm phần đang xem (và cả ngày trước nếu đang bật so sánh để không bị cắt đỉnh/đáy).
            let prevVisible = showsPrevious ? (previousReport?.labPoints(signal).filter { shown.contains($0.x) } ?? []) : []
            let ys = visible.map(\.y) + prevVisible.map(\.y)
            let least = signal == .spo2 ? 4.0 : signal == .skinTemp ? 1.5 : signal == .breathing ? 4 : 20
            let low = ys.min() ?? 0, high = ys.max() ?? 1, pad = max((high - low) * 0.12, (least - (high - low)) / 2, 0.5)
            let top = signal == .spo2 ? min(100.4, high + pad) : signal == .energy ? min(102, high + pad) : high + pad, floor = max(0, low - pad)
            let y = { (v: Double) in area.maxY - (v - floor) / (top - floor) * area.height }
            // Tô nền nhạt cho khoảng hở dữ liệu (> maxGap) để phân biệt tháo vòng với giữ nguyên nhịp.
            if signal.maxGap > 0 {
                for (a, b) in zip(points, points.dropFirst()) where b.x - a.x > signal.maxGap {
                    let x1 = x(a.x), x2 = x(b.x)
                    if x2 > area.minX && x1 < area.maxX {
                        plot.fill(Path(CGRect(x: x1, y: area.minY, width: x2 - x1, height: area.height)), with: .color(Theme.ink.opacity(0.06)))
                    }
                }
            }
            let gap = Self.step(top - floor, count: area.height / 34, choices: [0.5, 1, 2, 5, 10, 20, 25, 50])
            var v = (floor / gap).rounded(.up) * gap
            while v <= top {
                horizontal(y(v), signal.color.opacity(0.22))
                label(gap < 1 ? (Format.number(v, digits: 1) ?? "") : "\(Int(v))", CGPoint(x: area.minX - 6, y: y(v)), .trailing)
                v += gap
            }
            if signal == .heart {
                for (i, zone) in Scoring.zones.enumerated() {
                    let bpm = zone.pct * Double(model.maxHR)
                    guard bpm > floor, bpm < top else { continue }
                    horizontal(y(bpm), Theme.amber.opacity(0.55), dash: [2, 4])
                    label("Z\(5 - i)", CGPoint(x: area.maxX - 2, y: y(bpm) - 1), .bottomTrailing, Theme.amber)
                }
                if let resting = report.daily.restingHR, resting > floor, resting < top {
                    horizontal(y(resting), Theme.ink.opacity(0.6), dash: [6, 4])
                    label(String(localized: "Nghỉ \(Int(resting.rounded()))"), CGPoint(x: area.maxX - 2, y: y(resting) - 1), .bottomTrailing, Theme.ink)
                }
            }
            if showsPrevious, let prev = previousReport {
                trace(plot, prev.labPoints(signal), x, y, width: 1.2, dashed: true)
            }
            trace(plot, points, x, y, width: 1.6)
            // Phóng đủ gần thì hiện từng mẫu.
            if Double(visible.count) < area.width / 7 {
                for p in visible { plot.fill(Path(CGRect(x: x(p.x) - 2.5, y: y(p.y) - 2.5, width: 5, height: 5)), with: .color(signal.color)) }
            }
            if let p = nearest(points), shown.contains(p.x) {
                context.stroke(Path(CGRect(x: x(p.x) - 6, y: y(p.y) - 6, width: 12, height: 12)), with: .color(Theme.ink), lineWidth: 2)
            }
        }

        // Dải giai đoạn ngủ trên cùng, để mọi tín hiệu đều đọc được cùng giấc ngủ.
        if !signal.isStaged, let sleep = report.sleep {
            for s in sleep.timeline {
                let a = x(sleep.hour(s.start)), b = x(sleep.hour(s.end))
                plot.fill(Path(CGRect(x: a, y: 0, width: b - a, height: Self.strip)), with: .color(s.stage.color))
            }
        }
        if let cursor, shown.contains(cursor) {
            context.stroke(Path { $0.move(to: CGPoint(x: x(cursor), y: 0)); $0.addLine(to: CGPoint(x: x(cursor), y: area.maxY)) }, with: .color(Theme.ink.opacity(0.8)))
        }
    }
}

// MARK: Xoay màn hình

/// Cả app đứng dọc; chỉ phòng đo được xoay ngang.
final class Orientation: NSObject, UIApplicationDelegate {
    private static var mask = UIInterfaceOrientationMask.portrait
    private static var turning: Task<Void, Never>?

    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask { Self.mask }

    @MainActor static func unlock() {
        mask = .allButUpsideDown
        turn(to: .landscapeRight)
    }

    @MainActor static func lock() {
        mask = .portrait
        turn(to: .portrait)
    }

    @MainActor static func turn(to wanted: UIInterfaceOrientationMask) {
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            var top = scene.keyWindow?.rootViewController
            while let controller = top {
                controller.setNeedsUpdateOfSupportedInterfaceOrientations()
                top = controller.presentedViewController
            }
            // iOS chỉ nhận danh sách hướng mới sau khi màn hình mở xong, xin sớm hơn thì bị từ chối; thử lại tới khi được.
            turning?.cancel()
            turning = Task {
                for _ in 0..<8 {
                    try? await Task.sleep(for: .seconds(0.15))
                    if Task.isCancelled || wanted.contains(scene.effectiveGeometry.interfaceOrientation) { return }
                    scene.requestGeometryUpdate(.iOS(interfaceOrientations: wanted))
                }
            }
        }
    }
}

private extension UIInterfaceOrientationMask {
    func contains(_ orientation: UIInterfaceOrientation) -> Bool { rawValue & (1 << orientation.rawValue) != 0 }
}

/// Bảng mẫu gốc cho khung đang xem trong Phòng đo, đánh dấu `*` mẫu lệch > 3,5 × MAD.
private struct RawSamplesSheet: View {
    let signal: LabSignal
    let report: DayReport
    let visible: [LabPoint]
    @Environment(\.dismiss) private var dismiss

    private var usual: (center: Double, spread: Double)? {
        guard visible.count >= 4 else { return nil }
        let floor = signal == .skinTemp ? 0.15 : signal == .breathing ? 0.5 : signal == .spo2 ? 1.0 : 3.0
        return Stats.usual(visible.map(\.y), floor: floor)
    }

    var body: some View {
        let usual = usual
        let source = report.sourceBadge(signal.sourceKey)
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Bảng mẫu gốc · \(signal.title)").font(.headline)
                    Text("\(visible.count) mẫu trong khung đang xem · nguồn [\(source)] · * là điểm ngoại lai").font(.caption).foregroundStyle(Theme.muted)
                }
                Spacer()
                Button { dismiss() } label: { Image(systemName: "xmark").boxed() }.buttonStyle(.plain)
            }
            if visible.isEmpty {
                EmptyHint(text: String(localized: "Không có mẫu nào trong khung đang xem."))
                Spacer()
            } else {
                List(Array(visible.reversed().enumerated()), id: \.offset) { _, p in
                    let isOutlier = usual.map { abs(p.y - $0.center) > 3.5 * $0.spread } ?? false
                    HStack {
                        Text(Format.clock(hour: p.x)).foregroundStyle(Theme.muted)
                        Spacer()
                        Text("\(Format.number(p.y, digits: signal.digits) ?? "") \(signal.unit)\(isOutlier ? " *" : "")")
                            .foregroundStyle(isOutlier ? Theme.amber : Theme.ink)
                    }
                    .font(.system(.subheadline, design: .monospaced)).monospacedDigit()
                    .listRowBackground(Theme.paper)
                }
                .listStyle(.plain)
            }
        }
        .padding(16)
        .foregroundStyle(Theme.ink)
        .background { Theme.paper.ignoresSafeArea() }
    }
}
