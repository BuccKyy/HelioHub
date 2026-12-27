import XCTest
final class PulseShots: XCTestCase {
    func shot(_ n: String) { try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: ProcessInfo.processInfo.environment["SIMULATOR_HOST_HOME"]! + "/Library/Caches/HelioHubDev/ui/shots/p-\(n).png")) }
    @MainActor func testPulse() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments = ["-appearance", "light", "-source", "mock", "-autoLiveHeart", "NO", "-showsBeasts", "NO", "-showsGreeting", "NO", "-appLock", "NO"]
        app.launch(); sleep(4)
        let card = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Recovery'")).firstMatch
        for _ in 0..<5 where !card.isHittable { app.swipeUp(velocity: 500) }
        card.tap(); sleep(2)
        let go = app.buttons["Đo 60 giây"].firstMatch
        for _ in 0..<8 where !go.isHittable { app.swipeUp(velocity: 500) }
        sleep(1); shot("a"); XCTAssertTrue(go.isHittable)
        go.tap(); sleep(18); shot("b"); sleep(48); shot("c")
    }
}
