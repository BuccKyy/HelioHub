import XCTest
@testable import HelioHub

final class WidgetTests: XCTestCase {
    private let calendar = Calendar.current

    private func report(_ now: Date) async throws -> DayReport {
        let snapshot = try await MockHealthDataProvider().snapshot(days: 14, now: now, calendar: calendar)
        return DayReport(day: now, snapshot: snapshot, now: now, maxHR: 197, calendar: calendar)
    }

    /// Widget phải hiện đúng số của app, và đọc lại được sau khi lưu.
    func testSnapshotMatchesTheReportAndSurvivesSaving() async throws {
        let now = calendar.startOfDay(for: Date()).addingTimeInterval(20 * 3600)
        let report = try await report(now)
        let widget = WidgetSnapshot(report: report, updated: now, isSample: true, maxHR: 197)
        XCTAssertNotNil(widget.recovery)
        XCTAssertEqual(widget.recovery, report.scores.recovery)
        XCTAssertEqual(widget.energy, report.scores.energyCurrent)
        XCTAssertEqual(widget.hours.count, 24)
        let file = FileManager.default.temporaryDirectory.appending(path: "\(UUID()).json")
        defer { try? FileManager.default.removeItem(at: file) }
        widget.save(to: file)
        XCTAssertEqual(WidgetSnapshot.load(from: file)?.day, widget.day)
        XCTAssertEqual(WidgetSnapshot.load(from: file)?.hours.compactMap { $0 }.count, widget.hours.compactMap { $0 }.count)
    }

    func testYesterdayNeverLooksLikeToday() async throws {
        let now = calendar.startOfDay(for: Date()).addingTimeInterval(20 * 3600)
        let widget = WidgetSnapshot(report: try await report(now), updated: now, isSample: true, maxHR: 197)
        XCTAssertEqual(widget.valid(on: now), widget)
        XCTAssertTrue(widget.valid(on: now.addingTimeInterval(5 * 3600)).isEmpty)
    }

    /// Nhịp trực tiếp chỉ lấp phút trống; phút đã có trong Apple Health giữ nguyên.
    func testLiveMinutesOnlyFillGaps() {
        let t = LiveLog.minute(of: Date())
        let health = HealthSnapshot(heartRate: [HeartRatePoint(date: t.addingTimeInterval(20), bpm: 70)])
        let merged = LiveLog(minutes: [t: 99, t.addingTimeInterval(60): 100, t.addingTimeInterval(-60): 98]).merged(into: health)
        XCTAssertEqual(merged.heartRate.map(\.bpm), [98, 70, 100])
    }

    func testMonitorReportsMinuteAverages() {
        let monitor = LiveHeartMonitor(defaults: UserDefaults(suiteName: "live-\(UUID())")!)
        var points: [HeartRatePoint] = []
        monitor.onMinute = { points.append($0) }
        let t = LiveLog.minute(of: Date())
        for (offset, bpm) in [(1.0, 90), (2, 100), (61, 120)] as [(Double, UInt8)] {
            monitor.receive(Data([0, bpm]), at: t.addingTimeInterval(offset))
        }
        XCTAssertEqual(points.map(\.bpm), [95])
        XCTAssertEqual(points.first?.date, t)
        monitor.suspend()
        XCTAssertEqual(points.map(\.bpm), [95, 120])
    }
}
