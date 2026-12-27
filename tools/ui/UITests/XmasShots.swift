import XCTest
/// Chụp áo Giáng sinh ở mọi trang. Đứng ngoài tháng 12 thì app không mặc áo nên ảnh sẽ là giao diện thường.
final class XmasShots: XCTestCase {
    func shot(_ n: String) { try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: ProcessInfo.processInfo.environment["SIMULATOR_HOST_HOME"]! + "/Library/Caches/HelioHubDev/ui/shots/x-\(n).png")) }
    @MainActor private func tour(_ look: String) {
        let app = XCUIApplication()
        app.launchArguments = ["-appearance", look, "-source", "mock", "-autoLiveHeart", "NO", "-appLock", "NO", "-showsBeasts", "YES", "-showsGreeting", "NO"]
        app.launch(); sleep(5); shot("\(look)-home")
        app.swipeUp(velocity: .slow); sleep(1); shot("\(look)-home2")
        app.swipeUp(); sleep(1); shot("\(look)-home3")
        app.swipeUp(); sleep(3); shot("\(look)-home4")
        for _ in 0..<2 { app.swipeUp() }; sleep(3); shot("\(look)-home5")
        for (i, tab) in ["Xu hướng", "Nhật ký", "Cài đặt"].enumerated() { app.buttons[tab].firstMatch.tap(); sleep(2); shot("\(look)-tab\(i)") }
    }
    @MainActor func testLight() { tour("light") }
    @MainActor func testDark() { tour("dark") }
    /// Sân tim 3D và trang chi tiết.
    @MainActor func testStage() {
        let app = XCUIApplication()
        app.launchArguments = ["-appearance", "light", "-source", "mock", "-autoLiveHeart", "NO", "-appLock", "NO", "-showsBeasts", "YES", "-showsGreeting", "NO"]
        app.launch(); sleep(3); shot("day-home")
        for _ in 0..<12 where !(app.staticTexts["Heart Telemetry"].firstMatch.exists && app.staticTexts["Heart Telemetry"].firstMatch.frame.minY < 250) { app.swipeUp(velocity: 600) }
        sleep(4); shot("stage"); app.buttons["Kỷ lục"].firstMatch.exists ? () : app.swipeDown(velocity: .fast)
    }
    @MainActor func testGreetingAndToggle() {
        let app = XCUIApplication()
        app.launchArguments = ["-appearance", "light", "-source", "mock", "-autoLiveHeart", "NO", "-appLock", "NO", "-showsBeasts", "YES", "-showsGreeting", "YES"]
        app.launch(); usleep(1_200_000); shot("greet"); sleep(4)
        app.buttons["Cài đặt"].firstMatch.tap(); sleep(1); app.swipeUp(velocity: .slow); sleep(1)
        app.buttons["Cất đi"].firstMatch.tap(); sleep(2); shot("off")
        app.buttons["Home"].firstMatch.tap(); sleep(2); shot("off-home")
        app.buttons["Cài đặt"].firstMatch.tap(); sleep(1)
        if !app.buttons["Mặc"].firstMatch.isHittable { app.swipeUp(velocity: .slow); sleep(1) }
        app.buttons["Mặc"].firstMatch.tap(); sleep(1); app.buttons["Home"].firstMatch.tap(); sleep(2); shot("on-home")
    }
}
