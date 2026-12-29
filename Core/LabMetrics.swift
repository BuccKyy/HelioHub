import Foundation

/// Khoảng tham chiếu cho người lớn khỏe mạnh, dùng như cột "tham chiếu" trong phiếu xét nghiệm.
struct Reference: Sendable {
    enum Flag: Sendable { case low, within, high }

    var lo: Double?
    var hi: Double?
    let scale: ClosedRange<Double>  // phạm vi của thước vẽ
    let text: String
    var isAppTarget = false

    /// So bằng số đã làm tròn như khi hiển thị, để nhãn không mâu thuẫn với con số.
    func flag(_ value: Double, digits: Int = 0) -> Flag {
        let unit = pow(10, Double(digits))
        let shown = (value * unit).rounded() / unit
        if let lo, shown < lo { return .low }
        if let hi, shown > hi { return .high }
        return .within
    }

    // National Sleep Foundation, Sleep Health 2017
    static let efficiency = Reference(lo: 85, scale: 60...100, text: "≥ 85%")
    static let latency = Reference(hi: 30, scale: 0...60, text: String(localized: "≤ 30 phút"))
    static let waso = Reference(hi: 20, scale: 0...60, text: String(localized: "≤ 20 phút"))
    // Merck Manual, giấc ngủ người trẻ. Core của Apple gồm N1 (2–5%) và N2 (45–55%).
    static let deep = Reference(lo: 13, hi: 23, scale: 0...40, text: "13–23%")
    static let rem = Reference(lo: 20, hi: 25, scale: 0...40, text: "20–25%")
    static let core = Reference(lo: 47, hi: 60, scale: 30...80, text: "47–60%")
    // Medtronic, sinh hiệu người lớn
    static let spo2 = Reference(lo: 95, hi: 100, scale: 88...100, text: "95–100%")
    static let breathing = Reference(lo: 12, hi: 20, scale: 6...26, text: "12–20")
    // Mục tiêu của app, cùng số với Sleep Score
    static let duration = Reference(
        lo: Scoring.sleepTargetHours.lo * 60, hi: Scoring.sleepTargetHours.hi * 60, scale: 240...600, text: String(localized: "7,5–8,5 giờ"), isAppTarget: true)
}

struct LabMetric: Identifiable, Sendable {
    let name: String
    let value: Double?
    var unit = ""
    var digits = 0
    let reference: Reference
    var stage: SleepStage?

    var id: String { name }
    var flag: Reference.Flag? { value.map { reference.flag($0, digits: digits) } }
}

extension SleepSummary {
    private var firstAsleep: Date? { timeline.first { $0.stage.isAsleep }?.start }

    /// Từ lúc lên giường tới lúc ngủ; nil khi nguồn không ghi giờ lên giường.
    var latencyMinutes: Double? {
        guard let firstAsleep, firstAsleep > bedtime else { return nil }
        return firstAsleep.timeIntervalSince(bedtime) / 60
    }

    /// Thời gian thức sau khi đã ngủ và trước lần dậy cuối (WASO).
    var wasoMinutes: Double {
        guard let firstAsleep, let lastAsleep = timeline.last(where: { $0.stage.isAsleep })?.end else { return 0 }
        return timeline.filter { $0.stage == .awake && $0.start >= firstAsleep && $0.end <= lastAsleep }
            .reduce(0) { $0 + $1.end.timeIntervalSince($1.start) / 60 }
    }

    func share(_ stage: SleepStage) -> Double { minutes[stage, default: 0] / asleepMinutes * 100 }

    var continuity: [LabMetric] {
        [
            LabMetric(name: String(localized: "Tổng thời gian ngủ"), value: asleepMinutes, unit: String(localized: "phút"), reference: .duration),
            LabMetric(name: String(localized: "Hiệu suất giấc ngủ"), value: efficiency, unit: "%", reference: .efficiency),
            LabMetric(name: String(localized: "Thức giữa giấc"), value: wasoMinutes, unit: String(localized: "phút"), reference: .waso),
            LabMetric(name: String(localized: "Thời gian vào giấc"), value: latencyMinutes, unit: String(localized: "phút"), reference: .latency),
        ]
    }

    /// Phần trăm trên thời gian ngủ thực.
    var architecture: [LabMetric] {
        [
            LabMetric(name: String(localized: "Sâu (N3)"), value: share(.deep), unit: "%", reference: .deep, stage: .deep),
            LabMetric(name: "REM", value: share(.rem), unit: "%", reference: .rem, stage: .rem),
            LabMetric(name: String(localized: "Nông (N1 + N2)"), value: share(.core), unit: "%", reference: .core, stage: .core),
        ]
    }
}

extension SleepStage {
    var isAsleep: Bool { self == .deep || self == .rem || self == .core }
}

extension DailySummary {
    var breathing: [LabMetric] {
        [
            LabMetric(name: "SpO₂", value: spo2Avg, unit: "%", digits: 1, reference: .spo2),
            LabMetric(name: String(localized: "Nhịp thở"), value: respiratoryRate, unit: String(localized: "lần/phút"), digits: 1, reference: .breathing),
        ]
    }
}
