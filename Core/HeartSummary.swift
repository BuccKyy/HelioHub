import Foundation

/// Thống kê nhịp tim một ngày. Trung bình tính theo thời gian, vì buổi tập được đo dày hơn lúc nghỉ.
struct HeartSummary: Sendable {
    struct Hour: Identifiable, Sendable {
        let hour: Int
        let low: Double
        let high: Double
        let mean: Double
        var id: Int { hour }
    }

    let low: HeartRatePoint
    let peak: HeartRatePoint
    let mean: Double
    let hours: [Hour]
    /// Số phút trong từng vùng, cùng thứ tự với `Scoring.zones` (nặng nhất trước).
    let zoneMinutes: [Double]
    let belowZones: Double
    /// Trung bình lúc thức, từ khi dậy tới 21:00, bỏ các buổi tập.
    let awakeMean: Double?

    /// Phạm vi trục BPM; hạ đáy khi nhịp ngủ thấp hơn 40 để đường không bị cắt.
    var axis: ClosedRange<Double> { min(40, low.bpm - 4)...(max(120, peak.bpm) + 10) }

    init?(samples: [HeartRatePoint], day: Date, wake: Date?, workouts: [WorkoutEntry], maxHR: Double) {
        guard let low = samples.min(by: { $0.bpm < $1.bpm }), let peak = samples.max(by: { $0.bpm < $1.bpm }) else { return nil }
        self.low = low
        self.peak = peak
        let weighted = zip(samples, Scoring.sampleMinutes(samples)).map { (point: $0, minutes: $1) }
        func average(_ part: [(point: HeartRatePoint, minutes: Double)]) -> Double? {
            let total = part.reduce(0) { $0 + $1.minutes }
            return total > 0 ? part.reduce(0) { $0 + $1.point.bpm * $1.minutes } / total : nil
        }
        mean = average(weighted) ?? low.bpm

        hours = Dictionary(grouping: weighted) { Int($0.point.date.timeIntervalSince(day) / 3600) }
            .map { h, items in
                let bpms = items.map(\.point.bpm)
                return Hour(hour: h, low: bpms.min()!, high: bpms.max()!, mean: average(items) ?? bpms.min()!)
            }
            .sorted { $0.hour < $1.hour }

        var zones = Scoring.zones.map { _ in 0.0 }, below = 0.0
        for s in weighted {
            if let i = Scoring.zones.firstIndex(where: { s.point.bpm >= $0.pct * maxHR }) { zones[i] += s.minutes } else { below += s.minutes }
        }
        zoneMinutes = zones
        belowZones = below

        let evening = day.addingTimeInterval(21 * 3600)
        awakeMean = wake.flatMap { wake in
            average(weighted.filter { s in
                s.point.date >= wake && s.point.date < evening
                    && !workouts.contains { s.point.date >= $0.start && s.point.date < $0.end }
            })
        }
    }
}

extension SleepSummary {
    var meanBPM: Double? {
        let minutes = Scoring.sampleMinutes(heartRate), total = minutes.reduce(0, +)
        return total > 0 ? zip(heartRate, minutes).reduce(0) { $0 + $1.0.bpm * $1.1 } / total : nil
    }
}
