import Charts
import SwiftUI

/// Xem lại một buổi tập: sa bàn 3D ở trên, các con số ở dưới.
struct SessionView: View {
    let id: String
    @Environment(DashboardViewModel.self) private var model
    @Environment(\.looks) private var looks
    @Environment(\.showsBeasts) private var showsBeasts
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var player = SessionPlayer()
    @State private var showsStage = false
    @State private var court: WorkoutEntry?

    static func hour(_ date: Date) -> Double { date.timeIntervalSince(Calendar.current.startOfDay(for: date)) / 3600 }

    static func when(_ entry: WorkoutEntry) -> String {
        let calendar = Calendar.current
        let day = calendar.isDateInToday(entry.start) ? String(localized: "Hôm nay")
            : calendar.isDateInYesterday(entry.start) ? String(localized: "Hôm qua")
            : entry.start.formatted(.dateTime.weekday(.wide).day().month(.defaultDigits).locale(Language.locale))
        return "\(day), \(Format.clock(entry.start))"
    }

    private var session: TrainingSession? { model.sessions?.first { $0.id == id } }

    var body: some View {
        ScrollView {
            if let session {
                let day = Calendar.current.startOfDay(for: session.entry.start), report = model.reports.first { $0.day == day }
                let stats = SessionStats(session, maxHR: Double(model.maxHR), restingHR: report?.daily.restingHR)
                VStack(alignment: .leading, spacing: 28) {
                    stage(session, hasHeart: stats != nil)
                    VStack(alignment: .leading, spacing: 8) {
                        Text(Self.when(session.entry)).font(.subheadline).foregroundStyle(Theme.muted)
                        Text(stats?.story ?? String(localized: "Zepp không ghi nhịp tim cho buổi này, nên chỉ có thời gian và calo."))
                            .font(.system(.title3, design: .serif, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
                    }
                    figures(session.entry, stats)
                    if let stats {
                        zones(stats)
                        surges(stats, session.entry)
                        quarters(stats)
                        drop(stats)
                        peers(session, stats)
                    }
                    Block(title: String(localized: "Cảm giác của bạn"), note: String(localized: "Đồng hồ không đo được cơ mỏi tới đâu. Chấm ngay sau khi tập là chính xác nhất.")) {
                        MuscularRPERow(workoutID: session.id)
                    }
                    if showsBeasts, let report, CourtView(workout: session.entry, report: report, maxHR: model.maxHR) != nil {
                        Button { court = session.entry } label: { Label("Xem cả đàn chạy trên sân", systemImage: "play.fill").boxed() }.buttonStyle(.plain)
                            .fullScreenCover(item: $court) { CourtView(workout: $0, report: report, maxHR: model.maxHR) }
                    }
                }
                .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 32)
            } else {
                Text("Buổi tập này không còn trong Apple Health.").foregroundStyle(Theme.muted).padding(40)
            }
        }
        .scrollIndicators(.hidden)
        .background { Theme.background }
        .foregroundStyle(Theme.ink)
        .navigationTitle(session?.entry.kind.label ?? String(localized: "Buổi tập"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu("Đổi môn") {
                    ForEach(SportChoice.all, id: \.label) { choice in
                        Button(choice.kind.label, systemImage: choice.kind.icon) { Task { await model.setSport(choice.label, for: id) } }
                    }
                }
                .tint(Theme.ink)
            }
        }
        .onAppear { if reduceMotion { player.isPlaying = false } }
    }

    // MARK: Sa bàn

    private func stage(_ session: TrainingSession, hasHeart: Bool) -> some View {
        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                SkyView(hour: Self.hour(session.entry.start))
                Diorama(
                    session: session, maxHR: model.maxHR, looks: looks, showsBeasts: showsBeasts,
                    isActive: showsStage && court == nil, player: player)
                    .id(DioramaKey(session, model.maxHR, looks))
                    .accessibilityElement()
                    .accessibilityLabel("Sa bàn 3D của buổi \(session.entry.kind.label)")
                if hasHeart { Readout(session: session, maxHR: model.maxHR, player: player).padding(14) }
            }
            .frame(height: 400)
            .overlay(alignment: .bottomTrailing) { CameraChoice(player: player).padding(10) }
            .clipped()
            .onVisible($showsStage)
            if hasHeart { Scrubber(session: session, maxHR: model.maxHR, player: player).padding(12) }
        }
        .foregroundStyle(Theme.ink)
        .background(Theme.slab)
        .doubleFrame()
        .environment(\.colorScheme, .dark)
        .padding(.horizontal, -8)
    }

    // MARK: Các con số

    private func figures(_ entry: WorkoutEntry, _ stats: SessionStats?) -> some View {
        var items: [(label: String, value: String?, unit: String)] = [
            (String(localized: "Thời gian"), Format.hoursMinutes(entry.minutes), ""),
            (String(localized: "Trung bình"), Format.number(stats?.average ?? entry.avgHR), "bpm"),
            (String(localized: "Cao nhất"), Format.number(stats?.peak.bpm ?? entry.maxHR), "bpm"),
            (String(localized: "Calo"), Format.number(entry.activeCalories), "kcal"),
            (String(localized: "Tải tim"), Format.number(stats?.load), ""),
            (String(localized: "Dự trữ tim đã dùng"), stats?.reserve.map { "\(Int($0.rounded()))%" }, ""),
        ]
        if let km = entry.distanceKm, km > 0.05 {
            items.append((String(localized: "Quãng đường"), Format.number(km, digits: 2), "km"))
            let pace = entry.minutes / km
            items.append((String(localized: "Tốc độ"), String(format: "%d:%02d", Int(pace), Int(pace.truncatingRemainder(dividingBy: 1) * 60)), "/km"))
        }
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), alignment: .topLeading), count: 3), alignment: .leading, spacing: 18) {
            ForEach(items, id: \.label) { Figure(label: $0.label, value: $0.value, unit: $0.unit) }
        }
    }

    private static let zoneNames = [String(localized: "Rất nhẹ"), String(localized: "Nhẹ"), String(localized: "Vừa"), String(localized: "Nặng"), String(localized: "Tối đa")]

    /// Tải tim là phút nhân trọng số vùng, phần mà buổi này cộng vào Strain của ngày.
    private func zones(_ stats: SessionStats) -> some View {
        let most = max(1, stats.zoneMinutes.max() ?? 1)
        return Block(title: String(localized: "Thời gian ở từng vùng"), note: String(localized: "Tính theo nhịp tối đa \(model.maxHR) bpm. Tải tim cộng số phút ở mỗi vùng, vùng càng cao tính càng nặng.")) {
            VStack(spacing: 10) {
                ForEach((0..<5).reversed(), id: \.self) { i in
                    let limit = Scoring.zones[4 - i].pct, minutes = stats.zoneMinutes[i]
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("V\(i + 1) \(Self.zoneNames[i])").font(.subheadline)
                            Text("từ \(Int((limit * Double(model.maxHR)).rounded(.up))) bpm").font(.caption).foregroundStyle(Theme.muted)
                        }
                        .frame(width: 92, alignment: .leading)
                        GeometryReader { geo in
                            Rectangle().fill(Motion.zoneColor(limit * Double(model.maxHR) + 0.5, maxHR: model.maxHR))
                                .frame(width: max(minutes > 0 ? 2 : 0, geo.size.width * minutes / most))
                        }
                        .frame(height: 18)
                        Text(minutes > 0 && minutes < 1 ? "<1 phút" : "\(Int(minutes.rounded())) phút").font(.subheadline.weight(.semibold)).frame(width: 66, alignment: .trailing)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .monospacedDigit()
        }
    }

    private func surges(_ stats: SessionStats, _ entry: WorkoutEntry) -> some View {
        Block(title: String(localized: "Những lần bứt lên"), note: String(localized: "Một lần bứt bắt đầu khi tim qua 80% nhịp tối đa và kết thúc khi xuống dưới 75%.")) {
            if stats.surges.isEmpty {
                Text("Buổi này tim chưa lên tới 80%.").font(.subheadline).foregroundStyle(Theme.muted)
            } else {
                HStack(alignment: .top, spacing: 12) {
                    Figure(label: String(localized: "Số lần"), value: "\(stats.surges.count)")
                    Figure(label: String(localized: "Dài nhất"), value: stats.longestSurge.map { String(format: "%d:%02d", Int($0.minutes), Int(($0.minutes * 60).rounded()) % 60) }, unit: String(localized: "phút"))
                    Figure(label: String(localized: "Tổng cộng"), value: Format.duration(stats.surges.reduce(0) { $0 + $1.minutes }))
                }
                Chart(Array(stats.surges.enumerated()), id: \.offset) { _, s in
                    RectangleMark(
                        xStart: .value("Từ", s.start.timeIntervalSince(entry.start) / 60),
                        xEnd: .value("Đến", max(s.end.timeIntervalSince(entry.start) / 60, s.start.timeIntervalSince(entry.start) / 60 + entry.minutes / 200)),
                        yStart: .value("Ngưỡng", SessionStats.hard * Double(model.maxHR)), yEnd: .value("Đỉnh", s.peak + 1))
                        .foregroundStyle(Theme.heart)
                }
                .chartXScale(domain: 0...entry.minutes)
                .chartYScale(domain: (SessionStats.hard * Double(model.maxHR))...max(Double(model.maxHR), stats.peak.bpm + 2))
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 5)) { value in
                        AxisGridLine().foregroundStyle(Theme.ink.opacity(0.08))
                        AxisValueLabel { AxisText(text: String(localized: "\(value.as(Int.self) ?? 0)p")) }
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { value in
                        AxisGridLine().foregroundStyle(Theme.ink.opacity(0.08))
                        AxisValueLabel { AxisText(text: "\(value.as(Int.self) ?? 0)") }
                    }
                }
                .frame(height: 120)
                .accessibilityLabel("Các lần bứt theo phút, cột càng cao thì đỉnh càng cao")
                .chartOverlay { proxy in
                    GeometryReader { geo in
                        // Chạm vào một lần bứt thì sa bàn nhảy tới đúng lúc đó.
                        Rectangle().fill(.clear).contentShape(.rect).onTapGesture { at in
                            guard let plot = proxy.plotFrame, let minute: Double = proxy.value(atX: at.x - geo[plot].minX) else { return }
                            player.seek(minute / entry.minutes)
                        }
                    }
                }
            }
        }
    }

    private func quarters(_ stats: SessionStats) -> some View {
        let known = stats.quarters.compactMap { $0 }, low = (known.min() ?? 0) - 12, high = known.max() ?? 1
        return Block(title: String(localized: "Bốn chặng"), note: pacing(stats.quarters)) {
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(0..<4, id: \.self) { q in
                    VStack(spacing: 6) {
                        if let bpm = stats.quarters[q] {
                            Text("\(Int(bpm.rounded()))").font(.headline)
                            Rectangle().fill(Motion.zoneColor(bpm, maxHR: model.maxHR)).frame(height: 14 + 70 * (bpm - low) / max(1, high - low))
                        } else {
                            Text("Chưa có").font(.footnote).foregroundStyle(Theme.muted)
                            Rectangle().fill(Theme.line).frame(height: 2)
                        }
                        Text("Chặng \(q + 1)").font(.caption).foregroundStyle(Theme.muted)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .combine)
                }
            }
            .monospacedDigit()
        }
    }

    private func pacing(_ quarters: [Double?]) -> String {
        guard let first = quarters[0], let last = quarters[3] else { return String(localized: "Nhịp tim trung bình của từng phần tư buổi tập.") }
        let gap = Int((last - first).rounded())
        return abs(gap) < 4 ? String(localized: "Bạn giữ nhịp đều từ đầu tới cuối.") : gap > 0 ? String(localized: "Chặng cuối cao hơn chặng đầu \(gap) bpm.") : String(localized: "Chặng cuối thấp hơn chặng đầu \(-gap) bpm.")
    }

    private func drop(_ stats: SessionStats) -> some View {
        Block(title: String(localized: "Tim hạ sau khi dừng"), note: String(localized: "Hạ càng nhanh thì thường là thể lực càng tốt. Bấm kết thúc trong Zepp ngay lúc ngừng tập thì số mới đúng.")) {
            HStack(alignment: .top, spacing: 12) {
                Figure(label: String(localized: "Sau 1 phút"), value: Format.number(stats.drop.one), unit: "bpm")
                Figure(label: String(localized: "Sau 2 phút"), value: Format.number(stats.drop.two), unit: "bpm")
            }
        }
    }

    @ViewBuilder private func peers(_ session: TrainingSession, _ stats: SessionStats) -> some View {
        let others = (model.sessions ?? []).filter { $0.id != session.id && $0.entry.kind == session.entry.kind }
            .compactMap { s in SessionStats(s, maxHR: Double(model.maxHR)).map { (s.entry, $0) } }
        if others.count >= 2 {
            let mean = { (value: ((WorkoutEntry, SessionStats)) -> Double) in others.reduce(0) { $0 + value($1) } / Double(others.count) }
            Block(title: String(localized: "So với các buổi \(session.entry.kind.label) khác"), note: String(localized: "Trung bình \(others.count) buổi trong 90 ngày.")) {
                VStack(spacing: 12) {
                    versus(String(localized: "Thời gian"), session.entry.minutes, mean { $0.0.minutes }, String(localized: "phút"))
                    versus(String(localized: "Nhịp trung bình"), stats.average, mean { $0.1.average }, "bpm")
                    versus(String(localized: "Tim trên 80%"), stats.hardMinutes, mean { $0.1.hardMinutes }, String(localized: "phút"))
                    versus(String(localized: "Tải tim"), stats.load, mean { $0.1.load }, "")
                }
            }
        }
    }

    private func versus(_ label: String, _ now: Double, _ usual: Double, _ unit: String) -> some View {
        let gap = Int((now - usual).rounded())
        return HStack(alignment: .firstTextBaseline) {
            Text(label).foregroundStyle(Theme.muted)
            Spacer(minLength: 8)
            Text("\(Int(now.rounded())) \(unit)").fontWeight(.semibold)
            Text(gap == 0 ? "như thường lệ" : gap > 0 ? "hơn \(gap)" : "kém \(-gap)").font(.footnote).foregroundStyle(Theme.muted).frame(width: 92, alignment: .trailing)
        }
        .font(.subheadline).monospacedDigit()
        .accessibilityElement(children: .combine)
    }
}

/// Phút, nhịp tim và vùng tại chỗ đang chiếu. Tách riêng để chỉ phần này vẽ lại khi buổi tập chạy.
private struct Readout: View {
    let session: TrainingSession
    let maxHR: Int
    let player: SessionPlayer
    private let samples: [HeartRatePoint]

    init(session: TrainingSession, maxHR: Int, player: SessionPlayer) {
        (self.session, self.maxHR, self.player) = (session, maxHR, player)
        samples = session.during
    }

    var body: some View {
        let minutes = player.progress * session.entry.minutes
        let bpm = CourtView.bpm(in: samples, at: session.entry.start.addingTimeInterval(minutes * 60)), zone = CourtView.zone(bpm, maxHR: maxHR)
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("\(Int(bpm.rounded()))").font(.system(size: 44, weight: .bold)).foregroundStyle(Motion.zoneColor(bpm, maxHR: maxHR))
                    Text("bpm").font(.subheadline)
                }
                Text(zone == 0 ? "Dưới vùng 1" : "Vùng \(zone)").font(.subheadline.weight(.semibold))
            }
            Spacer()
            Text("Phút \(Int(minutes)) / \(Int(session.entry.minutes.rounded()))").font(.subheadline.weight(.semibold))
        }
        .monospacedDigit()
        .shadow(color: .black.opacity(0.7), radius: 3)
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
    }
}

/// Chọn góc quay; bấm lại vào góc đang chọn thì trả về tự động.
private struct CameraChoice: View {
    let player: SessionPlayer

    var body: some View {
        HStack(spacing: -1) {
            option(String(localized: "Toàn cảnh"), false)
            option(String(localized: "Cận cảnh"), true)
        }
        .buttonStyle(.plain)
    }

    private func option(_ label: String, _ value: Bool) -> some View {
        let isOn = player.isClose == value
        return Button { player.isClose = isOn ? nil : value } label: { Text(label).boxed(isOn).background(isOn ? .clear : Theme.slab.opacity(0.7)) }
            .accessibilityAddTraits(isOn ? .isSelected : [])
            .accessibilityHint(isOn ? "Bấm lại để máy quay tự đổi góc" : "")
    }
}

/// Nút chiếu và dải nhịp tim cả buổi; kéo để tua.
private struct Scrubber: View {
    let session: TrainingSession
    let maxHR: Int
    let player: SessionPlayer

    var body: some View {
        HStack(spacing: 10) {
            Button { player.isPlaying.toggle() } label: { Image(systemName: player.isPlaying ? "pause.fill" : "play.fill").boxed(player.isPlaying) }
                .accessibilityLabel(player.isPlaying ? "Dừng" : "Chiếu")
            GeometryReader { geo in
                HeartStrip(session: session, maxHR: maxHR).equatable()  // không vẽ lại theo từng bước chiếu
                    .overlay(alignment: .leading) { Playhead(player: player, width: geo.size.width) }
                    .contentShape(.rect)
                    // Phải nhích ngang một đoạn mới tính là kéo, để vuốt dọc từ đây vẫn cuộn được trang.
                    .onTapGesture { player.seek($0.x / geo.size.width) }
                    .gesture(DragGesture(minimumDistance: 14).onChanged { player.seek($0.location.x / geo.size.width) })
            }
            .frame(height: 44)
            .accessibilityElement()
            .accessibilityLabel("Vị trí trong buổi tập")
            .accessibilityValue("Phút \(Int(player.progress * session.entry.minutes))")
            .accessibilityAdjustableAction { player.seek(player.progress + ($0 == .increment ? 0.05 : -0.05)) }
            Button {
                player.isPlaying = false
                if let peak = session.during.max(by: { $0.bpm < $1.bpm }) {
                    player.seek(peak.date.timeIntervalSince(session.entry.start) / 60 / session.entry.minutes)
                }
            } label: { Text("Đỉnh").boxed() }
                .accessibilityLabel("Nhảy tới nhịp tim cao nhất")
        }
        .buttonStyle(.plain)
    }
}

private struct HeartStrip: View, Equatable {
    let session: TrainingSession
    let maxHR: Int

    nonisolated static func == (a: Self, b: Self) -> Bool {
        a.session.id == b.session.id && a.session.heartRate.count == b.session.heartRate.count && a.maxHR == b.maxHR
    }

    var body: some View {
        Canvas { context, size in
            let ring = HeartRing(session, count: max(1, Int(size.width / 4)))
            for (i, bpm) in ring.bars.enumerated() {
                let h = max(2, (bpm.map { HeartRing.height($0, maxHR: Double(maxHR)) } ?? 0) * size.height)
                context.fill(
                    Path(CGRect(x: Double(i) * 4, y: size.height - h, width: 3, height: h)),
                    with: .color(bpm.map { Motion.zoneColor($0, maxHR: maxHR) } ?? Theme.line))
            }
        }
    }
}

private struct Playhead: View {
    let player: SessionPlayer
    let width: Double

    var body: some View { Rectangle().fill(Theme.ink).frame(width: 2).offset(x: min(width - 2, player.progress * width)) }
}
