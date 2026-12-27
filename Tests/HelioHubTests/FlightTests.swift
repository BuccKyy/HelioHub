import XCTest
@testable import HelioHub

final class FlightTests: XCTestCase {
    private let seconds = stride(from: 0.0, to: 1_800, by: 0.25)

    func testSwingIsAStraightLine() {
        for t in seconds {
            let p = Flight.swing(width: 100, turns: 4_700, phase: 0.2).position(at: t)
            XCTAssertEqual(p.y, 0, accuracy: 1e-6)
            XCTAssertEqual(p.x, 100 * cos(2 * .pi * (4_700 * t / 86_400 + 0.2)), accuracy: 1e-6)
        }
    }

    func testStaysInTheSkyAndRoams() {
        for beast in Beast.allCases {
            let gait = Gait(beast), (path, lift) = gait.flight(reach: 100, rise: 80, hop: 10)
            let points = seconds.map { path.position(at: $0) }
            let x = points.map(\.x), up = points.map { lift - $0.y }
            XCTAssertLessThan(x.min()!, -95); XCTAssertGreaterThan(x.max()!, 95)
            XCTAssertLessThanOrEqual(x.map(abs).max()!, 100.001)
            XCTAssertGreaterThanOrEqual(up.min()!, -0.001); XCTAssertLessThanOrEqual(up.max()!, gait.sky == nil ? 10.001 : 80.001)
        }
    }

    func testFacesWhereItGoes() {
        for beast in Beast.allCases {
            let gait = Gait(beast), path = gait.stroll(reach: 100)
            for t in seconds {
                let dx = path.position(at: t + 0.001).x - path.position(at: t - 0.001).x
                if abs(dx) > 1e-4 { XCTAssertEqual(dx < 0, gait.facesLeft(at: t), "\(beast) \(t)") }
            }
        }
    }

    /// Cộng các lần quay lồng nhau theo đúng thứ tự `Flyer` vẽ phải ra cùng đường bay, và con vật luôn đứng thẳng.
    func testNestedSpinsMatchThePath() {
        let path = Gait(.dragon).flight(reach: 120, rise: 90, hop: 8).path
        for t in [0.0, 13.7, 4_321.5, 86_399] {
            var x = 0.0, y = 0.0, tilt = 0.0
            for (turns, arm) in path.nested {
                let a = 2 * .pi * Double(turns) * t / 86_400
                (x, y) = (x * cos(a) - y * sin(a), x * sin(a) + y * cos(a))
                tilt += a
                if let arm { x += arm.x; y += arm.y }
            }
            XCTAssertEqual(tilt, 0, accuracy: 1e-6)
            XCTAssertEqual(x, path.position(at: t).x, accuracy: 1e-6)
            XCTAssertEqual(y, path.position(at: t).y, accuracy: 1e-6)
        }
    }

    func testSeamlessAtMidnight() {
        for beast in Beast.allCases {
            let path = Gait(beast).flight(reach: 100, rise: 80, hop: 10).path
            XCTAssertEqual(path.position(at: 0).x, path.position(at: 86_400).x, accuracy: 1e-6)
            XCTAssertEqual(path.position(at: 0).y, path.position(at: 86_400).y, accuracy: 1e-6)
        }
    }
}
