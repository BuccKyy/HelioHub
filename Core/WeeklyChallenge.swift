import Foundation

/// Thẻ thách đấu tuần ngang hàng không cần server (kiểu Nintendo StreetPass qua link heliohub:// hoặc AirDrop/iMessage).
/// Chỉ đóng gói chỉ số trò chơi của tuần (không chứa dữ liệu y tế thô hay khóa).
struct WeeklyChallenge: Codable, Equatable, Sendable {
    let name: String
    let beastRaw: String
    let form: Int
    let greenDays: Int
    let workouts: Int
    let sri: Int?
    let sleepAvgMin: Int?
    let weekKey: String

    var beast: Beast { Beast(rawValue: beastRaw) ?? .phoenix }

    init(name: String, beast: Beast, form: Int, greenDays: Int, workouts: Int, sri: Int?, sleepAvgMin: Int?, weekKey: String) {
        self.name = name
        self.beastRaw = beast.rawValue
        self.form = form
        self.greenDays = greenDays
        self.workouts = workouts
        self.sri = sri
        self.sleepAvgMin = sleepAvgMin
        self.weekKey = weekKey
    }

    static let scheme = "heliohub"

    static func make(name: String, beast: Beast, form: Int, reports: [DayReport], today: Date, calendar: Calendar = .current) -> WeeklyChallenge {
        let week = Array(reports.suffix(7))
        let green = week.compactMap(\.scores.recovery).filter { $0 >= 67 }.count
        let workouts = week.reduce(0) { $0 + $1.workouts.count }
        let sri = week.compactMap(\.regularity).last.map { Int($0.rounded()) }
        let sleepAvg = Stats.mean(week.compactMap { $0.sleep?.asleepMinutes }).map { Int($0.rounded()) }
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return WeeklyChallenge(
            name: cleanName.isEmpty ? "Người chơi" : String(cleanName.prefix(20)),
            beast: beast,
            form: min(3, max(0, form)),
            greenDays: green,
            workouts: workouts,
            sri: sri,
            sleepAvgMin: sleepAvg,
            weekKey: DayKey.text(today, calendar)
        )
    }

    /// Mã hóa thành link tĩnh `heliohub://challenge?d=<base64url>` để gửi qua tin nhắn.
    var shareLink: String? {
        guard let data = try? JSONEncoder().encode(self) else { return nil }
        let b64 = data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        return "\(Self.scheme)://challenge?d=\(b64)"
    }

    static func decode(from text: String) -> WeeklyChallenge? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let payload: String
        if let url = URL(string: trimmed),
           url.scheme == Self.scheme,
           let comps = URLComponents(url: url, resolvingAgainstBaseURL: false),
           let d = comps.queryItems?.first(where: { $0.name == "d" })?.value {
            payload = d
        } else {
            return nil
        }
        var b64 = payload.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        let pad = (4 - b64.count % 4) % 4
        b64 += String(repeating: "=", count: pad)
        guard let data = Data(base64Encoded: b64) else { return nil }
        return try? JSONDecoder().decode(WeeklyChallenge.self, from: data)
    }
}
