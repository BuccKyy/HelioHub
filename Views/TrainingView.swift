import Charts
import SwiftUI

/// Tab Tập: buổi gần nhất trên sa bàn, tuần này nặng nhẹ ra sao, và mọi buổi Zepp đã ghi trong 90 ngày.
struct TrainingView: View {
    var embedded = false
    @Environment(DashboardViewModel.self) private var model
    @Environment(\.looks) private var looks
    @Environment(\.showsBeasts) private var showsBeasts
    @State private var path: [String] = []
    @State private var showsStage = false
    @State private var isLive = false
    @State private var showsAll = false
    private static let firstFew = 10
    @State private var player = SessionPlayer()

    var body: some View {
        Group {
            if embedded {
                scrollContent
                    .navigationTitle("Tập")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar(.visible, for: .navigationBar)
                    .toolbarBackground(.hidden, for: .navigationBar)
                    .navigationDestination(for: String.self) { SessionView(id: $0) }
            } else {
                NavigationStack(path: $path) {
                    scrollContent
                        .coversStatusBar()
                        .toolbar(.hidden, for: .navigationBar)
                        .navigationDestination(for: String.self) { SessionView(id: $0) }
                }
            }
        }
        .task(id: model.refreshed) { await model.loadSessions() }
        .onChange(of: model.sessions?.first?.id, initial: true) { openRequested() }
        .onChange(of: model.openedSession) { openRequested() }
        .fullScreenCover(isPresented: $isLive) { LiveSessionView(maxHR: model.maxHR) }
    }

    private var scrollContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                if embedded {
                    DayStrip()
                } else {
                    TopicHeader(title: String(localized: "Tập"))
                }
                if let report = model.report {
                    Statement(
                        head: report.workouts.isEmpty ? String(localized: "Chưa có buổi tập.") : String(localized: "\(report.workouts.count) buổi tập") + ".",
                        rest: model.isToday ? model.plan?.strain.map { String(localized: "Hôm nay nên vận động tới mức \(Int($0.lowerBound))–\(Int($0.upperBound)).") } ?? "" : "")
                    NavigationLink { ScoreDetailView(beast: .dragon) } label: { StrainCard(report: report) }
                        .buttonStyle(.plain)
                        .accessibilityHint("Mở cách tính Vận động")
                    NavigationLink { ScoreDetailView(beast: .qilin) } label: { EnergyCard(report: report, isToday: model.isToday) }
                        .buttonStyle(.plain)
                        .accessibilityHint("Mở cách tính Năng lượng")
                }
                if let sessions = model.sessions {
                    if let latest = sessions.first {
                        hero(latest)
                        WeekLoad(sessions: sessions, today: model.today, maxHR: model.maxHR)
                    } else {
                        empty
                    }
                } else {
                    ProgressView("Đang đọc các buổi tập").tint(Theme.ink).frame(maxWidth: .infinity).padding(.top, 120)
                }
                live
                TopicTrends(topic: .training)
                if let sessions = model.sessions, !sessions.isEmpty { list(sessions) }
            }
            .padding(.horizontal, 16).padding(.vertical, 16)
        }
        .scrollIndicators(.hidden)
        .refreshable { await model.refresh() }
        .background { Theme.background }
    }

    /// Mở buổi vừa được báo trên Home, khi danh sách đã có nó.
    private func openRequested() {
        guard let id = model.openedSession, model.sessions?.contains(where: { $0.id == id }) == true else { return }
        path = [id]
        model.openedSession = nil
    }

    private func hero(_ session: TrainingSession) -> some View {
        NavigationLink(value: session.id) {
            VStack(alignment: .leading, spacing: 0) {
                ZStack {
                    SkyView(hour: SessionView.hour(session.entry.start))
                    Diorama(
                        session: session, maxHR: model.maxHR, looks: looks, showsBeasts: showsBeasts,
                        isActive: showsStage && path.isEmpty && !isLive, isCompact: true, player: player)
                        .id(DioramaKey(session, model.maxHR, looks))
                        .allowsHitTesting(false)
                }
                .frame(height: 290)
                .clipped()
                .onVisible($showsStage)
                VStack(alignment: .leading, spacing: 6) {
                    Text(session.entry.kind.label).font(.heading(.title, weight: .bold))
                    Text(SessionView.when(session.entry)).font(.subheadline).foregroundStyle(Theme.muted)
                    if let stats = SessionStats(session, maxHR: Double(model.maxHR)) {
                        Text(stats.story).font(.subheadline).fixedSize(horizontal: false, vertical: true).padding(.top, 4)
                    }
                }
                .multilineTextAlignment(.leading)
                .padding(16)
            }
            .foregroundStyle(Theme.ink)
            .background(Theme.slab)
            .doubleFrame()
            .environment(\.colorScheme, .dark)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Mở buổi tập")
    }

    private func list(_ sessions: [TrainingSession]) -> some View {
        Block(title: String(localized: "Mọi buổi tập"), note: String(localized: "\(sessions.count) buổi trong 90 ngày. Mỗi vòng là nhịp tim cả buổi, bắt đầu từ đỉnh và đi theo chiều kim đồng hồ.")) {
            LazyVStack(spacing: 0) {
                ForEach(showsAll ? sessions : Array(sessions.prefix(Self.firstFew))) { s in
                    NavigationLink(value: s.id) { SessionRow(session: s, maxHR: model.maxHR) }.buttonStyle(.plain)
                }
            }
            if !showsAll, sessions.count > Self.firstFew {
                Button { showsAll = true } label: { Text("Xem thêm \(sessions.count - Self.firstFew) buổi").frame(maxWidth: .infinity).boxed() }.buttonStyle(.plain)
            }
        }
    }

    private var live: some View {
        Block(title: String(localized: "Đang tập?"), note: String(localized: "Bật bài tập trong Zepp như thường lệ, rồi mở màn hình này để xem nhịp tim ngay lúc tập.")) {
            Button { isLive = true } label: { Label("Nhịp tim trực tiếp", systemImage: "waveform.path.ecg").boxed() }.buttonStyle(.plain)
        }
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: 16) {
            HandSketch(kind: .courtBall, size: 88)
            Statement(head: String(localized: "Chưa có buổi tập nào."), rest: String(localized: "Tập xong một buổi trong Zepp là nó hiện ở đây."))
            VStack(alignment: .leading, spacing: 10) {
                ForEach(Array([
                    String(localized: "Trong Zepp, mở mục tập, chọn môn rồi bấm bắt đầu."),
                    String(localized: "Tập xong thì kết thúc bài trong Zepp và chờ đồng bộ."),
                    String(localized: "Mở lại Helio Hub. Nếu vẫn trống, vào Sức khỏe, chọn Chia sẻ, Ứng dụng, Zepp và bật Bài tập cùng Nhịp tim."),
                ].enumerated()), id: \.offset) { i, text in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text("\(i + 1)").monospacedDigit().fontWeight(.bold)
                        Text(text).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .font(.subheadline)
        }
        .padding(.top, 24)
    }
}

/// Sa bàn phải dựng lại khi nhịp tim, môn, nhịp tối đa hoặc dạng linh thú đổi.
struct DioramaKey: Hashable {
    let id: String, count: Int, kind: String, maxHR: Int, forms: [Int]
    init(_ s: TrainingSession, _ maxHR: Int, _ looks: [Beast: Look]) {
        (id, count, kind, self.maxHR) = (s.id, s.heartRate.count, s.entry.kind.label, maxHR)
        forms = Beast.allCases.map { looks[$0]?.form ?? 0 }
    }
}

private struct SessionRow: View {
    let session: TrainingSession
    let maxHR: Int

    var body: some View {
        let stats = SessionStats(session, maxHR: Double(maxHR))
        HStack(spacing: 14) {
            RingGlyph(session: session, maxHR: maxHR).frame(width: 62, height: 62)
            VStack(alignment: .leading, spacing: 3) {
                Text(session.entry.kind.label).font(.headline)
                Text(SessionView.when(session.entry)).font(.footnote).foregroundStyle(Theme.muted)
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 3) {
                Text(Format.duration(session.entry.minutes)).font(.subheadline.weight(.semibold))
                Text(stats.map { "Đỉnh \(Int($0.peak.bpm.rounded())) bpm" } ?? "Không có nhịp tim").font(.footnote).foregroundStyle(Theme.muted)
            }
        }
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .padding(.vertical, 10)
        .foregroundStyle(Theme.ink)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 1) }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

/// Sa bàn nhìn từ trên xuống: mỗi tia là một đoạn của buổi tập.
struct RingGlyph: View {
    let session: TrainingSession
    let maxHR: Int

    var body: some View {
        let ring = HeartRing(session, count: 48)
        Canvas { context, size in
            let middle = CGPoint(x: size.width / 2, y: size.height / 2), outer = min(size.width, size.height) / 2, inner = outer * 0.42
            for (i, bpm) in ring.bars.enumerated() {
                let a = (Double(i) + 1.5) / 50 * 2 * .pi - .pi / 2
                let end = inner + (outer - inner) * (bpm.map { HeartRing.height($0, maxHR: Double(maxHR)) } ?? 0.03)
                var path = Path()
                path.move(to: CGPoint(x: middle.x + cos(a) * inner, y: middle.y + sin(a) * inner))
                path.addLine(to: CGPoint(x: middle.x + cos(a) * end, y: middle.y + sin(a) * end))
                context.stroke(path, with: .color(bpm.map { Motion.zoneColor($0, maxHR: maxHR) } ?? Theme.line), lineWidth: 2.4)
            }
        }
        .overlay { Image(systemName: session.entry.kind.icon).font(.caption2).foregroundStyle(Theme.ink) }
        .accessibilityHidden(true)
    }
}

/// Bảy ngày gần nhất so với bảy ngày trước đó.
private struct WeekLoad: View {
    let sessions: [TrainingSession]
    let today: Date
    let maxHR: Int

    private struct Piece: Identifiable {
        let day: Date, band: Int, minutes: Double
        var id: String { "\(day.timeIntervalSince1970)-\(band)" }
    }
    private static let bands = [String(localized: "Dưới 60%"), String(localized: "60 đến 80%"), String(localized: "Trên 80%")]
    private static var colors: [Color] { [Theme.energy, Theme.amber, Theme.heart] }

    private func inWeek(_ back: Int) -> [(session: TrainingSession, stats: SessionStats?)] {
        let calendar = Calendar.current
        let from = calendar.date(byAdding: .day, value: -6 - 7 * back, to: today)!, to = calendar.date(byAdding: .day, value: 7, to: from)!
        return sessions.filter { $0.entry.start >= from && $0.entry.start < to }.map { ($0, SessionStats($0, maxHR: Double(maxHR))) }
    }

    var body: some View {
        let week = inWeek(0), before = inWeek(1)
        let minutes = week.reduce(0) { $0 + $1.session.entry.minutes }, old = before.reduce(0) { $0 + $1.session.entry.minutes }
        let hard = week.reduce(0) { $0 + ($1.stats?.hardMinutes ?? 0) }
        let days = (0..<7).map { Calendar.current.date(byAdding: .day, value: $0 - 6, to: today)! }
        let pieces = week.flatMap { item -> [Piece] in
            guard let s = item.stats else { return [] }
            let day = Calendar.current.startOfDay(for: item.session.entry.start)
            return [s.belowZones + s.zoneMinutes[0], s.zoneMinutes[1] + s.zoneMinutes[2], s.hardMinutes].enumerated().map { Piece(day: day, band: $0.offset, minutes: $0.element) }
        }
        Block(title: String(localized: "7 ngày qua"), note: compare(minutes, old, hasOlder: !before.isEmpty)) {
            HStack(alignment: .top, spacing: 12) {
                Figure(label: String(localized: "Số buổi"), value: "\(week.count)")
                Figure(label: String(localized: "Thời gian"), value: Format.hoursMinutes(minutes))
                Figure(label: String(localized: "Tim trên 80%"), value: "\(Int(hard.rounded()))", unit: String(localized: "phút"))
            }
            if !pieces.isEmpty {
                Chart(Dictionary(grouping: pieces, by: \.id).values.map { Piece(day: $0[0].day, band: $0[0].band, minutes: $0.reduce(0) { $0 + $1.minutes }) }
                    .sorted { ($0.day, $0.band) < ($1.day, $1.band) }) { p in
                    BarMark(x: .value("Ngày", p.day, unit: .day), y: .value("Phút", p.minutes), width: .ratio(0.5))
                        .foregroundStyle(Self.colors[p.band]).cornerRadius(0)
                }
                .chartXScale(domain: days[0]...Calendar.current.date(byAdding: .day, value: 1, to: today)!)
                .chartXAxis {
                    AxisMarks(values: days) { value in
                        AxisValueLabel(centered: true) {
                            Text((value.as(Date.self) ?? .now).formatted(.dateTime.day())).foregroundStyle(Theme.muted)
                        }
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { value in
                        AxisGridLine().foregroundStyle(Theme.ink.opacity(0.08))
                        AxisValueLabel { AxisText(text: String(localized: "\(value.as(Int.self) ?? 0)p")) }
                    }
                }
                .frame(height: 140)
                .accessibilityLabel("Phút tập mỗi ngày theo mức nhịp tim")
                HStack(spacing: 14) { ForEach(0..<3) { LegendDot(color: Self.colors[$0], text: Self.bands[$0]) } }
            }
        }
    }

    private func compare(_ now: Double, _ old: Double, hasOlder: Bool) -> String {
        guard hasOlder else { return String(localized: "Tuần trước chưa có buổi nào để so.") }
        let gap = now - old
        return abs(gap) < 5 ? String(localized: "Thời gian tập ngang tuần trước.") : gap > 0 ? String(localized: "Tập nhiều hơn tuần trước \(Format.duration(gap)).") : String(localized: "Tập ít hơn tuần trước \(Format.duration(-gap)).")
    }
}
