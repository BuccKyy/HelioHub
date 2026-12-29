import Foundation

/// EXP trong ngày: Recovery, Sleep, Strain mỗi thứ tối đa 100, cộng 1 điểm cho mỗi phút tập (tối đa 100).
enum PlayerStats {
    static let dailyGoal = 400

    enum Source: CaseIterable, Sendable { case recovery, sleep, strain, workout }

    static func exp(from source: Source, in report: DayReport) -> Int {
        let s = report.scores
        switch source {
        case .recovery: return Int((s.recovery ?? 0).rounded())
        case .sleep: return Int((s.sleep ?? 0).rounded())
        case .strain: return Int((s.strain ?? 0).rounded())
        case .workout: return workoutExp(report.workouts)
        }
    }

    static func exp(for report: DayReport) -> Int {
        Source.allCases.reduce(0) { $0 + exp(from: $1, in: report) }
    }

    static func workoutExp(_ workouts: [WorkoutEntry]) -> Int {
        Int(min(100, workouts.reduce(0) { $0 + $1.minutes }).rounded())
    }

    static func status(recovery: Double?) -> String {
        guard let recovery else { return String(localized: "Chờ dữ liệu") }
        if recovery >= 67 { return String(localized: "Sẵn sàng") }
        return recovery >= 34 ? String(localized: "Vừa sức") : String(localized: "Nên nghỉ")
    }
}
