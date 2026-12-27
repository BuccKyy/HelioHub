import XCTest

@testable import HelioHub

final class PulseTests: XCTestCase {
    private func run(_ demo: PulseDemo, halves: Int = 120, drop: Set<Int> = []) -> (PulseReading, PulseStream) {
        var demo = demo, stream = PulseStream()
        for i in 0..<halves {
            let packets = demo.next()
            for p in packets where !(drop.contains(i) && p[0] == 1) { stream.accept(p) }
        }
        return (PulseReading(stream), stream)
    }

    private func truth(_ demo: PulseDemo) -> Double {
        let beats = demo.beats.filter { $0 < 59 }, gaps = zip(beats, beats.dropFirst()).map { ($1 - $0) * 1000 }
        let steps = zip(gaps, gaps.dropFirst()).map { pow($1 - $0, 2) }
        return sqrt(steps.reduce(0, +) / Double(steps.count))
    }

    /// 25 và 50 Hz, sóng xuôi và ngược: RMSSD phải sát với nhịp đã đặt sẵn.
    func testRecoversKnownBeats() throws {
        for (count, inverted, seed) in [(13, false, 7), (12, true, 8), (25, false, 9), (26, true, 10)] {
            var demo = PulseDemo(seed: UInt64(seed))
            demo.samplesPerHalf = count
            demo.isInverted = inverted
            let (r, stream) = run(demo)
            XCTAssertTrue(stream.gaps.isEmpty)
            XCTAssertGreaterThan(r.clean, 0.95)
            XCTAssertEqual(try XCTUnwrap(r.rmssd), truth(demo), accuracy: 4)
            XCTAssertEqual(try XCTUnwrap(r.bpm), 63, accuracy: 3)
            XCTAssertEqual(stream.shake, 0, accuracy: 0.001)
        }
    }

    func testNoiseGivesNoNumber() {
        var demo = PulseDemo()
        demo.noise = 3
        XCTAssertNil(run(demo).0.rmssd)
        XCTAssertNil(run(PulseDemo(), halves: 20).0.rmssd, "10 giây là quá ngắn")
        XCTAssertNil(PulseReading(PulseStream()).bpm)
    }

    /// Mất gói thì bỏ các nhịp vắt qua chỗ hở, không tạo khoảng nhịp giả.
    func testLostPacketsAreNotBridged() throws {
        let demo = PulseDemo()
        let (r, stream) = run(demo, drop: [40, 80])
        XCTAssertFalse(stream.gaps.isEmpty)
        XCTAssertLessThan(r.clean, 1)
        XCTAssertEqual(try XCTUnwrap(r.rmssd), truth(demo), accuracy: 6)
    }

    func testBadPacketsAreIgnored() {
        var s = PulseStream()
        for p: Bytes in [[], [1], [7, 0, 1], [1, 0, 5], [0, 0, 1, 2], [0x80, 1, 2, 3]] { s.accept(p) }
        XCTAssertTrue(s.samples.isEmpty)
    }

    func testHealthHRVVerdict() {
        XCTAssertNil(HealthHRV.judge([(40, 60, 40), (42, 61, 41)]), "chưa đủ 3 đêm")
        XCTAssertEqual(HealthHRV.judge([(40, 60, 40), (42, 61, 41), (39, 58, 39)]), .rmssd)
        XCTAssertEqual(HealthHRV.judge([(60, 60, 40), (61, 61, 41), (58, 58, 39)]), .sdnn)
        XCTAssertNil(HealthHRV.judge([(50, 60, 40), (51, 61, 41), (49, 58, 39)]), "không khớp bên nào")
        XCTAssertNil(HealthHRV.judge([(40, 42, 40), (41, 42, 41), (39, 40, 39)]), "hai cách tính quá gần nhau")
    }
}
