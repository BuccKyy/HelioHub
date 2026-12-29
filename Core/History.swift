import Foundation

/// Bản tóm tắt một ngày, đủ nhẹ để giữ nhiều tháng.
struct DayPoint: Codable, Equatable, Sendable {
    var hrv, restingHR, sleepScore, strain, asleep, deep: Double?
    /// `sleepHR` là nhịp tim trung bình trong giấc ngủ; `peak` là nhịp cao nhất vòng ghi trong ngày.
    var rmssd, sleepHR, skinTemp, breath, peak: Double?
    /// SRI của 7 cặp đêm tính tới đêm này.
    var regularity: Double?
    /// Phút tính từ 0:00 của ngày thức dậy; giờ lên giường thường âm.
    var bed, wake: Double?
    /// Phút thức giữa giấc (WASO).
    var waso: Double?

    init(_ r: DayReport) {
        hrv = r.daily.hrvAvgMs
        restingHR = r.daily.restingHR
        sleepScore = r.scores.sleep
        strain = r.scores.strain
        rmssd = r.daily.rmssdMs
        sleepHR = r.sleepingHeartRate
        skinTemp = r.daily.skinTempC
        breath = r.daily.respiratoryRate
        peak = r.daily.peakHR
        asleep = r.sleep?.asleepMinutes
        deep = r.sleep?.minutes[.deep]
        regularity = r.sleep == nil ? nil : r.regularity
        bed = r.sleep.map { $0.bedtime.timeIntervalSince(r.day) / 60 }
        wake = r.sleep.map { $0.wake.timeIntervalSince(r.day) / 60 }
        waso = r.sleep?.wasoMinutes
    }

    /// Số mới thay số cũ; chỉ số tạm thời không đọc được thì giữ số cũ.
    fileprivate func filled(from old: DayPoint?) -> DayPoint {
        guard let old else { return self }
        var out = self
        out.hrv = hrv ?? old.hrv
        out.restingHR = restingHR ?? old.restingHR
        out.strain = strain ?? old.strain
        out.rmssd = rmssd ?? old.rmssd
        out.sleepHR = sleepHR ?? old.sleepHR
        out.skinTemp = skinTemp ?? old.skinTemp
        out.breath = breath ?? old.breath
        out.peak = peak ?? old.peak
        // Các số của một đêm đi cùng nhau, không trộn hai lần đọc.
        if asleep == nil {
            (out.sleepScore, out.asleep, out.deep, out.bed, out.wake) = (old.sleepScore, old.asleep, old.deep, old.bed, old.wake)
            out.regularity = old.regularity
            out.waso = old.waso
        }
        return out
    }
}

/// Khóa theo lịch chứ không theo thời điểm, nên đổi múi giờ không làm lệch ngày.
enum DayKey {
    static func text(_ day: Date, _ calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: day)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }
}

enum TrendMetric: String, CaseIterable, Identifiable, Sendable {
    case hrv, restingHR, asleep, regularity, strain
    var id: String { rawValue }
    var name: String {
        switch self {
        case .hrv: String(localized: "Độ biến thiên nhịp tim (HRV)")
        case .restingHR: String(localized: "Nhịp nghỉ")
        case .asleep: String(localized: "Giấc ngủ")
        case .regularity: String(localized: "Độ đều giấc ngủ")
        case .strain: String(localized: "Vận động")
        }
    }
    /// `rmssd`: lấy HRV theo RMSSD, để biểu đồ cùng cách đo với điểm Hồi phục.
    func value(_ p: DayPoint, rmssd: Bool = false) -> Double? {
        switch self {
        case .hrv: rmssd ? p.rmssd : p.hrv
        case .restingHR: p.restingHR
        case .asleep: p.asleep
        case .regularity: p.regularity
        case .strain: p.strain
        }
    }
}

struct TrendPoint: Equatable, Sendable {
    let day: Date
    let value: Double
}

struct History: Codable, Equatable, Sendable {
    static let span = 90

    private var days: [String: DayPoint] = [:]

    mutating func add(_ reports: [DayReport], calendar: Calendar) {
        for r in reports {
            let key = DayKey.text(r.day, calendar)
            days[key] = DayPoint(r).filled(from: days[key])
        }
    }

    subscript(_ day: Date, _ calendar: Calendar) -> DayPoint? { days[DayKey.text(day, calendar)] }

    /// `count` ngày gần nhất tính cả `today`, từ cũ đến mới; ngày không có số thì vắng mặt.
    /// Strain của hôm nay chưa trọn ngày nên không đưa vào.
    func points(_ metric: TrendMetric, last count: Int, today: Date, calendar: Calendar, rmssd: Bool = false) -> [TrendPoint] {
        (0..<count).reversed().compactMap { back in
            if back == 0, metric == .strain { return nil }
            let day = calendar.date(byAdding: .day, value: -back, to: today)!
            return self[day, calendar].flatMap { metric.value($0, rmssd: rmssd) }.map { TrendPoint(day: day, value: $0) }
        }
    }

    /// Các số có thật của những ngày cách `day` từ `back.lowerBound` tới `back.upperBound` ngày về trước.
    func values(_ back: ClosedRange<Int>, before day: Date, calendar: Calendar, _ pick: (DayPoint) -> Double?) -> [Double] {
        back.compactMap { self[calendar.date(byAdding: .day, value: -$0, to: day)!, calendar].flatMap(pick) }
    }

    // MARK: HRV 7 đêm

    /// Trung bình 7 đêm của ln RMSSD so với khoảng quen của 60 đêm trước đó (trung vị ± 0,5 độ lệch), đổi lại ra ms.
    func hrvWeek(_ day: Date, calendar: Calendar) -> (mean: Double, usual: ClosedRange<Double>)? {
        let week = values(0...6, before: day, calendar: calendar, \.rmssd).filter { $0 > 0 }.map { log($0) }
        let past = values(7...66, before: day, calendar: calendar, \.rmssd).filter { $0 > 0 }.map { log($0) }
        guard week.count >= 3, past.count >= 14, let mean = Stats.mean(week), let usual = Stats.usual(past, floor: 0.05) else { return nil }
        return (exp(mean), exp(usual.center - usual.spread / 2)...exp(usual.center + usual.spread / 2))
    }

    // MARK: Nhịp tối đa

    /// Nhịp cao nhất đã gặp ở hai ngày khác nhau, chênh nhau không quá 3 nhịp. Một ngày lẻ loi có thể chỉ là nhiễu.
    func provenMaxHR(today: Date, calendar: Calendar) -> Double? {
        let peaks = values(0...(Self.span - 1), before: today, calendar: calendar, \.peak).sorted(by: >)
        return zip(peaks, peaks.dropFirst()).first { $0 - $1 <= 3 }?.1
    }

    // MARK: Nợ ngủ

    /// Mốc mà từ đó Sleep Score cho trọn điểm thời lượng.
    static let sleepNeed = Scoring.sleepTargetHours.lo * 60
    static let minNights = 7

    /// Cộng dồn phần ngủ thiếu của 14 đêm; ngủ bù thì trừ bớt nhưng không để dành cho đêm sau. nil khi có dưới 7 đêm.
    func sleepDebt(today: Date, calendar: Calendar) -> (minutes: Double, nights: Int)? {
        let nights = points(.asleep, last: 14, today: today, calendar: calendar)
        guard nights.count >= Self.minNights else { return nil }
        return (nights.reduce(0) { max(0, $0 + Self.sleepNeed - $1.value) }, nights.count)
    }

    // MARK: Tải tập

    /// Strain trung bình 7 ngày đã trọn so với 28 ngày.
    func load(today: Date, calendar: Calendar) -> (week: Double, month: Double)? {
        // +1 vì hôm nay không được tính.
        let week = points(.strain, last: 8, today: today, calendar: calendar).map(\.value)
        let month = points(.strain, last: 29, today: today, calendar: calendar).map(\.value)
        guard week.count >= 4, month.count >= 14, let w = Stats.mean(week), let m = Stats.mean(month), m > 0 else { return nil }
        return (w, m)
    }

    // MARK: Tóm tắt tuần & bản đồ giờ ngủ

    struct WeeklySummary: Equatable, Sendable {
        var sleepAvg: Double?
        var sleepDelta: Double?
        var hrvAvg: Double?
        var hrvDelta: Double?
        var strainAvg: Double?
        var strainDelta: Double?
        var nightsCount: Int
    }

    /// So 7 ngày gần nhất với 7 ngày liền trước (Strain bỏ hôm nay).
    func weeklySummary(today: Date, calendar: Calendar, rmssd: Bool = false) -> WeeklySummary {
        func window(_ metric: TrendMetric, _ back: ClosedRange<Int>) -> [Double] {
            values(back, before: today, calendar: calendar) { metric.value($0, rmssd: rmssd) }
        }
        func delta(_ current: Double?, _ previous: Double?) -> Double? {
            guard let current, let previous else { return nil }
            return current - previous
        }
        let sNow = window(.asleep, 0...6), sPrev = window(.asleep, 7...13)
        let hNow = window(.hrv, 0...6), hPrev = window(.hrv, 7...13)
        let stNow = window(.strain, 1...7), stPrev = window(.strain, 8...14)
        let sAvg = Stats.mean(sNow), hAvg = Stats.mean(hNow), stAvg = Stats.mean(stNow)
        return WeeklySummary(
            sleepAvg: sAvg, sleepDelta: delta(sAvg, Stats.mean(sPrev)),
            hrvAvg: hAvg, hrvDelta: delta(hAvg, Stats.mean(hPrev)),
            strainAvg: stAvg, strainDelta: delta(stAvg, Stats.mean(stPrev)),
            nightsCount: sNow.count
        )
    }

    struct SleepSpan: Equatable, Sendable, Identifiable {
        let day: Date
        /// Phút tính từ 0:00 ngày thức dậy (âm là tối hôm trước). nil nếu đêm không có số.
        let bed: Double?
        let wake: Double?
        let asleep: Double?
        var id: Date { day }
    }

    /// Lưới giờ đi ngủ và thức dậy của `count` đêm gần nhất (từ cũ tới mới).
    func sleepSpans(last count: Int, today: Date, calendar: Calendar) -> [SleepSpan] {
        (0..<count).reversed().map { back in
            let day = calendar.date(byAdding: .day, value: -back, to: today)!
            let p = self[day, calendar]
            return SleepSpan(day: day, bed: p?.bed, wake: p?.wake, asleep: p?.asleep)
        }
    }
}

enum Stats {
    static func mean(_ x: [Double]) -> Double? { x.isEmpty ? nil : x.reduce(0, +) / Double(x.count) }

    /// Phương sai mẫu (chia n − 1).
    static func variance(_ x: [Double]) -> Double? {
        guard x.count >= 2, let m = mean(x) else { return nil }
        return x.reduce(0) { $0 + ($1 - m) * ($1 - m) } / Double(x.count - 1)
    }

    static func median(_ x: [Double]) -> Double? {
        let s = x.sorted()
        guard !s.isEmpty else { return nil }
        return s.count.isMultiple(of: 2) ? (s[s.count / 2 - 1] + s[s.count / 2]) / 2 : s[s.count / 2]
    }

    /// Trung vị và độ lệch quy từ MAD, nên vài ngày bất thường không kéo lệch mức quen.
    static func usual(_ x: [Double], floor: Double) -> (center: Double, spread: Double)? {
        guard let center = median(x), let mad = median(x.map { abs($0 - center) }) else { return nil }
        return (center, max(floor, 1.4826 * mad))
    }

    /// Trung bình ± 1 độ lệch chuẩn; nil khi có dưới 7 số.
    static func band(_ x: [Double]) -> ClosedRange<Double>? {
        guard x.count >= 7, let m = mean(x), let v = variance(x) else { return nil }
        return (m - v.squareRoot())...(m + v.squareRoot())
    }
}
