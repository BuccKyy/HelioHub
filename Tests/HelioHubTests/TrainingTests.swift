import XCTest
@testable import HelioHub

final class TrainingTests: XCTestCase {
    private let start = Date(timeIntervalSinceReferenceDate: 800_000_000)
    private func session(_ bpms: [Double], every seconds: Double = 60, minutes: Double? = nil) -> TrainingSession {
        let length = minutes ?? Double(bpms.count) * seconds / 60
        return TrainingSession(
            entry: WorkoutEntry(id: "s", kind: .basketball, start: start, end: start.addingTimeInterval(length * 60)),
            heartRate: bpms.enumerated().map { HeartRatePoint(date: start.addingTimeInterval(Double($0.offset) * seconds), bpm: $0.element) })
    }

    func testSurgesUseTwoThresholds() throws {
        // Tối đa 200: bứt từ 160, chỉ hết khi dưới 150. 155 và 158 ở giữa không cắt đôi lần bứt.
        let s = try XCTUnwrap(SessionStats(session([120, 165, 155, 158, 170, 140, 130, 162, 145, 120]), maxHR: 200))
        XCTAssertEqual(s.surges.map(\.minutes), [4, 1])
        XCTAssertEqual(s.surges.map(\.peak), [170, 162])
        XCTAssertEqual(s.longestSurge?.peak, 170)
        XCTAssertEqual(s.peak.bpm, 170)
    }

    func testSignalLossEndsASurge() throws {
        let entry = WorkoutEntry(id: "g", kind: .running, start: start, end: start.addingTimeInterval(3600))
        let points = [(0.0, 170.0), (1, 172), (40, 171), (41, 120)].map { HeartRatePoint(date: start.addingTimeInterval($0.0 * 60), bpm: $0.1) }
        let s = try XCTUnwrap(SessionStats(TrainingSession(entry: entry, heartRate: points), maxHR: 200))
        XCTAssertEqual(s.surges.map(\.minutes), [1, 1])
    }

    func testZonesLoadAndQuartersMatchTheDayFormulas() throws {
        let made = session([100, 100, 130, 130, 150, 150, 185, 185])
        let s = try XCTUnwrap(SessionStats(made, maxHR: 200, restingHR: 50))
        XCTAssertEqual(s.measuredMinutes, 8, accuracy: 1e-9)
        XCTAssertEqual(s.zoneMinutes[4], 2, accuracy: 1e-9)
        XCTAssertEqual(s.load, Scoring.strainLoad(samples: made.during, activeCalories: nil, maxHR: 200).zones, accuracy: 1e-9)
        XCTAssertEqual(s.quarters, [100, 130, 150, 185])
        XCTAssertEqual(try XCTUnwrap(s.reserve), (141.25 - 50) / 150 * 100, accuracy: 1e-9)
    }

    func testHeartRateDropNeedsSamplesAfterTheEnd() throws {
        let without = try XCTUnwrap(SessionStats(session([150, 160], minutes: 1), maxHR: 200))
        XCTAssertNil(without.drop.one)
        let with = try XCTUnwrap(SessionStats(session([150, 160, 135, 120], minutes: 1), maxHR: 200))
        XCTAssertEqual(with.drop.one, 25)
        XCTAssertEqual(with.drop.two, 40)
    }

    func testTooLittleDataGivesNoNumbers() {
        XCTAssertNil(SessionStats(session([]), maxHR: 200))
        XCTAssertNil(SessionStats(session([120]), maxHR: 200))
        let empty = HeartRing(session([], minutes: 30), count: 60)
        XCTAssertTrue(empty.bars.allSatisfy { $0 == nil })
        XCTAssertNil(empty.peakIndex)
    }

    func testRingKeepsThePeakAndLeavesLongGapsEmpty() throws {
        let entry = WorkoutEntry(id: "r", kind: .strength, start: start, end: start.addingTimeInterval(3600))
        let points = [(0.0, 100.0), (1, 120), (30, 140), (31, 181), (31.5, 150), (59, 110)].map { HeartRatePoint(date: start.addingTimeInterval($0.0 * 60), bpm: $0.1) }
        let ring = HeartRing(TrainingSession(entry: entry, heartRate: points), count: 60)
        XCTAssertEqual(ring.peakIndex, 31)
        XCTAssertEqual(ring.bars[31], 181)
        XCTAssertNil(ring.bars[15])
        XCTAssertEqual(ring.bars[0], 100)
    }

    func testStoryNeverClaimsEffortThatDidNotHappen() throws {
        let easy = try XCTUnwrap(SessionStats(session([110, 112, 115, 111]), maxHR: 200))
        XCTAssertTrue(easy.story.contains("nhẹ"))
        let hard = try XCTUnwrap(SessionStats(session([170, 175, 172, 120]), maxHR: 200))
        XCTAssertTrue(hard.story.contains("Bứt lên 1 lần"))
    }

    func testDenserSamplesWin() {
        let sparse = session([120, 130, 140], every: 60)
        let dense = (0..<30).map { HeartRatePoint(date: start.addingTimeInterval(Double($0) * 5), bpm: 125) }
        XCTAssertEqual(sparse.denser(dense).during.count, 30)
        XCTAssertEqual(sparse.denser([]).during.count, 3)
    }

    func testMockSessionsGoBackFurtherThanTheDashboard() async throws {
        let calendar = Calendar(identifier: .gregorian)
        let all = try await MockHealthDataProvider().sessions(days: 28, now: start, calendar: calendar)
        XCTAssertGreaterThan(all.count, 20)
        XCTAssertEqual(all.map(\.entry.start), all.map(\.entry.start).sorted(by: >))
        XCTAssertTrue(all.allSatisfy { SessionStats($0, maxHR: 192) != nil })
    }

    func testChosenSportReplacesTheOneZeppLost() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "training-tests"))
        defaults.removePersistentDomain(forName: "training-tests")
        let entry = WorkoutEntry(id: "x", kind: .other("Buổi tập"), start: start, end: start.addingTimeInterval(60))
        XCTAssertEqual(SportChoice.apply(to: [entry], from: defaults)[0].kind, .other("Buổi tập"))
        SportChoice.save("Bóng rổ", for: "x", in: defaults)
        XCTAssertEqual(SportChoice.apply(to: [entry], from: defaults)[0].kind, .basketball)
    }
}
