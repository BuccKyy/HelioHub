import XCTest
@testable import HelioHub

final class DaylightTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh")!
        return calendar
    }
    private func at(_ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 25, hour: hour, minute: minute))!
    }

    func testEveryHourHasItsLight() {
        let expected: [(Int, Daylight)] = [(0, .night), (4, .night), (5, .dawn), (7, .morning), (10, .morning), (11, .noon), (13, .noon), (14, .afternoon), (16, .afternoon), (17, .dusk), (19, .night), (23, .night)]
        for (hour, light) in expected { XCTAssertEqual(Daylight(at(hour), calendar: calendar), light, "\(hour)h") }
    }

    func testSunAndMoonStayOnTheirPath() {
        for minute in stride(from: 0, to: 1440, by: 7) {
            let progress = Daylight.progress(at(minute / 60, minute % 60), calendar: calendar)
            XCTAssertTrue((0..<1).contains(progress), "phút \(minute)")
        }
        XCTAssertEqual(Daylight.progress(at(12), calendar: calendar), 0.5, accuracy: 0.001)
        XCTAssertEqual(Daylight.progress(at(0), calendar: calendar), 0.5, accuracy: 0.001)
    }
}
