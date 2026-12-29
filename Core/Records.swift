import Foundation

enum RecordKind: String, CaseIterable, Identifiable, Sendable {
    case restingHR, hrv, recovery, deep, sleepScore, strain, heartDrop, steps
    var id: String { rawValue }

    var name: String {
        switch self {
        case .restingHR: String(localized: "Nhịp nghỉ thấp nhất")
        case .hrv: String(localized: "HRV cao nhất (SDNN)")
        case .recovery: String(localized: "Hồi phục cao nhất")
        case .deep: String(localized: "Đêm ngủ sâu dài nhất")
        case .sleepScore: String(localized: "Điểm giấc ngủ cao nhất")
        case .strain: String(localized: "Vận động cao nhất")
        case .heartDrop: String(localized: "Hạ nhịp 1 phút nhanh nhất")
        case .steps: String(localized: "Nhiều bước nhất")
        }
    }
    var isLowBetter: Bool { self == .restingHR }

    func value(in r: DayReport) -> Double? {
        switch self {
        case .restingHR: r.daily.restingHR
        // Một hai mẫu HRV thì quá nhiễu để gọi là kỷ lục.
        case .hrv: (r.vitals[.hrv]?.count ?? 0) >= 3 ? r.daily.hrvAvgMs : nil
        case .recovery: r.scores.recovery
        case .deep: r.sleep?.minutes[.deep]
        case .sleepScore: r.scores.sleep
        case .strain: r.scores.strain
        case .heartDrop: r.workouts.compactMap { r.heartRateRecovery($0)?.one }.max()
        case .steps: r.daily.steps
        }
    }

    func isBetter(_ a: Double, than b: Double) -> Bool { isLowBetter ? a < b : a > b }
}

struct Record: Codable, Equatable, Sendable {
    let value: Double
    let day: Date
}

/// Kỷ lục giữ mãi, kể cả khi ngày đó đã ra khỏi 14 ngày đang hiện.
struct Records: Codable, Equatable, Sendable {
    private var best: [String: Record] = [:]
    /// Ít ngày hơn thế thì ngày nào cũng phá kỷ lục, nên không báo.
    static let minDays = 4

    subscript(_ kind: RecordKind) -> Record? { best[kind.rawValue] }

    mutating func forget(_ kind: RecordKind) { best[kind.rawValue] = nil }

    /// Trả về những kỷ lục vừa bị phá trong ngày mới nhất. Ngày còn trong `reports` được tính lại, phòng khi Zepp sửa số.
    mutating func update(_ reports: [DayReport]) -> [RecordKind] {
        var beaten: [RecordKind] = []
        for kind in RecordKind.allCases {
            let known = reports.compactMap { r in kind.value(in: r).map { Record(value: $0, day: r.day) } }
            let old = self[kind]
            let kept = old.flatMap { o in known.contains { $0.day == o.day } ? nil : o }
            let new = ([kept].compactMap { $0 } + known).reduce(nil as Record?) { top, next in
                top.map { kind.isBetter(next.value, than: $0.value) ? next : $0 } ?? next
            }
            best[kind.rawValue] = new
            if let old, let new, new.day == reports.last?.day, old.day != new.day, kind.isBetter(new.value, than: old.value), known.count >= Self.minDays {
                beaten.append(kind)
            }
        }
        return beaten
    }
}
