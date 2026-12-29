import Foundation

struct SleepSummary: Sendable {
    let minutes: [SleepStage: Double]
    let asleepMinutes: Double
    let efficiency: Double  // 0–100
    let bedtime: Date
    let wake: Date
    let timeline: [SleepSegment]
    /// Mẫu gốc trong lúc ngủ, gồm cả phần trước nửa đêm.
    let heartRate: [HeartRatePoint]
    let pulse: [PulseMark]  // giờ tính từ 0:00 của ngày thức dậy, âm là tối hôm trước

    var awakenings: Int { timeline.filter { $0.stage == .awake }.count }
}

/// Mọi thứ màn hình cần cho một ngày. Cùng quy tắc với `build_day` trong `backend/dashboard.py`.
struct DayReport: Identifiable, Sendable {
    static let baselineDays = 14
    /// Số đêm RMSSD tối thiểu trước khi Recovery chuyển từ SDNN sang RMSSD. Hai cách tính không bao giờ trộn trong một nền.
    static let minRMSSDNights = 7

    let day: Date
    let scores: Scores
    let daily: DailySummary
    /// HRV mà Recovery dùng cho ngày này, và mức nền tính bằng đúng loại đó.
    let hrv: (value: Double?, base: Double?, isRMSSD: Bool)
    let rhrBaseline: Double?
    let sleep: SleepSummary?
    /// SRI của 7 cặp đêm gần nhất, tính cả đêm này.
    let regularity: Double?
    let heartRate: [HeartRatePoint]
    let energy: [EnergyPoint]
    let workouts: [WorkoutEntry]
    /// Strain nếu bỏ các buổi tập ra; phần chênh là do buổi tập.
    let strainWithoutWorkouts: Double?
    let pulse: [PulseMark]
    let heart: HeartSummary?
    /// Lúc ngủ, và mọi mẫu đo được trong khoảng đó.
    let night: ClosedRange<Date>
    let vitals: [Vital: [VitalPoint]]
    let hourly: [Double?]
    // Từng bước của phép tính, để trang chi tiết bày ra được.
    let recoveryParts: [(name: String, weight: Double, value: Double)]
    let strainLoad: (zones: Double, calories: Double)
    let energyStart: Double
    let energyDrain: Scoring.Drain
    /// Số phút của ngày đã trôi qua.
    let elapsed: Double

    var id: Date { day }
    var peakHR: Double? { heart?.peak.bpm }

    /// Tên nguồn cho từng chỉ số ("Vòng", "Live", hoặc "AH").
    func sourceBadge(_ key: String) -> String {
        (daily.sources[key] ?? .appleHealth).shortLabel
    }

    init(day: Date, snapshot: HealthSnapshot, now: Date, maxHR: Double, calendar: Calendar) {
        let start = calendar.startOfDay(for: day)
        let end = calendar.date(byAdding: .day, value: 1, to: start)!
        let daily = snapshot.dailies.first { $0.day == start } ?? DailySummary(day: start)

        let segments = snapshot.mainSleep(of: start)
        let night = snapshot.nightWindow(of: start)
        let stages = Scoring.stageMinutes(segments)
        let asleep = Scoring.asleepMinutes(stages)
        let recentNights = (0...SleepRegularity.scoreDays).reversed().compactMap { back -> (Date, [SleepSegment])? in
            let day = calendar.date(byAdding: .day, value: -back, to: start)!
            let timeline = Scoring.timeline(back == 0 ? segments : snapshot.mainSleep(of: day))
            return timeline.contains { $0.stage.isAsleep } ? (day, timeline) : nil
        }
        let regularity = SleepRegularity.index(recentNights, calendar: calendar)
        let sleepScore = Scoring.sleepScore(stages, regularity: regularity)
        var sleep: SleepSummary?
        if asleep > 0, let bedtime = segments.map(\.start).min(), let wake = segments.map(\.end).max() {
            let during = snapshot.heartRate.filter { $0.date >= bedtime && $0.date <= wake }
            sleep = SleepSummary(
                minutes: stages, asleepMinutes: asleep,
                efficiency: asleep / (wake.timeIntervalSince(bedtime) / 60) * 100,
                bedtime: bedtime, wake: wake, timeline: Scoring.timeline(segments), heartRate: during,
                pulse: PulseMark.marks(
                    from: during, dayStart: start.addingTimeInterval(-6 * 3600), workouts: []
                ).map { PulseMark(hour: $0.hour - 6, bpm: $0.bpm, run: $0.run, inWorkout: false) })
        }

        let baselineStart = calendar.date(byAdding: .day, value: -Self.baselineDays, to: start)!
        let past = snapshot.dailies.filter { $0.day >= baselineStart && $0.day < start }
        let rmssd = past.compactMap(\.rmssdMs)
        let hrv: (value: Double?, base: Double?, isRMSSD: Bool) = daily.rmssdMs != nil && (snapshot.hrvIsRMSSD || rmssd.count >= Self.minRMSSDNights)
            ? (daily.rmssdMs, Scoring.baseline(rmssd), true)
            : (daily.hrvAvgMs, Scoring.baseline(past.map(\.hrvAvgMs)), false)
        let rhrBase = Scoring.baseline(past.map(\.restingHR))
        let recovery = Scoring.recoveryScore(
            hrv: hrv.value, rhr: daily.restingHR, sleep: sleepScore, hrvBase: hrv.base, rhrBase: rhrBase)

        let samples = snapshot.heartRate.filter { $0.date >= start && $0.date < end }
        let hourly = Scoring.hourlyMeans(samples, dayStart: start)
        let elapsed = max(0, min(end, now).timeIntervalSince(start) / 60)
        let workouts = snapshot.workouts.filter { $0.start >= start && $0.start < end }
        let energy = Scoring.energySeries(
            dayStart: start, now: now, wake: sleep?.wake, recovery: recovery, hourlyHR: hourly,
            restingHR: daily.restingHR ?? rhrBase, workouts: workouts.map { ($0.start, $0.end) })

        self.energyStart = Scoring.clamp(recovery ?? Scoring.energyFallback, Scoring.energyRange)
        self.energyDrain = Scoring.energyDrains(
            dayStart: start, now: now, wake: sleep?.wake, hourlyHR: hourly, restingHR: daily.restingHR ?? rhrBase,
            workouts: workouts.map { ($0.start, $0.end) }
        ).compactMap { $0 }.reduce(into: Scoring.Drain()) { $0.time += $1.time; $0.heart += $1.heart; $0.workout += $1.workout }
        self.recoveryParts = Scoring.recoveryParts(
            hrv: hrv.value, rhr: daily.restingHR, sleep: sleepScore, hrvBase: hrv.base, rhrBase: rhrBase)
        self.strainLoad = Scoring.strainLoad(samples: samples, activeCalories: daily.activeCalories, maxHR: maxHR, elapsed: elapsed)
        self.day = start
        self.elapsed = elapsed
        self.night = night
        self.vitals = snapshot.vitals.mapValues { $0.filter { night.contains($0.date) } }
        self.hourly = hourly
        self.daily = daily
        self.hrv = hrv
        self.regularity = regularity
        self.rhrBaseline = rhrBase
        self.sleep = sleep
        self.heartRate = samples
        self.energy = energy
        self.workouts = workouts
        let workoutCalories = workouts.reduce(0) { $0 + ($1.activeCalories ?? 0) }
        self.strainWithoutWorkouts = Scoring.strainScore(
            samples: samples.filter { s in !workouts.contains { s.date >= $0.start && s.date < $0.end } },
            activeCalories: daily.activeCalories.map { max(0, $0 - workoutCalories) }, maxHR: maxHR, elapsed: elapsed)
        self.pulse = PulseMark.marks(from: samples, dayStart: start, workouts: workouts)
        self.heart = HeartSummary(samples: samples, day: start, wake: sleep?.wake, workouts: workouts, maxHR: maxHR)
        self.scores = Scores(
            strain: Scoring.strainScore(samples: samples, activeCalories: daily.activeCalories, maxHR: maxHR, elapsed: elapsed),
            recovery: recovery, sleep: sleepScore,
            energyCurrent: energy.last { $0.value != nil }?.value,
            baselineReady: hrv.base != nil || rhrBase != nil)
    }
}
