import XCTest
final class NewShots: XCTestCase {
    func shot(_ n: String) { try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: ProcessInfo.processInfo.environment["SIMULATOR_HOST_HOME"]! + "/Library/Caches/HelioHubDev/ui/shots/n-\(n).png")) }
    @MainActor func run(_ mode: String, details: Bool) {
        let app = XCUIApplication()
        app.launchArguments = ["-appearance", mode, "-source", "mock", "-autoLiveHeart", "NO"]
        app.launch(); sleep(5)
        shot("\(mode)-0"); app.swipeUp(velocity: .slow); sleep(3)
        shot("\(mode)-1"); app.swipeUp(velocity: .slow); sleep(3); shot("\(mode)-2")
        app.buttons["Cài đặt"].tap(); sleep(1); shot("\(mode)-3")
        guard details else { return }
        app.buttons["Home"].tap(); sleep(1)
        app.staticTexts["Xem chi tiết giấc ngủ"].firstMatch.tap(); sleep(2)
        for i in 4..<9 { shot("\(mode)-\(i)"); app.swipeUp(); sleep(1) }
        app.navigationBars.buttons.firstMatch.tap(); sleep(1)
        app.swipeDown(); app.swipeDown(); sleep(1)
        let h = app.staticTexts["Xem chi tiết nhịp tim"].firstMatch
        if !h.isHittable { app.swipeUp(velocity: .slow); sleep(1) }
        h.tap(); sleep(2)
        shot("\(mode)-90"); app.swipeUp(); sleep(1); shot("\(mode)-9"); app.swipeUp(); sleep(1); shot("\(mode)-91"); app.swipeUp(); sleep(1); shot("\(mode)-92")
    }
    @MainActor func testLight() { run("light", details: true) }
    @MainActor func testDark() { run("dark", details: true) }
}
