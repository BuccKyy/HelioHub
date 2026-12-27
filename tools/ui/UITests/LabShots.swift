import XCTest
final class LabShots: XCTestCase {
    func shot(_ n: String) { try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: ProcessInfo.processInfo.environment["SIMULATOR_HOST_HOME"]! + "/Library/Caches/HelioHubDev/ui/shots/l-\(n).png")) }
    @MainActor func start() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-appearance", "light", "-source", "mock", "-autoLiveHeart", "NO"]
        app.launch(); sleep(3); return app
    }
    @MainActor func testLab() {
        let app = start()
        let from = app.coordinate(withNormalizedOffset: .init(dx: 0.05, dy: 0.7))
        from.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: .init(dx: 0.05, dy: 0.35))); sleep(1); shot("0")
        app.buttons["Mở to Nhịp tim"].firstMatch.tap(); sleep(3); shot("1")
        XCTAssertGreaterThan(app.windows.firstMatch.frame.width, app.windows.firstMatch.frame.height)
        let plot = app.descendants(matching: .any)["Biểu đồ Nhịp tim"].firstMatch
        plot.coordinate(withNormalizedOffset: .init(dx: 0.8, dy: 0.5)).tap()
        app.buttons["Phóng to"].tap(); app.buttons["Phóng to"].tap(); app.buttons["Phóng to"].tap(); sleep(1); shot("2")
        for (i, name) in ["Giấc ngủ", "Nhịp thở", "SpO₂", "HRV"].enumerated() {
            app.buttons[name].firstMatch.tap(); sleep(1)
            app.descendants(matching: .any)["Biểu đồ \(name)"].firstMatch.coordinate(withNormalizedOffset: .init(dx: 0.45, dy: 0.5)).tap(); usleep(500_000); shot("\(3 + i)")
        }
        app.buttons["Xoay dọc"].tap(); sleep(2); shot("7")
        app.buttons["Đóng"].tap(); sleep(2); shot("8")
        XCTAssertLessThan(app.windows.firstMatch.frame.width, app.windows.firstMatch.frame.height)
    }
    @MainActor func testScores() {
        let app = start()
        for (i, name) in ["Recovery", "Strain", "Energy Bank"].enumerated() {
            let title = app.staticTexts[name].firstMatch
            for _ in 0..<4 where !title.isHittable || title.frame.maxY > 700 { app.swipeUp(velocity: .slow); sleep(1) }
            title.tap(); sleep(2); shot("9\(i)")
            app.navigationBars.buttons.firstMatch.tap(); sleep(1)
        }
    }
}
