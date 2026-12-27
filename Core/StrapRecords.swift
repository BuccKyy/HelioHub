import Foundation

// Giải mã bản ghi lịch sử của vòng. Theo tài liệu của unstrap (MIT, © 2026 OpenStrap contributors).

/// HRV dạng SDNN (loại 78), cùng loại với Apple Health nên đường cơ sở không bị lẫn hai cách tính.
struct StrapHRV: Equatable {
    static let type: UInt8 = 78
    let date: Date
    let sdnn: Double

    /// `giờ u32, múi giờ i8, sdnn u32 × 0,01 ms`
    static func parse(_ data: Bytes) -> [StrapHRV] {
        stride(from: 0, through: data.count - 9, by: 9).map {
            StrapHRV(date: Date(timeIntervalSince1970: Double(data.u32($0))), sdnn: Double(data.u32($0 + 5)) / 100)
        }
    }

    var isPlausible: Bool { (1...400).contains(sdnn) }
}

/// Phân biệt dữ liệu của mình với dữ liệu app khác xin: câu trả lời của vòng không ghi loại, nên chỉ còn cỡ bản ghi và giờ để dựa vào.
/// Không tách được hai loại có cùng cỡ và cùng kiểu giờ (58, 61, 73).
enum StrapCheck {
    private static let sizes: [UInt8: Int] = [StrapNight.type: StrapNight.size, StrapHRV.type: 9, 73: 6, 58: 6, 61: 6, 56: 8, StrapHeart.plainType: 5]

    /// Bản ghi ở tương lai là rác; để nó đẩy mốc đọc tiếp thì mất phần chưa đọc.
    static func isPast(_ date: Date, now: Date = Date()) -> Bool { date < now.addingTimeInterval(86400) }

    static func fits(_ type: UInt8, _ data: Bytes, start: Date, since: Date, now: Date = Date()) -> Bool {
        let earliest = since.addingTimeInterval(-3 * 86400)
        func isTimely(_ date: Date) -> Bool { date >= earliest && isPast(date, now: now) }
        func time(_ at: Int) -> Date { Date(timeIntervalSince1970: Double(data.u32(at))) }
        if type == StrapTemperature.type { return data.count % 8 == 0 && isTimely(start) }
        if type == StrapHeart.type {
            var at = 0
            while at + 6 <= data.count {
                guard isTimely(time(at)) else { return false }
                at += 6 + Int(data.u16(at + 4))
            }
            return at == data.count
        }
        guard let size = sizes[type] else { return true }
        guard data.count % size == 0 else { return false }
        // Vài bản ghi hỏng lẻ tẻ thì bỏ riêng chúng; quá nửa sai giờ thì cả lượt không phải của mình.
        let times = stride(from: 0, to: data.count, by: size).map(time)
        return times.filter(isTimely).count * 2 > times.count
    }
}

/// Bản ghi một byte: `giờ u32, múi giờ i8, giá trị u8`, nhịp thở có thêm hai byte chất lượng đo.
enum StrapByte: UInt8 {
    case breath = 56, restingHR = 58, peakHR = 61, rmssd = 73

    private var size: Int { self == .breath ? 8 : 6 }
    private var plausible: ClosedRange<Double> {
        switch self {
        case .breath: 5...40
        case .restingHR: 30...130
        case .peakHR: 60...230
        case .rmssd: 5...250  // 255 là tràn một byte
        }
    }

    /// `last` tính cả bản ghi bị loại, để lần sau không đọc lại nó.
    func parse(_ data: Bytes) -> (values: [Date: Double], last: Date?) {
        var out: [Date: Double] = [:], last: Date?
        for at in stride(from: 0, through: data.count - size, by: size) {
            let date = Date(timeIntervalSince1970: Double(data.u32(at))), value = Double(data[at + 5])
            guard StrapCheck.isPast(date) else { continue }
            last = max(last ?? date, date)
            if plausible.contains(value) { out[date] = value }
        }
        return (out, last)
    }
}

/// Một số cho mỗi phút, xếp theo giờ để tệp gọn; 0 là không có số.
struct MinuteSeries: Codable, Equatable {
    private var hours: [Int: [UInt16]] = [:]
    var isEmpty: Bool { hours.isEmpty }

    subscript(_ date: Date) -> UInt16 {
        get { let m = Self.minute(date); return hours[m / 60]?[m % 60] ?? 0 }
        set { let m = Self.minute(date); hours[m / 60, default: Array(repeating: 0, count: 60)][m % 60] = newValue }
    }

    private static func minute(_ date: Date) -> Int { Int((date.timeIntervalSince1970 / 60).rounded(.down)) }

    func values(in range: ClosedRange<Date>) -> [(date: Date, value: Double)] {
        let (a, b) = (Self.minute(range.lowerBound), Self.minute(range.upperBound))
        return (a / 60...b / 60).flatMap { h in
            (hours[h] ?? []).enumerated().compactMap { m, v in
                let minute = h * 60 + m
                return v > 0 && minute >= a && minute <= b ? (Date(timeIntervalSince1970: Double(minute) * 60), Double(v)) : nil
            }
        }
    }

    var all: [(date: Date, value: Double)] {
        guard let a = hours.keys.min(), let b = hours.keys.max() else { return [] }
        return values(in: Date(timeIntervalSince1970: Double(a) * 3600)...Date(timeIntervalSince1970: Double(b) * 3600 + 3599))
    }

    /// Thêm các phút còn trống từ `other`; phút đã có thì giữ nguyên. Giờ không đủ 60 phút là tệp hỏng, bỏ qua.
    mutating func fill(from other: MinuteSeries) {
        for (hour, theirs) in other.hours where theirs.count == 60 {
            hours[hour] = hours[hour].map { zip($0, theirs).map { $0 > 0 ? $0 : $1 } } ?? theirs
        }
    }

    mutating func drop(before date: Date) {
        let first = Self.minute(date) / 60
        hours = hours.filter { $0.key >= first }
    }
}

/// Nhiệt độ da (loại 46): mỗi phút 8 byte kể từ giờ ở đầu lượt đọc, nhiệt độ nằm ở byte 2–3, đơn vị 0,01 °C.
enum StrapTemperature {
    static let type: UInt8 = 46
    private static let onSkin = 2800...4200

    static func add(_ data: Bytes, from start: Date, to series: inout MinuteSeries) -> Date? {
        let count = data.count / 8
        for i in 0..<count {
            let value = Int(data.i16(i * 8 + 2))
            if onSkin.contains(value) { series[start.addingTimeInterval(Double(i) * 60)] = UInt16(value) }
        }
        return count > 0 ? start.addingTimeInterval(Double(count - 1) * 60) : nil
    }
}

/// Nhịp tim từng giây. Loại 87: các khối `giờ đầu u32, số mẫu u16, nhịp tim mỗi giây`, 0xFF là chỗ trống, vòng giữ khoảng 52 giờ.
/// Loại 85: cùng số đó, mỗi giây `giờ u32, nhịp u8`, nặng gấp năm nhưng giữ khoảng 5 ngày. Gộp thành trung bình từng phút.
enum StrapHeart {
    static let type: UInt8 = 87, plainType: UInt8 = 85
    static let kept: TimeInterval = 52 * 3600, plainKept: TimeInterval = 5 * 86400

    /// Loại 85: đổi thành khối của loại 87 rồi dùng chung một đường tính.
    static func addPlain(_ data: Bytes, to series: inout MinuteSeries) -> Date? {
        var blocks = Bytes(), run = Bytes(), start = 0
        func flush() { if !run.isEmpty { blocks += .le(UInt32(start)) + .le(UInt16(run.count)) + run } }
        for at in stride(from: 0, through: data.count - 5, by: 5) {
            let second = Int(data.u32(at))
            guard StrapCheck.isPast(Date(timeIntervalSince1970: Double(second))) else { continue }
            if run.isEmpty || second != start + run.count || run.count == 3600 {
                flush()
                (start, run) = (second, [])
            }
            run.append(data[at + 4])
        }
        flush()
        return add(blocks, to: &series)
    }

    static func add(_ data: Bytes, to series: inout MinuteSeries) -> Date? {
        var sums: [Int: (total: Int, count: Int, firstOffset: Int)] = [:], last: Int?, at = 0
        while at + 6 <= data.count {
            let start = Int(data.u32(at)), count = Int(data.u16(at + 4))
            at += 6
            let available = min(count, data.count - at)
            if available > 0 {
                // Luôn tiến mốc qua cả các giây 0xFF (tháo vòng) để lần đọc sau không bị kẹt/lặp lại.
                last = max(last ?? (start + available - 1), start + available - 1)
            }
            for i in 0..<available where (30...230).contains(data[at + i]) {
                let second = start + i
                let minute = second / 60
                let offset = second % 60
                if var cur = sums[minute] {
                    cur.total += Int(data[at + i])
                    cur.count += 1
                    cur.firstOffset = min(cur.firstOffset, offset)
                    sums[minute] = cur
                } else {
                    sums[minute] = (Int(data[at + i]), 1, offset)
                }
            }
            at += count
        }
        for (minute, s) in sums {
            let date = Date(timeIntervalSince1970: Double(minute) * 60)
            let existing = Int(series[date])
            if existing > 0, s.firstOffset > 0 {
                // Phút vắt ngang hai lượt đọc: gộp trung bình có trọng số theo số giây đã có ở đầu phút.
                let blended = Double(existing * s.firstOffset + s.total) / Double(s.firstOffset + s.count)
                series[date] = UInt16(blended.rounded())
            } else {
                series[date] = UInt16((Double(s.total) / Double(s.count)).rounded())
            }
        }
        return last.map { Date(timeIntervalSince1970: Double($0)) }
    }
}

/// Giấc đêm vòng tự phân tích (loại 72). Vòng gửi lại cả ngày mỗi khi có thay đổi; bản cuối là bản đúng.
struct StrapNight {
    static let type: UInt8 = 72
    static let size = 594

    let recorded: Date
    let day: Date
    let segments: [SleepSegment]  // rỗng khi chưa có giấc đêm

    static func parse(_ data: Bytes, calendar: Calendar) -> [StrapNight] {
        stride(from: 0, through: data.count - size, by: size).map { StrapNight(Bytes(data[$0..<($0 + size)]), calendar: calendar) }
    }

    private init(_ r: Bytes, calendar: Calendar) {
        recorded = Date(timeIntervalSince1970: Double(r.u32(0)))
        day = calendar.startOfDay(for: Date(timeIntervalSince1970: Double(r.u32(4)) + 2 * 3600))
        // Mọi mốc là số phút tính từ 0:00 của ngày hôm trước.
        let origin = calendar.date(byAdding: .day, value: -1, to: day)!
        let count = r[9] == 1 ? min(max(Int(Int8(bitPattern: r[84])), 0), 50) : 0
        segments = (0..<count).compactMap { i in
            let at = 86 + i * 5
            let stage: SleepStage
            switch r[at + 4] {
            case 4: stage = .core
            case 5: stage = .deep
            case 7: stage = .awake
            case 8: stage = .rem
            default: return nil
            }
            // `stop` là phút cuối còn thuộc giai đoạn đó.
            let (start, stop) = (r.i16(at), r.i16(at + 2))
            guard start >= 0, stop >= start, stop < 2 * 1440 else { return nil }
            return SleepSegment(
                start: origin.addingTimeInterval(Double(start) * 60), end: origin.addingTimeInterval(Double(stop + 1) * 60), stage: stage)
        }
    }
}

/// Điểm Readiness do chính vòng tính (dịch vụ 0x0049). Vòng không tính giấc ngủ vào điểm này nên chỉ để so, không vào Recovery của app.
struct StrapReadiness: Codable, Equatable, Sendable {
    var score: Double
    var hrv, restingHR, temperature, breathing: Double?

    /// `09, trạng thái, số bản ghi`, rồi mỗi ngày 44 byte. 0xFF là không có số.
    static func parse(_ data: Bytes, calendar: Calendar = .current) -> [Date: StrapReadiness] {
        guard data.count >= 3, data[1] == 0, data.count == 3 + Int(data[2]) * 44 else { return [:] }
        var out: [Date: StrapReadiness] = [:]
        for at in stride(from: 3, to: data.count, by: 44) {
            func part(_ offset: Int) -> Double? { data[at + offset] <= 100 ? Double(data[at + offset]) : nil }
            let day = Date(timeIntervalSince1970: Double(data.u32(at)))
            guard let score = part(15), StrapCheck.isPast(day) else { continue }
            out[calendar.startOfDay(for: day)] = StrapReadiness(score: score, hrv: part(18), restingHR: part(20), temperature: part(19), breathing: part(21))
        }
        return out
    }
}

/// Apple Health chỉ có một ô HRV và gọi nó là SDNN, còn Zepp hiển thị RMSSD. So với số của vòng để biết Zepp ghi loại nào.
enum HealthHRV: String, Sendable {
    case sdnn, rmssd

    static let minNights = 3
    private static let key = "healthHRV", nightsKey = "healthHRVNights"

    /// Kết luận gần nhất và số đêm đã so, app và widget dùng chung.
    static var known: HealthHRV? { Shared.defaults.string(forKey: key).flatMap(HealthHRV.init) }
    static var comparedNights: Int { Shared.defaults.integer(forKey: nightsKey) }

    static func learn(_ nights: [(health: Double, sdnn: Double, rmssd: Double)]) {
        let usable = usable(nights).count
        if usable > comparedNights { Shared.defaults.set(usable, forKey: nightsKey) }
        if let verdict = judge(nights), verdict != known { Shared.defaults.set(verdict.rawValue, forKey: key) }
    }

    /// Chỉ xét đêm mà hai cách tính cách nhau rõ. nil khi chưa đủ đêm hoặc số không khớp hẳn bên nào.
    static func judge(_ nights: [(health: Double, sdnn: Double, rmssd: Double)]) -> HealthHRV? {
        let nights = usable(nights)
        guard nights.count >= minNights else { return nil }
        func share(_ value: (Double, Double, Double) -> Double) -> Double {
            Double(nights.filter { n in
                let mine = value(n.health, n.sdnn, n.rmssd), gap = abs(n.sdnn - n.rmssd)
                return abs(n.health - mine) < gap / 3
            }.count) / Double(nights.count)
        }
        if share({ _, _, rmssd in rmssd }) >= 0.8 { return .rmssd }
        return share({ _, sdnn, _ in sdnn }) >= 0.8 ? .sdnn : nil
    }

    private static func usable(_ nights: [(health: Double, sdnn: Double, rmssd: Double)]) -> [(health: Double, sdnn: Double, rmssd: Double)] {
        nights.filter { abs($0.sdnn - $0.rmssd) >= 5 }
    }
}
