import XCTest
final class PlayShots: XCTestCase {
    func shot(_ n: String) { try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: ProcessInfo.processInfo.environment["SIMULATOR_HOST_HOME"]! + "/Library/Caches/HelioHubDev/ui/shots/p-\(n).png")) }
    func open() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-appearance", "light", "-source", "mock", "-autoLiveHeart", "NO", "-showsBeasts", "YES"]
        app.launch(); usleep(2_500_000); return app
    }
    func drag(_ app: XCUIApplication, _ a: Double, _ b: Double) { app.coordinate(withNormalizedOffset: .init(dx: 0.02, dy: a)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: .init(dx: 0.02, dy: b))); usleep(700_000) }
    @MainActor func testShareAndRecords() {
        let app = open(); drag(app, 0.7, 0.4); shot("a")
        app.buttons["Chia sẻ"].firstMatch.tap(); sleep(2); shot("b")
        app.buttons["Rồng"].firstMatch.tap(); sleep(1); shot("c")
        app.buttons["Lưu hoặc gửi ảnh"].firstMatch.tap(); sleep(3); shot("d")
        app.terminate(); let two = open(); drag(two, 0.7, 0.5)
        two.buttons["Kỷ lục"].firstMatch.tap(); sleep(1); shot("e")
    }
    @MainActor func testCourt() {
        let app = open(); drag(app, 0.7, 0.4)
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'tháng 12'")).allElementsBoundByIndex.dropLast().last?.tap(); sleep(1); shot("f")
        app.buttons["Trận 3D"].firstMatch.tap(); sleep(3)
        for i in 1...6 { shot("\(i)"); usleep(i == 5 ? 6_000_000 : 1_300_000) }
        XCUIDevice.shared.orientation = .portrait; sleep(3); shot("g")
        app.buttons["Đóng"].firstMatch.tap(); sleep(1); XCTAssertTrue(app.buttons["Trận 3D"].firstMatch.exists)
    }
    @MainActor func testToast() {
        let app = XCUIApplication()
        app.launchArguments = ["-appearance", "light", "-source", "mock", "-autoLiveHeart", "NO", "-showsBeasts", "YES"]
        app.launch(); for i in 0..<4 { shot("s\(i)"); usleep(500_000) }
    }
}
