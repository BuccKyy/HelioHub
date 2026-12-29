import XCTest
@testable import HelioHub

final class BeastTests: XCTestCase {
    private let calendar = Calendar.current
    private lazy var today = calendar.startOfDay(for: Date())
    private func day(_ back: Int) -> Date { calendar.date(byAdding: .day, value: -back, to: today)! }

    /// Một đêm ngủ tám tiếng, đủ Deep và REM.
    private func night(_ back: Int) -> DayReport {
        let start = day(back).addingTimeInterval(-2 * 3600)
        let parts: [(SleepStage, Double)] = [(.core, 280), (.deep, 90), (.rem, 110)]
        var at = start
        let sleep = parts.map { stage, minutes in
            defer { at += minutes * 60 }
            return SleepSegment(start: at, end: at + minutes * 60, stage: stage)
        }
        return DayReport(day: day(back), snapshot: HealthSnapshot(sleep: sleep), now: Date(), maxHR: 197, calendar: calendar)
    }

    /// Hàng lệch độ dài sẽ làm méo cả bản 2D lẫn bản khối 3D; cao quá thì bị cắt trong widget.
    func testSpritesAreRectangular() {
        for beast in Beast.allCases {
            for form in Look.names.indices {
                let rows = beast.rows(form: form)
                XCTAssertEqual(Set(rows.map(\.count)), [Beast.width], "\(beast.name) \(form)")
                XCTAssertLessThanOrEqual(rows.count + beast.legLength, 14, "\(beast.name) \(form)")
                XCTAssertTrue(rows.joined().allSatisfy { ".BDLGAE".contains($0) }, "\(beast.name) \(form)")
            }
        }
    }

    func testGrowsWithGoodDaysAndCountsEachDayOnce() {
        var growth = Growth()
        XCTAssertEqual(growth.form(.turtle), 0)
        let nights = [1, 2, 3].map(night)
        growth.add(nights, today: today, calendar: calendar)
        growth.add(nights, today: today, calendar: calendar)
        XCTAssertEqual(growth.total(.turtle), 3)
        XCTAssertEqual(growth.form(.turtle), 1)
        XCTAssertEqual(growth.total(.phoenix), 0, "Không có Hồi phục thì không được cộng")
        XCTAssertTrue(growth.look(.turtle, today: today).hasAura, "3 ngày tốt trong 7 ngày")
        // Bỏ một hai ngày: hào quang vẫn sáng. Nghỉ cả tuần thì tắt nhưng dạng giữ nguyên.
        XCTAssertTrue(growth.look(.turtle, today: calendar.date(byAdding: .day, value: 2, to: today)!).hasAura)
        let later = calendar.date(byAdding: .day, value: 7, to: today)!
        XCTAssertEqual(growth.look(.turtle, today: later), Look(form: 1, hasAura: false))
    }

    func testStrainWaitsForTheDayToEnd() {
        let hard = (0..<90).map { HeartRatePoint(date: day(0).addingTimeInterval(Double($0) * 60), bpm: 170) }
        let report = DayReport(day: today, snapshot: HealthSnapshot(heartRate: hard), now: day(0).addingTimeInterval(7200), maxHR: 197, calendar: calendar)
        XCTAssertGreaterThan(report.scores.strain ?? 0, 45)
        XCTAssertFalse(Growth.isGood(.dragon, report, isFinished: false))
        XCTAssertTrue(Growth.isGood(.dragon, report, isFinished: true))
    }

    /// Lần đầu lên thẳng dạng; các lần sau báo tiến hóa; mở lại app vẫn nhớ.
    @MainActor func testModelRemembersGrowth() async throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "beast-\(UUID().uuidString)"))
        defaults.set("mock", forKey: "source")
        let model = DashboardViewModel(defaults: defaults)
        await model.refresh()
        XCTAssertTrue(model.evolutions.isEmpty)
        print("GROWTH", Beast.allCases.map { "\($0.name) \(model.growth.total($0))" })
        print("SCORES", model.reports.map { r in Beast.allCases.map { $0.score(in: r).map { Int($0) } ?? -1 } })
        XCTAssertGreaterThan(model.growth.total(.turtle), 0)
        XCTAssertEqual(DashboardViewModel(defaults: defaults).growth, model.growth)
        XCTAssertEqual(model.widget?.growth, model.growth)

        defaults.set(try JSONEncoder().encode(Growth()), forKey: "growth.mock")
        await model.refresh()
        XCTAssertFalse(model.evolutions.isEmpty)
        XCTAssertTrue(model.evolutions.allSatisfy { $0.form > 0 })
    }
}
