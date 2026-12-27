import XCTest
@testable import HelioHub

final class MotionDataTests: XCTestCase {
    private let day = Date(timeIntervalSinceReferenceDate: 0)
    private func at(_ minute: Double) -> Date { day.addingTimeInterval(minute * 60) }

    func testMarksAreFinerInWorkoutsAndBreakAtGaps() {
        let workout = WorkoutEntry(id: "w", kind: .basketball, start: at(60), end: at(90))
        let points = (0..<120).map { HeartRatePoint(date: at(Double($0)), bpm: 100) } + [HeartRatePoint(date: at(400), bpm: 70)]
        let marks = PulseMark.marks(from: points, dayStart: day, workouts: [workout])
        XCTAssertEqual(marks.filter(\.inWorkout).count, 30)
        XCTAssertEqual(marks.filter { !$0.inWorkout }.count, 12 + 6 + 1)
        XCTAssertEqual(marks.last?.run, 1)
        XCTAssertEqual(marks.map(\.hour), marks.map(\.hour).sorted())
        XCTAssertTrue(PulseMark.marks(from: [], dayStart: day, workouts: []).isEmpty)
    }

    func testReplayCoversTheWholeDay() throws {
        let points = (0..<288).map { HeartRatePoint(date: at(Double($0) * 5), bpm: 60 + Double($0 % 40)) }
        let replay = HeartReplay(PulseMark.marks(from: points, dayStart: day, workouts: []))
        XCTAssertEqual(try XCTUnwrap(replay.position(at: -1)).index, 0)
        XCTAssertEqual(try XCTUnwrap(replay.position(at: replay.duration + 5)).index, 287)
        var last = -1.0
        for step in 0...100 {
            let p = try XCTUnwrap(replay.position(at: replay.duration * Double(step) / 100))
            XCTAssertGreaterThan(p.hour, last)
            XCTAssertTrue((60...99).contains(p.bpm))
            last = p.hour
        }
        XCTAssertNil(HeartReplay([]).position(at: 1))
    }

    func testWorkoutsExplainTheStrainJump() async throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh")!
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 24, hour: 21))!
        let s = try await MockHealthDataProvider().snapshot(days: 14, now: now, calendar: calendar)
        let r = DayReport(day: now, snapshot: s, now: now, maxHR: 197, calendar: calendar)
        XCTAssertGreaterThan(try XCTUnwrap(r.scores.strain), try XCTUnwrap(r.strainWithoutWorkouts) + 30)
        XCTAssertGreaterThan(HeartReplay(r.pulse).duration, 5)
        XCTAssertLessThan(HeartReplay(r.pulse).duration, 15)
    }

    @MainActor func testNewWorkoutIsAnnouncedOnce() async throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: UUID().uuidString))
        defaults.set("mock", forKey: "source")
        let calendar = Calendar.current
        var now = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 24, hour: 17)))
        let model = DashboardViewModel(defaults: defaults, calendar: calendar, clock: { now })
        await model.refresh()
        XCTAssertNil(model.newWorkout)  // lần mở đầu tiên
        now = now.addingTimeInterval(4 * 3600)
        await model.refresh()
        XCTAssertEqual(model.newWorkout?.kind, .basketball)
        XCTAssertEqual(model.newWorkout?.exp, 90)
        model.dismissNewWorkout()
        await model.refresh()
        XCTAssertNil(model.newWorkout)
    }

    func testSleepTimelineIsContinuousAndMatchesTotals() async throws {
        let calendar = Calendar.current
        let now = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 24, hour: 21)))
        let s = try await MockHealthDataProvider().snapshot(days: 14, now: now, calendar: calendar)
        let sleep = try XCTUnwrap(DayReport(day: now, snapshot: s, now: now, maxHR: 197, calendar: calendar).sleep)
        for (a, b) in zip(sleep.timeline, sleep.timeline.dropFirst()) {
            XCTAssertLessThanOrEqual(a.end, b.start)
            XCTAssertFalse(a.stage == b.stage && a.end == b.start)
        }
        let total = sleep.timeline.reduce(0) { $0 + $1.end.timeIntervalSince($1.start) / 60 }
        XCTAssertEqual(total, sleep.minutes.values.reduce(0, +), accuracy: 1e-6)
        XCTAssertEqual(sleep.awakenings, 4)
        // Nhịp tim trong đêm phải gồm cả phần trước nửa đêm.
        XCTAssertLessThan(try XCTUnwrap(sleep.pulse.first).hour, 0)
        XCTAssertEqual(try XCTUnwrap(sleep.pulse.last).hour, sleep.hours.upperBound, accuracy: 0.2)
        XCTAssertNotNil(sleep.stage(at: 2))
    }

    func testClockWrapsBeforeMidnight() {
        XCTAssertEqual(Format.clock(hour: -2.25), "21:45")
        XCTAssertEqual(Format.clock(hour: 5.5), "05:30")
    }
}
