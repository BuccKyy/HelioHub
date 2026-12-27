import SwiftUI

struct HomeView: View {
    var onOpenJournal: () -> Void = {}
    var onOpenTraining: () -> Void = {}
    @Environment(DashboardViewModel.self) private var model
    @Environment(\.showsBeasts) private var showsBeasts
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
            VStack(spacing: 22) {
                if Season.isOn { ChristmasScene().padding(.horizontal, -16).padding(.bottom, -6) }
                PlayerHeader(report: model.report, level: model.level, isMock: model.source == .mock, isToday: model.isToday, maxHR: model.maxHR)
                DayStrip()
                if Reminders.isExpiringSoon(expiry: Reminders.expiry), let expiry = Reminders.expiry {
                    Notice(
                        icon: "clock.badge.exclamationmark",
                        text: String(localized: "Bản cài miễn phí sắp hết hạn lúc \(Format.clock(expiry)) ngày \(expiry.formatted(.dateTime.day().month(.defaultDigits).locale(Language.locale))). Cắm cáp vào Mac và cài đè trước mốc này để giữ dữ liệu.")
                    )
                }
                if let message = model.errorMessage {
                    Notice(icon: "lock.fill", text: message)
                } else if model.source == .live && model.hasNoData {
                    Notice(icon: "heart.text.square.fill", text: String(localized: "Apple Health chưa có dữ liệu. Trong Zepp, bật đồng bộ Apple Health. Sau đó mở Sức khỏe → ảnh hồ sơ → Ứng dụng → Helio Hub và cho phép đọc."))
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
        .overlay(alignment: .bottom) { ZStack(alignment: .bottom) { NewWorkoutToast(onOpen: onOpenTraining); RecordToast() }.padding(.bottom, 14) }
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
            let text = report.statement(isToday: model.isToday)
            Statement(head: text.head, rest: text.rest)
            if model.isToday, let target = model.plan?.strain {
                strainBudgetBar(strain: report.scores.strain, target: target)
            }
            if let warmup = warmupProgress {
                warmupBanner(warmup)
            }
            actions(report)
            if shouldNudgeJournal {
                Button(action: onOpenJournal) {
                    TapedNote(tone: .rose, tilt: 0.6) {
                        HStack(spacing: 12) {
                            HandSketch(kind: .journalPen, size: 38, tint: Color(hex: 0x181613))
                            Text("Chưa ghi nhật ký tối nay — chạm để ghi").font(.subheadline.weight(.semibold))
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption).opacity(0.65)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
            HStack(spacing: 14) {
                NavigationLink { ScoreDetailView(beast: .phoenix) } label: { RecoveryCard(report: report) }
                    .accessibilityHint("Mở cách tính Recovery")
                NavigationLink { ScoreDetailView(beast: .dragon) } label: { StrainCard(report: report) }
                    .accessibilityHint("Mở cách tính Strain")
            }
            .buttonStyle(.plain)
            .fixedSize(horizontal: false, vertical: true)
            .flips(on: report.id, order: 0)
            .depthScroll()
            NavigationLink { ScoreDetailView(beast: .qilin) } label: { EnergyCard(report: report, isToday: model.isToday) }
                .buttonStyle(.plain)
                .accessibilityHint("Mở cách tính Energy")
                .flips(on: report.id, order: 1)
                .depthScroll()
            NavigationLink { SleepDetailView() } label: { SleepCard(report: report) }
                .buttonStyle(.plain)
                .accessibilityHint("Mở chi tiết giấc ngủ")
                .flips(on: report.id, order: 2)
                .depthScroll()
            if model.isToday, let plan = model.plan { PlanCard(plan: plan, strain: report.scores.strain) }
            BodySignalsCard(signals: model.bodySignals)
            HeartCard(report: report, isToday: model.isToday, maxHR: model.maxHR)
            if showsBeasts {
                NavigationLink { EvolutionView() } label: { EvolutionCard() }
                    .buttonStyle(.plain)
                    .accessibilityHint("Mở trang tiến hóa")
                    .depthScroll()
            }
        }
        .animation(Motion.buff, value: report.id)
    }

    /// Thanh cân bằng nhanh giữa Strain hiện tại và ngân sách mục tiêu trong ngày.
    private func strainBudgetBar(strain: Double?, target: ClosedRange<Double>) -> some View {
        HStack(spacing: 10) {
            Text("Ngân sách Strain")
                .font(.caption.weight(.semibold)).foregroundStyle(Theme.muted)
            GeometryReader { geo in
                let w = geo.size.width / 100
                Rectangle().fill(Theme.track).frame(height: 6).offset(y: 4)
                Rectangle().fill(Theme.strain.opacity(0.65))
                    .frame(width: max(2, (target.upperBound - target.lowerBound) * w), height: 6)
                    .offset(x: target.lowerBound * w, y: 4)
                if let strain {
                    Rectangle().fill(Theme.ink)
                        .frame(width: 2.5, height: 14)
                        .offset(x: min(max(0, strain * w - 1.25), geo.size.width - 2.5))
                }
            }
            .frame(height: 14)
            Text("\(Int(target.lowerBound))–\(Int(target.upperBound))")
                .font(.system(.caption, design: .monospaced, weight: .semibold)).monospacedDigit()
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .overlay { Rectangle().strokeBorder(Theme.line) }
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
                        Text("\(w.nights)/\(w.bodyNeed) đêm").font(.system(.caption, design: .monospaced, weight: .bold))
                    }
                    GeometryReader { geo in
                        Rectangle().fill(ink.opacity(0.16))
                        Rectangle().fill(ink).frame(width: geo.size.width * min(1, Double(w.nights) / Double(w.bodyNeed)))
                    }
                    .frame(height: 5)
                    HStack(spacing: 8) {
                        Text("Recovery \(min(w.nights, w.recoveryNeed))/\(w.recoveryNeed)")
                        Text("·").opacity(0.55)
                        Text("SRI \(min(w.nights, w.sriNeed))/\(w.sriNeed)")
                        Text("·").opacity(0.55)
                        Text("Nền \(w.nights)/\(w.bodyNeed)")
                    }
                    .font(.system(.caption2, design: .monospaced)).monospacedDigit().opacity(0.8)
                }
            }
        }
    }

    private var shouldNudgeJournal: Bool {
        model.isToday && model.habits(on: model.today) == nil && Calendar.current.component(.hour, from: Date()) >= 20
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
                    Image(systemName: workout.kind.icon).font(.title3).foregroundStyle(Theme.amber)
                        .symbolEffect(.bounce, value: workout.id)
                    Text(workout.kind.label).fontWeight(.semibold)
                    Text("+\(workout.exp) EXP")
                        .font(.system(.title3, design: .monospaced, weight: .heavy))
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

private struct Notice: View {
    let icon: String
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon).foregroundStyle(Theme.amber)
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
        .font(.footnote)
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay { Rectangle().strokeBorder(Theme.amber) }
    }
}

private struct DayStrip: View {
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
                            Text(day.formatted(.dateTime.day())).font(.system(.callout, design: .monospaced, weight: .bold))
                        }
                        .frame(width: 46, height: 52)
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
        .sensoryFeedback(.selection, trigger: model.selectedDay)
        .padding(.horizontal, -16)
    }
}
