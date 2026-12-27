import Foundation

/// Các con tem khoa học mở khóa từ mốc sinh học thật (chỉ đọc từ lịch sử và báo cáo trên máy).
enum ScienceStamp: String, CaseIterable, Identifiable, Sendable {
    case sriWeek, deepNightLow, fastHRR, unbrokenSleep, zone5Peak, solidWeekSleep

    var id: String { rawValue }

    var title: String {
        switch self {
        case .sriWeek: "Nhịp đều"
        case .deepNightLow: "Tim đêm êm"
        case .fastHRR: "Hồi nhịp nhanh"
        case .unbrokenSleep: "Giấc liền mạch"
        case .zone5Peak: "Chạm Vùng 5"
        case .solidWeekSleep: "Tuần đủ giấc"
        }
    }

    var code: String {
        switch self {
        case .sriWeek: "SRI≥80"
        case .deepNightLow: "<48 BPM"
        case .fastHRR: "HRR≥30"
        case .unbrokenSleep: "WASO≤10"
        case .zone5Peak: "ZONE 5"
        case .solidWeekSleep: "5×7.5H"
        }
    }

    var rule: String {
        switch self {
        case .sriWeek: "Đạt độ đều giấc ngủ SRI từ 80 trở lên"
        case .deepNightLow: "Nửa giờ ngủ thấp nhất dưới 48 bpm"
        case .fastHRR: "Nhịp tim hạ từ 30 bpm trở lên sau 1 phút dừng tập"
        case .unbrokenSleep: "Ngủ từ 7 giờ và thức giữa giấc không quá 10 phút"
        case .zone5Peak: "Đạt từ 90% nhịp tim tối đa trong một buổi tập"
        case .solidWeekSleep: "Ít nhất 5 đêm ngủ từ 7,5 giờ trong 7 đêm gần nhất"
        }
    }

    static func earned(
        reports: [DayReport],
        history: History,
        today: Date,
        maxHR: Int,
        calendar: Calendar
    ) -> Set<ScienceStamp> {
        var out = Set<ScienceStamp>()
        if history.points(.regularity, last: 90, today: today, calendar: calendar).contains(where: { $0.value >= 80 }) {
            out.insert(.sriWeek)
        }
        if reports.contains(where: { ($0.nightLow?.bpm ?? 999) < 48 }) {
            out.insert(.deepNightLow)
        }
        if reports.contains(where: { r in
            r.workouts.contains { (r.heartRateRecovery($0)?.one ?? 0) >= 30 }
        }) {
            out.insert(.fastHRR)
        }
        if reports.contains(where: { r in
            guard let s = r.sleep else { return false }
            return s.asleepMinutes >= 420 && s.wasoMinutes <= 10
        }) {
            out.insert(.unbrokenSleep)
        }
        if reports.contains(where: { r in
            r.workouts.contains { ($0.maxHR ?? 0) >= 0.9 * Double(maxHR) }
        }) {
            out.insert(.zone5Peak)
        }
        let goodNights = (0..<7).filter { back in
            let d = calendar.date(byAdding: .day, value: -back, to: today)!
            return (history[d, calendar]?.asleep ?? 0) >= History.sleepNeed
        }.count
        if goodNights >= 5 {
            out.insert(.solidWeekSleep)
        }
        return out
    }
}
