import XCTest
@testable import HelioHub

/// Giao diện có hai thứ tiếng: thiếu một bản dịch hoặc lệch một chỗ điền số là hỏng câu.
final class LanguageTests: XCTestCase {
    private func table(_ language: String) throws -> [String: String] {
        let folder = try XCTUnwrap(Bundle.main.path(forResource: language, ofType: "lproj"))
        var all = try XCTUnwrap(NSDictionary(contentsOfFile: folder + "/Localizable.strings") as? [String: String])
        let plurals = NSDictionary(contentsOfFile: folder + "/Localizable.stringsdict") as? [String: [String: Any]] ?? [:]
        // Lấy dạng số nhiều làm đại diện cho câu có số ít và số nhiều.
        for (key, rule) in plurals {
            var text = try XCTUnwrap(rule["NSStringLocalizedFormatKey"] as? String)
            for (name, value) in rule {
                guard let forms = value as? [String: String], let other = forms["other"] else { continue }
                text = text.replacingOccurrences(of: "%(\\d+\\$)?#@\(name)@", with: other.replacingOccurrences(of: "$", with: "\\$"), options: .regularExpression)
            }
            all[key] = text
        }
        return all
    }

    /// Kiểu dữ liệu theo đúng thứ tự tham số, ví dụ ["1@", "2lld"].
    private func slots(_ text: String) -> [String] {
        let plain = text.replacingOccurrences(of: "%%", with: "")
        let regex = try! NSRegularExpression(pattern: "%(?:(\\d+)\\$)?(lld|@|u)")
        return regex.matches(in: plain, range: NSRange(plain.startIndex..., in: plain)).enumerated().map { i, m in
            let place = Range(m.range(at: 1), in: plain).map { String(plain[$0]) } ?? "\(i + 1)"
            return place + plain[Range(m.range(at: 2), in: plain)!]
        }.sorted()
    }

    func testEveryStringHasBothLanguagesAndTheSameSlots() throws {
        let vi = try table("vi"), en = try table("en")
        XCTAssertGreaterThan(vi.count, 900)
        XCTAssertEqual(Set(vi.keys).symmetricDifference(en.keys), [])
        for (key, text) in en {
            XCTAssertFalse(text.isEmpty, key)
            XCTAssertEqual(slots(text), slots(key), key)
            XCTAssertNil(text.range(of: "[ăâđêôơưĂÂĐÊÔƠƯ\\u1EA0-\\u1EF9]", options: .regularExpression), "Còn tiếng Việt: \(text)")
        }
    }

    func testEnglishClockKeeps24Hours() throws {
        let night = try XCTUnwrap(Calendar.current.date(bySettingHour: 22, minute: 5, second: 0, of: .now))
        let midnight = try XCTUnwrap(Calendar.current.date(bySettingHour: 0, minute: 5, second: 0, of: .now))
        for region in ["US", "GB", "VN"] {
            let style = Date.FormatStyle.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits).locale(Language.english(region: region))
            XCTAssertEqual(night.formatted(style), "22:05", region)
            XCTAssertEqual(midnight.formatted(style), "00:05", region)
        }
    }

    /// Tên môn được lưu bằng tiếng Việt và chỉ dịch lúc hiện.
    func testSportNamesAreTranslated() throws {
        let en = try table("en")
        for choice in SportChoice.all where choice.label.range(of: "[^\\x00-\\x7F]", options: .regularExpression) != nil {
            XCTAssertNotNil(en[choice.label], choice.label)
        }
        XCTAssertEqual(WorkoutKind.sport("Cầu lông").label, "Cầu lông")
    }
}
