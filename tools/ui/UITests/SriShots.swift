import XCTest
final class SriShots: XCTestCase {
    func shot(_ n: String) { try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: ProcessInfo.processInfo.environment["SIMULATOR_HOST_HOME"]! + "/Library/Caches/HelioHubDev/ui/shots/w-\(n).png")) }
    @MainActor func testSri() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments = ["-appearance", "light", "-source", "mock", "-autoLiveHeart", "NO", "-showsBeasts", "NO"]
        app.launch(); sleep(4); app.buttons["Xu hướng"].firstMatch.tap(); sleep(3)
        let open = app.buttons["Mở to Độ đều giấc ngủ"].firstMatch
        for _ in 0..<8 where !open.isHittable { app.swipeUp(velocity: 400) }
        app.swipeUp(velocity: 200); sleep(1); shot("a")
        open.tap(); sleep(2); shot("b")
    }
}
