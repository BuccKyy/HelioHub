import XCTest
final class NightShots: XCTestCase {
    func shot(_ n: String) { try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: ProcessInfo.processInfo.environment["SIMULATOR_HOST_HOME"]! + "/Library/Caches/HelioHubDev/ui/shots/k-\(n).png")) }
    func open() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-appearance", "light", "-source", "mock", "-autoLiveHeart", "NO", "-showsBeasts", "YES"]
        app.launch(); sleep(3); return app
    }
    func find(_ app: XCUIApplication, _ q: String) -> XCUIElement {
        let e = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", q)).firstMatch
        for _ in 0..<14 where !(e.exists && e.isHittable) {
            app.coordinate(withNormalizedOffset: .init(dx: 0.02, dy: 0.75)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: .init(dx: 0.02, dy: 0.35)))
        }
        return e
    }
    func down(_ app: XCUIApplication) { app.coordinate(withNormalizedOffset: .init(dx: 0.02, dy: 0.85)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: .init(dx: 0.02, dy: 0.15))); sleep(1) }
    @MainActor func testNight() {
        let app = open()
        find(app, "Mở to Nhịp tim").tap(); sleep(3)
        app.buttons["Toàn đêm"].firstMatch.tap(); sleep(1); shot("1")
        app.buttons["Chiếu lại cả đêm"].firstMatch.tap(); sleep(7); shot("2")
        app.buttons["Dừng"].firstMatch.tap()
        app.buttons["Phóng to"].firstMatch.tap(); sleep(1); shot("3")
        app.buttons["Xoay dọc"].firstMatch.tap(); sleep(2); shot("4")
    }
    @MainActor func testDetail() {
        let app = open()
        find(app, "Xem chi tiết nhịp tim").tap(); sleep(2); shot("a")
        down(app); down(app); shot("b"); down(app); shot("c")
    }
    @MainActor func testScore() {
        let app = open()
        find(app, "Recovery").tap(); sleep(2); shot("d")
    }
    @MainActor func testSleep() {
        let app = open()
        app.swipeUp(); app.swipeUp()
        find(app, "Sleep Regen").tap(); sleep(2)
        for _ in 0..<7 { app.swipeUp(velocity: .fast) }; sleep(1); shot("e"); app.swipeDown(); sleep(1); shot("f")
    }
}
