import XCTest
@testable import HelioHub

final class QuickLogTests: XCTestCase {
    /// Hay ghi nhất đứng trước, chưa ghi gì thì theo thứ tự mặc định, và chạm hôm nay không làm nút đổi chỗ.
    func testFrequentHabitsStayPutWhileLoggingToday() {
        let calendar = Calendar(identifier: .gregorian), today = calendar.startOfDay(for: Date(timeIntervalSince1970: 1_800_000_000))
        var journal = Journal()
        XCTAssertEqual(journal.frequent(3, before: today, calendar), [.coffee, .alcohol, .stress])
        for back in 1...4 {
            journal[calendar.date(byAdding: .day, value: -back, to: today)!, calendar] = back < 3 ? [.nap, .screen] : [.screen]
        }
        let usual = journal.frequent(3, before: today, calendar)
        XCTAssertEqual(usual, [.screen, .nap, .coffee])
        journal[today, calendar] = [.alcohol, .relax, .stress]
        XCTAssertEqual(journal.frequent(3, before: today, calendar), usual)
    }

    func testTopClearInsightPicksStrongestSignalAndIgnoresNoise() {
        let calendar = Calendar(identifier: .gregorian)
        let today = calendar.startOfDay(for: Date(timeIntervalSince1970: 1_800_000_000))
        var journal = Journal()
        var history = History()

        func report(back: Int, rhr: Double) -> DayReport {
            let d = calendar.date(byAdding: .day, value: -back, to: today)!
            return DayReport(
                day: d,
                snapshot: HealthSnapshot(dailies: [DailySummary(day: d, restingHR: rhr)]),
                now: d.addingTimeInterval(86_399),
                maxHR: 197,
                calendar: calendar
            )
        }

        // Too few nights (4 per group < 5) -> nil
        var early: [DayReport] = []
        for back in 1...8 {
            let day = calendar.date(byAdding: .day, value: -back, to: today)!
            journal[day, calendar] = back % 2 == 0 ? [.coffee] : []
            early.append(report(back: back - 1, rhr: back % 2 == 0 ? 62 : 52))
        }
        history.add(early, calendar: calendar)
        XCTAssertNil(journal.topClearInsight(history: history, today: today, calendar: calendar))

        // 16 nights (8 per group) with clear restingHR difference -> coffee -> restingHR
        var later: [DayReport] = []
        for back in 9...16 {
            let day = calendar.date(byAdding: .day, value: -back, to: today)!
            let hasCoffee = back % 2 == 0
            journal[day, calendar] = hasCoffee ? [.coffee] : []
            later.append(report(back: back - 1, rhr: hasCoffee ? Double(62 + (back % 4 == 0 ? 1 : 0)) : Double(52 + (back % 3 == 0 ? 1 : 0))))
        }
        history.add(later, calendar: calendar)
        let top = journal.topClearInsight(history: history, today: today, calendar: calendar)
        XCTAssertEqual(top?.label, Habit.coffee.name)
        XCTAssertEqual(top?.outcome, .restingHR)
        XCTAssertTrue(top?.effect.isClear ?? false)
    }

    func testCSVExportsCustomHabitsWithEscaping() {
        let calendar = Calendar(identifier: .gregorian)
        let day = calendar.startOfDay(for: Date(timeIntervalSince1970: 1_800_000_000))
        var journal = Journal()
        journal.addCustom("Tea, green")
        journal.toggleCustom("Tea, green", on: day, calendar)
        let csv = journal.csv
        XCTAssertTrue(csv.contains("\"Tea, green\""))
        let lines = csv.split(separator: "\n")
        XCTAssertEqual(lines.count, 2)
        XCTAssertTrue(lines[1].hasSuffix(",1"))
    }
}
