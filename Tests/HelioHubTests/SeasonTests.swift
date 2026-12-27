import XCTest
@testable import HelioHub

final class SeasonTests: XCTestCase {
    private let calendar = Calendar(identifier: .gregorian)
    private func date(_ month: Int, _ day: Int) -> Date { calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: 9))! }

    func testWornOnlyInDecemberAndOnlyIfAllowed() {
        XCTAssertFalse(Season.isFestive(date(11, 30), isAllowed: true, calendar: calendar))
        XCTAssertTrue(Season.isFestive(date(12, 1), isAllowed: true, calendar: calendar))
        XCTAssertTrue(Season.isFestive(date(12, 31), isAllowed: true, calendar: calendar))
        XCTAssertFalse(Season.isFestive(date(1, 1), isAllowed: true, calendar: calendar))
        XCTAssertFalse(Season.isFestive(date(12, 25), isAllowed: false, calendar: calendar))
    }

    func testGreetingFollowsTheDay() {
        XCTAssertEqual(Season.greeting(date(12, 20), name: "bạn", calendar: calendar), "Còn 5 ngày nữa là Giáng sinh, bạn.")
        XCTAssertEqual(Season.greeting(date(12, 25), name: "bạn", calendar: calendar), "Giáng sinh an lành, bạn.")
        XCTAssertEqual(Season.greeting(date(12, 28), name: "bạn", calendar: calendar), "Mùa lễ an lành, bạn.")
    }

    /// Mũ không được làm lệch hàng, và phải vừa ô vẽ cao 16 của widget.
    func testHatsFitEveryForm() {
        for beast in Beast.allCases {
            for form in Look.names.indices {
                let rows = beast.hatted(beast.rows(form: form))
                XCTAssertEqual(Set(rows.map(\.count)), [Beast.width], "\(beast.name) \(form)")
                XCTAssertLessThanOrEqual(rows.count + beast.legLength, 14, "\(beast.name) \(form)")
                XCTAssertEqual(rows.joined().filter { $0 == "W" }.count, 5, "\(beast.name) \(form)")
                XCTAssertTrue(rows.joined().contains("E"), "\(beast.name) \(form)")
            }
        }
    }
}
