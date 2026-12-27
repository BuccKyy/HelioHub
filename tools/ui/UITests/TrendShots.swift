import XCTest
final class TrendShots: XCTestCase {
    func shot(_ n: String) { try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: ProcessInfo.processInfo.environment["SIMULATOR_HOST_HOME"]! + "/Library/Caches/HelioHubDev/ui/shots/p-\(n).png")) }
    func open(_ look: String = "light") -> XCUIApplication {
        XCUIDevice.shared.orientation = .landscapeLeft; sleep(1); XCUIDevice.shared.orientation = .portrait; sleep(1)
        let app = XCUIApplication()
        app.launchArguments = ["-appearance", look, "-source", "mock", "-autoLiveHeart", "NO", "-showsBeasts", "YES", "-appLock", "NO"]
        app.launch(); sleep(4); return app
    }
    @MainActor func testTrends() {
        let app = open(); app.swipeUp(velocity: 300); sleep(1); shot("a")
        app.buttons["Xu hướng"].firstMatch.tap(); sleep(1); shot("b")
        app.buttons["90 ngày"].firstMatch.tap(); sleep(1); app.swipeUp(); sleep(1); shot("c")
        app.swipeUp(); app.swipeUp(); sleep(1); shot("d")
        for _ in 0..<5 { app.swipeDown() }
        app.buttons["Mở to HRV"].firstMatch.tap(); sleep(1); shot("1")
        app.coordinate(withNormalizedOffset: .init(dx: 0.6, dy: 0.6)).tap(); sleep(1); shot("2")
        app.buttons["Xoay dọc"].firstMatch.tap(); sleep(2); shot("s0b")
        app.buttons["Đóng"].firstMatch.tap(); sleep(2); shot("s3")
    }
    @MainActor func testJournal() {
        let app = open("dark"); app.buttons["Nhật ký"].firstMatch.tap(); sleep(1)
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Căng thẳng'")).firstMatch.tap(); sleep(1); shot("e")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Căng thẳng'")).firstMatch.tap(); sleep(1); XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Không có gì'")).firstMatch.isSelected)
        app.swipeUp(); sleep(1); shot("f")
        app.buttons["Cài đặt"].firstMatch.tap(); app.swipeUp(); sleep(1)
        let bedReminder = app.otherElements["Giờ lên giường"].buttons["Bật"].firstMatch
        if bedReminder.exists { bedReminder.tap() } else { app.buttons.matching(identifier: "Bật").element(boundBy: 1).tap() }
        sleep(2); shot("g")
        let ask = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.buttons
        if ask.element(boundBy: 1).waitForExistence(timeout: 3) { ask.element(boundBy: 1).tap() }
        sleep(1); shot("s0")
    }
}
