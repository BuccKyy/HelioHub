import Foundation

/// Dáng của một linh thú lúc này.
struct Look: Hashable, Sendable {
    /// 0 con non, 1 trưởng thành, 2 chiến giáp, 3 thần thú.
    var form = 1
    var hasAura = false

    static let names = [String(localized: "Con non"), String(localized: "Trưởng thành"), String(localized: "Chiến giáp"), String(localized: "Thần thú")]
    /// Số ngày tốt cần có cho từng dạng.
    static let needs = [0, 3, 10, 21]
    /// Hào quang sáng khi có ít nhất 3 ngày tốt trong 7 ngày gần nhất, không cần liền nhau.
    static let auraDays = 3
    static let auraWindow = 7
}

/// Những ngày tốt đã tích được. Chỉ tăng, không mất vì ngủ dở hay bỏ một ngày. Làm việc nhỏ linh thú rủ cũng là một ngày tốt.
struct Growth: Codable, Equatable, Sendable {
    private var days: [String: Set<String>] = [:]

    static func isGood(_ beast: Beast, _ report: DayReport, isFinished: Bool) -> Bool {
        let s = report.scores
        return switch beast {
        case .phoenix: (s.recovery ?? 0) >= 65
        case .turtle: (s.sleep ?? 0) >= 75
        // Strain và Energy còn đổi tới hết ngày nên chỉ xét ngày đã xong.
        case .dragon: isFinished && s.strain.map { $0 >= 45 || (s.recovery ?? 100) < 50 } ?? false
        case .qilin: isFinished && (s.energyCurrent ?? 0) >= 25
        }
    }

    static func rule(_ beast: Beast) -> String {
        switch beast {
        case .phoenix: String(localized: "Ngày có Hồi phục từ 65.")
        case .turtle: String(localized: "Đêm có điểm giấc ngủ từ 75.")
        case .dragon: String(localized: "Ngày có Vận động từ 45. Khi Hồi phục dưới 50 thì ngày nghỉ cũng được tính, vì lúc đó nghỉ mới là đúng.")
        case .qilin: String(localized: "Ngày kết thúc mà Năng lượng còn từ 25.")
        }
    }

    mutating func add(_ reports: [DayReport], today: Date, calendar: Calendar) {
        for beast in Beast.allCases {
            for r in reports where Self.isGood(beast, r, isFinished: r.day < today) {
                days[beast.rawValue, default: []].insert(Self.key(r.day, calendar))
            }
        }
    }

    func total(_ beast: Beast) -> Int { days[beast.rawValue]?.count ?? 0 }
    func form(_ beast: Beast) -> Int { Look.needs.lastIndex { total(beast) >= $0 } ?? 0 }
    func has(_ beast: Beast, on day: Date, calendar: Calendar = .current) -> Bool {
        days[beast.rawValue]?.contains(Self.key(day, calendar)) ?? false
    }

    /// Đánh dấu hoặc bỏ đánh dấu ngày đã làm việc nhỏ.
    mutating func care(_ beast: Beast, on day: Date, isDone: Bool, calendar: Calendar) {
        if isDone { days[beast.rawValue, default: []].insert(Self.key(day, calendar)) } else { days[beast.rawValue]?.remove(Self.key(day, calendar)) }
    }

    /// Số ngày tốt trong 7 ngày gần nhất, tính cả hôm nay.
    func recent(_ beast: Beast, today: Date, calendar: Calendar = .current) -> Int {
        (0..<Look.auraWindow).filter { has(beast, on: calendar.date(byAdding: .day, value: -$0, to: today)!, calendar: calendar) }.count
    }

    func look(_ beast: Beast, today: Date, calendar: Calendar = .current) -> Look {
        Look(form: form(beast), hasAura: recent(beast, today: today, calendar: calendar) >= Look.auraDays)
    }

    private static func key(_ day: Date, _ calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: day)
        return "\(c.year!)-\(c.month!)-\(c.day!)"
    }
}
