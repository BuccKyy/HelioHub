import XCTest
final class WidgetShots: XCTestCase {
    func shot(_ n: String) { try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: ProcessInfo.processInfo.environment["SIMULATOR_HOST_HOME"]! + "/Library/Caches/HelioHubDev/ui/shots/w-\(n).png")) }
    /// Thêm bản nhỏ "Một linh thú".
    @MainActor func testDSmall() {
        let app = XCUIApplication()
        app.launchArguments = ["-appearance", "light", "-source", "mock", "-autoLiveHeart", "NO"]
        app.launch(); sleep(4)
        XCUIDevice.shared.press(.home); sleep(1)
        let sb = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        sb.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.72)).press(forDuration: 2); sleep(1); _ = 0
        let edit = sb.buttons.matching(NSPredicate(format: "label IN {'Edit','Sửa'}")).firstMatch
        if edit.waitForExistence(timeout: 3) { edit.tap(); sleep(1) }
        let add = sb.buttons.matching(NSPredicate(format: "label IN {'Add Widget','Thêm tiện ích','Thêm Tiện ích'}")).firstMatch
        if add.waitForExistence(timeout: 3) { add.tap() }; sleep(2)
        let search = sb.searchFields.firstMatch
        if search.waitForExistence(timeout: 4) { search.tap(); search.typeText("Helio"); sleep(2) }
        sb.coordinate(withNormalizedOffset: .init(dx: 0.25, dy: 0.262)).tap(); sleep(3); shot("0")
        sb.swipeLeft(); sleep(2); shot("1")
        sb.swipeLeft(); sleep(2); shot("2")
        let add2 = sb.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Thêm tiện ích'")).firstMatch
        if add2.exists { add2.tap(); sleep(3) }; shot("3")
        try? sb.debugDescription.write(toFile: "/tmp/sb2.txt", atomically: true, encoding: .utf8)
        let done = sb.buttons.matching(NSPredicate(format: "label IN {'Xong','Done'}")).firstMatch
        if done.exists { done.tap(); sleep(2) }; shot("4")
    }
    /// Thêm bản vừa và bản lớn của "Tứ linh" vào màn hình chính của máy ảo.
    @MainActor func testBAdd() {
        XCUIDevice.shared.press(.home); sleep(1)
        let sb = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for swipes in [0, 1] {
            sb.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.72)).press(forDuration: 2); sleep(1)
            let edit = sb.buttons.matching(NSPredicate(format: "label IN {'Edit','Sửa'}")).firstMatch
            if edit.waitForExistence(timeout: 3) { edit.tap(); sleep(1) }
            let add = sb.buttons.matching(NSPredicate(format: "label IN {'Add Widget','Thêm tiện ích','Thêm Tiện ích'}")).firstMatch
            if add.waitForExistence(timeout: 3) { add.tap() }; sleep(2)
            let search = sb.searchFields.firstMatch
            if search.waitForExistence(timeout: 4) { search.tap(); search.typeText("Helio"); sleep(2) }
            sb.coordinate(withNormalizedOffset: .init(dx: 0.25, dy: 0.262)).tap(); sleep(2)
            for _ in 0..<swipes { sb.swipeLeft(); sleep(1) }
            shot("g\(swipes)")
            let ok = sb.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Thêm tiện ích'")).firstMatch
            if ok.exists { ok.tap(); sleep(2) }
            let done = sb.buttons.matching(NSPredicate(format: "label IN {'Xong','Done'}")).firstMatch
            if done.exists { done.tap(); sleep(1) }
        }
        sleep(9); shot("added")
    }
    /// Sang trang có bản vừa và bản lớn rồi đứng yên để quay màn hình từ ngoài.
    @MainActor func testCTeam() {
        let sb = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        XCUIDevice.shared.press(.home); sleep(1); XCUIDevice.shared.press(.home); sleep(1)
        let dragon = sb.buttons["Chọc cả đàn"].firstMatch
        for i in 0..<5 {
            shot("page\(i)")
            if dragon.exists, sb.frame.contains(dragon.frame) { sleep(9); return }
            sb.swipeLeft(); sleep(1)
        }
        XCTFail("chưa thấy bản vừa hay bản lớn, chạy testBAdd trước")
    }
    /// Chạm vào khoảng trời: cả đàn nhảy lên mà app không mở. Chạy sau testBAdd.
    @MainActor func testAPoke() {
        testCTeam()
        let sb = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        sb.buttons["Chọc cả đàn"].firstMatch.tap(); sleep(4)
        XCTAssertNotEqual(XCUIApplication().state, .runningForeground)
    }
    @MainActor func testLock() {
        let sb = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let d = XCUIDevice.shared
        d.perform(NSSelectorFromString("pressLockButton")); sleep(1)
        d.press(.home); sleep(1)
        sb.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.55)).press(forDuration: 2); sleep(2)
        sb.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.928)).tap(); sleep(3); shot("3")
        sb.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.79)).tap(); sleep(3); shot("4")
        let poster = XCUIApplication(bundleIdentifier: "com.apple.PosterBoard")
        try? (sb.debugDescription + "\n=====\n" + poster.debugDescription).write(toFile: "/tmp/sb3.txt", atomically: true, encoding: .utf8)
        let helio = sb.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Helio Hub'")).firstMatch
        for _ in 0..<4 where !helio.isHittable { sb.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.9)).press(forDuration: 0.05, thenDragTo: sb.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.55))); sleep(1) }
        helio.tap(); sleep(2)
        sb.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.708)).tap(); sleep(1)
        sb.coordinate(withNormalizedOffset: .init(dx: 0.7, dy: 0.65)).press(forDuration: 0.05, thenDragTo: sb.coordinate(withNormalizedOffset: .init(dx: 0.1, dy: 0.65))); sleep(1); shot("5")
        sb.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.708)).tap(); sleep(2); shot("6")
        try? sb.debugDescription.write(toFile: "/tmp/sb4.txt", atomically: true, encoding: .utf8)
    }
}
