import XCTest
@testable import HelioHub

final class CherryFeastTests: XCTestCase {
    private struct Seeded: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
    }
    private static let width = 330.0

    /// 1600 màn bốc thăm cố định hạt giống: mọi con, mọi kiểu, mọi dạng, cả khi chạm sát mép.
    private let all: [CherryFeast] = {
        var g = Seeded(state: 7)
        return (0..<1600).map { i in
            let home = Double.random(in: 24...306, using: &g)
            return CherryFeast(
                Beast.allCases[i / 4 % 4], style: CherryFeast.Style.allCases[i / 16 % 8], form: i / 128 % 4, home: home,
                target: min(330, max(0, home + .random(in: -160...160, using: &g))), rest: .random(in: 24...306, using: &g), width: width, sky: i % 2 == 0 ? 96 : 215,
                source: i % 4 < 2 ? nil : .init(x: .random(in: 180...260, using: &g), y: .random(in: 66...135, using: &g)), dice: .throwing(using: &g))
        }
    }()

    func testEveryActStartsAtHomeAndEndsAtRest() {
        for feast in all {
            let start = feast.frame(at: 0), end = feast.frame(at: feast.duration)
            XCTAssertEqual(start.x, feast.home, accuracy: 0.01)
            XCTAssertEqual(end.x, feast.rest, accuracy: 0.01)
            XCTAssertEqual(end.lift, 0, accuracy: 0.01)
            XCTAssertNil(end.cherry)
            XCTAssertNil(end.love)
            XCTAssertEqual(feast.biteTimes.isEmpty, feast.style == .robbed || feast.style == .stroll)
        }
    }

    /// Cắn là phải chạm: lúc cắn, trái cherry nằm sát miệng, dù con nào ăn kiểu nào.
    func testCherryIsAtTheMouthOnEveryBite() {
        for feast in all {
            for bite in feast.biteTimes {
                let f = feast.frame(at: bite - 0.0005), side = f.facesLeft ? -1.0 : 1
                guard let cherry = f.cherry else { XCTFail("\(feast.beast) \(feast.style)"); continue }
                XCTAssertEqual(cherry.x, f.x + side * feast.mouth.x, accuracy: 2, "\(feast.beast) \(feast.style)")
                XCTAssertEqual(cherry.y, f.lift + feast.mouth.y, accuracy: 14, "\(feast.beast) \(feast.style)")
                XCTAssertEqual(cherry.x, feast.bitePoint.x, accuracy: 2)
            }
        }
    }

    /// Không nhảy cóc giữa hai khung hình, không ra khỏi bãi cỏ.
    func testMotionIsSmoothAndStaysInside() {
        for (n, feast) in all.enumerated() {
            // Trời cao hơn thì lúc chạm đất trái rơi nhanh hơn; văng từ cây ra thì cộng thêm vận tốc ngang.
            let fastest = n % 4 >= 2 ? 18.0 : n % 2 == 0 ? 9 : 12
            var last = feast.frame(at: 0)
            for i in 1...Int(feast.duration * 60) {
                let f = feast.frame(at: Double(i) / 60), at = "\(feast.beast) \(feast.style) \(i)"
                XCTAssertLessThan(abs(f.x - last.x), 6.5, at)
                XCTAssertLessThan(abs(f.lift - last.lift), 6, at)
                XCTAssertGreaterThanOrEqual(f.lift, -0.01, at)
                XCTAssertLessThan(f.lift + feast.head.y, CherryFeast.ceiling, at)
                if let a = f.cherry {
                    XCTAssertTrue((10...Self.width - 10).contains(a.x), "\(at) \(a.x)")
                    if let b = last.cherry { XCTAssertLessThan(hypot(a.x - b.x, a.y - b.y), fastest, at) }
                }
                last = f
            }
        }
    }

    func testDiceReallyVary() {
        XCTAssertEqual(Set(all.map(\.dice.bites)), [1, 2, 3, 4])
        XCTAssertEqual(Set(all.map(\.dice.touches)), [1, 2, 3, 4])
        XCTAssertEqual(Set(all.map(\.dice.joy)).count, CherryFeast.Joy.allCases.count)
    }
}
