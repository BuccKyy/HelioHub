import XCTest
final class BackupShots: XCTestCase {
    func shot(_ n: String) { try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: ProcessInfo.processInfo.environment["SIMULATOR_HOST_HOME"]! + "/Library/Caches/HelioHubDev/ui/shots/bk-\(n).png")) }
    @MainActor func testExportUpdatesLastBackup() {
        let app = XCUIApplication()
        app.launchArguments = ["-appearance", "light", "-source", "mock", "-autoLiveHeart", "NO", "-showsGreeting", "NO", "-appLock", "NO"]
        app.launch(); sleep(3)
        app.buttons["Cài đặt"].firstMatch.tap(); sleep(1)
        let export = app.buttons["Xuất JSON"].firstMatch
        for _ in 0..<8 where !export.isHittable { app.swipeUp(velocity: 500) }
        sleep(1); shot("1")
        export.tap(); sleep(3); shot("2")
        let save = app.buttons.matching(NSPredicate(format: "label IN {'Save', 'Lưu', 'Move', 'Di chuyển'}")).firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 8)); save.tap()
        XCTAssertTrue(app.staticTexts["Đã xuất tệp sao lưu JSON."].waitForExistence(timeout: 8)); shot("3")
        app.swipeUp(); sleep(1); shot("4")
    }
}
