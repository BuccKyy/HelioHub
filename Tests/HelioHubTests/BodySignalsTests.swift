import XCTest
@testable import HelioHub

final class BodySignalsTests: XCTestCase {
    private var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()
    private let today = Date(timeIntervalSinceReferenceDate: 0)
    private func day(_ back: Int) -> Date { today.addingTimeInterval(Double(-back) * 86400) }

    /// `heart` theo số ngày về trước; mỗi đêm 8 giờ, mỗi phút một mẫu.
    private func history(
        _ backs: some Sequence<Int>, heart: (Int) -> Double = { _ in 55 }, temperature: (Int) -> Double? = { _ in nil },
        breath: (Int) -> Double? = { _ in nil }, rmssd: (Int) -> Double? = { _ in nil }, peak: (Int) -> Double? = { _ in nil }
    ) -> History {
        var out = History()
        out.add(backs.map { back in
            let d = day(back)
            let snapshot = HealthSnapshot(
                dailies: [DailySummary(day: d, respiratoryRate: breath(back), rmssdMs: rmssd(back), skinTempC: temperature(back), peakHR: peak(back))],
                heartRate: (0..<480).map { HeartRatePoint(date: d.addingTimeInterval(Double($0 - 60) * 60), bpm: heart(back)) },
                sleep: [SleepSegment(start: d.addingTimeInterval(-3600), end: d.addingTimeInterval(7 * 3600), stage: .core)])
            return DayReport(day: d, snapshot: snapshot, now: d.addingTimeInterval(86399), maxHR: 192, calendar: calendar)
        }, calendar: calendar)
        return out
    }
    private func signals(_ h: History) -> BodySignals { BodySignals(history: h, day: today, calendar: calendar) }

    func testLearnsBeforeItSpeaks() {
        XCTAssertEqual(signals(History()).state, .noNight)
        let short = signals(history(0..<19, heart: { $0 == 0 ? 90 : 55 }))
        XCTAssertEqual(short.state, .learning)
        XCTAssertEqual(short.signals[0].nights, 13)
        XCTAssertEqual(signals(history(0..<20)).state, .steady)
    }

    func testOneHighNightIsOnlyAWatch() {
        XCTAssertEqual(signals(history(0..<30, heart: { $0 == 0 ? 60 : 55 })).state, .watch)
        XCTAssertEqual(signals(history(0..<30, heart: { $0 == 0 ? 58 : 55 })).state, .steady, "+3 nhịp còn nằm trong dao động thường")
        XCTAssertEqual(signals(history(0..<30, heart: { $0 == 0 ? 45 : 55 })).state, .steady, "thấp hơn không phải là dấu hiệu")
    }

    func testTwoNightsOrTwoSignalsRaiseIt() {
        XCTAssertEqual(signals(history(0..<30, heart: { $0 < 2 ? 60 : 55 })).state, .alert)
        XCTAssertEqual(signals(history((0..<30).filter { $0 != 1 }, heart: { $0 < 3 ? 60 : 55 })).state, .alert, "bỏ qua được một đêm không đeo")
        let warm = signals(history(0..<30, heart: { $0 == 0 ? 60 : 55 }, temperature: { $0 == 0 ? 35.4 : 34.6 }))
        XCTAssertEqual(warm.state, .alert)
        XCTAssertEqual(warm.signals.map(\.isHigh), [true, true, false])
        XCTAssertEqual(signals(history(0..<30, breath: { $0 == 0 ? 17 : 14 })).state, .watch)
    }

    func testWeeklyRMSSDAgainstUsual() throws {
        XCTAssertNil(history(0..<20, rmssd: { _ in 50 }).hrvWeek(today, calendar: calendar))
        let same = try XCTUnwrap(history(0..<30, rmssd: { _ in 50 }).hrvWeek(today, calendar: calendar))
        XCTAssertEqual(same.mean, 50, accuracy: 0.001)
        XCTAssertTrue(same.usual.contains(same.mean))
        let low = try XCTUnwrap(history(0..<30, rmssd: { $0 < 7 ? 40 : 50 }).hrvWeek(today, calendar: calendar))
        XCTAssertLessThan(low.mean, low.usual.lowerBound)
    }

    func testRegularityTrend() {
        // Lịch sử nạp từng đêm riêng thì không có đêm trước để so.
        XCTAssertTrue(history(0..<10).points(.regularity, last: 28, today: today, calendar: calendar).isEmpty)
        let sleep = (0..<10).filter { $0 != 2 }.map { SleepSegment(start: day($0).addingTimeInterval(-3600), end: day($0).addingTimeInterval(7 * 3600), stage: .core) }
        var h = History()
        h.add((0..<10).map { DayReport(day: day($0), snapshot: HealthSnapshot(sleep: sleep), now: today, maxHR: 192, calendar: calendar) }, calendar: calendar)
        let points = h.points(.regularity, last: 28, today: today, calendar: calendar)
        // Đêm 2 không đeo nên không có điểm; đêm 9 đến 5 chưa đủ 5 cặp.
        XCTAssertEqual(points.map(\.day), [4, 3, 1, 0].map(day))
        XCTAssertEqual(points.map(\.value), [100, 100, 100, 100])
        XCTAssertEqual(TrendChart.smooth(points, isWeekly: true).map(\.run), [0, 0, 1, 1], "không nối qua đêm trống")
    }

    func testMaxHeartRateNeedsTwoDays() {
        XCTAssertNil(history(0..<5, peak: { [0: 210, 2: 195][$0] }).provenMaxHR(today: today, calendar: calendar))
        XCTAssertEqual(history(0..<5, peak: { [0: 210, 2: 196, 3: 194, 4: 180][$0] }).provenMaxHR(today: today, calendar: calendar), 194)
    }

    /// Đủ 7 đêm RMSSD mới chuyển, và nền không lẫn hai cách tính.
    func testRecoverySwitchesToRMSSD() {
        func hrv(_ nights: Int, tonight: Double? = 40) -> (value: Double?, base: Double?, isRMSSD: Bool) {
            let dailies = (0...10).map { DailySummary(day: day($0), hrvAvgMs: 80, rmssdMs: $0 == 0 ? tonight : $0 <= nights ? 50 : nil) }
            return DayReport(day: today, snapshot: HealthSnapshot(dailies: dailies), now: today, maxHR: 192, calendar: calendar).hrv
        }
        XCTAssertTrue(hrv(7) == (40, 50, true))
        XCTAssertTrue(hrv(6) == (80, 80, false))
        XCTAssertTrue(hrv(10, tonight: nil) == (80, 80, false))
    }
}
