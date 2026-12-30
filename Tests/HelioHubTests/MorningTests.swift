import XCTest
@testable import HelioHub

final class MorningTests: XCTestCase {
    /// Ảnh mặc định không được lộ số đo.
    func testMoodHasNoNumbers() {
        for reason in [MorningNote.Reason.tired, .shortSleep, .fastHeart, .ready, .steady] {
            XCTAssertNil(reason.mood.rangeOfCharacter(from: .decimalDigits), reason.rawValue)
        }
    }

    private func reason(_ recovery: Double?, asleep: Double? = nil, usual: Double? = nil, resting: Double? = nil, base: Double? = nil) -> MorningNote.Reason? {
        MorningNote(recovery: recovery, asleep: asleep, usualSleep: usual, resting: resting, restingBase: base)?.reason
    }

    func testRules() {
        XCTAssertNil(reason(nil), "Không có số thì không nói gì")
        XCTAssertNil(reason(nil, resting: 70, base: 60))
        XCTAssertEqual(reason(33.9, asleep: 300, usual: 450), .tired)
        XCTAssertEqual(reason(34), .steady)
        XCTAssertEqual(reason(67, asleep: 300, usual: 450), .ready)
        XCTAssertEqual(reason(50, asleep: 420, usual: 450), .shortSleep)
        XCTAssertEqual(reason(50, asleep: 421, usual: 450), .steady)
        XCTAssertEqual(reason(50, asleep: 300), .steady, "Chưa đủ đêm để so thì không kết luận ngủ ít")
        XCTAssertEqual(reason(50, resting: 63, base: 60), .fastHeart)
        XCTAssertEqual(reason(50, resting: 62, base: 60), .steady)
        XCTAssertEqual(reason(nil, asleep: 430), .steady)
    }

    /// Đánh dấu thì nhớ qua lần mở sau và cộng đúng một ngày; bỏ đánh dấu thì trả lại như cũ.
    @MainActor func testCareIsRememberedAndUndone() async throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "care-\(UUID().uuidString)"))
        defaults.set("mock", forKey: "source")
        let model = DashboardViewModel(defaults: defaults)
        await model.refresh()
        XCTAssertNotNil(model.morningNote)
        let before = model.growth
        // Rồng và Lân chỉ được chấm khi ngày đã xong, nên hôm nay chắc chắn chưa có.
        model.toggleCare(.steady)
        XCTAssertEqual(model.careDone, .steady)
        XCTAssertEqual(model.growth.total(.qilin), before.total(.qilin) + 1)
        XCTAssertEqual(DashboardViewModel(defaults: defaults).careDone, .steady)
        model.toggleCare(.steady)
        XCTAssertNil(model.careDone)
        XCTAssertEqual(model.growth, before)
        // Ngày vốn đã tốt nhờ số đo thì đánh dấu rồi bỏ cũng không làm mất.
        for reason in [MorningNote.Reason.tired, .shortSleep, .ready] {
            model.toggleCare(reason); model.toggleCare(reason)
            XCTAssertEqual(model.growth, before, reason.rawValue)
        }
    }

    func testCareCountsAsAGoodDay() {
        let calendar = Calendar.current, today = calendar.startOfDay(for: Date())
        var growth = Growth()
        growth.care(.turtle, on: today, isDone: true, calendar: calendar)
        XCTAssertEqual(growth.recent(.turtle, today: today), 1)
        growth.care(.turtle, on: today, isDone: false, calendar: calendar)
        XCTAssertEqual(growth.total(.turtle), 0)
    }
}
