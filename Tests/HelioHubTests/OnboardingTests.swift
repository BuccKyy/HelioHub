import XCTest
@testable import HelioHub

final class OnboardingTests: XCTestCase {
    private func defaults() throws -> UserDefaults { try XCTUnwrap(UserDefaults(suiteName: "onboarding-\(UUID())")) }

    func testNewInstallSeesItUntilDone() throws {
        let d = try defaults()
        Onboarding.prepare(d)
        XCTAssertTrue(d.bool(forKey: Onboarding.key))
        // Bước 3 đã lưu dữ liệu mà app bị tắt giữa chừng: vẫn còn hướng dẫn.
        d.set(Data(), forKey: "history.live")
        Onboarding.prepare(d)
        XCTAssertTrue(d.bool(forKey: Onboarding.key))
        d.set(false, forKey: Onboarding.key)
        Onboarding.prepare(d)
        XCTAssertFalse(d.bool(forKey: Onboarding.key))
    }

    func testNameIsOnlyKeptForExistingUsers() throws {
        let new = try defaults(), named = try defaults()
        Onboarding.prepare(new)
        XCTAssertNil(new.string(forKey: "playerName"))
        named.set("live", forKey: "source")
        named.set("An", forKey: "playerName")
        Onboarding.prepare(named)
        XCTAssertEqual(named.string(forKey: "playerName"), "An")
    }

    func testExistingUserNeverSeesIt() throws {
        for key in ["source", "history.live", "history.mock"] {
            let d = try defaults()
            d.set("x", forKey: key)
            Onboarding.prepare(d)
            XCTAssertFalse(d.bool(forKey: Onboarding.key), key)
            XCTAssertEqual(d.string(forKey: "playerName"), "DUC")
        }
    }
}
