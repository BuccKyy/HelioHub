import Foundation

/// Chỉ số rút thẳng từ các mẫu gốc, dùng để đọc và đối chiếu. Riêng độ đều (SRI) có góp vào Sleep Score.
extension DayReport {
    private var nightHeart: [(point: HeartRatePoint, minutes: Double)] {
        guard let sleep else { return [] }
        let samples = sleep.heartRate
        return Array(zip(samples, Scoring.sampleMinutes(samples)).map { (point: $0, minutes: $1) })
    }

    /// Nửa giờ có nhịp tim trung bình thấp nhất khi ngủ, và giờ bắt đầu của nó. Vững hơn một mẫu thấp lẻ loi.
    var nightLow: (bpm: Double, start: Date)? {
        let all = nightHeart
        var best: (bpm: Double, start: Date)?
        for (i, first) in all.enumerated() {
            let part = all[i...].prefix { $0.point.date < first.point.date.addingTimeInterval(1800) }
            let minutes = part.reduce(0) { $0 + $1.minutes }
            guard minutes >= 25 else { continue }  // nửa giờ này thiếu mẫu
            let mean = part.reduce(0) { $0 + $1.point.bpm * $1.minutes } / minutes
            if mean < (best?.bpm ?? .infinity) - 0.01 {  // bằng nhau thì giữ mốc sớm hơn
                best = (mean, first.point.date)
            }
        }
        return best
    }

    /// Nhịp tim trung bình cả giấc, theo thời gian. nil khi ngủ dưới 3 giờ hoặc có dưới 2 giờ nhịp tim.
    var sleepingHeartRate: Double? {
        let all = nightHeart, minutes = all.reduce(0) { $0 + $1.minutes }
        guard let sleep, sleep.asleepMinutes >= 180, minutes >= 120 else { return nil }
        return all.reduce(0) { $0 + $1.point.bpm * $1.minutes } / minutes
    }

    /// Nhịp tim trung bình của từng giai đoạn ngủ; giai đoạn có dưới 5 phút nhịp tim thì bỏ.
    var stageHeart: [SleepStage: Double] {
        guard let sleep else { return [:] }
        var sum: [SleepStage: Double] = [:], time = sum
        for s in nightHeart {
            guard let stage = sleep.timeline.first(where: { $0.start <= s.point.date && s.point.date < $0.end })?.stage else { continue }
            sum[stage, default: 0] += s.point.bpm * s.minutes
            time[stage, default: 0] += s.minutes
        }
        return time.filter { $0.value >= 5 }.reduce(into: [:]) { $0[$1.key] = sum[$1.key]! / $1.value }
    }

    /// Phần thời gian đã qua của ngày có nhịp tim, 0–1.
    var heartCoverage: Double? {
        guard elapsed > 0, !heartRate.isEmpty else { return nil }
        return min(1, Scoring.sampleMinutes(heartRate).reduce(0, +) / elapsed)
    }

    /// Sai số chuẩn của HRV đêm, quy ra điểm Recovery. Cần ít nhất 3 mẫu.
    var recoveryError: (points: Double, samples: Int)? {
        let values = (vitals[hrv.isRMSSD ? .rmssd : .hrv] ?? []).map(\.value)
        guard values.count >= 3, let base = hrv.base, base > 0, let part = recoveryParts.first(where: { $0.name == "HRV" }) else { return nil }
        let mean = values.reduce(0, +) / Double(values.count)
        let variance = values.reduce(0) { $0 + pow($1 - mean, 2) } / Double(values.count - 1)
        let weight = part.weight / recoveryParts.reduce(0) { $0 + $1.weight }
        return (sqrt(variance / Double(values.count)) / base * Scoring.hrvSlope * weight, values.count)
    }

    /// Nhịp tim lúc dừng tập và mức đã hạ sau 1, 2 phút. Mẫu phải cách mốc không quá 30 giây.
    func heartRateRecovery(_ workout: WorkoutEntry) -> (end: Double, one: Double?, two: Double?)? {
        func bpm(at date: Date) -> Double? {
            heartRate.map { (abs($0.date.timeIntervalSince(date)), $0.bpm) }.filter { $0.0 <= 30 }.min { $0.0 < $1.0 }?.1
        }
        guard let end = bpm(at: workout.end) else { return nil }
        let one = bpm(at: workout.end.addingTimeInterval(60)), two = bpm(at: workout.end.addingTimeInterval(120))
        return one == nil && two == nil ? nil : (end, one.map { end - $0 }, two.map { end - $0 })
    }
}

enum SleepRegularity {
    static let minPairs = 5
    /// Sleep Score xét 7 cặp đêm gần nhất.
    static let scoreDays = 7

    /// Sleep Regularity Index (Phillips 2017): xác suất cùng ngủ hoặc cùng thức ở cùng một phút của hai ngày liền nhau.
    /// 100 là y hệt mỗi ngày, 0 là ngẫu nhiên. Chỉ xét giấc chính; nil khi chưa đủ 5 cặp đêm liền nhau.
    static func index(_ reports: [DayReport], calendar: Calendar = .current) -> Double? {
        index(reports.compactMap { r in r.sleep.map { (r.day, $0.timeline) } }, calendar: calendar)
    }

    /// `nights`: ngày thức dậy và dải giai đoạn không chồng nhau của giấc chính, từ cũ tới mới.
    static func index(_ nights: [(Date, [SleepSegment])], calendar: Calendar) -> Double? {
        let nights = nights.map { ($0.0, minutesAsleep($0.1, day: $0.0)) }
        var same = 0, pairs = 0
        for (a, b) in zip(nights, nights.dropFirst()) where calendar.date(byAdding: .day, value: 1, to: a.0) == b.0 {
            same += zip(a.1, b.1).reduce(0) { $0 + ($1.0 == $1.1 ? 1 : 0) }
            pairs += 1
        }
        return pairs >= minPairs ? -100 + 200 * Double(same) / Double(pairs * 1440) : nil
    }

    /// 1440 phút, từ 12:00 trưa hôm trước.
    private static func minutesAsleep(_ timeline: [SleepSegment], day: Date) -> [Bool] {
        var out = [Bool](repeating: false, count: 1440)
        let noon = day.addingTimeInterval(-12 * 3600)
        for s in timeline where s.stage.isAsleep {
            let a = Int(s.start.timeIntervalSince(noon) / 60), b = Int(s.end.timeIntervalSince(noon) / 60)
            for m in max(0, a)..<max(0, a, min(1440, b)) { out[m] = true }
        }
        return out
    }
}
