import XCTest
@testable import HelioHub

final class MockAndReportTests: XCTestCase {
    private var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh")!
        return c
    }()
    private func thursday(hour: Int, minute: Int = 10) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 24, hour: hour, minute: minute))!
    }
    private func reports(_ s: HealthSnapshot, now: Date) -> [DayReport] {
        (0..<14).reversed().map {
            DayReport(day: calendar.date(byAdding: .day, value: -$0, to: now)!, snapshot: s, now: now, maxHR: 197, calendar: calendar)
        }
    }

    func testMockFollowsWeeklyRules() async throws {
        let now = thursday(hour: 21)
        let s = try await MockHealthDataProvider().snapshot(days: 14, now: now, calendar: calendar)
        XCTAssertEqual(s.dailies.count, 14)
        XCTAssertEqual(s.workouts.count, 14)
        for w in s.workouts {
            let weekday = calendar.component(.weekday, from: w.start)
            let avg = try XCTUnwrap(w.avgHR), peak = try XCTUnwrap(w.maxHR)
            XCTAssertEqual(w.kind == .basketball, [3, 5, 7].contains(weekday))
            if w.kind == .basketball {
                XCTAssertTrue((145...155).contains(avg) && (175...186).contains(peak), "\(avg) \(peak)")
            }
            if w.kind == .running {
                XCTAssertTrue((45...50).contains(w.minutes) && (150...168).contains(avg))
            }
        }
        let office = s.heartRate.filter {
            (2...6).contains(calendar.component(.weekday, from: $0.date)) && (9..<18).contains(calendar.component(.hour, from: $0.date))
        }
        XCTAssertTrue(office.allSatisfy { (58...74).contains($0.bpm) })
        XCTAssertLessThan(s.dailies.filter { $0.respiratoryRate != nil }.count, 7)
        XCTAssertEqual(s.heartRate.map(\.date), s.heartRate.map(\.date).sorted())
    }

    func testReportsStayInRange() async throws {
        let now = thursday(hour: 21)
        let r = reports(try await MockHealthDataProvider().snapshot(days: 14, now: now, calendar: calendar), now: now)
        XCTAssertFalse(r[2].scores.baselineReady)
        XCTAssertNil(r[2].scores.recovery)
        XCTAssertTrue(r[3].scores.baselineReady)
        for d in r {
            for v in [d.scores.strain, d.scores.recovery, d.scores.sleep, d.scores.energyCurrent].compactMap({ $0 }) {
                XCTAssertTrue((0...100).contains(v))
            }
            XCTAssertTrue((0...PlayerStats.dailyGoal).contains(PlayerStats.exp(for: d)))
            let hours = try XCTUnwrap(d.sleep).asleepMinutes / 60
            XCTAssertTrue((5.49...6.01).contains(hours) || (7.49...8.21).contains(hours), "\(hours)")
        }
    }

    func testMockNeverReachesIntoTheFuture() async throws {
        for hour in [0, 3, 6, 12, 19] {
            let now = thursday(hour: hour)
            let s = try await MockHealthDataProvider().snapshot(days: 14, now: now, calendar: calendar)
            XCTAssertTrue(s.heartRate.allSatisfy { $0.date <= now })
            XCTAssertTrue(s.sleep.allSatisfy { $0.end <= now })
            XCTAssertTrue(s.workouts.allSatisfy { $0.end <= now })
            XCTAssertEqual(reports(s, now: now).count, 14)
        }
    }

    func testEmptySnapshot() {
        let r = reports(HealthSnapshot(), now: thursday(hour: 9)).last!
        XCTAssertNil(r.scores.strain)
        XCTAssertNil(r.scores.recovery)
        XCTAssertNil(r.scores.sleep)
        XCTAssertNil(r.scores.energyCurrent)
        XCTAssertFalse(r.scores.baselineReady)
        XCTAssertNil(r.sleep)
        XCTAssertNil(r.peakHR)
        XCTAssertEqual(PlayerStats.exp(for: r), 0)
    }

    func testStatementOnlySaysWhatIsKnown() {
        let calendar = Calendar.current
        let day = calendar.startOfDay(for: Date())
        let empty = DayReport(day: day, snapshot: HealthSnapshot(), now: day, maxHR: 190, calendar: calendar).statement(isToday: true)
        XCTAssertEqual(empty.head, "Chưa có điểm hồi phục.")
        XCTAssertFalse(empty.rest.contains("0"))

        let dailies = (0..<6).map { i in
            DailySummary(day: calendar.date(byAdding: .day, value: -i, to: day)!, restingHR: 55, hrvAvgMs: i == 0 ? 44 : 40)
        }
        let known = DayReport(day: day, snapshot: HealthSnapshot(dailies: dailies), now: day, maxHR: 190, calendar: calendar)
        XCTAssertTrue(known.statement(isToday: true).rest.contains("HRV cao hơn mức nền 10%."))
        XCTAssertFalse(known.statement(isToday: true).rest.contains("ngủ"))
    }
}
