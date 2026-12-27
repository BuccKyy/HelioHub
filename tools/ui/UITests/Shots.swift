import XCTest
final class Shots: XCTestCase {
    func shot(_ n: String) { try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: ProcessInfo.processInfo.environment["SIMULATOR_HOST_HOME"]! + "/Library/Caches/HelioHubDev/ui/shots/\(n).png")) }
    func testLive() {
        let app = XCUIApplication(); app.launchArguments = ["-autoLiveHeart", "NO", "-appLock", "NO", "-showsGreeting", "NO"]; app.launch()
        let on = app.buttons["Kết nối nhịp tim trực tiếp"]
        let off = app.buttons["Tắt nhịp tim trực tiếp"]
        for _ in 0..<10 where !((on.exists && on.isHittable && on.frame.maxY < 790) || (off.exists && off.isHittable && off.frame.maxY < 790)) { app.swipeUp() }
        if off.exists && off.isHittable { off.tap(); sleep(1) }
        sleep(1); shot("live-off"); on.tap(); sleep(2); app.swipeUp(velocity: .slow); sleep(1); shot("live-on")
        XCTAssertTrue(app.staticTexts["Trực tiếp từ Helio Strap"].exists)
    }
}
