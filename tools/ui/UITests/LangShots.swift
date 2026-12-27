import XCTest
/// Đi hết các màn hình bằng tiếng Anh, chụp lại và liệt kê mọi nhãn còn sót tiếng Việt.
final class LangShots: XCTestCase {
    private let folder = ProcessInfo.processInfo.environment["SIMULATOR_HOST_HOME"]! + "/Library/Caches/HelioHubDev/ui/shots/"
    private var left: Set<String> = []
    private var app: XCUIApplication!

    private func audit(_ n: String) {
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(folder)en-\(n).png"))
        guard let tree = try? app.snapshot() else { return }
        func walk(_ e: any XCUIElementSnapshot) {
            for text in [e.label, e.title, e.placeholderValue ?? "", e.value as? String ?? ""]
            where text.range(of: "[ăâđêôơưĂÂĐÊÔƠƯ\\u00C0-\\u00C3\\u00E0-\\u00E3\\u00E8-\\u00EA\\u00EC-\\u00ED\\u00F2-\\u00F5\\u00F9-\\u00FA\\u00FD\\u0129\\u0169\\u1EA0-\\u1EF9]", options: .regularExpression) != nil { left.insert("\(n)|\(text)") }
            e.children.forEach(walk)
        }
        walk(tree)
    }
    private func start(_ look: String = "light") {
        continueAfterFailure = true
        app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-appearance", look, "-source", "mock", "-autoLiveHeart", "NO", "-showsGreeting", "NO", "-appLock", "NO", "-festive", "NO"]
        app.launch(); sleep(3)
    }
    private func page() {
        app.coordinate(withNormalizedOffset: .init(dx: 0.02, dy: 0.85)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: .init(dx: 0.02, dy: 0.2)), withVelocity: .fast, thenHoldForDuration: 0.2)
        usleep(500_000)
    }
    private func pages(_ n: String, _ count: Int) { for i in 0..<count { audit("\(n)\(i)"); if i < count - 1 { page() } } }
    private func open(_ label: String) -> Bool {
        let match = NSPredicate(format: "label ==[c] %@ OR label CONTAINS %@", label, label)
        for _ in 0..<7 {
            for e in [app.staticTexts.matching(match).firstMatch, app.buttons.matching(match).firstMatch] where e.exists && e.isHittable && e.frame.maxY < 838 { e.tap(); sleep(2); return true }
            page()
        }
        left.insert("KHÔNG THẤY|\(label)"); return false
    }
    override func tearDown() { try? left.sorted().joined(separator: "\n").write(toFile: "\(folder)en-\(name.filter(\.isLetter)).txt", atomically: true, encoding: .utf8) }

    func testTabs() {
        start(); pages("home", 6)
        for (tab, count) in [("Training", 3), ("Trends", 7), ("Journal", 4), ("Settings", 6)] {
            app.buttons[tab].firstMatch.tap(); sleep(2); pages(tab, count)
        }
    }
    private func details(_ list: [(String, Int)]) { for (label, count) in list { start("dark"); if open(label) { pages("d-" + label.filter(\.isLetter), count) } } }
    func testSleepAndHeart() { details([("View sleep details", 7), ("View heart rate details", 7)]) }
    func testScores() { details([("Recovery", 3), ("Strain", 3), ("Energy Bank", 3)]) }
    func testOthers() { details([("Records", 2)]) }
    func testShare() {
        start(); app.buttons["Share"].firstMatch.tap(); sleep(2); audit("share0")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "7 days")).firstMatch.tap(); sleep(2); audit("share1")
    }
    /// Bốn ảnh trong README.
    func testReadme() {
        start(); audit("home"); start("dark"); page(); audit("scores")
        for (sport, name) in [("Basketball", "basketball"), ("Calisthenics", "calisthenics")] {
            start(); app.buttons["Training"].firstMatch.tap(); sleep(2)
            let row = app.staticTexts[sport].firstMatch
            for _ in 0..<5 where !(row.exists && row.isHittable && row.frame.minY > 120 && row.frame.maxY < 800) { page() }
            row.tap(); sleep(3); app.buttons["Jump to peak heart rate"].firstMatch.tap(); sleep(3); audit(name)
        }
    }
    /// Biểu tượng app cạnh các app khác trên màn hình chính.
    func testIcon() {
        start(); XCUIDevice.shared.press(.home); sleep(1)
        let sb = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for _ in 0..<4 where !sb.icons["Helio Hub"].firstMatch.isHittable { sb.swipeLeft(); sleep(1) }
        audit("icon")
    }
    func testEvolution() {
        start()
        let link = app.staticTexts["View evolution"].firstMatch
        for _ in 0..<7 where !link.isHittable { page() }
        sleep(1); print("LINK", link.frame, app.buttons.containing(NSPredicate(format: "label CONTAINS 'View evolution'")).allElementsBoundByIndex.map { ($0.frame, $0.isHittable, $0.label) })
        link.tap(); sleep(2); XCTAssertTrue(app.navigationBars["Evolution path"].exists || app.staticTexts["Current streak"].exists); pages("evolution", 2)
    }
    func testSession() {
        start(); app.buttons["Training"].firstMatch.tap(); sleep(3)
        app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5)).tap(); sleep(3); pages("session", 5)
        if open("Change sport") { audit("sports") }
        start(); if open("Breathe") { audit("breathe") }
    }
}
