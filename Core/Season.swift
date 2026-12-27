import Foundation

/// Áo Giáng sinh: tự mặc suốt tháng 12, tự cởi khi sang năm mới. Tắt được trong Cài đặt.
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
}
