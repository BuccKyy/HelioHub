import XCTest
final class SignalShots: XCTestCase {
    func shot(_ n: String) { try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: ProcessInfo.processInfo.environment["SIMULATOR_HOST_HOME"]! + "/Library/Caches/HelioHubDev/ui/shots/q-\(n).png")) }
    @MainActor func testSignals() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments = ["-appearance", "light", "-source", "mock", "-autoLiveHeart", "NO", "-showsBeasts", "NO"]
        app.launch(); sleep(6); app.swipeUp(velocity: 500); sleep(1); shot("a")
        app.swipeUp(velocity: 700); sleep(1); shot("b")
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'Recovery'")).firstMatch.tap(); sleep(2); app.swipeUp(velocity: 500); sleep(1); shot("c")
        app.navigationBars.buttons.firstMatch.tap(); sleep(1); app.swipeUp(); app.swipeUp(); sleep(1)
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'Sleep'")).firstMatch.tap(); sleep(2)
        for i in 0..<4 { app.swipeUp(velocity: 900); sleep(1); shot("d\(i)") }
        app.buttons["Cài đặt"].firstMatch.tap(); sleep(1); for _ in 0..<3 { app.swipeUp() }; sleep(1); shot("e")
    }
}
