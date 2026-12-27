import Foundation

/// Một buổi tập kèm nhịp tim của riêng nó, gồm cả vài phút sau khi dừng để đo tim hạ nhanh hay chậm.
struct TrainingSession: Identifiable, Sendable {
    static let tail: TimeInterval = 150

    var entry: WorkoutEntry
    /// Mẫu từ lúc bắt đầu tới `end + tail`, sắp theo thời gian.
    let heartRate: [HeartRatePoint]

    var id: String { entry.id }
    var during: [HeartRatePoint] { heartRate.filter { $0.date >= entry.start && $0.date <= entry.end } }

    init(entry: WorkoutEntry, heartRate: [HeartRatePoint]) {
        self.entry = entry
        let last = entry.end.addingTimeInterval(Self.tail)
        self.heartRate = heartRate.filter { $0.date >= entry.start && $0.date <= last }
    }

    /// Chọn chuỗi nhịp tim dày hơn, vì số đọc thẳng từ vòng có thể dày hơn số trong Apple Health.
    func denser(_ other: [HeartRatePoint]) -> TrainingSession {
        let next = TrainingSession(entry: entry, heartRate: other)
        return next.during.count > during.count ? next : self
    }
}

/// Mọi con số của một buổi tập. Chỉ tính từ nhịp tim đo được; thiếu thì nil.
struct SessionStats: Sendable {
    /// Một lần tim vượt 80% nhịp tối đa, kết thúc khi xuống dưới 75%. Hai ngưỡng để số dao động quanh 80% không bị đếm nhiều lần.
    struct Surge: Equatable, Sendable {
        let start: Date
        let end: Date
        let peak: Double
        var minutes: Double { end.timeIntervalSince(start) / 60 }
    }

    static let hard = 0.8, eased = 0.75

    let average: Double
    let peak: HeartRatePoint
    /// Số phút ở V1…V5, và số phút dưới V1.
    let zoneMinutes: [Double]
    let belowZones: Double
    /// Phần đóng góp vào Strain: phút nhân trọng số vùng, cùng công thức với `Scoring.strainLoad`.
    let load: Double
    /// Trung bình buổi tập theo phần trăm dự trữ nhịp tim (Karvonen); cần nhịp nghỉ.
    let reserve: Double?
    let surges: [Surge]
    /// Trung bình từng phần tư buổi tập.
    let quarters: [Double?]
    /// Nhịp tim đã hạ sau 1 và 2 phút kể từ lúc dừng.
    let drop: (one: Double?, two: Double?)

    var hardMinutes: Double { zoneMinutes[3] + zoneMinutes[4] }
    var measuredMinutes: Double { zoneMinutes.reduce(0, +) + belowZones }
    var longestSurge: Surge? { surges.max { $0.minutes < $1.minutes } }

    init?(_ session: TrainingSession, maxHR: Double, restingHR: Double? = nil) {
        let samples = session.during, entry = session.entry
        guard samples.count >= 2, entry.minutes > 0, maxHR > 0,
              let summary = HeartSummary(samples: samples, day: entry.start, wake: nil, workouts: [], maxHR: maxHR)
        else { return nil }
        average = summary.mean
        peak = summary.peak
        zoneMinutes = summary.zoneMinutes.reversed()
        belowZones = summary.belowZones
        load = Scoring.strainLoad(samples: samples, activeCalories: nil, maxHR: maxHR).zones
        reserve = restingHR.flatMap { $0 < maxHR ? min(100, max(0, (summary.mean - $0) / (maxHR - $0) * 100)) : nil }

        var found: [Surge] = [], open: (start: Date, peak: Double)?
        for (i, s) in samples.enumerated() {
            // Mất tín hiệu lâu thì coi như lần bứt đã dừng ở mẫu cuối cùng còn đo được.
            if let now = open, i > 0, s.date.timeIntervalSince(samples[i - 1].date) > Scoring.maxSampleMinutes * 60 {
                found.append(Surge(start: now.start, end: samples[i - 1].date, peak: now.peak))
                open = nil
            }
            if let now = open {
                if s.bpm < Self.eased * maxHR {
                    found.append(Surge(start: now.start, end: s.date, peak: now.peak))
                    open = nil
                } else {
                    open = (now.start, max(now.peak, s.bpm))
                }
            } else if s.bpm >= Self.hard * maxHR {
                open = (s.date, s.bpm)
            }
        }
        if let now = open { found.append(Surge(start: now.start, end: samples.last!.date, peak: now.peak)) }
        surges = found

        let weights = Scoring.sampleMinutes(samples), quarter = entry.end.timeIntervalSince(entry.start) / 4
        quarters = (0..<4).map { q in
            let part = zip(samples, weights).filter { min(3, Int($0.0.date.timeIntervalSince(entry.start) / quarter)) == q }
            let total = part.reduce(0) { $0 + $1.1 }
            return total > 0 ? part.reduce(0) { $0 + $1.0.bpm * $1.1 } / total : nil
        }

        func bpm(after seconds: Double) -> Double? {
            let target = entry.end.addingTimeInterval(seconds)
            return session.heartRate.map { (abs($0.date.timeIntervalSince(target)), $0.bpm) }.filter { $0.0 <= 30 }.min { $0.0 < $1.0 }?.1
        }
        let end = bpm(after: 0)
        func fall(_ seconds: Double) -> Double? { end.flatMap { e in bpm(after: seconds).map { e - $0 } } }
        drop = (fall(60), fall(120))
    }

    /// Một câu kể lại buổi tập bằng số thật.
    var story: String {
        let hardMinutes = Int(hardMinutes.rounded())
        guard hardMinutes > 0, let longest = longestSurge else {
            let busiest = zoneMinutes.indices.max { zoneMinutes[$0] < zoneMinutes[$1] }!
            return zoneMinutes[busiest] > belowZones
                ? String(localized: "Buổi nhẹ. Tim chủ yếu ở vùng \(busiest + 1) và chưa vượt 80% nhịp tối đa.")
                : String(localized: "Buổi rất nhẹ. Tim chủ yếu dưới vùng 1.")
        }
        let length = Int(longest.minutes.rounded())
        let tail = length >= 1 ? String(localized: ", lần dài nhất \(length) phút") : ""
        return String(localized: "Tim ở vùng 4 và 5 trong \(hardMinutes) phút. Bứt lên \(surges.count) lần\(tail).")
    }
}

/// Vòng cột nhịp tim: hình dùng chung cho sa bàn 3D và biểu tượng của buổi tập trong danh sách.
struct HeartRing: Sendable {
    /// Nhịp tim từng cột; nil là khoảng không đo được.
    let bars: [Double?]
    let peakIndex: Int?

    init(_ session: TrainingSession, count: Int) {
        let samples = session.during, start = session.entry.start
        let step = session.entry.end.timeIntervalSince(start) / Double(count)
        guard step > 0, let peak = samples.max(by: { $0.bpm < $1.bpm }) else {
            (bars, peakIndex) = (Array(repeating: nil, count: count), nil)
            return
        }
        func index(_ date: Date) -> Int { min(count - 1, max(0, Int(date.timeIntervalSince(start) / step))) }
        let groups = Dictionary(grouping: samples) { index($0.date) }
        let top = index(peak.date)
        bars = (0..<count).map { i in
            if i == top { return peak.bpm }
            if let group = groups[i] { return group.reduce(0) { $0 + $1.bpm } / Double(group.count) }
            // Vòng đo thưa hơn số cột thì nối thẳng giữa hai mẫu, trừ khi khoảng trống quá dài.
            let middle = start.addingTimeInterval((Double(i) + 0.5) * step)
            guard let next = samples.firstIndex(where: { $0.date > middle }), next > 0 else { return nil }
            let (a, b) = (samples[next - 1], samples[next]), gap = b.date.timeIntervalSince(a.date)
            guard gap <= Scoring.maxSampleMinutes * 60 else { return nil }
            return a.bpm + (b.bpm - a.bpm) * middle.timeIntervalSince(a.date) / gap
        }
        peakIndex = top
    }

    /// Chiều cao 0–1 theo phần trăm nhịp tối đa, chung một thang cho mọi buổi để so được với nhau.
    static func height(_ bpm: Double, maxHR: Double) -> Double { min(1, max(0.04, (bpm / maxHR - 0.45) / 0.55)) }
}

/// Zepp ghi nhiều môn vào Apple Health với loại "Khác", nên người dùng được chọn lại môn cho từng buổi.
enum SportChoice {
    static let all: [(label: String, kind: WorkoutKind)] = [
        ("Bóng rổ", .basketball), ("Calisthenics", .strength), ("Chạy bộ", .running), ("Đi bộ", .walking), ("Đạp xe", .cycling),
        ("Bơi", .swimming), ("Bóng đá", .sport("Bóng đá")), ("Cầu lông", .sport("Cầu lông")), ("HIIT", .other("HIIT")), ("Boxing", .other("Boxing")), ("Nhảy dây", .other("Nhảy dây")), ("Giãn cơ", .other("Giãn cơ")),
    ]
    private static let key = "workoutSport.v1"

    static func save(_ label: String, for id: String, in defaults: UserDefaults) {
        var saved = defaults.dictionary(forKey: key) as? [String: String] ?? [:]
        saved[id] = label
        defaults.set(saved, forKey: key)
    }

    static func apply(to entries: [WorkoutEntry], from defaults: UserDefaults) -> [WorkoutEntry] {
        let saved = defaults.dictionary(forKey: key) as? [String: String] ?? [:]
        return entries.map { e in
            guard let kind = all.first(where: { $0.label == saved[e.id] })?.kind else { return e }
            var e = e
            e.kind = kind
            return e
        }
    }
}
