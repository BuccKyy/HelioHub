import XCTest
@testable import HelioHub

final class LabAndHeartTests: XCTestCase {
    private let day = Date(timeIntervalSinceReferenceDate: 0)
    private func at(_ minute: Double) -> Date { day.addingTimeInterval(minute * 60) }

    private func night(_ parts: [(SleepStage, Double)]) -> SleepSummary {
        var t = 0.0
        let segments = parts.map { stage, minutes in
            defer { t += minutes }
            return SleepSegment(start: at(t), end: at(t + minutes), stage: stage)
        }
        let stages = Scoring.stageMinutes(segments), asleep = Scoring.asleepMinutes(stages)
        return SleepSummary(
            minutes: stages, asleepMinutes: asleep, efficiency: asleep / t * 100, bedtime: at(0), wake: at(t),
            timeline: Scoring.timeline(segments), heartRate: [], pulse: [])
    }

    func testLatencyAndWasoExcludeEachOther() {
        let s = night([(.inBed, 10), (.awake, 5), (.core, 100), (.awake, 12), (.deep, 50), (.rem, 40), (.awake, 7)])
        XCTAssertEqual(s.latencyMinutes, 15)
        XCTAssertEqual(s.wasoMinutes, 12)  // không tính lúc chưa ngủ và lúc đã dậy hẳn
        XCTAssertEqual(s.architecture.compactMap(\.value).reduce(0, +), 100, accuracy: 1e-9)
        // Không có giờ lên giường thì là "chưa có", không phải 0 phút.
        XCTAssertNil(night([(.core, 60)]).latencyMinutes)
    }

    func testFlagsUseTheShownNumber() {
        XCTAssertEqual(Reference.efficiency.flag(84.6), .within)
        XCTAssertEqual(Reference.efficiency.flag(84.4), .low)
        XCTAssertEqual(Reference.waso.flag(21), .high)
        XCTAssertEqual(Reference.spo2.flag(94.94, digits: 1), .low)
        XCTAssertEqual(Reference.spo2.flag(94.96, digits: 1), .within)
    }

    func testHeartSummaryWeighsByTime() throws {
        // 100 phút ở 60 bpm (mẫu 5 phút) rồi 20 phút ở 180 bpm (mẫu 1 phút).
        let points = (0..<20).map { HeartRatePoint(date: at(Double($0) * 5), bpm: 60) }
            + (0..<20).map { HeartRatePoint(date: at(100 + Double($0)), bpm: 180) }
        let h = try XCTUnwrap(HeartSummary(samples: points, day: day, wake: at(0), workouts: [
            WorkoutEntry(id: "w", kind: .running, start: at(100), end: at(120)),
        ], maxHR: 200))
        XCTAssertEqual(h.mean, 80, accuracy: 1e-9)
        XCTAssertEqual(h.zoneMinutes, [20, 0, 0, 0, 0])
        XCTAssertEqual(h.belowZones, 100)
        XCTAssertEqual(h.awakeMean, 60)
        XCTAssertEqual(h.hours.map(\.hour), [0, 1])
        let deepSleep = HeartSummary(samples: [HeartRatePoint(date: at(0), bpm: 36)], day: day, wake: nil, workouts: [], maxHR: 200)
        XCTAssertEqual(deepSleep?.axis, 32...130)
        XCTAssertNil(HeartSummary(samples: [], day: day, wake: nil, workouts: [], maxHR: 200))
    }
}
