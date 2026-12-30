import XCTest
@testable import HelioHub

final class TrendTests: XCTestCase {
    private let calendar = Calendar.current
    private lazy var today = calendar.startOfDay(for: Date())
    private func day(_ back: Int) -> Date { calendar.date(byAdding: .day, value: -back, to: today)! }

    /// Một ngày với số phút ngủ (dậy 6:00), HRV, nhịp nghỉ và nhịp tim đều trong ngày.
    private func report(_ back: Int, asleep: Double? = nil, hrv: Double? = nil, bpm: Double? = nil) -> DayReport {
        let d = day(back), wake = d.addingTimeInterval(6 * 3600)
        let sleep = asleep.map { [SleepSegment(start: wake.addingTimeInterval(-$0 * 60), end: wake, stage: .core)] } ?? []
        let hr = bpm.map { b in stride(from: 0.0, to: 1440, by: 5).map { HeartRatePoint(date: d.addingTimeInterval($0 * 60), bpm: b) } } ?? []
        return DayReport(
            day: d, snapshot: HealthSnapshot(dailies: [DailySummary(day: d, hrvAvgMs: hrv)], heartRate: hr, sleep: sleep),
            now: d.addingTimeInterval(86_399), maxHR: 197, calendar: calendar)
    }
    private func history(_ reports: [DayReport]) -> History {
        var h = History()
        h.add(reports, calendar: calendar)
        return h
    }

    func testSleepDebtAddsUpAndIsRepaid() throws {
        let short = history((0..<7).map { report($0, asleep: 390) })
        let debt = try XCTUnwrap(short.sleepDebt(today: today, calendar: calendar))
        XCTAssertEqual(debt.minutes, 7 * 60, accuracy: 0.01)
        XCTAssertEqual(debt.nights, 7)
        // Ngủ bù đêm cuối trả được, còn ngủ dư từ trước thì không để dành.
        let repaid = history((0..<7).map { report($0, asleep: $0 == 0 ? 510 : $0 == 6 ? 600 : 440) })
        XCTAssertEqual(try XCTUnwrap(repaid.sleepDebt(today: today, calendar: calendar)).minutes, 0, accuracy: 0.01)
        XCTAssertNil(history((0..<6).map { report($0, asleep: 390) }).sleepDebt(today: today, calendar: calendar), "6 đêm chưa đủ")
    }

    func testMissingReadingKeepsTheOldValue() {
        var h = history([report(3, asleep: 400, hrv: 60)])
        h.add([report(3, hrv: 65)], calendar: calendar)
        XCTAssertEqual(h[day(3), calendar]?.hrv, 65)
        XCTAssertEqual(h[day(3), calendar]?.asleep, 400)
        XCTAssertNil(h[day(4), calendar])
    }

    func testTodaysStrainIsLeftOut() {
        let h = history((0..<20).map { report($0, bpm: $0 == 0 ? 190 : 120) })
        XCTAssertEqual(h.points(.strain, last: 7, today: today, calendar: calendar).count, 6)
        let load = h.load(today: today, calendar: calendar)
        XCTAssertEqual(load?.week ?? 0, load?.month ?? 1, accuracy: 0.01)
        XCTAssertNil(history((0..<10).map { report($0, bpm: 120) }).load(today: today, calendar: calendar))
    }

    func testJournalComparesWithTheNextMorning() {
        var journal = Journal()
        var reports: [DayReport] = []
        for back in 1...12 {
            let coffee = back.isMultiple(of: 2)
            journal[day(back), calendar] = coffee ? [.coffee] : []
            reports.append(report(back - 1, hrv: (coffee ? 50 : 60) + Double(back % 3)))
        }
        let h = history(reports)
        let effect = journal.effect(of: .coffee, on: .hrv, history: h, today: today, calendar: calendar)
        XCTAssertEqual([effect.with.count, effect.without.count], [6, 6])
        XCTAssertEqual(effect.difference ?? 0, -10, accuracy: 0.01)
        XCTAssertTrue(effect.isClear)
        XCTAssertNil(journal.effect(of: .alcohol, on: .hrv, history: h, today: today, calendar: calendar).difference, "Chưa đêm nào có thì không so")
    }

    func testUnloggedDaysAreNotCounted() {
        var journal = Journal()
        journal[day(1), calendar] = []
        let effect = journal.effect(of: .coffee, on: .hrv, history: history((0..<9).map { report($0, hrv: 60) }), today: today, calendar: calendar)
        XCTAssertEqual([effect.with.count, effect.without.count], [0, 1])
    }

    func testNoiseIsNotCalledClear() {
        XCTAssertFalse(Effect(with: [50, 70, 55, 65, 60], without: [52, 71, 58, 66, 57]).isClear)
        XCTAssertFalse(Effect(with: [60, 60, 60, 60, 60], without: [60, 60, 60, 60, 60]).isClear)
    }

    func testPlanBedtime() throws {
        let reports = (0..<14).map { report($0, asleep: 390) }
        let plan = DayPlan(report: reports[0], history: history(reports), today: today, calendar: calendar)
        XCTAssertNil(plan.strain, "Chưa có Hồi phục thì không gợi ý Vận động")
        XCTAssertEqual(plan.sleepGoal, 495, "7 giờ 30 cộng tối đa 45 phút trả nợ")
        XCTAssertEqual(try XCTUnwrap(plan.bed), 360 - 495, accuracy: 5)
        XCTAssertNil(DayPlan(report: reports[0], history: history(Array(reports.prefix(5))), today: today, calendar: calendar).bed)
    }

    func testReminders() {
        let now = today.addingTimeInterval(22 * 3600)
        func ids(_ kinds: Set<Reminders.Kind>, logged: Bool = false, expiry: Date? = nil) -> [Reminders.Item] {
            Reminders.items(kinds, bed: -90, hasLoggedToday: logged, expiry: expiry, now: now, calendar: calendar)
        }
        XCTAssertEqual(ids([]), [])
        XCTAssertEqual(ids([.bed]).count, 6, "22:00 hôm nay đã qua")
        XCTAssertEqual(ids([.bed]).first?.date, calendar.date(byAdding: .hour, value: 22, to: day(-1)))
        XCTAssertTrue(ids([.bed])[0].body.contains("22:30"))
        XCTAssertEqual(ids([.journal]).count, 6)
        let noon = Reminders.items([.journal], bed: nil, hasLoggedToday: true, expiry: nil, now: today.addingTimeInterval(12 * 3600), calendar: calendar)
        XCTAssertEqual(noon.count, 6, "Hôm nay ghi rồi thì không nhắc nữa")
        func mornings(_ hour: Double, cared: Bool = false) -> [Date] {
            Reminders.items([.morning], bed: nil, hasLoggedToday: false, expiry: nil, morning: 6 * 60 + 30, hasCared: cared, now: today.addingTimeInterval(hour * 3600), calendar: calendar).map(\.date)
        }
        XCTAssertEqual(mornings(5).first, today.addingTimeInterval(6.5 * 3600))
        XCTAssertEqual(mornings(5).count, 7)
        XCTAssertEqual(mornings(7).count, 6, "giờ nhắc hôm nay đã qua")
        XCTAssertEqual(mornings(5, cared: true).count, 6, "việc hôm nay làm rồi thì thôi nhắc")
        XCTAssertEqual(ids([.expiry], expiry: now.addingTimeInterval(10 * 3600)).map(\.id), ["expiry3"])
    }

    func testReadsExpiryFromProfile() {
        let xml = "junk<?xml version=\"1.0\"?><plist version=\"1.0\"><dict><key>ExpirationDate</key><date>2026-12-31T12:53:34Z</date></dict></plist>junk"
        XCTAssertEqual(Reminders.expiry(in: Data(xml.utf8)), ISO8601DateFormatter().date(from: "2026-12-31T12:53:34Z"))
        XCTAssertNil(Reminders.expiry(in: Data("x".utf8)))
    }

    @MainActor func testModelFillsNinetyDaysAndKeepsJournal() async throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "TrendTests"))
        defaults.removePersistentDomain(forName: "TrendTests")
        defaults.set("mock", forKey: "source")
        // Trước giờ dậy thì hôm nay chưa có Recovery, nên cố định giữa trưa để chạy giờ nào cũng như nhau.
        let noon = Calendar.current.startOfDay(for: Date()).addingTimeInterval(12 * 3600)
        let model = DashboardViewModel(defaults: defaults, clock: { noon })
        await model.refresh()
        XCTAssertGreaterThanOrEqual(model.trend(.asleep, last: 90).count, 89)
        XCTAssertNotNil(model.plan?.strain)
        XCTAssertNotNil(model.effect(of: .coffee, on: .hrv).difference)
        model.log([.stress], on: model.today)
        let again = DashboardViewModel(defaults: defaults, clock: { noon })
        XCTAssertEqual(again.habits(on: again.today), [.stress])
        XCTAssertGreaterThan(again.trend(.asleep, last: 90).count, 80)
        again.log(nil, on: again.today)
        XCTAssertNil(again.habits(on: again.today))
    }

    /// Biểu đồ HRV phải cùng cách đo với điểm Hồi phục, và không trộn hai cách đo.
    func testHRVTrendCanUseRMSSD() throws {
        var p = try JSONDecoder().decode(DayPoint.self, from: Data("{}".utf8))
        p.hrv = 69; p.rmssd = 55
        XCTAssertEqual(TrendMetric.hrv.value(p), 69)
        XCTAssertEqual(TrendMetric.hrv.value(p, rmssd: true), 55)
        p.rmssd = nil
        XCTAssertNil(TrendMetric.hrv.value(p, rmssd: true))
    }
}
