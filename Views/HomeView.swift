import SwiftUI

struct HomeView: View {
    var onOpen: (Tab) -> Void = { _ in }
    @Environment(DashboardViewModel.self) private var model
    @Environment(\.showsBeasts) private var showsBeasts
    @Environment(\.openURL) private var openURL
    @AppStorage("wearableDevice") private var wearableDevice = WearableDevice.helioStrap
    @AppStorage(Onboarding.key) private var needsOnboarding = false
    @State private var isSharing = false
    @State private var isBreathing = false
    @State private var court: WorkoutEntry?

    var body: some View {
        NavigationStack {
            content.toolbar(.hidden, for: .navigationBar)
        }
    }

    private var content: some View {
        ScrollView {
            VStack(spacing: 16) {
                Group {
                    if Season.isOn { ChristmasScene() } else { CherryGarden() }
                }
                .padding(.horizontal, -16).padding(.bottom, -6)
                PlayerHeader(report: model.report, level: model.level, isMock: model.source == .mock, isToday: model.isToday, maxHR: model.maxHR)
                DayStrip()
                if Reminders.isExpiringSoon(expiry: Reminders.expiry), let expiry = Reminders.expiry {
                    Notice(
                        icon: "clock.badge.exclamationmark",
                        text: String(localized: "Bản cài miễn phí sắp hết hạn lúc \(Format.clock(expiry)) ngày \(expiry.formatted(.dateTime.day().month(.defaultDigits).locale(Language.locale))). Cắm cáp vào Mac và cài đè trước mốc này để giữ dữ liệu.")
                    )
                }
                if let message = model.errorMessage {
                    Notice(
                        icon: "lock.fill",
                        text: message,
                        actions: [
                            NoticeAction(title: String(localized: "Mở Cài đặt")) {
                                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                            },
                            NoticeAction(title: String(localized: "Thử lại")) {
                                Task { await model.refresh() }
                            },
                        ]
                    )
                } else if model.source == .live && model.hasNoData {
                    Notice(
                        icon: "heart.text.square.fill",
                        text: wearableDevice.syncHint,
                        actions: [
                            NoticeAction(title: String(localized: "Dùng dữ liệu mẫu")) { model.source = .mock },
                            NoticeAction(title: String(localized: "Xem lại hướng dẫn")) { needsOnboarding = true },
                        ]
                    )
                }
                if let report = model.report {
                    cards(report)
                } else if model.isLoading {
                    ProgressView("Đang tải chỉ số").tint(Theme.ink).padding(.top, 80)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .coversStatusBar()
        .refreshable { await model.refresh() }
        .overlay(alignment: .bottom) { ZStack(alignment: .bottom) { NewWorkoutToast(onOpen: { onOpen(.training) }); RecordToast() }.padding(.bottom, 14) }
        .background { Theme.background }
    }

    private func actions(_ report: DayReport) -> some View {
        HStack(spacing: 8) {
            Button { isSharing = true } label: { action(String(localized: "Chia sẻ"), "square.and.arrow.up") }
            NavigationLink { RecordsView() } label: { action(String(localized: "Kỷ lục"), "trophy") }
            Button { isBreathing = true } label: { action(String(localized: "Thở"), "square") }
            // Buổi mới nhất có đủ nhịp tim để chiếu.
            if showsBeasts, let last = report.workouts.last(where: { CourtView(workout: $0, report: report, maxHR: model.maxHR) != nil }) {
                Button { court = last } label: { action("3D", "play.fill") }
            }
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $isSharing) { ShareSheet(report: report) }
        .fullScreenCover(isPresented: $isBreathing) { BoxBreathingView() }
        .fullScreenCover(item: $court) { CourtView(workout: $0, report: report, maxHR: model.maxHR) }
    }

    private func action(_ text: String, _ icon: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
            Text(text)
        }
        .font(.footnote.weight(.semibold))
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, minHeight: 44)
        .foregroundStyle(Theme.ink)
        .overlay { Rectangle().strokeBorder(Theme.ink) }
        .contentShape(.rect)
    }

    @ViewBuilder
    private func cards(_ report: DayReport) -> some View {
        Group {
            let text = report.statement(isToday: model.isToday), note = model.isToday ? model.morningNote : nil
            NavigationLink { ScoreDetailView(beast: .phoenix) } label: {
                Statement(head: note?.why ?? text.head, rest: note != nil ? "" : report.scores.recovery == nil ? text.rest : PlayerStats.status(recovery: report.scores.recovery) + ".")
                    .multilineTextAlignment(.leading)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Mở cách tính Hồi phục")
            if let note { MorningCard(note: note) }
            HStack(alignment: .top, spacing: 10) {
                TopicTile(title: String(localized: "Ngủ"), icon: "moon.stars.fill", color: Theme.sleep, value: report.sleep.map { Format.hoursMinutes($0.asleepMinutes) }, unit: String(localized: "giờ"), word: report.sleepVerdict ?? String(localized: "Chưa có đêm này")) { onOpen(.sleep) }
                TopicTile(title: String(localized: "Tim"), icon: "heart.fill", color: Theme.heart, value: Format.number(report.daily.restingHR), unit: "bpm", word: report.restingVerdict) { onOpen(.heart) }
                TopicTile(title: String(localized: "Tập"), icon: "figure.run", color: Theme.strain, value: Format.number(report.scores.strain), unit: "/100", word: report.workouts.isEmpty ? String(localized: "Chưa có buổi tập") : String(localized: "\(report.workouts.count) buổi tập")) { onOpen(.training) }
            }
            .fixedSize(horizontal: false, vertical: true)
            if model.isToday {
                if let plan = model.plan { TodayPlanRow(plan: plan, strain: report.scores.strain) }
                QuickLog(onOpenJournal: { onOpen(.journal) })
                if let insight = model.topJournalInsight, let diff = insight.effect.difference {
                    JournalInsightRow(label: insight.label, outcome: insight.outcome, difference: diff, withCount: insight.effect.with.count, withoutCount: insight.effect.without.count) { onOpen(.journal) }
                }
            }
            actions(report)
            if let warmup = warmupProgress {
                warmupBanner(warmup)
            }
            if showsBeasts {
                NavigationLink { EvolutionView() } label: { EvolutionCard() }
                    .buttonStyle(.plain)
                    .accessibilityHint("Mở trang tiến hóa")
            }
        }
        .animation(Motion.buff, value: report.id)
    }

    /// Thanh tiến độ gom gọn trạng thái "đang gom dữ liệu" trong 14 đêm đầu đeo vòng.
    private var warmupProgress: (nights: Int, recoveryNeed: Int, sriNeed: Int, bodyNeed: Int)? {
        let nights = model.trend(.asleep, last: 28).count
        guard nights < BodySignals.minNights else { return nil }
        return (nights, Scoring.minBaselineDays, SleepRegularity.minPairs + 1, BodySignals.minNights)
    }

    private func warmupBanner(_ w: (nights: Int, recoveryNeed: Int, sriNeed: Int, bodyNeed: Int)) -> some View {
        let ink = Color(hex: 0x181613)
        return TapedNote(tone: .butter, tilt: -0.7) {
            HStack(alignment: .center, spacing: 12) {
                HandSketch(kind: .strapHeart, size: 44, tint: ink)
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Đang học mức nền của bạn").font(.caption.weight(.bold))
                        Spacer()
                        Text("\(w.nights)/\(w.bodyNeed) đêm").font(.system(.caption, weight: .bold).monospacedDigit())
                    }
                    GeometryReader { geo in
                        Rectangle().fill(ink.opacity(0.16))
                        Rectangle().fill(ink).frame(width: geo.size.width * min(1, Double(w.nights) / Double(w.bodyNeed)))
                    }
                    .frame(height: 5)
                    HStack(spacing: 8) {
                        Text("Hồi phục \(min(w.nights, w.recoveryNeed))/\(w.recoveryNeed)")
                        Text("·").opacity(0.55)
                        Text("SRI \(min(w.nights, w.sriNeed))/\(w.sriNeed)")
                        Text("·").opacity(0.55)
                        Text("Nền \(w.nights)/\(w.bodyNeed)")
                    }
                    .font(.caption2.monospacedDigit()).opacity(0.8)
                }
            }
        }
    }
}

/// +EXP khi lần đồng bộ này có buổi tập mới.
private struct NewWorkoutToast: View {
    let onOpen: () -> Void
    @Environment(DashboardViewModel.self) private var model

    var body: some View {
        ZStack {
            if let workout = model.newWorkout {
                Button {
                    model.openedSession = workout.id
                    model.dismissNewWorkout()
                    onOpen()
                } label: {
                HStack(spacing: 12) {
                    Image(systemName: workout.kind.icon).font(.heading(.title3)).foregroundStyle(Theme.amber)
                        .symbolEffect(.bounce, value: workout.id)
                    Text(workout.kind.label).fontWeight(.semibold)
                    Text("+\(workout.exp) EXP")
                        .font(.heading(.title3, weight: .heavy).monospacedDigit())
                        .foregroundStyle(Theme.amber)
                    Text("Xem lại").font(.footnote).underline()
                }
                .padding(.horizontal, 20).padding(.vertical, 12)
                .foregroundStyle(Theme.ink)
                .background(Theme.slab)
                .doubleFrame()
                }
                .buttonStyle(.plain)
                .environment(\.colorScheme, .dark)
                .transition(.move(edge: .bottom).combined(with: .opacity).combined(with: .scale(scale: 0.8)))
                .accessibilityElement(children: .combine)
                .task(id: workout.id) {
                    try? await Task.sleep(for: .seconds(6))
                    if !Task.isCancelled { model.dismissNewWorkout() }
                }
            }
        }
        .animation(Motion.surge, value: model.newWorkout)
        .sensoryFeedback(.success, trigger: model.newWorkout) { _, new in new != nil }
    }
}

private struct NoticeAction {
    let title: String
    let run: () -> Void
}

private struct Notice: View {
    let icon: String
    let text: String
    var actions: [NoticeAction] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: icon).foregroundStyle(Theme.amber)
                Text(text).fixedSize(horizontal: false, vertical: true)
            }
            if !actions.isEmpty {
                HStack(spacing: 8) {
                    ForEach(Array(actions.enumerated()), id: \.offset) { _, action in
                        Button(action: action.run) {
                            Text(action.title).frame(maxWidth: .infinity).boxed()
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .font(.footnote)
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay { Rectangle().strokeBorder(Theme.amber) }
    }
}

/// Một phát hiện rõ ràng nhất từ Nhật ký (tính hoàn toàn trên máy, ngưỡng 3 SE Welch).
private struct JournalInsightRow: View {
    let label: String
    let outcome: Outcome
    let difference: Double
    let withCount: Int
    let withoutCount: Int
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: "waveform.path.ecg.text")
                    .font(.body)
                    .foregroundStyle(Theme.amber)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(label) → \(outcome.name)")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.ink)
                    Text("\(withCount) đêm có · \(withoutCount) đêm không · chỉ đi kèm")
                        .font(.caption)
                        .foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 6)
                Text(outcome.formatDelta(difference))
                    .font(.system(.subheadline, weight: .bold).monospacedDigit())
                    .foregroundStyle(Theme.ink)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay { Rectangle().strokeBorder(Theme.line) }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Mở tab Nhật ký")
    }
}

struct DayStrip: View {
    @Environment(DashboardViewModel.self) private var model
    private static let locale = Language.locale

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: -1) {
                ForEach(model.days, id: \.self) { day in
                    let selected = day == model.selectedDay
                    Button {
                        withAnimation(.spring(duration: 0.5)) { model.selectedDay = day }
                    } label: {
                        VStack(spacing: 3) {
                            Text(day.formatted(.dateTime.weekday(.narrow).locale(Self.locale))).font(.caption2.weight(.medium))
                            Text(day.formatted(.dateTime.day())).font(.system(.callout, weight: .bold).monospacedDigit())
                        }
                        .frame(minWidth: 46, minHeight: 52)
                        .foregroundStyle(selected ? Theme.paper : Theme.ink)
                        .background(selected ? Theme.ink : .clear)
                        .overlay { Rectangle().strokeBorder(selected ? Theme.ink : Theme.line) }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(day.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Self.locale)))
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            .padding(.horizontal, 16)
        }
        .scrollIndicators(.hidden)
        .defaultScrollAnchor(.trailing)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .sensoryFeedback(.selection, trigger: model.selectedDay)
        .padding(.horizontal, -16)
    }
}
