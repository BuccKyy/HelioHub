import Foundation

/// Port 1:1 từ `Tests/scoring.py`. Hàm thuần; thiếu dữ liệu thì trả nil.
/// Đổi hằng số ở đây thì đổi cả bên Python rồi chạy lại `Tests/make_parity_fixture.py`.
enum Scoring {
    static let sleepTargetHours = (lo: 7.5, hi: 8.5)
    /// Không chấm tỷ lệ Deep/REM: thiết bị đeo nhận giai đoạn ngủ kém (Schyvens 2025, kappa 0,21–0,53).
    /// Thức tới 30 phút vẫn trọn điểm, từ 120 phút thì 0.
    static let awakeLimit = (lo: 30.0, hi: 120.0)
    /// SRI ứng với 0 và 100 điểm; 87 là mốc nhóm đều nhất trong Windred 2024.
    static let regularityRange = (lo: 50.0, hi: 87.0)

    static let sessionGapHours = 2.0

    static let minBaselineDays = 3
    static let recoveryWeights = (hrv: 0.5, rhr: 0.3, sleep: 0.2)
    static let atBaseline = 70.0
    static let hrvSlope = 150.0

    static let zones: [(pct: Double, weight: Double)] = [(0.9, 5), (0.8, 4), (0.7, 3), (0.6, 2), (0.5, 1)]
    static let strainK = 250.0
    static let maxSampleMinutes = 10.0
    static let fullCoverageMinutes = 16.0 * 60
    static let kcalLoad = 0.1

    static let energyFallback = 75.0
    static let energyRange = 5.0...100.0
    static let drainPerHour = 1.0
    static let drainPerBpm = 0.07
    static let drainPerWorkoutMinute = 0.05

    static func clamp(_ x: Double, _ range: ClosedRange<Double> = 0...100) -> Double {
        guard x.isFinite else { return range.lowerBound }
        return min(range.upperBound, max(range.lowerBound, x))
    }

    // MARK: Sleep

    /// Dải giai đoạn không chồng nhau, sắp theo thời gian; mỗi thời điểm chỉ thuộc một giai đoạn.
    static func timeline(_ segments: [SleepSegment]) -> [SleepSegment] {
        var out: [SleepSegment] = []
        let edges = Set(segments.flatMap { [$0.start, $0.end] }).sorted()
        for (a, b) in zip(edges, edges.dropFirst()) {
            let active = Set(segments.filter { $0.start <= a && $0.end >= b }.map(\.stage))
            guard let stage = SleepStage.allCases.first(where: active.contains) else { continue }
            if let last = out.last, last.stage == stage, last.end == a {
                out[out.count - 1] = SleepSegment(start: last.start, end: b, stage: stage)
            } else {
                out.append(SleepSegment(start: a, end: b, stage: stage))
            }
        }
        return out
    }

    /// Giấc chính: các đoạn cách nhau không quá 2 giờ gộp làm một, lấy giấc có nhiều phút ngủ nhất.
    /// Nhờ vậy lần chợp mắt lúc chập tối không kéo dài thời gian nằm và làm tụt hiệu suất.
    static func mainSleep(_ segments: [SleepSegment]) -> [SleepSegment] {
        var groups: [[SleepSegment]] = [], end = Date.distantPast
        for s in segments.sorted(by: { $0.start < $1.start }) {
            if s.start.timeIntervalSince(end) > sessionGapHours * 3600 { groups.append([]) }
            groups[groups.count - 1].append(s)
            end = max(end, s.end)
        }
        // Bằng nhau thì giữ giấc sớm hơn, giống `max` của Python.
        return groups.map { ($0, asleepMinutes(stageMinutes($0))) }.reduce(nil as ([SleepSegment], Double)?) { best, next in
            best.map { $0.1 >= next.1 ? $0 : next } ?? next
        }?.0 ?? []
    }

    static func stageMinutes(_ segments: [SleepSegment]) -> [SleepStage: Double] {
        var totals = Dictionary(uniqueKeysWithValues: SleepStage.allCases.map { ($0, 0.0) })
        for s in timeline(segments) { totals[s.stage, default: 0] += s.end.timeIntervalSince(s.start) / 60 }
        return totals
    }

    static func asleepMinutes(_ stages: [SleepStage: Double]) -> Double {
        stages[.core, default: 0] + stages[.deep, default: 0] + stages[.rem, default: 0]
    }

    static let sleepWeights = (duration: 0.65, quality: 0.35)

    static func sleepScore(_ stages: [SleepStage: Double], regularity: Double? = nil) -> Double? {
        sleepParts(stages, regularity: regularity).map { clamp(sleepWeights.duration * $0.duration + sleepWeights.quality * $0.quality) }
    }

    /// Hai thành phần của Sleep Score, mỗi thành phần 0–100.
    /// Chất lượng là trung bình của độ liền giấc và độ đều; chưa có SRI thì chỉ độ liền giấc.
    static func sleepParts(_ stages: [SleepStage: Double], regularity: Double? = nil) -> (duration: Double, quality: Double)? {
        let asleep = asleepMinutes(stages)
        guard asleep > 0 else { return nil }

        let hours = asleep / 60
        let duration = hours < sleepTargetHours.lo
            ? hours / sleepTargetHours.lo * 100
            : clamp(100 - max(0, hours - sleepTargetHours.hi) * 15, 60...100)

        let unbroken = clamp((awakeLimit.hi - stages[.awake, default: 0]) / (awakeLimit.hi - awakeLimit.lo) * 100)
        let even = regularity.map { clamp(($0 - regularityRange.lo) / (regularityRange.hi - regularityRange.lo) * 100) }
        return (duration, even.map { (unbroken + $0) / 2 } ?? unbroken)
    }

    // MARK: Recovery

    /// Trung vị; nil khi chưa đủ 3 ngày có dữ liệu.
    static func baseline(_ values: [Double?]) -> Double? {
        let known = values.compactMap { $0 }.sorted()
        guard known.count >= minBaselineDays else { return nil }
        let mid = known.count / 2
        return known.count.isMultiple(of: 2) ? (known[mid - 1] + known[mid]) / 2 : known[mid]
    }

    /// Thành phần thiếu thì chia lại trọng số; chỉ có giấc ngủ thì chưa đủ để kết luận.
    static func recoveryScore(hrv: Double?, rhr: Double?, sleep: Double?, hrvBase: Double?, rhrBase: Double?) -> Double? {
        let parts = recoveryParts(hrv: hrv, rhr: rhr, sleep: sleep, hrvBase: hrvBase, rhrBase: rhrBase)
        guard !parts.isEmpty else { return nil }
        return parts.reduce(0) { $0 + $1.weight * $1.value } / parts.reduce(0) { $0 + $1.weight }
    }

    /// Các thành phần của Recovery, mỗi thành phần 0–100; rỗng khi chưa đủ để chấm.
    static func recoveryParts(
        hrv: Double?, rhr: Double?, sleep: Double?, hrvBase: Double?, rhrBase: Double?
    ) -> [(name: String, weight: Double, value: Double)] {
        var parts: [(name: String, weight: Double, value: Double)] = []
        if let hrv, let hrvBase, hrvBase != 0 {
            parts.append(("HRV", recoveryWeights.hrv, clamp(atBaseline + (hrv / hrvBase - 1) * hrvSlope)))
        }
        if let rhr, let rhrBase, rhrBase != 0 {
            parts.append((String(localized: "Nhịp nghỉ"), recoveryWeights.rhr, clamp(atBaseline + (1 - rhr / rhrBase) * 400)))
        }
        guard !parts.isEmpty else { return [] }
        if let sleep { parts.append((String(localized: "Giấc ngủ"), recoveryWeights.sleep, sleep)) }
        return parts
    }

    // MARK: Strain

    /// Số phút mỗi mẫu đại diện: tới mẫu kế tiếp, tối đa 10 phút để không lấp chỗ thiếu dữ liệu.
    static func sampleMinutes(_ samples: [HeartRatePoint]) -> [Double] {
        samples.indices.map { i in
            i + 1 < samples.count ? min(samples[i + 1].date.timeIntervalSince(samples[i].date) / 60, maxSampleMinutes) : 1
        }
    }

    /// `samples` phải sắp theo thời gian. `elapsed` là số phút của ngày đã trôi qua: calo chỉ bù cho phần
    /// nhịp tim thật sự thiếu, không bù cho những giờ chưa tới.
    static func strainScore(samples: [HeartRatePoint], activeCalories: Double?, maxHR: Double, elapsed: Double = 1440) -> Double? {
        if samples.isEmpty && activeCalories == nil { return nil }
        let load = strainLoad(samples: samples, activeCalories: activeCalories, maxHR: maxHR, elapsed: elapsed)
        return clamp(100 * (1 - exp(-(load.zones + load.calories) / strainK)))
    }

    static func strainLoad(
        samples: [HeartRatePoint], activeCalories: Double?, maxHR: Double, elapsed: Double = 1440
    ) -> (zones: Double, calories: Double) {
        var load = 0.0, covered = 0.0
        for (sample, minutes) in zip(samples, sampleMinutes(samples)) {
            covered += minutes
            load += minutes * (zones.first { sample.bpm >= $0.pct * maxHR }?.weight ?? 0)
        }
        let sparse = 1 - min(1, covered / max(1, min(fullCoverageMinutes, elapsed)))
        return (load, (activeCalories ?? 0) * kcalLoad * sparse)
    }

    /// Thang 0–21 để tham khảo; cùng đường cong bão hòa với thang 0–100.
    static func strain21(_ strain: Double) -> Double { strain * 21 / 100 }

    // MARK: Energy

    /// Trung bình từng giờ theo thời gian, vì lúc tập vòng đo dày gấp bốn lần lúc nghỉ.
    static func hourlyMeans(_ samples: [HeartRatePoint], dayStart: Date) -> [Double?] {
        var sum = [Double](repeating: 0, count: 24), weight = sum
        for (s, minutes) in zip(samples, sampleMinutes(samples)) {
            let hour = Int(s.date.timeIntervalSince(dayStart) / 3600)
            guard (0..<24).contains(hour) else { continue }
            sum[hour] += s.bpm * minutes
            weight[hour] += minutes
        }
        return (0..<24).map { weight[$0] > 0 ? sum[$0] / weight[$0] : nil }
    }

    /// Luôn trả 24 điểm.
    static func energySeries(
        dayStart: Date, now: Date, wake: Date?, recovery: Double?,
        hourlyHR: [Double?], restingHR: Double?, workouts: [(start: Date, end: Date)]
    ) -> [EnergyPoint] {
        guard recovery != nil || hourlyHR.contains(where: { $0 != nil }) else {
            return (0..<24).map { EnergyPoint(hour: $0, value: nil) }
        }
        var level = clamp(recovery ?? energyFallback, energyRange)
        return energyDrains(dayStart: dayStart, now: now, wake: wake, hourlyHR: hourlyHR, restingHR: restingHR, workouts: workouts)
            .enumerated().map { hour, drain in
                guard let drain else { return EnergyPoint(hour: hour, value: nil) }
                level = clamp(level - drain.time - drain.heart - drain.workout, energyRange)
                return EnergyPoint(hour: hour, value: level)
            }
    }

    struct Drain: Sendable { var time = 0.0, heart = 0.0, workout = 0.0 }

    /// Phần hao của từng giờ; nil trước khi thức dậy và ở tương lai.
    static func energyDrains(
        dayStart: Date, now: Date, wake: Date?, hourlyHR: [Double?], restingHR: Double?, workouts: [(start: Date, end: Date)]
    ) -> [Drain?] {
        let begin = wake ?? dayStart.addingTimeInterval(6 * 3600)
        return (0..<24).map { hour in
            let a = max(dayStart.addingTimeInterval(Double(hour) * 3600), begin)
            let b = min(dayStart.addingTimeInterval(Double(hour + 1) * 3600), now)
            guard b > a else { return nil }
            let hours = b.timeIntervalSince(a) / 3600
            var drain = Drain(time: drainPerHour * hours)
            if hour < hourlyHR.count, let hr = hourlyHR[hour], let restingHR {
                drain.heart = max(0, hr - restingHR) * drainPerBpm * hours
            }
            for w in workouts {
                drain.workout += max(0, min(b, w.end).timeIntervalSince(max(a, w.start)) / 60) * drainPerWorkoutMinute
            }
            return drain
        }
    }
}
