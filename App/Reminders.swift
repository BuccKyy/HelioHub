import Foundation
import UserNotifications

/// Thông báo hẹn ngay trên iPhone, không qua máy chủ.
enum Reminders {
    enum Kind: String, CaseIterable, Identifiable {
        case morning, bed, journal, expiry, backup
        var id: String { rawValue }
        var key: String { "remind.\(rawValue)" }
        var label: String {
            switch self {
            case .morning: String(localized: "Lời nhắn buổi sáng")
            case .bed: String(localized: "Giờ lên giường")
            case .journal: String(localized: "Ghi nhật ký")
            case .expiry: String(localized: "App sắp hết hạn")
            case .backup: String(localized: "Sao lưu mỗi tuần")
            }
        }
        var isOn: Bool { UserDefaults.standard.bool(forKey: key) }
    }

    struct Item: Equatable {
        let id: String
        let date: Date
        let title: String
        let body: String
    }

    static let journalHour = 21
    /// Giờ nhắc buổi sáng, tính bằng phút từ 0:00. Người dùng tự chọn trong Cài đặt.
    static let morningKey = "remind.morningMinute"
    static let morningDefault = 7 * 60
    static let backupHour = 20

    /// Hẹn sẵn 7 ngày vì bản cài miễn phí cũng chỉ sống 7 ngày; mỗi lần mở app thì hẹn lại.
    static func items(_ kinds: Set<Kind>, bed: Double?, hasLoggedToday: Bool, expiry: Date?, lastBackup: Date? = nil, morning: Int = morningDefault, hasCared: Bool = false, now: Date, calendar: Calendar) -> [Item] {
        let today = calendar.startOfDay(for: now)
        var out: [Item] = []
        for ahead in 0..<7 {
            let day = calendar.date(byAdding: .day, value: ahead, to: today)!
            // App không chạy nền nên lời nhắc không nói số đo, chỉ mời mở app.
            if kinds.contains(.morning), ahead > 0 || !hasCared,
               let at = calendar.date(bySettingHour: morning / 60, minute: morning % 60, second: 0, of: day) {
                out.append(Item(id: "morning\(ahead)", date: at, title: String(localized: "Chào buổi sáng!"), body: String(localized: "Linh thú có lời nhắn và một việc nhỏ cho bạn hôm nay.")))
            }
            if kinds.contains(.bed), let bed {
                let midnight = calendar.date(byAdding: .day, value: 1, to: day)!
                out.append(Item(id: "bed\(ahead)", date: midnight.addingTimeInterval((bed - 30) * 60), title: String(localized: "Còn 30 phút nữa là giờ lên giường"), body: String(localized: "Kế hoạch tối nay: lên giường lúc \(Format.clock(hour: (bed / 60 + 24).truncatingRemainder(dividingBy: 24))).")))
            }
            if kinds.contains(.journal), ahead > 0 || !hasLoggedToday {
                out.append(Item(id: "journal\(ahead)", date: calendar.date(byAdding: .hour, value: journalHour, to: day)!, title: String(localized: "Hôm nay của bạn thế nào?"), body: String(localized: "Mở tab Nhật ký và chạm vài ô để so với số đo sáng mai.")))
            }
        }
        if kinds.contains(.expiry), let expiry {
            let when = expiry.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits).day().month(.defaultDigits).locale(Language.locale))
            for hours in [24.0, 3] {
                out.append(Item(id: "expiry\(Int(hours))", date: expiry.addingTimeInterval(-hours * 3600), title: String(localized: "Helio Hub sắp hết hạn"), body: String(localized: "Cắm iPhone vào Mac và cài lại trước \(when).")))
            }
        }
        // Tối Chủ nhật, trừ khi trong 6 ngày trước đó đã sao lưu.
        if kinds.contains(.backup), let sunday = calendar.nextDate(after: now, matching: DateComponents(hour: backupHour, weekday: 1), matchingPolicy: .nextTime),
           (lastBackup ?? .distantPast) < sunday.addingTimeInterval(-6 * 86400) {
            out.append(Item(id: "backup", date: sunday, title: String(localized: "Sao lưu Helio Hub"), body: String(localized: "Mở Cài đặt → Sao lưu cục bộ → Xuất JSON để giữ dữ liệu của tuần này.")))
        }
        return out.filter { $0.date > now }
    }

    static func schedule(bed: Double?, hasLoggedToday: Bool, hasCared: Bool) {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        let calendar = Calendar.current
        let morning = UserDefaults.standard.object(forKey: morningKey) as? Int ?? morningDefault
        let last = UserDefaults.standard.double(forKey: LocalBackup.lastKey)
        for item in items(Set(Kind.allCases.filter(\.isOn)), bed: bed, hasLoggedToday: hasLoggedToday, expiry: expiry, lastBackup: last > 0 ? Date(timeIntervalSince1970: last) : nil, morning: morning, hasCared: hasCared, now: Date(), calendar: calendar) {
            let content = UNMutableNotificationContent()
            (content.title, content.body, content.sound) = (item.title, item.body, .default)
            let at = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: item.date)
            center.add(UNNotificationRequest(identifier: item.id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: at, repeats: false)))
        }
    }

    static func ask() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    /// Hạn của chữ ký, đọc từ hồ sơ đi kèm bản cài. Máy ảo không có hồ sơ này.
    static let expiry: Date? = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision").flatMap { try? Data(contentsOf: $0) }.flatMap(expiry(in:))

    /// Hiện cảnh báo trên Home khi chữ ký còn dưới 36 giờ (hoặc đã quá hạn).
    static func isExpiringSoon(expiry: Date?, now: Date = Date(), hours: Double = 36) -> Bool {
        guard let expiry else { return false }
        return expiry.timeIntervalSince(now) <= hours * 3600
    }

    static func expiry(in profile: Data) -> Date? {
        guard let start = profile.range(of: Data("<?xml".utf8)), let end = profile.range(of: Data("</plist>".utf8), in: start.lowerBound..<profile.endIndex),
              let plist = try? PropertyListSerialization.propertyList(from: profile[start.lowerBound..<end.upperBound], format: nil) as? [String: Any]
        else { return nil }
        return plist["ExpirationDate"] as? Date
    }
}
