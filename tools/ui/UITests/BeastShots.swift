import XCTest
final class BeastShots: XCTestCase {
    func shot(_ n: String) { try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: ProcessInfo.processInfo.environment["SIMULATOR_HOST_HOME"]! + "/Library/Caches/HelioHubDev/ui/shots/b-\(n).png")) }
    @MainActor func testBeasts() {
        let app = XCUIApplication()
        app.launchArguments = ["-appearance", "light", "-source", "mock", "-autoLiveHeart", "NO", "-showsBeasts", "YES"]
        app.launch(); sleep(4)
        let stage = app.descendants(matching: .any)["Tứ linh chạy quanh trái tim theo nhịp tim"].firstMatch
        XCTAssertTrue(stage.exists)
        let from = app.coordinate(withNormalizedOffset: .init(dx: 0.05, dy: 0.7))
        from.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: .init(dx: 0.05, dy: 0.45))); sleep(1)
        shot("0"); usleep(100_000); shot("1")
        stage.coordinate(withNormalizedOffset: .init(dx: 0.25, dy: 0.6)).tap(); shot("2")
        stage.swipeLeft(); shot("3"); usleep(300_000); shot("4")
        app.buttons["Thứ Ba, 22 tháng 12"].firstMatch.exists ? app.buttons["Thứ Ba, 22 tháng 12"].firstMatch.tap() : (); shot("5")
    }

    @MainActor func testLiveDark() {
        let app = XCUIApplication()
        app.launchArguments = ["-appearance", "dark", "-source", "mock", "-autoLiveHeart", "YES", "-showsBeasts", "YES"]
        app.launch(); sleep(5)
        let from = app.coordinate(withNormalizedOffset: .init(dx: 0.05, dy: 0.7))
        from.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: .init(dx: 0.05, dy: 0.42))); sleep(3)
        shot("6"); usleep(400_000); shot("7")
        app.swipeUp(); sleep(1); shot("8")
        app.buttons["Cài đặt"].firstMatch.tap(); sleep(1); shot("9")
    }
    @MainActor func testHidden() {
        let app = XCUIApplication()
        app.launchArguments = ["-appearance", "light", "-source", "mock", "-autoLiveHeart", "NO", "-showsBeasts", "NO"]
        app.launch(); sleep(3)
        XCTAssertFalse(app.descendants(matching: .any)["Tứ linh chạy quanh trái tim theo nhịp tim"].firstMatch.exists)
        shot("a"); app.swipeUp(); sleep(1); shot("b")
    }
}
