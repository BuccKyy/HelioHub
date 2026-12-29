import Foundation

/// Cùng quy luật với `backend/mock_data.py`; tất định theo ngày và không sinh gì vượt quá `now`.
struct MockHealthDataProvider: HealthDataProvider {
    func snapshot(days: Int, now: Date, calendar: Calendar) async throws -> HealthSnapshot {
        var out = HealthSnapshot()
        let today = calendar.startOfDay(for: now)
        for back in (0..<days).reversed() {
            addDay(calendar.date(byAdding: .day, value: -back, to: today)!, now: now, calendar: calendar, to: &out)
        }
        return out
    }

    func sessions(days: Int, now: Date, calendar: Calendar) async throws -> [TrainingSession] {
        let all = try await snapshot(days: days, now: now, calendar: calendar)
        return all.workouts.map { TrainingSession(entry: $0, heartRate: all.heartRate) }.sorted { $0.entry.start > $1.entry.start }
    }

    private func addDay(_ midnight: Date, now: Date, calendar: Calendar, to out: inout HealthSnapshot) {
        let epoch = calendar.startOfDay(for: Date(timeIntervalSinceReferenceDate: 43_200))
        let ordinal = calendar.dateComponents([.day], from: epoch, to: midnight).day!
        let weekday = calendar.component(.weekday, from: midnight)  // 1 = Chủ nhật
        let limit = min(now, midnight.addingTimeInterval(86_399))
        var rng = SeededRandom(seed: UInt64(ordinal))
        let good = ordinal % 3 != 0  // 2 đêm ngủ đủ, 1 đêm thiếu
        let rhr = good ? rng.uniform(51, 55) : rng.uniform(57, 60)

        let night = sleep(&rng, midnight: midnight, good: good)
        let wake = night.last!.end
        let (workout, workoutHR) = self.workout(&rng, midnight: midnight, weekday: weekday)
        let nextBed = midnight.addingTimeInterval(((ordinal + 1) % 3 != 0 ? 22 : 24) * 3600)

        var hr = workoutHR
        for minute in stride(from: 0.0, to: 1440, by: 5) {
            let t = midnight.addingTimeInterval(minute * 60)
            if t >= workout.start && t < workout.end { continue }
            var bpm = idleHR(&rng, hour: minute / 60, weekday: weekday, rhr: rhr, asleep: t < wake || t >= nextBed)
            let cooldown = t.timeIntervalSince(workout.end) / 60
            if (0..<30).contains(cooldown) { bpm += (30 * (1 - cooldown / 30)).rounded() }
            hr.append(HeartRatePoint(date: t, bpm: bpm))
        }

        let done = workout.end <= limit
        let woke = wake <= limit
        let elapsed = limit.timeIntervalSince(midnight) / 86_400
        let bonusSteps: Double = workout.kind == .running ? 9500 : workout.kind == .basketball ? 5000 : 0
        let steps = rng.uniform(6500, 9000) + (done ? bonusSteps : 0)
        let calories = rng.uniform(220, 320)
        let hrv = good ? rng.uniform(64, 76) : rng.uniform(46, 55)
        let spo2 = rng.uniform(96.2, 98.4)
        // Zepp thường không xuất hai chỉ số này: chỉ có ở 1 trong 5 ngày.
        let rare = ordinal % 5 == 0
        let breath = rng.uniform(13.5, 16), temp = rng.uniform(-0.4, 0.4)

        out.dailies.append(DailySummary(
            day: midnight,
            steps: (steps * elapsed).rounded(),
            activeCalories: (calories * elapsed).rounded() + (done ? workout.activeCalories ?? 0 : 0),
            restingHR: woke ? rhr.rounded() : nil,
            hrvAvgMs: woke ? hrv.rounded() : nil,
            spo2Avg: woke ? spo2 : nil,
            respiratoryRate: woke && rare ? breath : nil,
            skinTempDelta: woke && rare ? temp : nil,
            rmssdMs: woke ? hrv.rounded() * 0.8 : nil,
            skinTempC: woke ? 34.6 + temp / 2 : nil,
            readiness: woke ? StrapReadiness(score: 78, hrv: 74, restingHR: 81, temperature: 96, breathing: 100) : nil))
        out.heartRate += hr.filter { $0.date <= limit }.sorted { $0.date < $1.date }
        out.sleep += night.filter { $0.end <= limit }
        if woke, let bed = night.first?.start {
            // Dao động đối xứng quanh trung bình đêm; không dùng `rng` để các số khác vẫn khớp với backend.
            func wave(_ vital: Vital, _ mean: Double, every minutes: Double, swing: Double) {
                let count = Int(wake.timeIntervalSince(bed) / 60 / minutes)
                out.vitals[vital, default: []] += (0..<count).map { i in
                    let x = Double(i) / Double(count) * 2 * .pi
                    return VitalPoint(date: bed.addingTimeInterval(Double(i) * minutes * 60), value: mean + swing * (0.6 * sin(5 * x) + 0.4 * sin(23 * x)))
                }
            }
            wave(.breathing, breath, every: 1, swing: 1.4)
            wave(.spo2, spo2, every: 5, swing: 1.2)
            wave(.hrv, hrv.rounded(), every: 45, swing: 14)
            wave(.rmssd, hrv.rounded() * 0.8, every: 45, swing: 11.2)
        }
        if done { out.workouts.append(workout) }
    }

    /// T3/T5/T7 bóng rổ tối; T2/T4/T6/CN sáng, xen kẽ calisthenics và chạy 10km.
    private func workout(_ rng: inout SeededRandom, midnight: Date, weekday: Int) -> (WorkoutEntry, [HeartRatePoint]) {
        let kind: WorkoutKind
        let startMinute: Double, level: Double, swing: Double, peak: Double, kcalPerMinute: Double
        let minutes: Int
        switch weekday {
        case 3, 5, 7:
            (kind, startMinute, minutes) = (.basketball, 18.5 * 60, 90)
            (level, swing, peak, kcalPerMinute) = (148, 18, rng.uniform(176, 185).rounded(), 8.2)
        case 1, 4:
            (kind, startMinute, minutes) = (.running, 6.25 * 60, Int(rng.uniform(45, 50).rounded()))
            (level, swing, peak, kcalPerMinute) = (160, 0, rng.uniform(169, 176).rounded(), 13)
        default:
            (kind, startMinute, minutes) = (.strength, 6.25 * 60, Int(rng.uniform(45, 55).rounded()))
            (level, swing, peak, kcalPerMinute) = (115, 17, rng.uniform(148, 158).rounded(), 6)
        }
        let start = midnight.addingTimeInterval(startMinute * 60)
        let peakAt = Int(Double(minutes) * 0.7)
        let hr = (0..<minutes).map { m -> HeartRatePoint in
            let warmup = Double(max(0, 5 - m)) * 8
            // Bóng rổ, calisthenics: bứt tốc rồi hạ dần (răng cưa). Chạy bộ: giữ đều và nhích dần lên.
            let shape = kind == .running
                ? 9 * (Double(m) / Double(minutes) - 0.5)
                : swing * (1 - 2 * Double(m % 5) / 5)
            let wave = level - warmup + shape + rng.gauss(0, kind == .running ? 1.5 : 2.5)
            return HeartRatePoint(
                date: start.addingTimeInterval(Double(m) * 60),
                bpm: m == peakAt ? peak : min(peak - 1, wave.rounded()))
        }
        let entry = WorkoutEntry(
            id: "mock-\(Int(start.timeIntervalSince1970))", kind: kind,
            start: start, end: start.addingTimeInterval(Double(minutes) * 60),
            avgHR: hr.reduce(0) { $0 + $1.bpm } / Double(minutes), maxHR: peak,
            activeCalories: (Double(minutes) * kcalPerMinute).rounded(),
            distanceKm: kind == .running ? 10 : nil)
        return (entry, hr)
    }

    private func sleep(_ rng: inout SeededRandom, midnight: Date, good: Bool) -> [SleepSegment] {
        let wake = midnight.addingTimeInterval((5 * 60 + rng.uniform(45, 58).rounded()) * 60)
        let asleep = (good ? rng.uniform(7.5, 8.2) : rng.uniform(5.5, 6)) * 60
        let awakeEach = (good ? rng.uniform(3, 9) : rng.uniform(7, 11)).rounded()
        let cycles = good ? 5 : 4
        let deepShare = good ? rng.uniform(0.15, 0.2) : 0.13
        let remShare = good ? rng.uniform(0.18, 0.24) : 0.17
        let cycle = asleep / Double(cycles)

        var t = wake.addingTimeInterval(-(asleep + awakeEach * Double(cycles - 1)) * 60)
        var segments: [SleepSegment] = []
        for c in 0..<cycles {
            // deep dồn đầu đêm, rem dồn cuối đêm
            let tilt = 1 - 2 * Double(c) / Double(cycles - 1)
            let deep = cycle * deepShare * (1 + 0.6 * tilt)
            let rem = cycle * remShare * (1 - 0.6 * tilt)
            var plan: [(SleepStage, Double)] = [(.core, cycle - deep - rem), (.deep, deep), (.rem, rem)]
            if c < cycles - 1 { plan.append((.awake, awakeEach)) }
            for (stage, minutes) in plan {
                let end = t.addingTimeInterval(minutes * 60)
                segments.append(SleepSegment(start: t, end: end, stage: stage))
                t = end
            }
        }
        return segments
    }

    private func idleHR(_ rng: inout SeededRandom, hour: Double, weekday: Int, rhr: Double, asleep: Bool) -> Double {
        if asleep { return (rhr + rng.uniform(-1, 6)).rounded() }
        if (2...6).contains(weekday) && (9..<18).contains(hour) {
            let afternoon = hour >= 13 ? 4 * sin(.pi * (hour - 13) / 5) : 0
            return min(74, max(58, 64 + afternoon + rng.gauss(0, 2.5))).rounded()
        }
        return max(rhr + 3, 70 + rng.gauss(0, 5)).rounded()
    }
}

/// SplitMix64: cùng seed luôn cho cùng dãy số (bộ sinh của hệ thống không đặt seed được).
struct SeededRandom: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed &* 0x9E37_79B9_7F4A_7C15 }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    mutating func uniform(_ lo: Double, _ hi: Double) -> Double { .random(in: lo...hi, using: &self) }

    mutating func gauss(_ mean: Double, _ sd: Double) -> Double {
        mean + sd * sqrt(-2 * log(uniform(.leastNonzeroMagnitude, 1))) * cos(2 * .pi * uniform(0, 1))
    }
}
