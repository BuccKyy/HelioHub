import XCTest
@testable import HelioHub

final class LiveHeartTests: XCTestCase {
    func testParsesTheStandardPacket() {
        XCTAssertEqual(HeartRateMeasurement(Data([0x00, 142]))?.bpm, 142)
        XCTAssertEqual(HeartRateMeasurement(Data([0x01, 0x96, 0x00]))?.bpm, 150)
        XCTAssertNil(HeartRateMeasurement(Data([0x00, 80]))?.onSkin)
        XCTAssertEqual(HeartRateMeasurement(Data([0x06, 80]))?.onSkin, true)
        XCTAssertEqual(HeartRateMeasurement(Data([0x04, 80]))?.onSkin, false)
        XCTAssertEqual(HeartRateMeasurement(Data([0x10, 61, 0xE8, 0x03]))?.bpm, 61)  // kèm khoảng RR
        // Gói hỏng, cụt hoặc chưa đo được thì bỏ qua, không thành 0 bpm.
        for bad in [[], [0x00], [0x01, 0x96], [0x00, 0], [0x01, 0xFF, 0xFF]] as [[UInt8]] {
            XCTAssertNil(HeartRateMeasurement(Data(bad)))
        }
    }

    func testStaleReadingsDisappear() {
        let monitor = LiveHeartMonitor(defaults: UserDefaults(suiteName: "live-\(UUID())")!)
        let t = Date()
        monitor.receive(Data([0x04, 90]), at: t)  // vòng không chạm da
        XCTAssertNil(monitor.bpm)
        monitor.receive(Data([0x00, 90]), at: t)
        monitor.receive(Data([0x00, 95]), at: t.addingTimeInterval(130))
        XCTAssertEqual(monitor.bpm, 95)
        XCTAssertEqual(monitor.samples.map(\.bpm), [95])
        monitor.check(now: t.addingTimeInterval(140))
        XCTAssertNil(monitor.bpm)
        XCTAssertFalse(monitor.isStalled)
        monitor.check(now: t.addingTimeInterval(150))
        XCTAssertTrue(monitor.isStalled)
    }

    func testOnlyAmazfitStraps() {
        XCTAssertTrue(LiveHeartMonitor.isStrap("Amazfit Helio Strap"))
        XCTAssertFalse(LiveHeartMonitor.isStrap("Polar H10"))
        XCTAssertFalse(LiveHeartMonitor.isStrap(nil))
    }

    /// LOOPØ chỉ dùng cho nhịp tim trực tiếp; phần đọc bằng khóa của Amazfit không được đụng tới nó.
    func testOpenBandGivesLiveHeartOnly() {
        XCTAssertTrue(LiveHeartMonitor.hasLiveHeart("LOOPØ"))
        XCTAssertTrue(LiveHeartMonitor.hasLiveHeart("Amazfit Helio Strap"))
        XCTAssertFalse(LiveHeartMonitor.hasLiveHeart("Polar H10"))
        XCTAssertFalse(LiveHeartMonitor.isStrap("LOOPØ"))
    }
}
