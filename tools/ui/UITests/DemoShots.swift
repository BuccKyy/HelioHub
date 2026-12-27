import XCTest
/// Diễn các cảnh để quay ảnh động cho README. Ghi mốc giờ của từng cảnh vào demo.txt.
final class DemoShots: XCTestCase {
    private var marks: [String] = []
    private func mark(_ name: String) { marks.append("\(name) \(Date().timeIntervalSince1970)") }
    private func start(_ look: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-appearance", look, "-source", "mock", "-autoLiveHeart", "NO", "-showsGreeting", "NO", "-appLock", "NO", "-showsBeasts", "YES"]
        app.launch(); sleep(3); return app
    }
    override func tearDown() {
        let folder = ProcessInfo.processInfo.environment["SIMULATOR_HOST_HOME"]! + "/Library/Caches/HelioHubDev/ui/shots/"
        try? marks.joined(separator: "\n").write(toFile: folder + "demo.txt", atomically: true, encoding: .utf8)
    }
    func testSports() {
        let app = start("dark"); app.buttons["Training"].firstMatch.tap(); sleep(2)
        app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.4)).tap(); sleep(2)
        for name in ["Basketball", "Running", "Cycling", "Swimming", "Badminton", "Boxing", "Calisthenics", "Soccer"] {
            app.buttons["Change sport"].firstMatch.tap(); sleep(1); app.buttons[name].firstMatch.tap(); sleep(2)
            app.buttons["Wide view"].firstMatch.tap(); usleep(800_000); mark(name); sleep(5)
        }
    }
    func testHome() {
        let app = start("light"); mark("home"); sleep(2)
        for i in 0..<5 {
            app.coordinate(withNormalizedOffset: .init(dx: 0.02, dy: 0.8)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: .init(dx: 0.02, dy: 0.3)), withVelocity: 700, thenHoldForDuration: 0.1)
            mark("page\(i)"); sleep(i == 3 ? 5 : 2)
        }
    }
}
