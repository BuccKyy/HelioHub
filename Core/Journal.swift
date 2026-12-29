import Foundation

enum Habit: String, Codable, CaseIterable, Identifiable, Sendable {
    case coffee, alcohol, lateMeal, stress, screen, lateWorkout, relax, nap
    var id: String { rawValue }
    var name: String {
        switch self {
        case .coffee: String(localized: "Cà phê muộn")
        case .alcohol: String(localized: "Rượu bia")
        case .lateMeal: String(localized: "Ăn khuya")
        case .stress: String(localized: "Căng thẳng")
        case .screen: String(localized: "Màn hình trước ngủ")
        case .lateWorkout: String(localized: "Tập muộn")
        case .relax: String(localized: "Thư giãn / thở 4–4")
        case .nap: String(localized: "Ngủ trưa")
        }
    }
    /// Quy ước để ngày nào cũng ghi giống nhau.
    var rule: String {
        switch self {
        case .coffee: String(localized: "Sau 14:00")
        case .alcohol: String(localized: "Từ một ly")
        case .lateMeal: String(localized: "Trong 2 giờ trước ngủ")
        case .stress: String(localized: "Hơn ngày thường")
        case .screen: String(localized: "Trong 1 giờ trước ngủ")
        case .lateWorkout: String(localized: "Sau 20:00")
        case .relax: String(localized: "Trước khi ngủ")
        case .nap: String(localized: "Từ 20 phút")
        }
    }
    var icon: String {
        switch self {
        case .coffee: "cup.and.saucer.fill"
        case .alcohol: "wineglass.fill"
        case .lateMeal: "fork.knife"
        case .stress: "bolt.fill"
        case .screen: "iphone"
        case .lateWorkout: "figure.run"
        case .relax: "wind"
        case .nap: "moon.zzz.fill"
        }
    }
}

/// Số đo sáng hôm sau đem ra so.
enum Outcome: String, CaseIterable, Identifiable, Sendable {
    case hrv, restingHR, sleepHR, asleep, waso, deep
    var id: String { rawValue }
    var name: String {
        switch self {
        case .hrv: "HRV"
        case .restingHR: String(localized: "Nhịp nghỉ")
        case .sleepHR: String(localized: "Nhịp tim khi ngủ")
        case .asleep: String(localized: "Thời gian ngủ")
        case .waso: String(localized: "Thức giữa giấc")
        case .deep: String(localized: "Ngủ sâu")
        }
    }
    var unit: String {
        switch self {
        case .hrv: "ms"
        case .restingHR, .sleepHR: "bpm"
        case .asleep, .waso, .deep: String(localized: "phút")
        }
    }
    func value(_ p: DayPoint) -> Double? {
        switch self {
        case .hrv: p.hrv
        case .restingHR: p.restingHR
        case .sleepHR: p.sleepHR
        case .asleep: p.asleep
        case .waso: p.waso
        case .deep: p.deep
        }
    }
    func formatDelta(_ d: Double) -> String {
        let n = Int(d.rounded())
        return n == 0 ? String(localized: "Như nhau") : "\(n > 0 ? "+" : "−")\(abs(n)) \(unit)"
    }
}

/// So các đêm có và không có một thói quen. Chỉ nói hai thứ đi kèm nhau, không nói cái nào gây ra cái nào.
struct Effect: Equatable, Sendable {
    static let minNights = 5

    let with: [Double]
    let without: [Double]

    var isReady: Bool { min(with.count, without.count) >= Self.minNights }
    var difference: Double? {
        guard isReady, let a = Stats.mean(with), let b = Stats.mean(without) else { return nil }
        return a - b
    }
    /// Độ lệch tính theo sai số chuẩn (Welch); ≥ 3 thì coi là khác rõ.
    var zScore: Double? {
        guard let difference, let a = Stats.variance(with), let b = Stats.variance(without) else { return nil }
        let error = (a / Double(with.count) + b / Double(without.count)).squareRoot()
        guard error > 0 else { return nil }
        return abs(difference) / error
    }
    /// Khác biệt lớn gấp 3 lần sai số chuẩn (Welch). Ngưỡng cao vì app so 20 cặp cùng lúc, ngưỡng thấp sẽ hay báo nhầm.
    var isClear: Bool {
        guard let zScore else { return false }
        return zScore >= 3
    }
}

/// Mỗi ngày đã ghi là một tập thói quen; tập rỗng nghĩa là "không có gì", khác với ngày chưa ghi.
struct Journal: Codable, Equatable, Sendable {
    private var days: [String: Set<Habit>] = [:]
    private(set) var customNames: [String] = []
    private var customDays: [String: Set<String>] = [:]

    enum CodingKeys: String, CodingKey { case days, customNames, customDays }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        days = try c.decodeIfPresent([String: Set<Habit>].self, forKey: .days) ?? [:]
        customNames = try c.decodeIfPresent([String].self, forKey: .customNames) ?? []
        customDays = try c.decodeIfPresent([String: Set<String>].self, forKey: .customDays) ?? [:]
    }

    subscript(_ day: Date, _ calendar: Calendar) -> Set<Habit>? {
        get { days[DayKey.text(day, calendar)] }
        set { days[DayKey.text(day, calendar)] = newValue }
    }
    var count: Int { days.count }

    /// Các thói quen hay ghi nhất. Không tính `day`, để nút trên Home không đổi chỗ ngay khi vừa chạm.
    func frequent(_ n: Int, before day: Date, _ calendar: Calendar) -> [Habit] {
        let key = DayKey.text(day, calendar), usual: [Habit] = [.coffee, .alcohol, .stress]
        let all = usual + Habit.allCases.filter { !usual.contains($0) }
        let counts = all.map { h in days.count { $0.key != key && $0.value.contains(h) } }
        return all.indices.sorted { (counts[$1], $0) < (counts[$0], $1) }.prefix(n).map { all[$0] }
    }

    mutating func addCustom(_ raw: String) {
        let clean = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, !customNames.contains(clean), customNames.count < 12 else { return }
        customNames.append(clean)
    }

    mutating func removeCustom(_ name: String) {
        customNames.removeAll { $0 == name }
        for key in customDays.keys { customDays[key]?.remove(name) }
    }

    func custom(on day: Date, _ calendar: Calendar) -> Set<String> {
        customDays[DayKey.text(day, calendar)] ?? []
    }

    mutating func toggleCustom(_ name: String, on day: Date, _ calendar: Calendar) {
        let key = DayKey.text(day, calendar)
        var set = customDays[key] ?? []
        if set.contains(name) { set.remove(name) } else { set.insert(name) }
        customDays[key] = set.isEmpty ? nil : set
        // Nếu ngày đó chưa có log mặc định, đánh dấu là đã ghi để đưa vào tập so sánh.
        if days[key] == nil, !set.isEmpty { days[key] = [] }
    }

    /// Tối ngày D đi với đêm rạng sáng ngày D + 1.
    func effect(of habit: Habit, on outcome: Outcome, history: History, today: Date, calendar: Calendar) -> Effect {
        var with: [Double] = [], without: [Double] = []
        for back in 1...History.span {
            let day = calendar.date(byAdding: .day, value: -back, to: today)!
            let next = calendar.date(byAdding: .day, value: 1, to: day)!
            guard let habits = self[day, calendar], let value = history[next, calendar].flatMap(outcome.value) else { continue }
            if habits.contains(habit) { with.append(value) } else { without.append(value) }
        }
        return Effect(with: with, without: without)
    }

    func effect(ofCustom name: String, on outcome: Outcome, history: History, today: Date, calendar: Calendar) -> Effect {
        var with: [Double] = [], without: [Double] = []
        for back in 1...History.span {
            let day = calendar.date(byAdding: .day, value: -back, to: today)!
            let next = calendar.date(byAdding: .day, value: 1, to: day)!
            guard self[day, calendar] != nil, let value = history[next, calendar].flatMap(outcome.value) else { continue }
            if custom(on: day, calendar).contains(name) { with.append(value) } else { without.append(value) }
        }
        return Effect(with: with, without: without)
    }

    /// Cặp thói quen → chỉ số rõ nhất trong 90 ngày (chỉ trả về khi vượt ngưỡng 3 SE).
    func topClearInsight(history: History, today: Date, calendar: Calendar) -> (label: String, outcome: Outcome, effect: Effect)? {
        var best: (label: String, outcome: Outcome, effect: Effect, score: Double)?
        let consider: (String, Outcome, Effect) -> Void = { label, outcome, eff in
            guard eff.isClear, let z = eff.zScore, (eff.difference.map { Int($0.rounded()) != 0 } ?? false) else { return }
            if best == nil || z > best!.score { best = (label, outcome, eff, z) }
        }
        for h in Habit.allCases {
            for o in Outcome.allCases {
                consider(h.name, o, effect(of: h, on: o, history: history, today: today, calendar: calendar))
            }
        }
        for name in customNames {
            for o in Outcome.allCases {
                consider(name, o, effect(ofCustom: name, on: o, history: history, today: today, calendar: calendar))
            }
        }
        return best.map { ($0.label, $0.outcome, $0.effect) }
    }

    private static func csvField(_ text: String) -> String {
        guard text.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" || $0 == "\r" }) else { return text }
        return "\"" + text.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    var csv: String {
        let allKeys = Set(days.keys).union(customDays.keys).sorted()
        let header = ([String(localized: "Ngày")] + Habit.allCases.map(\.name) + customNames).map(Self.csvField).joined(separator: ",")
        let rows = allKeys.map { day in
            let builtIn = days[day] ?? []
            let custom = customDays[day] ?? []
            return ([day] + Habit.allCases.map { builtIn.contains($0) ? "1" : "0" } + customNames.map { custom.contains($0) ? "1" : "0" }).joined(separator: ",")
        }
        return header + "\n" + rows.joined(separator: "\n") + (rows.isEmpty ? "" : "\n")
    }

    /// Nhật ký cho dữ liệu mẫu: cà phê muộn hay rơi vào trước đêm ngủ ít.
    static func sample(history: History, today: Date, calendar: Calendar) -> Journal {
        var out = Journal(), rng = SeededRandom(seed: 7)
        for back in (1...30).reversed() {
            let day = calendar.date(byAdding: .day, value: -back, to: today)!
            let next = calendar.date(byAdding: .day, value: 1, to: day)!
            guard let asleep = history[next, calendar]?.asleep else { continue }
            var habits: Set<Habit> = []
            if rng.uniform(0, 1) < (asleep < 420 ? 0.85 : 0.15) { habits.insert(.coffee) }
            if rng.uniform(0, 1) < 0.35 { habits.insert(.screen) }
            if rng.uniform(0, 1) < 0.1 { habits.insert(.alcohol) }
            out[day, calendar] = habits
        }
        return out
    }
}
