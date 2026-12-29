import Foundation

/// Áo lễ hội: Giáng sinh suốt tháng 12 cho app và widget, Tết cho vườn cherry. Tự mặc, tự cởi, tắt được trong Cài đặt.
enum Season {
    static let key = "festive"
    /// Màu và hình đọc cờ này rất nhiều lần mỗi khung nên tính sẵn; gọi `refresh` khi mở app, khi đổi cài đặt và khi làm lịch widget.
    private(set) static var isOn = false

    static func refresh(now: Date = Date()) {
        isOn = isFestive(now, isAllowed: Shared.defaults.object(forKey: key) as? Bool ?? true)
    }

    static func isFestive(_ date: Date, isAllowed: Bool, calendar: Calendar = .current) -> Bool {
        isAllowed && calendar.component(.month, from: date) == 12
    }

    static func greeting(_ date: Date, name: String, calendar: Calendar = .current) -> String {
        let day = calendar.component(.day, from: date)
        return day < 24 ? String(localized: "Còn \(25 - day) ngày nữa là Giáng sinh, \(name).") : day <= 25 ? String(localized: "Giáng sinh an lành, \(name).") : String(localized: "Mùa lễ an lành, \(name).")
    }

    /// Mùng 1 Tết theo lịch Việt Nam. iOS 17 chưa có lịch Việt, còn lịch Trung Quốc thì lệch một ngày năm 2030.
    private static let tet = [(2027, 2, 6), (2028, 1, 26), (2029, 2, 13), (2030, 2, 2), (2031, 1, 23), (2032, 2, 11), (2033, 1, 31), (2034, 2, 19), (2035, 2, 8), (2036, 1, 28)]

    /// Còn mấy ngày tới mùng 1 (0 là mùng 1, -6 là mùng 7); nil khi ngoài dịp Tết, tức trước đó quá một tuần hoặc sau mùng 7.
    static func daysToTet(_ date: Date, isAllowed: Bool, calendar: Calendar = .current) -> Int? {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        let today = gregorian.startOfDay(for: date), year = gregorian.component(.year, from: date)
        guard isAllowed, let (y, m, d) = tet.first(where: { $0.0 == year }),
            let first = gregorian.date(from: DateComponents(year: y, month: m, day: d)),
            let days = gregorian.dateComponents([.day], from: today, to: first).day, (-6...7).contains(days) else { return nil }
        return days
    }

    static func tetGreeting(_ days: Int, name: String) -> String {
        days == 1 ? String(localized: "Giao thừa ấm áp, \(name).") : days > 0 ? String(localized: "Còn \(days) ngày nữa là Tết, \(name).") : String(localized: "Chúc mừng năm mới, \(name).")
    }

    /// Lời chúc trong bao lì xì, bốc ngẫu nhiên khi hái trái đầu tiên của ngày.
    static var tetWishes: [String] {
        [
            String(localized: "Lì xì: ngủ ngon cả năm."), String(localized: "Lì xì: tim khỏe, chân bền."), String(localized: "Lì xì: hồi phục nhanh như mây bay."),
            String(localized: "Lì xì: bình an và đủ đầy."), String(localized: "Lì xì: mỗi ngày một trái ngọt."), String(localized: "Lì xì: đi đâu cũng có bạn đồng hành."),
        ]
    }
}
