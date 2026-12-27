import XCTest
final class TrainShots: XCTestCase {
    func shot(_ n: String) { try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: ProcessInfo.processInfo.environment["SIMULATOR_HOST_HOME"]! + "/Library/Caches/HelioHubDev/ui/shots/train-\(n).png")) }
    func open(_ look: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-appearance", look, "-source", "mock", "-autoLiveHeart", "NO", "-showsBeasts", "YES", "-showsGreeting", "NO", "-appLock", "NO"]
        app.launch(); sleep(3); app.buttons["Tập"].firstMatch.tap(); sleep(5); return app
    }
    func drag(_ app: XCUIApplication, _ a: Double, _ b: Double) {
        app.coordinate(withNormalizedOffset: .init(dx: 0.02, dy: a)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: .init(dx: 0.02, dy: b)), withVelocity: .fast, thenHoldForDuration: 0.2)
    }
    @MainActor func testList() {
        let app = open("light"); shot("a"); drag(app, 0.85, 0.25); sleep(1); shot("b")
        XCTAssertTrue(app.staticTexts["Mọi buổi tập"].exists)
    }
    @MainActor func testDetail() {
        let app = open("light")
        app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5)).tap(); sleep(4); shot("c")
        app.buttons["Đổi môn"].firstMatch.tap(); sleep(1); app.buttons["Bóng rổ"].firstMatch.tap(); sleep(4)
        for i in 0..<6 { shot("h\(i)"); usleep(900_000) }
        app.buttons["Nhảy tới nhịp tim cao nhất"].tap(); sleep(2); shot("d")
        for i in 1...4 { drag(app, 0.85, 0.2); sleep(1); shot("e\(i)") }
    }
    @MainActor func testHard() {
        let app = open("dark"); drag(app, 0.85, 0.25); sleep(1)
        app.staticTexts["Thứ Năm, 24/12, 18:30"].firstMatch.tap(); sleep(3)
        app.buttons["Nhảy tới nhịp tim cao nhất"].tap(); sleep(2); shot("k0")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH '180'")).firstMatch.exists, "Đỉnh phải hiện đúng nhịp cao nhất")
        // Vuốt dọc bắt đầu từ sa bàn, rồi từ dải nhịp tim: trang đều phải cuộn.
        let title = app.staticTexts["Thời gian ở từng vùng"]
        for y in [0.35, 0.57] {
            let before = title.frame.minY
            app.coordinate(withNormalizedOffset: .init(dx: 0.45, dy: y)).press(forDuration: 0.02, thenDragTo: app.coordinate(withNormalizedOffset: .init(dx: 0.45, dy: y - 0.25)))
            sleep(1); XCTAssertLessThan(title.frame.minY, before - 50, "không cuộn từ \(y)"); app.swipeDown(); sleep(1)
        }
        for i in 1...3 { drag(app, 0.8, 0.35); sleep(1); shot("k\(i)") }
    }
    /// Đứng yên ở từng trang để đo CPU từ bên ngoài.
    @MainActor func testIdle() {
        let app = open("light"); sleep(12)
        app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5)).tap(); sleep(14)
        app.swipeUp(); app.swipeUp(); sleep(12)
    }
    @MainActor func testSports() {
        let app = open("dark")
        app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5)).tap(); sleep(2)
        for (i, name) in ["Bóng rổ", "Calisthenics", "Chạy bộ", "Đạp xe", "Bơi", "Cầu lông", "HIIT"].enumerated() {
            app.buttons["Đổi môn"].firstMatch.tap(); sleep(1)
            app.buttons[name].firstMatch.tap(); sleep(5); shot("s\(i)")
            XCTAssertTrue(app.navigationBars[name].exists, name)
        }
    }
}
