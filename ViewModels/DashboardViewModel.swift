import Foundation
import Observation

enum DataSource: String, CaseIterable {
    case mock, live
}

@MainActor @Observable
final class DashboardViewModel {
    nonisolated static let dayCount = 14
    /// Tanaka 2001: 208 − 0,7 × 23 tuổi.
    nonisolated static let defaultMaxHR = 192
    /// Tăng khi đổi công thức Sleep Score, để kỷ lục của công thức cũ không đứng mãi.
    private static let formula = 2
    /// Tăng khi công thức hoặc các mục trong `DayPoint` đổi, để 90 ngày được đọc bù lại.
    private static let historyVersion = 4

    private(set) var reports: [DayReport] = []
    private(set) var isLoading = false
    private(set) var errorMessage: String?
    /// Buổi tập vừa xuất hiện ở lần đồng bộ này, để cộng +EXP trên màn hình.
    private(set) var newWorkout: NewWorkout?

    struct NewWorkout: Equatable {
        let id: String
        let kind: WorkoutKind
        let exp: Int
    }

    /// Lần lên dạng đang chờ được xem.
    struct Evolution: Equatable, Identifiable {
        let beast: Beast
        let form: Int
        var id: String { "\(beast.rawValue)\(form)" }
    }
    var evolutions: [Evolution] = []
    private(set) var records = Records()
    private(set) var newRecords: [RecordKind] = []
    private(set) var growth = Growth()
    private(set) var history = History()
    private(set) var journal = Journal()
    private(set) var isFillingHistory = false
    /// 90 ngày buổi tập, mới nhất trước; nil khi chưa đọc xong lần đầu.
    private(set) var sessions: [TrainingSession]?
    /// Buổi mà tab Tập phải mở ngay khi hiện ra.
    var openedSession: String?
    var looks: [Beast: Look] {
        Dictionary(uniqueKeysWithValues: Beast.allCases.map { ($0, growth.look($0, today: today, calendar: calendar)) })
    }

    /// nil = luôn theo hôm nay, kể cả khi app mở qua nửa đêm.
    private var pickedDay: Date?

    var source: DataSource {
        didSet {
            guard source != oldValue else { return }
            defaults.set(source.rawValue, forKey: "source")
            // Không để số của nguồn cũ nằm dưới nhãn nguồn mới.
            snapshot = HealthSnapshot()
            reports = []
            newWorkout = nil
            sessions = nil
            evolutions = []
            newRecords = []
            growth = loadGrowth() ?? Growth()
            careMark = defaults.string(forKey: careKey) ?? ""
            records = loadRecords()
            (history, journal) = (load("history") ?? History(), load("journal") ?? Journal())
        }
    }
    var maxHR: Int {
        didSet { defaults.set(maxHR, forKey: "maxHR") }
    }
    var level: Int {
        didSet { defaults.set(level, forKey: "level") }
    }

    private var snapshot = HealthSnapshot()
    private(set) var refreshed = Date.distantPast

    /// Số của hôm nay cho widget, bất kể đang xem ngày nào.
    var widget: WidgetSnapshot? {
        reports.last.map { WidgetSnapshot(report: $0, updated: refreshed, isSample: source == .mock, maxHR: Double(maxHR), growth: growth) }
    }
    private let defaults: UserDefaults
    private let calendar: Calendar
    private let clock: () -> Date

    init(defaults: UserDefaults = .standard, calendar: Calendar = .current, clock: @escaping () -> Date = { Date() }) {
        self.defaults = defaults
        self.calendar = calendar
        self.clock = clock
        source = defaults.string(forKey: "source").flatMap(DataSource.init) ?? Self.defaultSource
        maxHR = defaults.object(forKey: "maxHR") as? Int ?? Self.defaultMaxHR
        level = defaults.object(forKey: "level") as? Int ?? 1
        growth = loadGrowth() ?? Growth()
        careMark = defaults.string(forKey: careKey) ?? ""
        records = loadRecords()
        (history, journal) = (load("history") ?? History(), load("journal") ?? Journal())
    }

    // MARK: Lịch sử, nhật ký, kế hoạch

    /// Mỗi nguồn dữ liệu một ngăn riêng, để số mẫu không lẫn vào số thật.
    private func load<T: Decodable>(_ name: String) -> T? {
        defaults.data(forKey: "\(name).\(source.rawValue)").flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }
    private func save(_ value: some Encodable, _ name: String) {
        defaults.set(try? JSONEncoder().encode(value), forKey: "\(name).\(source.rawValue)")
    }

    private func keepHistory(_ reports: [DayReport]) {
        var next = history
        next.add(reports, calendar: calendar)
        guard next != history else { return }
        history = next
        save(next, "history")
    }

    /// Đọc bù các ngày trước 14 ngày đang hiện, mỗi đợt 14 ngày để nhẹ máy. Mỗi ngày làm một lần, và làm lại khi đổi nhịp tối đa.
    private func fillHistory(_ provider: any HealthDataProvider, source requested: DataSource) async throws {
        let key = "historyFilled.\(requested.rawValue)", mark = "\(DayKey.text(today, calendar)) \(maxHR) h\(Self.historyVersion) \(HealthHRV.known?.rawValue ?? "")"
        guard !isFillingHistory, !hasNoData, defaults.string(forKey: key) != mark else { return }
        isFillingHistory = true
        defer { isFillingHistory = false }
        let (calendar, maxHR, today) = (calendar, Double(maxHR), today)
        for back in stride(from: Self.dayCount, to: History.span, by: Self.dayCount) {
            let last = calendar.date(byAdding: .day, value: -back, to: today)!
            let end = calendar.date(byAdding: .day, value: 1, to: last)!.addingTimeInterval(-1)
            let raw = try await provider.snapshot(days: Self.dayCount, now: end, calendar: calendar)
            let old = await Task.detached {
                let snapshot = requested == .live ? raw.combinedWithStrap(calendar: calendar) : raw
                return (0..<Self.dayCount).map { i in
                    DayReport(day: calendar.date(byAdding: .day, value: -i, to: last)!, snapshot: snapshot, now: end, maxHR: maxHR, calendar: calendar)
                }
            }.value
            guard requested == source, !Task.isCancelled else { return }
            keepHistory(old)
        }
        defaults.set(mark, forKey: key)
        if requested == .mock, journal.count == 0 {
            journal = .sample(history: history, today: today, calendar: calendar)
            save(journal, "journal")
        }
    }

    /// Đêm đang xem so với mức quen.
    var bodySignals: BodySignals { BodySignals(history: history, day: selectedDay, calendar: calendar) }
    func hrvWeek(_ day: Date) -> (mean: Double, usual: ClosedRange<Double>)? { history.hrvWeek(day, calendar: calendar) }
    /// Mức nên nâng nhịp tối đa lên, khi vòng đã ghi nhịp cao hơn ở hai ngày khác nhau.
    var higherMaxHR: Int? {
        history.provenMaxHR(today: today, calendar: calendar).map { min(220, Int($0)) }.flatMap { $0 > maxHR ? $0 : nil }
    }

    var plan: DayPlan? {
        reports.last.map {
            DayPlan(
                report: $0,
                history: history,
                today: today,
                calendar: calendar,
                bodySignals: BodySignals(history: history, day: today, calendar: calendar)
            )
        }
    }

    /// Mọi biểu đồ HRV dùng cùng cách đo với điểm Hồi phục.
    private var usesRMSSD: Bool { reports.contains(where: \.hrv.isRMSSD) }
    func trend(_ metric: TrendMetric, last count: Int) -> [TrendPoint] { history.points(metric, last: count, today: today, calendar: calendar, rmssd: usesRMSSD) }
    var sleepDebt: (minutes: Double, nights: Int)? { history.sleepDebt(today: today, calendar: calendar) }
    var trainingLoad: (week: Double, month: Double)? { history.load(today: today, calendar: calendar) }
    var weeklySummary: History.WeeklySummary { history.weeklySummary(today: today, calendar: calendar, rmssd: usesRMSSD) }
    func sleepSpans(last count: Int) -> [History.SleepSpan] { history.sleepSpans(last: count, today: today, calendar: calendar) }

    /// Thử thách tuần nhẹ dựa trên dữ liệu thật: số đêm ngủ ≥ 7,5 giờ và số buổi có vùng tim cao (V4–V5).
    var weeklyChallenge: (sleepNights: Int, hardWorkouts: Int) {
        let nights = (0..<7).filter { back in
            let day = calendar.date(byAdding: .day, value: -back, to: today)!
            return (history[day, calendar]?.asleep ?? 0) >= History.sleepNeed
        }.count
        let hard = reports.suffix(7).flatMap(\.workouts).filter { ($0.maxHR ?? 0) >= 0.8 * Double(maxHR) }.count
        return (nights, hard)
    }

    /// Nạp lại lịch sử, nhật ký, kỷ lục, linh thú và tùy chọn sau khi khôi phục sao lưu cục bộ.
    func reloadAfterRestore() async {
        maxHR = defaults.object(forKey: "maxHR") as? Int ?? Self.defaultMaxHR
        level = defaults.object(forKey: "level") as? Int ?? 1
        growth = loadGrowth() ?? Growth()
        careMark = defaults.string(forKey: careKey) ?? ""
        records = loadRecords()
        (history, journal) = (load("history") ?? History(), load("journal") ?? Journal())
        await refresh()
    }

    func habits(on day: Date) -> Set<Habit>? { journal[day, calendar] }
    var frequentHabits: [Habit] { journal.frequent(3, before: today, calendar) }
    /// nil là xóa ngày đó khỏi nhật ký.
    func log(_ habits: Set<Habit>?, on day: Date) {
        journal[day, calendar] = habits
        save(journal, "journal")
    }
    func effect(of habit: Habit, on outcome: Outcome) -> Effect {
        journal.effect(of: habit, on: outcome, history: history, today: today, calendar: calendar)
    }
    func customHabits(on day: Date) -> Set<String> { journal.custom(on: day, calendar) }
    func addCustomHabit(_ name: String) {
        journal.addCustom(name)
        save(journal, "journal")
    }
    func removeCustomHabit(_ name: String) {
        journal.removeCustom(name)
        save(journal, "journal")
    }
    func toggleCustomHabit(_ name: String, on day: Date) {
        journal.toggleCustom(name, on: day, calendar)
        save(journal, "journal")
    }
    func effect(ofCustom name: String, on outcome: Outcome) -> Effect {
        journal.effect(ofCustom: name, on: outcome, history: history, today: today, calendar: calendar)
    }
    var topJournalInsight: (label: String, outcome: Outcome, effect: Effect)? {
        journal.topClearInsight(history: history, today: today, calendar: calendar)
    }

    private var recordsKey: String { "records.\(source.rawValue)" }
    private func loadRecords() -> Records {
        var saved = defaults.data(forKey: recordsKey).flatMap { try? JSONDecoder().decode(Records.self, from: $0) } ?? Records()
        if defaults.integer(forKey: "\(recordsKey).formula") != Self.formula { saved.forget(.sleepScore) }
        return saved
    }

    private func keepRecords() {
        var next = records
        newRecords += next.update(reports).filter { !newRecords.contains($0) }
        defaults.set(Self.formula, forKey: "\(recordsKey).formula")
        guard next != records else { return }
        records = next
        defaults.set(try? JSONEncoder().encode(next), forKey: recordsKey)
    }

    func dismissRecord() { if !newRecords.isEmpty { newRecords.removeFirst() } }

    /// Dữ liệu mẫu nuôi một đàn riêng, không làm lớn linh thú thật.
    private var growthKey: String { "growth.\(source.rawValue)" }
    private func loadGrowth() -> Growth? {
        defaults.data(forKey: growthKey).flatMap { try? JSONDecoder().decode(Growth.self, from: $0) }
    }

    /// Câu cho hôm nay, so giấc ngủ với trung bình tối đa 14 đêm trước.
    var morningNote: MorningNote? {
        guard let r = reports.last, r.day == today else { return nil }
        let before = trend(.asleep, last: 15).filter { $0.day < today }.map(\.value)
        return MorningNote(recovery: r.scores.recovery, asleep: r.sleep?.asleepMinutes, usualSleep: before.count >= 3 ? before.reduce(0, +) / Double(before.count) : nil,
                           resting: r.daily.restingHR, restingBase: r.rhrBaseline)
    }

    /// Việc nhỏ đã làm hôm nay, lưu dạng "2026-12-29|steady". Sang ngày mới tự hết hiệu lực.
    private var careMark = ""
    private var careKey: String { "care.\(source.rawValue)" }
    var careDone: MorningNote.Reason? {
        let parts = careMark.split(separator: "|")
        return parts.count == 2 && parts[0] == DayKey.text(today, calendar) ? MorningNote.Reason(rawValue: String(parts[1])) : nil
    }

    func toggleCare(_ reason: MorningNote.Reason) {
        let isDone = careDone == nil
        careMark = isDone ? "\(DayKey.text(today, calendar))|\(reason.rawValue)" : ""
        defaults.set(careMark, forKey: careKey)
        feedBeasts { $0.care(reason.beast, on: today, isDone: isDone, calendar: calendar) }
    }

    /// Bỏ đánh dấu xong vẫn chấm lại từ số đo, nên ngày vốn đã tốt không bị mất.
    private func feedBeasts(_ change: (inout Growth) -> Void = { _ in }) {
        let saved = loadGrowth()
        var grown = saved ?? Growth()
        change(&grown)
        grown.add(reports, today: today, calendar: calendar)
        guard grown != saved else { return }
        defaults.set(try? JSONEncoder().encode(grown), forKey: growthKey)
        // Lần đầu chấm từ dữ liệu cũ thì lên thẳng dạng, không chiếu cả loạt.
        if let saved {
            evolutions += Beast.allCases.filter { grown.form($0) > saved.form($0) }.map { Evolution(beast: $0, form: grown.form($0)) }
        }
        growth = grown
    }

    static var defaultSource: DataSource {
        #if targetEnvironment(simulator)
        .mock
        #else
        HealthKitProvider.isAvailable ? .live : .mock
        #endif
    }

    var today: Date { calendar.startOfDay(for: clock()) }
    var days: [Date] {
        (0..<Self.dayCount).reversed().map { calendar.date(byAdding: .day, value: -$0, to: today)! }
    }
    var selectedDay: Date {
        get { pickedDay.flatMap { days.contains($0) ? $0 : nil } ?? today }
        set { pickedDay = newValue == today ? nil : newValue }
    }
    var report: DayReport? { reports.first { $0.day == selectedDay } }
    var isToday: Bool { selectedDay == today }

    /// Live mà cả 14 ngày trống: gần như chắc chắn là chưa cấp quyền hoặc Zepp chưa đồng bộ.
    var hasNoData: Bool {
        !reports.isEmpty && reports.allSatisfy {
            $0.heartRate.isEmpty && $0.sleep == nil && $0.workouts.isEmpty && $0.daily.steps == nil
        }
    }

    func refresh() async {
        let requested = source
        isLoading = true
        errorMessage = nil
        let provider: any HealthDataProvider = requested == .mock ? MockHealthDataProvider() : HealthKitProvider()
        do {
            var loaded = try await provider.snapshot(days: Self.dayCount, now: clock(), calendar: calendar)
            if requested == .live {
                loaded = await Task.detached { [loaded, calendar] in loaded.combinedWithStrap(calendar: calendar) }.value
            }
            guard requested == source else { return }  // đã đổi nguồn trong lúc tải
            loaded.workouts = SportChoice.apply(to: loaded.workouts, from: defaults)
            snapshot = loaded
            refreshed = clock()
            await rescore()
            guard requested == self.source else { return }
            feedBeasts()
            keepRecords()
            keepHistory(reports)
            announceNewWorkout(source: requested)
            isLoading = false
            // Đọc bù hỏng thì thôi, lần tải sau thử lại; số hôm nay đã hiện xong.
            try? await fillHistory(provider, source: requested)
            return
        } catch is CancellationError {
        } catch {
            guard requested == source else { return }
            errorMessage = String(localized: "Không đọc được Apple Health. Mở khóa iPhone rồi kéo xuống để thử lại.")
        }
        isLoading = false
    }

    /// Tab Tập gọi khi hiện ra và sau mỗi lần tải lại.
    func loadSessions() async {
        guard refreshed != .distantPast else { return }
        let requested = source
        let provider: any HealthDataProvider = requested == .mock ? MockHealthDataProvider() : HealthKitProvider()
        guard let loaded = try? await provider.sessions(days: History.span, now: clock(), calendar: calendar), requested == source else { return }
        sessions = loaded.map { s in
            var s = s
            s.entry = SportChoice.apply(to: [s.entry], from: defaults)[0]
            let day = calendar.startOfDay(for: s.entry.start)
            return s.denser(reports.first { $0.day == day }?.heartRate ?? [])
        }
    }

    func setSport(_ label: String, for id: String) async {
        SportChoice.save(label, for: id, in: defaults)
        await loadSessions()
        await refresh()
    }

    func dismissNewWorkout() { newWorkout = nil }

    private func announceNewWorkout(source: DataSource) {
        guard let workouts = reports.last?.workouts else { return }
        let key = "seenWorkouts.\(source.rawValue)"
        let seen = defaults.stringArray(forKey: key)
        // Chỉ cần nhớ ID của hôm nay; nil là lần mở đầu tiên nên không thông báo.
        defaults.set(workouts.map(\.id), forKey: key)
        guard let seen, let latest = workouts.last(where: { !seen.contains($0.id) }) else { return }
        let before = PlayerStats.workoutExp(workouts.filter { seen.contains($0.id) })
        newWorkout = NewWorkout(id: latest.id, kind: latest.kind, exp: PlayerStats.workoutExp(workouts) - before)
    }

    /// Chấm lại từ dữ liệu đã có, ví dụ sau khi đổi nhịp tim tối đa.
    func rescore() async {
        let (snapshot, days, now, maxHR, calendar) = (snapshot, days, clock(), Double(maxHR), calendar)
        reports = await Task.detached {
            days.map { DayReport(day: $0, snapshot: snapshot, now: now, maxHR: maxHR, calendar: calendar) }
        }.value
    }
}
