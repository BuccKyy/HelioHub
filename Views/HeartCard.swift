import Charts
import SwiftUI

struct HeartCard: View {
    let report: DayReport
    let isToday: Bool
    let maxHR: Int
    @Environment(LiveHeartMonitor.self) private var live
    @Environment(DashboardViewModel.self) private var model

    @State private var picked: Double?
    @State private var visible = false
    @State private var drawn = false
    @State private var replayStart: Date?
    @State private var zoom: WorkoutEntry?
    @State private var touched: Beast?
    @State private var treats = 0
    @State private var opensFullStage = false
    @Environment(\.showsBeasts) private var showsBeasts
    @Environment(\.looks) private var looks
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var marks: [PulseMark] { report.pulse }

    /// Con số đang nói về điều gì: phát lại, điểm đang chạm, nhịp gần nhất, hoặc trung bình của ngày cũ.
    private struct Reading {
        let bpm: Double
        let caption: String
        /// Giờ của con số khi đang xem lại; nil là bây giờ.
        var hour: Double?
    }

    private func reading(at date: Date, replay: HeartReplay) -> Reading? {
        if let replayStart, let p = replay.position(at: date.timeIntervalSince(replayStart)) {
            return Reading(bpm: p.bpm, caption: String(localized: "Phát lại \(Format.clock(hour: p.hour))"), hour: p.hour)
        }
        if let m = selected { return Reading(bpm: m.bpm, caption: String(localized: "Lúc \(Format.clock(hour: m.hour))"), hour: m.hour) }
        if isToday, let bpm = live.bpm { return Reading(bpm: bpm, caption: String(localized: "Trực tiếp")) }
        guard let last = report.heartRate.last else { return nil }
        if isToday {
            let ago = last.date.formatted(.relative(presentation: .numeric).locale(Language.locale))
            return Reading(bpm: last.bpm, caption: String(localized: "Đo \(ago)"))
        }
        return report.heart.map { Reading(bpm: $0.mean, caption: String(localized: "Trung bình ngày")) }
    }

    private var selected: PulseMark? { picked.flatMap { x in marks.min { abs($0.hour - x) < abs($1.hour - x) } } }

    var body: some View {
        StatCard(title: String(localized: "Nhịp tim"), icon: "waveform.path.ecg", color: Theme.heart, isSlab: true) {
            if let heart = report.heart {
                let replay = HeartReplay(marks)
                if showsBeasts { stage(replay) }
                HStack(spacing: 14) {
                    pulse(replay)
                    Spacer(minLength: 0)
                    stat(String(localized: "Nhịp nghỉ"), report.daily.restingHR)
                    stat(String(localized: "Cao nhất"), heart.peak.bpm)
                }
                chart(replay, axis: heart.axis)
                controls(report)
                if isToday { LiveHeartRow(maxHR: maxHR) }
                NavigationLink { HeartDetailView() } label: {
                    DetailLink(text: String(localized: "Xem chi tiết nhịp tim"))
                }
                .buttonStyle(.plain)
            } else {
                HStack(alignment: .center, spacing: 12) {
                    HandSketch(kind: .strapHeart, size: 44)
                    EmptyHint(text: String(localized: "Chưa có nhịp tim cho ngày này. Mở Zepp để đồng bộ rồi kéo xuống làm mới."))
                }
                if isToday { LiveHeartRow(maxHR: maxHR, showsNumber: true) }
            }
        }
        .onVisible($visible)
        .onChange(of: visible) { if visible { drawn = true } }
        .onChange(of: report.day) { (replayStart, picked, zoom, touched) = (nil, nil, nil, nil) }
        .task(id: replayStart) {
            guard let replayStart else { return }
            try? await follow(HeartReplay(marks), from: replayStart)
        }
        .fullScreenCover(isPresented: $opensFullStage) {
            FullScreenStageView(report: report, maxHR: maxHR, isToday: isToday)
        }
    }

    /// Phóng to khi con trỏ vào buổi tập, thu lại khi ra. Bị hủy thì dừng tại chỗ.
    private func follow(_ replay: HeartReplay, from start: Date) async throws {
        func wait(until second: Double) async throws {
            try await Task.sleep(for: .seconds(max(0, second - Date().timeIntervalSince(start))))
        }
        setZoom(nil)
        for w in report.workouts {
            try await wait(until: replay.time(at: hour(w.start)) - 0.2)
            setZoom(w)
            try await wait(until: replay.time(at: hour(w.end)) + 0.1)
            setZoom(nil)
        }
        try await wait(until: replay.duration + 0.8)
        replayStart = nil
    }

    private func setZoom(_ workout: WorkoutEntry?) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.45)) { zoom = workout }
    }

    private var domain: ClosedRange<Double> {
        guard let zoom else { return 0...24 }
        return max(0, hour(zoom.start) - 0.15)...min(24, hour(zoom.end) + 0.15)
    }

    /// Sân 3D chạy theo đúng con số bên dưới: trực tiếp, phát lại, điểm đang chạm hoặc nhịp gần nhất.
    private func stage(_ replay: HeartReplay) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            TimelineView(.animation(minimumInterval: 0.25, paused: !visible)) { timeline in
                let now = reading(at: timeline.date, replay: replay)
                let clock = timeline.date.timeIntervalSince(Calendar.current.startOfDay(for: timeline.date)) / 3600
                let hour = ((now?.hour ?? clock) * 4).rounded() / 4
                BeastStage(
                    bpm: now?.bpm, maxHR: maxHR,
                    scores: Dictionary(uniqueKeysWithValues: Beast.allCases.compactMap { b in b.score(in: report).map { (b, $0) } }),
                    looks: looks, hour: hour, strain: report.scores.strain, celebrates: !model.newRecords.isEmpty, isPlaying: visible && !reduceMotion, treats: treats
                ) { touched = $0 }
                .background { SkyView(hour: hour) }
            }
            .frame(height: 270)
            .padding(.horizontal, -12)
            .accessibilityElement()
            .accessibilityLabel("Tứ linh chạy quanh trái tim theo nhịp tim")
            .overlay(alignment: .bottomLeading) {
                if !reduceMotion { TreatButton { treats += 1 }.padding(2) }
            }
            Text(stageCaption).font(.footnote).foregroundStyle(Theme.muted).lineLimit(2, reservesSpace: true).contentTransition(.opacity)
        }
        .animation(.easeOut(duration: 0.2), value: touched)
        .sensoryFeedback(.impact(weight: .medium), trigger: touched) { _, new in new != nil }
        .task(id: touched) {
            guard touched != nil else { return }
            try? await Task.sleep(for: .seconds(3))
            if !Task.isCancelled { touched = nil }
        }
    }

    private var stageCaption: String {
        if let touched {
            return String(localized: "\(touched.name) giữ \(touched.stat): \(touched.score(in: report).map { String(localized: "\(Int($0.rounded())) trên 100") } ?? String(localized: "chưa có điểm")).")
        }
        if replayStart != nil { return String(localized: "Đang chạy lại nhịp tim trong ngày.") }
        if isToday, live.bpm != nil { return String(localized: "Đang chạy theo nhịp tim trực tiếp của bạn.") }
        return String(localized: "Chạy theo nhịp đang hiện bên dưới. Chạm một linh thú để nó nhảy, vuốt ngang để xoay.")
    }

    /// Tim đập đúng nhịp của con số bên cạnh, màu theo vùng nhịp tim.
    private func pulse(_ replay: HeartReplay) -> some View {
        BeatTimeline(bpm: { reading(at: $0, replay: replay)?.bpm }, active: visible) { beat, phase, date in
            if let now = reading(at: date, replay: replay) {
                let color = Motion.zoneColor(now.bpm, maxHR: maxHR)
                HStack(spacing: 14) {
                    ZStack {
                        Rectangle().stroke(color, lineWidth: 2).scaleEffect(0.6 + 0.5 * phase).opacity(0.8 * pow(1 - phase, 2))
                        PixelHeart(level: 1, color: color).frame(width: 38, height: 34).scaleEffect(0.9 + 0.3 * beat)
                    }
                    .frame(width: 58, height: 58)
                    VStack(alignment: .leading, spacing: 0) {
                        Text("\(Int(now.bpm.rounded()))")
                            .font(.heading(size: 48, weight: .semibold).monospacedDigit())
                            .monospacedDigit()
                        Text(now.caption).font(.caption).monospacedDigit().foregroundStyle(Theme.muted)
                    }
                    .lineLimit(1)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func stat(_ label: String, _ value: Double?) -> some View {
        VStack(alignment: .trailing, spacing: 0) {
            BigNumber(value: value, size: 24)
            Text(label).font(.caption).foregroundStyle(Theme.muted)
        }
        .accessibilityElement(children: .combine)
    }

    private func controls(_ report: DayReport) -> some View {
        HStack(spacing: 6) {
            // Tên của dải màu trên biểu đồ.
            if let first = report.workouts.first {
                Label(report.workouts.count > 1 ? String(localized: "\(report.workouts.count) buổi tập") : first.kind.label, systemImage: first.kind.icon)
                    .font(.footnote).foregroundStyle(Theme.amber).lineLimit(1)
            }
            Spacer(minLength: 0)
            if replayStart != nil || zoom != nil {
                Button {
                    replayStart = nil
                    setZoom(nil)
                } label: {
                    Label(replayStart != nil ? "Dừng" : "Cả ngày", systemImage: replayStart != nil ? "stop.fill" : "arrow.down.right.and.arrow.up.left").boxed(true)
                }
                .buttonStyle(.plain)
            } else {
                if showsBeasts {
                    Button { opensFullStage = true } label: { Text(verbatim: "3D").boxed() }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Mở sân 3D toàn màn hình")
                }
                LabButton(signal: .heart)
                more(report)
            }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: replayStart)
    }

    /// Việc ít dùng gom vào một nút: phát lại cả ngày, phóng to từng buổi tập.
    @ViewBuilder private func more(_ report: DayReport) -> some View {
        if !reduceMotion || !report.workouts.isEmpty {
            Menu {
                if !reduceMotion {
                    Button {
                        picked = nil
                        replayStart = Date()
                    } label: { Label("Phát lại", systemImage: "play.fill") }
                }
                ForEach(report.workouts) { w in
                    Button {
                        picked = nil
                        setZoom(w)
                    } label: { Label("Phóng to \(w.kind.label)", systemImage: w.kind.icon) }
                }
            } label: {
                Image(systemName: "ellipsis").boxed()
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Thêm")
        }
    }

    private func chart(_ replay: HeartReplay, axis: ClosedRange<Double>) -> some View {
        let faded = replayStart != nil
        return Chart {
            ForEach(report.workouts) { w in
                RectangleMark(xStart: .value("Bắt đầu", hour(w.start)), xEnd: .value("Kết thúc", hour(w.end)))
                    .foregroundStyle(Theme.amber.opacity(0.18))
            }
            ForEach(marks) { m in
                AreaMark(x: .value("Giờ", m.hour), yStart: .value("Đáy", axis.lowerBound), yEnd: .value("BPM", m.bpm), series: .value("Đoạn", m.run))
                    .foregroundStyle(Theme.heart.opacity(faded ? 0.06 : 0.16))
                LineMark(x: .value("Giờ", m.hour), y: .value("BPM", m.bpm), series: .value("Đoạn", m.run))
                    .foregroundStyle(Theme.heart.opacity(faded ? 0.3 : 1))
                    .lineStyle(StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
            }
            if let selected {
                RuleMark(x: .value("Giờ", selected.hour)).foregroundStyle(Theme.ink.opacity(0.4))
                PointMark(x: .value("Giờ", selected.hour), y: .value("BPM", selected.bpm)).foregroundStyle(Theme.ink).symbolSize(70)
            }
        }
        .chartXScale(domain: domain)
        .chartYScale(domain: axis)
        .chartXSelection(value: $picked)
        .hourAxis(domain)
        .chartPlotStyle { plot in
            // Đường nhịp tim tự vẽ từ trái sang phải khi cuộn tới.
            plot.mask(alignment: .leading) {
                Rectangle()
                    .scaleEffect(x: drawn || reduceMotion ? 1 : 0, anchor: .leading)
                    .animation(.easeInOut(duration: 1.4), value: drawn)
            }
        }
        .chartOverlay { proxy in
            GeometryReader { geo in
                if let plot = proxy.plotFrame.map({ geo[$0] }) {
                    playhead(replay, proxy: proxy, plot: plot)
                }
            }
            .allowsHitTesting(false)
        }
        .frame(height: 190)
        .accessibilityLabel("Biểu đồ nhịp tim theo giờ")
    }

    /// Khi phát lại: vệt sáng đã đi qua và đầu chạy. Lúc thường: chấm đập ở nhịp gần nhất của hôm nay.
    private func playhead(_ replay: HeartReplay, proxy: ChartProxy, plot: CGRect) -> some View {
        BeatTimeline(bpm: { reading(at: $0, replay: replay)?.bpm }, active: visible) { beat, phase, date in
            Canvas { context, _ in
                context.clip(to: Path(plot.insetBy(dx: -8, dy: -8)))
                func point(_ hour: Double, _ bpm: Double) -> CGPoint? {
                    guard let x = proxy.position(forX: hour), let y = proxy.position(forY: bpm) else { return nil }
                    return CGPoint(x: plot.minX + x, y: plot.minY + y)
                }
                let head: (hour: Double, bpm: Double)
                if let replayStart, let p = replay.position(at: date.timeIntervalSince(replayStart)) {
                    head = (p.hour, p.bpm)
                    // Gom các điểm liền nhau cùng màu thành một nét.
                    var path = Path()
                    var color: Color?
                    var previous: (point: CGPoint, run: Int)?
                    func flush() {
                        if let color { context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round)) }
                    }
                    let trail = marks[...p.index].map { ($0.hour, $0.bpm, $0.run) } + [(p.hour, p.bpm, marks[p.index].run)]
                    for (hour, bpm, run) in trail {
                        guard let here = point(hour, bpm) else { continue }
                        let zone = Motion.zoneColor(bpm, maxHR: maxHR)
                        if zone != color || previous?.run != run {
                            flush()
                            path = Path()
                            path.move(to: previous.flatMap { $0.run == run ? $0.point : nil } ?? here)
                            color = zone
                        }
                        path.addLine(to: here)
                        previous = (here, run)
                    }
                    flush()
                } else if isToday, picked == nil, let last = marks.last {
                    head = (last.hour, last.bpm)
                } else {
                    return
                }
                guard drawn, let c = point(head.hour, head.bpm) else { return }
                let color = Motion.zoneColor(head.bpm, maxHR: maxHR)
                func square(_ r: Double) -> Path { Path( CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)) }
                context.stroke(square(5 + 17 * phase), with: .color(color.opacity(0.9 * pow(1 - phase, 2))), lineWidth: 2)
                context.fill(square(5 + 2.5 * beat), with: .color(color))
                context.fill(square(2.5), with: .color(Theme.ink))
            }
        }
        .accessibilityHidden(true)
    }

    private func hour(_ date: Date) -> Double { min(24, date.timeIntervalSince(report.day) / 3600) }
}

private struct TreatButton: View {
    let action: () -> Void
    @State private var taps = 0
    var body: some View {
        Button {
            taps += 1
            action()
        } label: {
            HStack(spacing: 5) {
                CherryArt(form: .twin, size: 20)
                Text("Thả cherry")
            }
            .boxed()
        }
        .buttonStyle(.plain)
        .background(Theme.slab.opacity(0.92))
        .sensoryFeedback(.impact(weight: .light), trigger: taps)
    }
}

/// Sân 3D toàn màn hình tương tác: xoay 360°, chụm phóng to/thu nhỏ, thanh trượt giờ bầu trời 00:00 → 24:00 và kích hoạt nhào lộn.
private struct FullScreenStageView: View {
    let report: DayReport
    let maxHR: Int
    let isToday: Bool
    @Environment(LiveHeartMonitor.self) private var live
    @Environment(\.looks) private var looks
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var skyHour: Double
    @State private var locked: Beast?
    @State private var celebrate = false
    @State private var treats = 0

    init(report: DayReport, maxHR: Int, isToday: Bool) {
        self.report = report
        self.maxHR = maxHR
        self.isToday = isToday
        let now = Calendar.current.dateComponents([.hour, .minute], from: Date())
        _skyHour = State(initialValue: Double(now.hour ?? 14) + Double(now.minute ?? 0) / 60.0)
    }

    private var currentBPM: Double? {
        (isToday ? live.bpm : nil) ?? report.heartRate.last?.bpm ?? report.heart?.mean
    }

    var body: some View {
        ZStack {
            SkyView(hour: skyHour).ignoresSafeArea()
            BeastStage(
                bpm: currentBPM,
                maxHR: maxHR,
                scores: Dictionary(uniqueKeysWithValues: Beast.allCases.compactMap { b in b.score(in: report).map { (b, $0) } }),
                looks: looks,
                hour: skyHour,
                strain: report.scores.strain,
                celebrates: celebrate,
                isPlaying: !reduceMotion,
                treats: treats
            ) { beast in
                locked = beast
            }
            .ignoresSafeArea()

            VStack {
                HStack {
                    Spacer()
                    Button { dismiss() } label: { Image(systemName: "xmark").boxed() }
                        .buttonStyle(.plain)
                        .background(Theme.slab.opacity(0.92))
                        .accessibilityLabel("Đóng sân 3D")
                }
                .padding(.horizontal, 16).padding(.top, 12)
                Spacer()
                VStack(spacing: 12) {
                    HStack {
                        Text("BẦU TRỜI · \(Format.clock(hour: skyHour))")
                            .font(.system(.caption, weight: .bold).monospacedDigit())
                        Spacer()
                        if !reduceMotion { TreatButton { treats += 1 } }
                        Button {
                            celebrate = true
                            Task {
                                try? await Task.sleep(for: .milliseconds(900))
                                celebrate = false
                            }
                        } label: {
                            Label("Nhào lộn", systemImage: "sparkles").boxed()
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Cho cả bốn linh thú nhào lộn")
                    }
                    Slider(value: $skyHour, in: 0...23.95, step: 0.25)
                        .tint(Theme.amber)
                    Text(locked.map { b in b.name + (b.score(in: report).map { ": \(b.stat) \(Int($0.rounded()))" } ?? "") } ?? String(localized: "Kéo ngang để xoay, chụm để phóng to, chạm một linh thú để nó nhảy."))
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                }
                .padding(14)
                .background(Theme.slab.opacity(0.84))
                .doubleFrame()
                .padding(.horizontal, 16).padding(.bottom, 16)
            }
        }
        .foregroundStyle(Theme.ink)
        .environment(\.colorScheme, .dark)
    }
}
