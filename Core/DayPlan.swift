import Foundation

/// Chế độ lập kế hoạch giấc ngủ (học hỏi từ WHOOP Sleep Planner).
enum SleepMode: String, CaseIterable, Identifiable, Sendable {
    case peak, perform, getBy
    var id: String { rawValue }
    var label: String {
        switch self {
        case .peak: String(localized: "Đỉnh cao")
        case .perform: String(localized: "Ổn định")
        case .getBy: String(localized: "Vừa đủ")
        }
    }
    var factor: Double {
        switch self {
        case .peak: 1.0
        case .perform: 0.88
        case .getBy: 0.78
        }
    }
}

/// Gợi ý cho hôm nay. Các mốc là quy tắc của app, không phải lời khuyên y tế.
struct DayPlan: Equatable, Sendable {
    /// nil khi chưa có Recovery.
    let strain: ClosedRange<Double>?
    let reasons: [String]
    /// Phút tính từ 0:00 ngày mai, thường âm. nil khi chưa đủ 7 đêm.
    let bed: Double?
    let sleepGoal: Double
    let usualWake: Double?
    let usualIdle: Double?

    static let highDebt = 300.0, highLoad = 1.3

    init(report: DayReport, history: History, today: Date, calendar: Calendar, bodySignals: BodySignals? = nil) {
        let debt = history.sleepDebt(today: today, calendar: calendar)
        let load = history.load(today: today, calendar: calendar)

        var why: [String] = []
        if let recovery = report.scores.recovery {
            // Cùng mốc 34 và 67 với trạng thái nhân vật.
            var target = recovery >= 67 ? 55.0...75 : recovery >= 34 ? 35.0...55 : 10.0...30
            why.append(String(localized: "Hồi phục \(Int(recovery.rounded()))"))
            var isEased = false
            if let debt, debt.minutes >= Self.highDebt {
                why.append(String(localized: "nợ ngủ \(Int((debt.minutes / 60).rounded())) giờ"))
                isEased = true
            }
            if let load, load.week >= load.month * Self.highLoad {
                why.append(String(localized: "tuần này tập nặng hơn thường lệ \(Int(((load.week / load.month - 1) * 100).rounded()))%"))
                isEased = true
            }
            if bodySignals?.state == .alert {
                why.append(String(localized: "tín hiệu đêm đang lệch khỏi mức quen"))
                isEased = true
            }
            if isEased { target = max(0, target.lowerBound - 10)...(target.upperBound - 10) }
            strain = target
        } else {
            strain = nil
        }
        reasons = why

        // Trả nợ dần trong một tuần, mỗi đêm ngủ thêm nhiều nhất 45 phút.
        sleepGoal = History.sleepNeed + min(45, (debt?.minutes ?? 0) / 7)
        let nights = (0..<14).compactMap { history[calendar.date(byAdding: .day, value: -$0, to: today)!, calendar] }
        let wakes = nights.compactMap(\.wake)
        // Phần nằm mà không ngủ: lúc chờ ngủ và các lần thức giữa đêm.
        let idle = nights.compactMap { n -> Double? in
            guard let bed = n.bed, let wake = n.wake, let asleep = n.asleep else { return nil }
            return max(0, wake - bed - asleep)
        }
        if wakes.count >= History.minNights, let wake = Stats.median(wakes), let idle = Stats.median(idle) {
            usualWake = wake
            usualIdle = min(60, idle)
            bed = ((wake - sleepGoal - min(60, idle)) / 5).rounded(.down) * 5
        } else {
            (usualWake, usualIdle, bed) = (nil, nil, nil)
        }
    }

    /// Tính giờ lên giường và nhu cầu ngủ theo chế độ (Đỉnh cao / Ổn định / Vừa đủ) và phụ tải Strain hôm nay.
    func schedule(for mode: SleepMode, strain: Double? = nil) -> (bed: Double, need: Double)? {
        guard let wake = usualWake, let idle = usualIdle else { return nil }
        let strainBonus = strain.map { min(30.0, max(0.0, ($0 - 40.0) * 0.5)) } ?? 0
        let need = max(330.0, (sleepGoal + strainBonus) * mode.factor)
        let bedTime = ((wake - need - idle) / 5).rounded(.down) * 5
        return (bedTime, need)
    }
}
