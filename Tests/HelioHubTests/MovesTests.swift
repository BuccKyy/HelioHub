import simd
import XCTest
@testable import HelioHub

final class MovesTests: XCTestCase {
    private let arenas: [Arena] = [
        .court, .goal, .rally(hasRacket: true), .rally(hasRacket: false), .road(isWalk: false), .road(isWalk: true), .bike, .pool, .gym, .circuit, .rope, .mat, .bag,
    ]

    /// Xương không dài ra, không có NaN, và không ai lún xuống sàn (trừ bể bơi).
    func testBodiesStayWholeAndAboveTheFloor() {
        for arena in arenas {
            for i in 0..<2400 {
                let t = Double(i) / 30, act = arena.act(t, effort: 0.8)
                for f in [act.lead, act.mate].compactMap({ $0 }) {
                    for side in 0..<2 {
                        let arm = f.pose.arm(side), leg = f.pose.leg(side)
                        XCTAssertEqual(simd_distance(f.pose.shoulder(side), arm.joint), Pose.upperArm, accuracy: 0.01, "\(arena) \(t)")
                        XCTAssertEqual(simd_distance(leg.joint, leg.end), Pose.shin, accuracy: 0.01, "\(arena) \(t)")
                        if arena != .pool {
                            for p in [arm.joint, arm.end, leg.joint, leg.end, f.pose.hips, f.pose.neck] {
                                XCTAssertGreaterThan(p.y + f.at.y, -0.03, "\(arena) \(t)")
                            }
                        }
                    }
                }
                if let ball = act.ball { XCTAssertGreaterThan(ball.y, 0.1, "\(arena) \(t)") }
            }
        }
    }

    /// Người và bóng không được dịch chuyển tức thời giữa hai khung hình.
    func testNothingTeleports() {
        for arena in arenas {
            var last = arena.act(0, effort: 0.8)
            for i in 1..<4800 {
                let t = Double(i) / 60, now = arena.act(t, effort: 0.8)
                XCTAssertLessThan(simd_distance(now.lead.at, last.lead.at), 0.2, "\(arena) người ở \(t)")
                if let a = now.mate, let b = last.mate { XCTAssertLessThan(simd_distance(a.at, b.at), 0.2, "\(arena) bạn ở \(t)") }
                if let a = now.ball, let b = last.ball { XCTAssertLessThan(simd_distance(a, b), 0.45, "\(arena) bóng ở \(t)") }
                XCTAssertLessThan(simd_distance(now.lead.pose.hips, last.lead.pose.hips), 0.2, "\(arena) hông ở \(t)")
                last = now
            }
        }
    }

    func testRunningFeetGripTheGround() {
        // Trong lúc chạm đất, bàn chân lùi đúng bằng quãng đường cảnh vật trôi.
        let g = Moves.run, a = Moves.gait(g, 0.05).feet[0].x, b = Moves.gait(g, 0.15).feet[0].x
        XCTAssertEqual(a - b, 0.1 * Moves.reach(g), accuracy: 1e-9)
    }

    func testHandsReachTheirEquipment() {
        for i in 0..<1000 {
            let pose = Moves.bike(Double(i) / 30, effort: 0.9).lead.pose
            XCTAssertLessThan(simd_distance(pose.arm(0).end, Moves.grips), 0.06)
            XCTAssertLessThan(simd_distance(pose.leg(0).end, pose.feet[0] + Point(0, 0.1, 0)), 0.06)
        }
        let hang = Moves.gym(3).lead.pose
        XCTAssertLessThan(abs(hang.arm(0).end.y - Moves.highBar), 0.08)
    }

    func testSportsGetTheirOwnArena() {
        XCTAssertEqual(Arena(.basketball), .court)
        XCTAssertEqual(Arena(.sport("Bóng đá")), .goal)
        XCTAssertEqual(Arena(.sport("Cầu lông")), .rally(hasRacket: true))
        XCTAssertEqual(Arena(.other("Giãn cơ")), .mat)
        XCTAssertEqual(Arena(.other("Buổi tập")), .circuit)
    }
}
