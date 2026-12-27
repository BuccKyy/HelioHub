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
        StatCard(title: "Heart Telemetry", subtitle: "BPM", icon: "waveform.path.ecg", color: Theme.heart, isSlab: true) {
            if let heart = report.heart {
                let replay = HeartReplay(marks)
                if showsBeasts { stage(replay) }
                HStack(spacing: 14) {
                    pulse(replay)
                    Spacer(minLength: 0)
                    stat("Resting", report.daily.restingHR)
                    stat("Peak", heart.peak.bpm)
                }
                chart(replay, axis: heart.axis)
                // Chữ tiếng Anh dài hơn: hết chỗ thì nút phát lại chỉ còn biểu tượng, không cắt cụt chữ.
                ViewThatFits(in: .horizontal) {
                    controls(report) { replayButton }
                    controls(report) { replayButton.labelStyle(.iconOnly) }
                }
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
                    looks: looks, hour: hour, strain: report.scores.strain, celebrates: !model.newRecords.isEmpty, isPlaying: visible && !reduceMotion
                ) { touched = $0 }
                .background { SkyView(hour: hour) }
                .overlay {
                    TelemetryHUD(
                        bpm: now?.bpm,
                        maxHR: maxHR,
                        isReplay: replayStart != nil,
                        isLive: isToday && live.bpm != nil,
                        lockedBeast: touched,
                        lockedScore: touched.flatMap { $0.score(in: report) }
                    )
                }
            }
            .frame(height: 270)
            .padding(.horizontal, -12)
            .accessibilityElement()
            .accessibilityLabel("Tứ linh chạy quanh trái tim theo nhịp tim")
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
                            .font(.system(size: 48, weight: .semibold, design: .monospaced))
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

    private func controls(_ report: DayReport, @ViewBuilder replay: () -> some View) -> some View {
        HStack(spacing: 6) {
            ForEach(report.workouts) { zoomButton($0) }
            Spacer(minLength: 0)
            if showsBeasts {
                Button { opensFullStage = true } label: {
                    Image(systemName: "arrow.up.left.and.arrow.down.right").boxed()
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Mở sân 3D toàn màn hình")
            }
            if !reduceMotion { replay() }
            LabButton(signal: .heart)
        }
    }

    /// Vừa là chú thích cho dải màu trên biểu đồ, vừa là nút phóng to buổi tập đó.
    private func zoomButton(_ workout: WorkoutEntry) -> some View {
        let isOn = zoom?.id == workout.id
        return Button {
            replayStart = nil
            picked = nil
            setZoom(isOn ? nil : workout)
        } label: {
            Label(isOn ? String(localized: "Cả ngày") : workout.kind.label, systemImage: isOn ? "arrow.down.right.and.arrow.up.left" : workout.kind.icon)
                .boxed(isOn)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isOn ? "Xem cả ngày" : "Phóng to \(workout.kind.label)")
    }

    private var replayButton: some View {
        Button {
            picked = nil
            if replayStart == nil {
                replayStart = Date()
            } else {
                replayStart = nil
                setZoom(nil)
            }
        } label: {
            Label(replayStart == nil ? "Phát lại" : "Dừng", systemImage: replayStart == nil ? "play.fill" : "stop.fill")
                .boxed(replayStart != nil)
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.impact(weight: .light), trigger: replayStart)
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

/// Khung ngắm theo dõi thông số kiểu TouchDesigner Blob-Track trên sân 3D (khung góc, tọa độ nhịp tim & khóa mục tiêu linh thú).
private struct TelemetryHUD: View {
    let bpm: Double?
    let maxHR: Int
    let isReplay: Bool
    let isLive: Bool
    let lockedBeast: Beast?
    let lockedScore: Double?

    private var zoneLabel: String {
        guard let bpm else { return "Z0" }
        let pct = bpm / Double(maxHR)
        if let idx = Scoring.zones.firstIndex(where: { pct >= $0.pct }) {
            return "Z\(5 - idx)"
        }
        return "Z0"
    }

    private var telemetryLine: String {
        guard let bpm else { return "TRK // STANDBY" }
        let hz = String(format: "%.2f", bpm / 60.0)
        return String(format: "TRK // %03d BPM · %@ · %@ HZ", Int(bpm.rounded()), zoneLabel, hz)
    }

    private var statusTag: String {
        if let lockedBeast {
            let s = lockedScore.map { "\(Int($0.rounded()))/100" } ?? "--"
            return "[ LOCK: \(lockedBeast.name.uppercased()) · \(s) ]"
        }
        if isReplay { return "[ REPLAY · 3D ]" }
        if isLive { return "[ LIVE · BLE ]" }
        return "[ STAGE · 3D ]"
    }

    var body: some View {
        ZStack {
            // 4 góc khung ngắm [ ]
            Canvas { ctx, size in
                let pad: CGFloat = 10
                let arm: CGFloat = 10
                var path = Path()
                // Trên trái
                path.move(to: CGPoint(x: pad, y: pad + arm))
                path.addLine(to: CGPoint(x: pad, y: pad))
                path.addLine(to: CGPoint(x: pad + arm, y: pad))
                // Trên phải
                path.move(to: CGPoint(x: size.width - pad - arm, y: pad))
                path.addLine(to: CGPoint(x: size.width - pad, y: pad))
                path.addLine(to: CGPoint(x: size.width - pad, y: pad + arm))
                // Dưới trái
                path.move(to: CGPoint(x: pad, y: size.height - pad - arm))
                path.addLine(to: CGPoint(x: pad, y: size.height - pad))
                path.addLine(to: CGPoint(x: pad + arm, y: size.height - pad))
                // Dưới phải
                path.move(to: CGPoint(x: size.width - pad - arm, y: size.height - pad))
                path.addLine(to: CGPoint(x: size.width - pad, y: size.height - pad))
                path.addLine(to: CGPoint(x: size.width - pad, y: size.height - pad - arm))
                ctx.stroke(path, with: .color(Theme.ink.opacity(0.42)), style: StrokeStyle(lineWidth: 1))
            }
            VStack {
                HStack {
                    GlyphScrambleText(telemetryLine)
                        .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Theme.ink.opacity(0.82))
                        .padding(.horizontal, 6).padding(.vertical, 3)
                        .background(Theme.slab.opacity(0.68))
                    Spacer()
                }
                Spacer()
                HStack {
                    Spacer()
                    GlyphScrambleText(statusTag)
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(lockedBeast != nil ? Theme.amber : Theme.ink.opacity(0.75))
                        .padding(.horizontal, 6).padding(.vertical, 3)
                        .background(Theme.slab.opacity(0.72))
                        .overlay {
                            if lockedBeast != nil {
                                Rectangle().strokeBorder(Theme.amber.opacity(0.85), lineWidth: 0.8)
                            }
                        }
                }
            }
            .padding(14)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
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
                isPlaying: !reduceMotion
            ) { beast in
                locked = beast
            }
            .ignoresSafeArea()

            TelemetryHUD(
                bpm: currentBPM,
                maxHR: maxHR,
                isReplay: false,
                isLive: isToday && live.bpm != nil,
                lockedBeast: locked,
                lockedScore: locked.flatMap { $0.score(in: report) }
            )
            .padding(.top, 52)
            .padding(.bottom, 130)

            VStack {
                HStack {
                    Spacer()
                    Button { dismiss() } label: { Image(systemName: "xmark").boxed() }
                        .buttonStyle(.plain)
                        .background(Theme.slab.opacity(0.75))
                        .accessibilityLabel("Đóng sân 3D")
                }
                .padding(.horizontal, 16).padding(.top, 12)
                Spacer()
                VStack(spacing: 12) {
                    HStack {
                        Text("BẦU TRỜI · \(Format.clock(hour: skyHour))")
                            .font(.system(.caption, design: .monospaced, weight: .bold))
                        Spacer()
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
                    Text("Kéo ngang xoay 360° · Chụm 2 ngón phóng to · Chạm linh thú khóa mục tiêu")
                        .font(.system(.caption2, design: .monospaced))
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
