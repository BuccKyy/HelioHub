import Foundation
import HealthKit

/// Chỉ đọc từ Apple Health (nơi Zepp ghi dữ liệu Helio Strap).
/// iOS không cho biết người dùng từ chối quyền đọc: khi đó truy vấn chỉ trả rỗng.
struct HealthKitProvider: HealthDataProvider {
    /// Widget không được hiện hộp thoại xin quyền; nó dùng quyền đã cấp cho app.
    var asksPermission = true
    private let store = HKHealthStore()

    static var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    private static let quantities: [HKQuantityTypeIdentifier] = [
        .heartRate, .restingHeartRate, .heartRateVariabilitySDNN, .oxygenSaturation, .stepCount,
        .activeEnergyBurned, .distanceWalkingRunning, .respiratoryRate, .appleSleepingWristTemperature,
    ]

    func snapshot(days: Int, now: Date, calendar: Calendar) async throws -> HealthSnapshot {
        let read = Set<HKObjectType>(Self.quantities.map { HKQuantityType($0) })
            .union([HKCategoryType(.sleepAnalysis), HKObjectType.workoutType()])
        if asksPermission { try await store.requestAuthorization(toShare: [], read: read) }

        let today = calendar.startOfDay(for: now)
        let first = calendar.date(byAdding: .day, value: 1 - days, to: today)!
        // Ngày cũ nhất trên màn hình vẫn cần đủ các ngày trước đó làm đường cơ sở.
        let baselineFirst = calendar.date(byAdding: .day, value: -DayReport.baselineDays, to: first)!

        @Sendable func daily(_ id: HKQuantityTypeIdentifier, _ options: HKStatisticsOptions, _ unit: HKUnit) async throws -> [Date: Double] {
            try await dailyValues(id, options, unit, from: baselineFirst, to: now, calendar: calendar)
        }
        let bpm = HKUnit.count().unitDivided(by: .minute())
        async let steps = daily(.stepCount, .cumulativeSum, .count())
        async let calories = daily(.activeEnergyBurned, .cumulativeSum, .kilocalorie())
        async let resting = daily(.restingHeartRate, .discreteAverage, bpm)
        // HRV và nhiệt độ cần cả các đêm nền; SpO₂ và nhịp thở đo dày nên chỉ lấy những ngày sẽ hiện.
        let evening = first.addingTimeInterval(-6 * 3600), firstNight = baselineFirst.addingTimeInterval(-6 * 3600)
        async let hrv = points(.heartRateVariabilitySDNN, from: firstNight, to: now, unit: .secondUnit(with: .milli))
        async let spo2 = points(.oxygenSaturation, from: evening, to: now, unit: .percent())
        async let breath = points(.respiratoryRate, from: evening, to: now, unit: bpm)
        async let wristTemp = points(.appleSleepingWristTemperature, from: firstNight, to: now, unit: .degreeCelsius())
        async let heartRate = points(.heartRate, from: evening, to: now, unit: bpm)
        async let sleep = sleepSegments(from: firstNight, to: now)

        let hr = try await heartRate.map { HeartRatePoint(date: $0.date, bpm: $0.value) }
        let workouts = try await workoutEntries(from: first, to: now, heartRate: hr, unit: bpm)
        let (st, ca, re) = try await (steps, calories, resting)

        let dailies = (0..<(days + DayReport.baselineDays)).map { offset -> DailySummary in
            let day = calendar.date(byAdding: .day, value: offset, to: baselineFirst)!
            return DailySummary(day: day, steps: st[day], activeCalories: ca[day], restingHR: re[day])
        }
        // Trung bình đêm được tính ở `withNightlyMeans`, sau khi ghép xong dữ liệu từ vòng.
        return HealthSnapshot(
            dailies: dailies, heartRate: hr, sleep: try await sleep, workouts: workouts,
            vitals: [
                .hrv: try await hrv, .breathing: try await breath, .temperature: try await wristTemp,
                .spo2: try await spo2.map { VitalPoint(date: $0.date, value: $0.value * 100) },
            ])
    }

    /// Gộp theo ngày; HealthKit tự loại phần trùng giữa iPhone và Zepp với bước chân, calo.
    private func dailyValues(
        _ id: HKQuantityTypeIdentifier, _ options: HKStatisticsOptions, _ unit: HKUnit,
        from: Date, to: Date, calendar: Calendar
    ) async throws -> [Date: Double] {
        try await emptyIfNoData([:]) {
            let query = HKStatisticsCollectionQueryDescriptor(
                predicate: .quantitySample(
                    type: HKQuantityType(id),
                    predicate: HKQuery.predicateForSamples(withStart: from, end: to, options: .strictStartDate)),
                options: options, anchorDate: from, intervalComponents: DateComponents(day: 1))
            var out: [Date: Double] = [:]
            for s in try await query.result(for: store).statistics() {
                let quantity = options.contains(.cumulativeSum) ? s.sumQuantity() : s.averageQuantity()
                if let value = quantity?.doubleValue(for: unit), value.isFinite {
                    out[calendar.startOfDay(for: s.startDate)] = value
                }
            }
            return out
        }
    }

    private func points(_ id: HKQuantityTypeIdentifier, from: Date, to: Date, unit: HKUnit) async throws -> [VitalPoint] {
        try await emptyIfNoData([]) {
            let query = HKSampleQueryDescriptor(
                predicates: [.quantitySample(
                    type: HKQuantityType(id),
                    predicate: HKQuery.predicateForSamples(withStart: from, end: to, options: .strictStartDate))],
                sortDescriptors: [SortDescriptor(\.startDate)])
            return try await query.result(for: store).map {
                VitalPoint(date: $0.startDate, value: $0.quantity.doubleValue(for: unit))
            }
        }
    }

    private func sleepSegments(from: Date, to: Date) async throws -> [SleepSegment] {
        try await emptyIfNoData([]) {
            let query = HKSampleQueryDescriptor(
                predicates: [.categorySample(
                    type: HKCategoryType(.sleepAnalysis),
                    predicate: HKQuery.predicateForSamples(withStart: from, end: to, options: .strictStartDate))],
                sortDescriptors: [SortDescriptor(\.startDate)])
            let samples = try await query.result(for: store).filter { $0.endDate > $0.startDate }
            return Self.segments(samples.compactMap { s in
                HKCategoryValueSleepAnalysis(rawValue: s.value).map { (s.startDate, s.endDate, $0) }
            })
        }
    }

    /// `asleepUnspecified` coi là core, nhưng chỉ khi không có giai đoạn chi tiết nào phủ lên nó.
    static func segments(_ raw: [(start: Date, end: Date, value: HKCategoryValueSleepAnalysis)]) -> [SleepSegment] {
        let staged = raw.compactMap { r -> SleepSegment? in
            let stage: SleepStage
            switch r.value {
            case .asleepCore: stage = .core
            case .asleepDeep: stage = .deep
            case .asleepREM: stage = .rem
            case .awake: stage = .awake
            case .inBed: stage = .inBed
            default: return nil
            }
            return SleepSegment(start: r.start, end: r.end, stage: stage)
        }
        let detailed = staged.filter { [.core, .deep, .rem].contains($0.stage) }
        let fallback = raw.filter { r in
            r.value == .asleepUnspecified && !detailed.contains { $0.start < r.end && $0.end > r.start }
        }
        return staged + fallback.map { SleepSegment(start: $0.start, end: $0.end, stage: .core) }
    }

    private func workoutEntries(from: Date, to: Date, heartRate: [HeartRatePoint], unit: HKUnit) async throws -> [WorkoutEntry] {
        try await emptyIfNoData([]) {
            let query = HKSampleQueryDescriptor(
                predicates: [.workout(HKQuery.predicateForSamples(withStart: from, end: to, options: .strictStartDate))],
                sortDescriptors: [SortDescriptor(\.startDate)])
            return try await query.result(for: store).map { w in
                // App ngoài không phải lúc nào cũng gắn nhịp tim vào buổi tập: tự tính trung bình theo thời gian từ mẫu HR.
                let during = heartRate.filter { $0.date >= w.startDate && $0.date <= w.endDate }
                let weightedAvg: Double? = {
                    guard !during.isEmpty else { return nil }
                    let mins = Scoring.sampleMinutes(during)
                    let total = mins.reduce(0, +)
                    return total > 0 ? zip(during, mins).reduce(0) { $0 + $1.0.bpm * $1.1 } / total : nil
                }()
                let hr = w.statistics(for: HKQuantityType(.heartRate))
                let distance = w.statistics(for: HKQuantityType(.distanceWalkingRunning))?.sumQuantity() ?? w.totalDistance
                return WorkoutEntry(
                    id: w.uuid.uuidString, kind: Self.kind(w.workoutActivityType), start: w.startDate, end: w.endDate,
                    avgHR: hr?.averageQuantity()?.doubleValue(for: unit) ?? weightedAvg,
                    maxHR: hr?.maximumQuantity()?.doubleValue(for: unit) ?? during.map(\.bpm).max(),
                    activeCalories: w.statistics(for: HKQuantityType(.activeEnergyBurned))?.sumQuantity()?.doubleValue(for: .kilocalorie()),
                    distanceKm: distance?.doubleValue(for: .meterUnit(with: .kilo)))
            }
        }
    }

    /// Nhịp tim chỉ đọc quanh từng buổi, nên lấy xa về trước vẫn nhẹ.
    func sessions(days: Int, now: Date, calendar: Calendar) async throws -> [TrainingSession] {
        let from = calendar.date(byAdding: .day, value: 1 - days, to: calendar.startOfDay(for: now))!
        let bpm = HKUnit.count().unitDivided(by: .minute())
        var out: [TrainingSession] = []
        for entry in try await workoutEntries(from: from, to: now, heartRate: [], unit: bpm).reversed() {
            let points = try await points(.heartRate, from: entry.start, to: entry.end.addingTimeInterval(TrainingSession.tail), unit: bpm)
            out.append(TrainingSession(entry: entry, heartRate: points.map { HeartRatePoint(date: $0.date, bpm: $0.value) }))
        }
        return out
    }

    static func kind(_ type: HKWorkoutActivityType) -> WorkoutKind {
        switch type {
        case .basketball: .basketball
        case .running: .running
        case .walking: .walking
        case .hiking: .other("Leo núi")
        case .cycling, .handCycling: .cycling
        case .swimming: .swimming
        case .traditionalStrengthTraining, .functionalStrengthTraining, .coreTraining, .gymnastics: .strength
        case .soccer: .sport("Bóng đá")
        case .volleyball: .sport("Bóng chuyền")
        case .badminton: .sport("Cầu lông")
        case .tennis: .sport("Quần vợt")
        case .tableTennis: .sport("Bóng bàn")
        case .pickleball: .sport("Pickleball")
        case .baseball: .sport("Bóng chày")
        case .golf: .sport("Golf")
        case .highIntensityIntervalTraining: .other("HIIT")
        case .crossTraining: .other("Cross training")
        case .mixedCardio: .other("Cardio")
        case .jumpRope: .other("Nhảy dây")
        case .rowing: .other("Chèo thuyền")
        case .elliptical: .other("Máy elliptical")
        case .stairClimbing, .stairs, .stepTraining: .other("Leo cầu thang")
        case .yoga: .other("Yoga")
        case .pilates: .other("Pilates")
        case .flexibility, .preparationAndRecovery, .cooldown: .other("Giãn cơ")
        case .boxing, .kickboxing: .other("Boxing")
        case .martialArts: .other("Võ thuật")
        case .cardioDance, .socialDance: .other("Nhảy")
        default: .other("Buổi tập")
        }
    }

    private func emptyIfNoData<T>(_ empty: T, _ body: () async throws -> T) async throws -> T {
        do { return try await body() } catch let error as HKError where error.code == .errorNoData { return empty }
    }
}
