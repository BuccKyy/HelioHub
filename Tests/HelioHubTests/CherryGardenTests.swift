import XCTest
@testable import HelioHub

final class CherryGardenTests: XCTestCase {
    private let utc = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }()
    private func recent(_ raw: String, _ day: String) -> Int {
        CherryDays.recent(raw, now: ISO8601DateFormatter().date(from: "\(day)T12:00:00Z")!, calendar: utc)
    }

    /// Bỏ vài ngày không về 0; chỉ ngày quá 3 tuần mới thôi tính.
    func testMissedDaysDoNotResetTheTree() {
        let raw = "2026-12-25,2026-12-29,2026-12-30,2026-12-31,2027-01-01"
        XCTAssertEqual(recent(raw, "2027-01-01"), 5)
        XCTAssertEqual(recent(raw, "2027-01-04"), 5)
        XCTAssertEqual(recent(raw, "2027-01-15"), 4)
        XCTAssertEqual(recent(raw, "2027-02-01"), 0)
        XCTAssertEqual(recent("", "2027-01-01"), 0)
    }

    /// Một ngày đã hái là một trái, nằm trong tán, và trái cũ không đổi chỗ khi thêm ngày.
    func testOneFruitPerDay() {
        for total in [0, 3, 10, 30] {
            for days in 0...CherryTree.mostFruits {
                let tree = CherryTree(total: max(total, days), recent: days)
                XCTAssertEqual(tree.fruits.count, days)
                XCTAssertTrue(tree.fruits.allSatisfy(tree.covers))
                let next = CherryTree(total: max(total, days), recent: days + 1)
                XCTAssertEqual(Array(next.fruits.prefix(days)), tree.fruits)
            }
        }
        XCTAssertEqual(CherryTree(total: 90, recent: 90).fruits.count, CherryTree.mostFruits)
    }

    /// Nghỉ lâu thì hết trái chứ cây không nhỏ lại.
    func testTreeNeverShrinks() {
        XCTAssertEqual(CherryTree(total: 40, recent: 0).stage, 3)
        XCTAssertEqual([0, 2, 3, 9, 10, 29, 30].map { CherryTree(total: $0, recent: 0).stage }, [0, 0, 1, 1, 2, 2, 3])
    }
}
