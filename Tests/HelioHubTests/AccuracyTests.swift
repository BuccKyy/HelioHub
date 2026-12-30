import XCTest
@testable import HelioHub

/// Các lỗi tìm thấy khi rà lại thuật toán với dữ liệu thật của vòng.
final class AccuracyTests: XCTestCase {
    private let day = Date(timeIntervalSinceReferenceDate: 0)
    private func at(_ hour: Double) -> Date { day.addingTimeInterval(hour * 3600) }

    func testEveningNapIsNotPartOfTheNight() {
        let nap = SleepSegment(start: at(-5.5), end: at(-5), stage: .core)
        let night = [SleepSegment(start: at(-1), end: at(3), stage: .core), SleepSegment(start: at(4), end: at(7), stage: .deep)]
        XCTAssertEqual(Scoring.mainSleep([nap] + night), night)
        XCTAssertEqual(Scoring.mainSleep([]), [])
    }

    func testHourlyMeanIsWeightedByTime() throws {
        let dense = (0..<180).map { HeartRatePoint(date: at(17).addingTimeInterval(Double($0) * 10), bpm: 160) }
        let quiet = (0..<30).map { HeartRatePoint(date: at(17.5).addingTimeInterval(Double($0) * 60), bpm: 80) }
        XCTAssertEqual(try XCTUnwrap(Scoring.hourlyMeans(dense + quiet, dayStart: day)[17]), 120, accuracy: 0.05)
    }

    func testCaloriesDoNotFillHoursThatHaveNotHappened() throws {
        let samples = (0..<480).map { HeartRatePoint(date: day.addingTimeInterval(Double($0) * 60), bpm: 60) }
        XCTAssertEqual(Scoring.strainScore(samples: samples, activeCalories: 300, maxHR: 197, elapsed: 480), 0)
        XCTAssertGreaterThan(try XCTUnwrap(Scoring.strainScore(samples: samples, activeCalories: 300, maxHR: 197)), 0)
    }

    /// Mẫu trước nửa đêm thuộc đêm của ngày thức dậy; mẫu ban ngày không được làm đổi Recovery.
    func testVitalsBelongToTheNightTheyWereMeasured() {
        let snapshot = HealthSnapshot(
            dailies: [DailySummary(day: at(-24)), DailySummary(day: day)],
            sleep: [SleepSegment(start: at(-1), end: at(7), stage: .core)],
            vitals: [.hrv: [(-0.5, 40), (3, 60), (15, 200)].map { VitalPoint(date: at($0.0), value: $0.1) }])
        XCTAssertEqual(snapshot.withNightlyMeans().dailies.map(\.hrvAvgMs), [nil, 50])
    }

    func testRecoveryPartsAddUpToTheScore() throws {
        let parts = Scoring.recoveryParts(hrv: 66, rhr: 52, sleep: 90, hrvBase: 60, rhrBase: 54)
        let total = parts.reduce(0) { $0 + $1.weight * $1.value }
        XCTAssertEqual(try XCTUnwrap(Scoring.recoveryScore(hrv: 66, rhr: 52, sleep: 90, hrvBase: 60, rhrBase: 54)), total, accuracy: 0.001)
    }

    // MARK: Chỉ số rút từ mẫu gốc

    private func report(day: Date? = nil, now: Date? = nil, sleep: [SleepSegment] = [], heart: [HeartRatePoint] = [], hrv: [Double] = [], past: [DailySummary] = []) -> DayReport {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let day = day ?? self.day
        let points = hrv.enumerated().map { VitalPoint(date: day.addingTimeInterval(Double($0) * 3600), value: $1) }
        let snapshot = HealthSnapshot(
            dailies: past + [DailySummary(day: day, hrvAvgMs: hrv.isEmpty ? nil : hrv.reduce(0, +) / Double(hrv.count))],
            heartRate: heart, sleep: sleep, vitals: [.hrv: points])
        return DayReport(day: day, snapshot: snapshot, now: now ?? day.addingTimeInterval(86400), maxHR: 197, calendar: calendar)
    }

    /// Lúc 9:10 thì giá trị cuối phải nằm ở giờ 9, không phải giờ 10.
    func testEnergyIsNotDrawnInTheFuture() throws {
        let r = report(now: at(9 + 1.0 / 6), heart: (0..<540).map { HeartRatePoint(date: at(Double($0) / 60), bpm: 70) })
        XCTAssertEqual(try XCTUnwrap(r.energy.last { $0.value != nil }).hour, 9)
    }

    func testNightLowIgnoresASingleLowSample() throws {
        let night = [SleepSegment(start: at(-1), end: at(3), stage: .core), SleepSegment(start: at(3), end: at(6), stage: .deep)]
        // 60 bpm, riêng 4:00–5:00 là 50; một mẫu nhiễu 35 lúc 0:30.
        let heart = (-60..<360).map { m in HeartRatePoint(date: at(Double(m) / 60), bpm: m == 30 ? 35 : (240..<300).contains(m) ? 50 : 60) }
        let r = report(sleep: night, heart: heart), low = try XCTUnwrap(r.nightLow)
        XCTAssertEqual(low.bpm, 50, accuracy: 0.001)
        XCTAssertEqual(low.start, at(4))
        XCTAssertEqual(try XCTUnwrap(r.stageHeart[.deep]), (120 * 60 + 60 * 50) / 180, accuracy: 0.1)
        XCTAssertLessThan(try XCTUnwrap(r.sleep?.pulse.first?.hour), 0, "Phải có cả nhịp tim trước nửa đêm")
    }

    func testHeartRateRecovery() throws {
        let end = at(18)
        let heart = [(-10.0, 160.0), (55, 130), (118, 110)].map { HeartRatePoint(date: end.addingTimeInterval($0.0), bpm: $0.1) }
        let workout = WorkoutEntry(id: "a", kind: .running, start: at(17), end: end)
        let drop = try XCTUnwrap(report(heart: heart).heartRateRecovery(workout))
        XCTAssertEqual([drop.end, drop.one, drop.two], [160, 30, 50])
        XCTAssertNil(report(heart: [heart[0]]).heartRateRecovery(workout), "Thiếu mẫu sau khi dừng thì không đoán")
    }

    func testRecoveryErrorNeedsThreeSamples() throws {
        let past = (1...5).map { DailySummary(day: at(Double(-24 * $0)), hrvAvgMs: 60) }
        XCTAssertNil(report(hrv: [50, 70], past: past).recoveryError)
        // sd 10, n 3: 10/√3 ÷ 60 × 150 = 14,4 điểm khi chỉ có HRV.
        XCTAssertEqual(try XCTUnwrap(report(hrv: [50, 60, 70], past: past).recoveryError).points, 14.43, accuracy: 0.01)
    }

    func testSleepRegularity() throws {
        func nights(_ shift: (Int) -> Double, count: Int = 7) -> [DayReport] {
            (0..<count).map { i in
                let d = at(Double(24 * i)), start = d.addingTimeInterval(shift(i) * 3600)
                return report(day: d, sleep: [SleepSegment(start: start, end: start.addingTimeInterval(8 * 3600), stage: .core)])
            }
        }
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        XCTAssertEqual(SleepRegularity.index(nights { _ in -1 }, calendar: utc), 100)
        // Lệch 2 giờ mỗi đêm: 4 trong 24 giờ khác nhau, SRI = −100 + 200 × 20/24.
        XCTAssertEqual(try XCTUnwrap(SleepRegularity.index(nights { $0 % 2 == 0 ? -1 : 1 }, calendar: utc)), 66.67, accuracy: 0.01)
        XCTAssertNil(SleepRegularity.index(nights({ _ in -1 }, count: 5), calendar: utc))
    }
}
