import HealthKit
import XCTest
@testable import HelioHub

final class ScoringTests: XCTestCase {
    private let t0 = Date(timeIntervalSinceReferenceDate: 0)
    private func at(_ minute: Double) -> Date { t0.addingTimeInterval(minute * 60) }
    private func seg(_ a: Double, _ b: Double, _ stage: SleepStage) -> SleepSegment {
        SleepSegment(start: at(a), end: at(b), stage: stage)
    }
    private func hr(_ bpm: Double, minutes: Int) -> [HeartRatePoint] {
        (0..<minutes).map { HeartRatePoint(date: at(Double($0)), bpm: bpm) }
    }

    // MARK: Sleep

    func testOverlappingSegmentsAreCountedOnce() {
        let m = Scoring.stageMinutes([seg(0, 480, .inBed), seg(0, 200, .core), seg(100, 200, .deep), seg(200, 210, .awake)])
        XCTAssertEqual(m, [.deep: 100, .rem: 0, .core: 100, .awake: 10, .inBed: 270])
    }

    func testSleepScore() throws {
        let ideal: [SleepStage: Double] = [.core: 288, .deep: 90, .rem: 102, .awake: 10]
        XCTAssertEqual(Scoring.sleepScore(ideal), 100)
        XCTAssertLessThan(try XCTUnwrap(Scoring.sleepScore(ideal.merging([.core: 168]) { $1 })), 95)
        XCTAssertLessThan(try XCTUnwrap(Scoring.sleepScore(ideal.merging([.awake: 80]) { $1 })), 100)
        // Giai đoạn ngủ không đổi điểm; giờ giấc thất thường thì trừ, và không bao giờ quá 17,5 điểm.
        XCTAssertEqual(Scoring.sleepScore([.core: 480, .awake: 10]), 100)
        XCTAssertEqual(Scoring.sleepScore(ideal, regularity: 90), 100)
        XCTAssertEqual(try XCTUnwrap(Scoring.sleepScore(ideal, regularity: 20)), 82.5, accuracy: 1e-9)
        XCTAssertNil(Scoring.sleepScore([:]))
        XCTAssertNil(Scoring.sleepScore(Scoring.stageMinutes([seg(0, 480, .inBed)])))
    }

    // MARK: Recovery

    func testRecoveryDirectionAndMissingValues() throws {
        let base = try XCTUnwrap(Scoring.recoveryScore(hrv: 60, rhr: 55, sleep: 70, hrvBase: 60, rhrBase: 55))
        let better = try XCTUnwrap(Scoring.recoveryScore(hrv: 72, rhr: 52, sleep: 90, hrvBase: 60, rhrBase: 55))
        let worse = try XCTUnwrap(Scoring.recoveryScore(hrv: 48, rhr: 60, sleep: 50, hrvBase: 60, rhrBase: 55))
        XCTAssertEqual(base, 70, accuracy: 1e-9)
        XCTAssertGreaterThan(better, base)
        XCTAssertLessThan(worse, base)
        XCTAssertNil(Scoring.recoveryScore(hrv: nil, rhr: nil, sleep: 90, hrvBase: 60, rhrBase: 55))
        XCTAssertNil(Scoring.recoveryScore(hrv: 60, rhr: 55, sleep: 90, hrvBase: nil, rhrBase: nil))
        XCTAssertNil(Scoring.recoveryScore(hrv: 60, rhr: 55, sleep: 90, hrvBase: 0, rhrBase: 0))
        XCTAssertEqual(Scoring.recoveryScore(hrv: 60, rhr: nil, sleep: nil, hrvBase: 60, rhrBase: 55), 70)
    }

    func testBaselineNeedsThreeDays() {
        XCTAssertNil(Scoring.baseline([60, nil, 62]))
        XCTAssertEqual(Scoring.baseline([60, nil, 62, 64]), 62)
        XCTAssertEqual(Scoring.baseline([60, 61, 63, 70]), 62)
    }

    // MARK: Strain

    func testStrainIsMonotonicAndBounded() throws {
        func score(_ bpm: Double, _ minutes: Int, _ kcal: Double? = nil) throws -> Double {
            try XCTUnwrap(Scoring.strainScore(samples: hr(bpm, minutes: minutes), activeCalories: kcal, maxHR: 197))
        }
        XCTAssertNil(Scoring.strainScore(samples: [], activeCalories: nil, maxHR: 197))
        XCTAssertEqual(try score(60, 60), 0)
        XCTAssertGreaterThan(try score(180, 60), try score(125, 60))
        XCTAssertLessThanOrEqual(try score(185, 1400, 3000), 100)
        XCTAssertTrue((0.1..<30).contains(try score(60, 0, 600)))
        XCTAssertEqual(Scoring.strain21(100), 21)
    }

    // MARK: Energy

    private func energy(
        now: Double = 1440, recovery: Double? = 80, hourly: Double? = 70, workouts: [(start: Date, end: Date)] = []
    ) -> [Double?] {
        Scoring.energySeries(
            dayStart: t0, now: at(now), wake: at(360), recovery: recovery,
            hourlyHR: Array(repeating: hourly, count: 24), restingHR: 55, workouts: workouts).map(\.value)
    }

    func testEnergy() throws {
        let series = energy()
        XCTAssertEqual(series.count, 24)
        XCTAssertTrue(series[..<6].allSatisfy { $0 == nil })
        let awake = series[6...].compactMap { $0 }
        XCTAssertEqual(awake, awake.sorted(by: >))
        XCTAssertTrue(energy(now: 750)[13...].allSatisfy { $0 == nil })
        XCTAssertLessThan(try XCTUnwrap(energy(workouts: [(at(1080), at(1140))])[23]), try XCTUnwrap(series[23]))
        XCTAssertTrue((70..<75).contains(try XCTUnwrap(energy(recovery: nil)[6])))
        XCTAssertTrue(energy(recovery: nil, hourly: nil).allSatisfy { $0 == nil })
        for value in (energy(hourly: 180) + energy(recovery: 0) + energy(recovery: 100)).compactMap({ $0 }) {
            XCTAssertTrue((5...100).contains(value))
        }
        XCTAssertEqual(energy(hourly: 180)[23], 5)
    }

    func testClampNeverReturnsNaN() {
        XCTAssertEqual(Scoring.clamp(.nan), 0)
        XCTAssertEqual(Scoring.clamp(.infinity, 5...100), 5)
        XCTAssertEqual(Scoring.clamp(120), 100)
    }

    // MARK: Đối chiếu với Tests/scoring.py

    private struct Fixture: Decodable {
        struct Segment: Decodable { let start, end: Double; let stage: String }
        struct Regularity: Decodable { let nights: [[[Value]]]; let result: Double? }
        enum Value: Decodable {
            case minute(Double), stage(String)
            init(from d: any Decoder) throws {
                let c = try d.singleValueContainer()
                self = if let n = try? c.decode(Double.self) { .minute(n) } else { .stage(try c.decode(String.self)) }
            }
        }
        struct Sleep: Decodable { let regularity: Double?; let segments: [Segment]; let minutes: [String: Double]; let score: Double? }
        struct Recovery: Decodable { let args: [Double?]; let result: Double? }
        struct Baseline: Decodable { let values: [Double?]; let result: Double? }
        struct Strain: Decodable { let samples: [[Double]]; let kcal: Double?; let maxHR: Double; let result: Double? }
        struct Energy: Decodable {
            let now: Double, wake, recovery, rhr: Double?
            let hourly: [Double?], workouts: [[Double]], result: [Double?]
        }
        let regularity: [Regularity], sleep: [Sleep], recovery: [Recovery], baseline: [Baseline], strain: [Strain], energy: [Energy]
    }

    private func assertSame(_ a: Double?, _ b: Double?, _ what: String, line: UInt = #line) {
        switch (a, b) {
        case (nil, nil): break
        case let (a?, b?): XCTAssertEqual(a, b, accuracy: 1e-6, what, line: line)
        default: XCTFail("\(what): \(String(describing: a)) khác \(String(describing: b))", line: line)
        }
    }

    func testMatchesPython() throws {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "scoring_parity", withExtension: "json"))
        let f = try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url))
        func stage(_ name: String) throws -> SleepStage { try XCTUnwrap(name == "inbed" ? .inBed : SleepStage(rawValue: name)) }

        for (i, c) in f.sleep.enumerated() {
            let m = Scoring.stageMinutes(try c.segments.map { seg($0.start, $0.end, try stage($0.stage)) })
            for (name, value) in c.minutes { assertSame(m[try stage(name)], value, "minutes \(i)") }
            assertSame(Scoring.sleepScore(m, regularity: c.regularity), c.score, "sleep \(i)")
        }
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        for (i, c) in f.regularity.enumerated() {
            let nights = try c.nights.enumerated().compactMap { day, segments -> (Date, [SleepSegment])? in
                let timeline = Scoring.timeline(try segments.map { s in
                    guard case .minute(let a) = s[0], case .minute(let b) = s[1], case .stage(let name) = s[2] else { throw CocoaError(.coderInvalidValue) }
                    return seg(a, b, try stage(name))
                })
                return timeline.contains { $0.stage.isAsleep } ? (at(Double(day) * 1440), timeline) : nil
            }
            assertSame(SleepRegularity.index(nights, calendar: utc), c.result, "regularity \(i)")
        }
        for (i, c) in f.baseline.enumerated() { assertSame(Scoring.baseline(c.values), c.result, "baseline \(i)") }
        for (i, c) in f.recovery.enumerated() {
            let a = c.args
            assertSame(Scoring.recoveryScore(hrv: a[0], rhr: a[1], sleep: a[2], hrvBase: a[3], rhrBase: a[4]), c.result, "recovery \(i)")
        }
        for (i, c) in f.strain.enumerated() {
            let samples = c.samples.map { HeartRatePoint(date: at($0[0]), bpm: $0[1]) }
            assertSame(Scoring.strainScore(samples: samples, activeCalories: c.kcal, maxHR: c.maxHR), c.result, "strain \(i)")
        }
        for (i, c) in f.energy.enumerated() {
            let series = Scoring.energySeries(
                dayStart: t0, now: at(c.now), wake: c.wake.map(at), recovery: c.recovery, hourlyHR: c.hourly,
                restingHR: c.rhr, workouts: c.workouts.map { (at($0[0]), at($0[1])) })
            XCTAssertEqual(series.count, c.result.count)
            for (p, expected) in zip(series, c.result) { assertSame(p.value, expected, "energy \(i) giờ \(p.hour)") }
        }
        XCTAssertGreaterThan(f.sleep.count, 100)
    }

    // MARK: HealthKit

    func testUnspecifiedSleepOnlyFillsGaps() {
        let out = HealthKitProvider.segments([
            (at(0), at(480), .asleepUnspecified),  // bị giai đoạn chi tiết phủ lên
            (at(60), at(120), .asleepDeep),
            (at(700), at(760), .asleepUnspecified),
        ])
        let m = Scoring.stageMinutes(out)
        XCTAssertEqual(m[.deep], 60)
        XCTAssertEqual(m[.core], 60)
    }
}
