import XCTest

final class StrapShots: XCTestCase {
    @MainActor func shot(_ app: XCUIApplication, _ n: String) {
        try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: ProcessInfo.processInfo.environment["SIMULATOR_HOST_HOME"]! + "/Library/Caches/HelioHubDev/ui/shots/\(n).png"))
    }
    @MainActor func testStrap() {
        let app = XCUIApplication()
        app.launchArguments = ["-source", "live"]
        app.launch()
        sleep(3)
        shot(app, "k0")
        for b in ["Bật tất cả", "Cho phép", "OK"] where app.buttons[b].exists { app.buttons[b].tap(); sleep(1) }
        app.buttons["Cài đặt"].tap()
        sleep(1)
        if app.buttons["Xóa khóa"].exists { app.buttons["Xóa khóa"].tap(); sleep(1); app.buttons["Xóa"].firstMatch.tap(); sleep(2) }
        shot(app, "k1")
        let f = app.secureTextFields.firstMatch
        XCTAssertTrue(f.waitForExistence(timeout: 5))
        f.tap(); f.typeText("123")
        app.buttons["Lưu khóa và kết nối"].tap()
        sleep(1); shot(app, "k2")
        f.tap(); f.typeText("00112233445566778899aabbccddeeff")
        app.buttons["Lưu khóa và kết nối"].tap()
        sleep(3); shot(app, "k3")
        app.buttons["Xóa khóa"].tap(); sleep(1); shot(app, "k4")
    }
}
