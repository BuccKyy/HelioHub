import Foundation

/// Ghép các gói cảm biến thô của vòng thành sóng mạch có giờ.
/// Gói: `loại u8, số đếm u8, nội dung`. Loại 0 gia tốc (3 × i16, khoảng 4100 mỗi g), loại 1 tín hiệu quang (u32),
/// loại 7 dấu giờ mỗi nửa giây (`loại đích u8, mili giây u64`). Theo helio-strap-protocol (CC-BY 4.0).
struct PulseStream {
    struct Sample: Equatable { let time, value: Double }

    /// Giây tính từ dấu giờ đầu tiên.
    private(set) var samples: [Sample] = []
    /// Những chỗ mất gói; khoảng nhịp vắt qua đây không đáng tin.
    private(set) var gaps: [Double] = []
    /// Độ rung của tay trong nửa giây gần nhất, đơn vị g.
    private(set) var shake = 0.0

    private var batch: [Double] = []
    private var origin: Double?, lastStamp = 0.0, lastCount: UInt8?, lostPacket = false

    mutating func accept(_ p: Bytes) {
        guard p.count > 2 else { return }
        switch p[0] {
        case 0:
            let force = stride(from: 2, through: p.count - 6, by: 6).map { at in
                sqrt((0..<3).reduce(0.0) { $0 + pow(Double(p.i16(at + $1 * 2)) / 4100, 2) })
            }
            guard let mean = Stats.mean(force) else { return }
            shake = sqrt(force.reduce(0) { $0 + pow($1 - mean, 2) } / Double(force.count))
        case 1:
            if let lastCount, p[1] != lastCount &+ 1 { lostPacket = true }
            lastCount = p[1]
            batch += stride(from: 2, through: p.count - 4, by: 4).map { Double(p.u32($0)) }
        case 7 where p.count >= 11 && p[2] == 1:
            stamp(Double(UInt64(p.u32(3)) | UInt64(p.u32(7)) << 32) / 1000)
        default: break
        }
    }

    /// Tần số lấy mẫu đổi giữa 25 và 50 Hz, nên chia đều các mẫu trong từng nửa giây thay vì giả định tần số.
    private mutating func stamp(_ now: Double) {
        guard let origin else {
            (origin, lastStamp, batch) = (now, 0, [])
            return
        }
        let end = now - origin, length = end - lastStamp
        if lostPacket || length <= 0 || length > 0.75 || batch.isEmpty {
            gaps.append(lastStamp)
        } else {
            let step = length / Double(batch.count)
            for (i, v) in batch.enumerated() { samples.append(Sample(time: lastStamp + Double(i) * step, value: v)) }
        }
        (lastStamp, batch, lostPacket) = (max(end, lastStamp), [], false)
    }
}

/// Nhịp tim và RMSSD tính từ sóng mạch.
struct PulseReading: Equatable {
    /// Giờ từng nhịp, giây.
    var beats: [Double] = []
    /// Khoảng giữa hai nhịp, ms, và có được dùng hay không.
    var intervals: [(ms: Double, isClean: Bool)] = []
    var bpm: Double?
    var rmssd: Double?
    var clean: Double { intervals.isEmpty ? 0 : Double(intervals.filter(\.isClean).count) / Double(intervals.count) }

    static let minClean = 0.85, minPairs = 25
    private static let rate = 100.0

    static func == (a: Self, b: Self) -> Bool { a.beats == b.beats && a.rmssd == b.rmssd && a.bpm == b.bpm }

    init(_ stream: PulseStream) {
        let wave = Self.filtered(stream.samples)
        beats = Self.findBeats(wave.values, from: wave.start)
        let raw = zip(beats, beats.dropFirst()).map { a, b in (ms: (b - a) * 1000, broken: stream.gaps.contains { $0 >= a - 0.5 && $0 <= b }) }
        intervals = raw.indices.map { i in
            let near = raw[max(0, i - 2)...min(raw.count - 1, i + 2)].map(\.ms).sorted()
            let usual = near[near.count / 2], ms = raw[i].ms
            return (ms, !raw[i].broken && (300...2000).contains(ms) && abs(ms - usual) <= 0.2 * usual)
        }
        let good = intervals.filter(\.isClean).map(\.ms).sorted()
        if good.count >= 4 { bpm = 60000 / good[good.count / 2] }
        let steps = zip(intervals, intervals.dropFirst()).filter { $0.isClean && $1.isClean }.map { pow($1.ms - $0.ms, 2) }
        if steps.count >= Self.minPairs, clean >= Self.minClean { rmssd = sqrt(steps.reduce(0, +) / Double(steps.count)) }
    }

    /// Đưa về 100 Hz bằng nội suy bậc ba, bỏ trôi nền, làm mượt nhẹ và lật cho sườn dốc hướng lên.
    static func filtered(_ s: [PulseStream.Sample]) -> (values: [Double], start: Double) {
        guard s.count >= 25, let first = s.first, let last = s.last else { return ([], 0) }
        var out: [Double] = [], i = 0
        for k in 0...Int((last.time - first.time) * rate) {
            let t = first.time + Double(k) / rate
            while i < s.count - 2, s[i + 1].time <= t { i += 1 }
            let (a, b) = (s[i], s[i + 1]), p = s[max(0, i - 1)], q = s[min(s.count - 1, i + 2)]
            let h = b.time - a.time, x = min(1, max(0, (t - a.time) / h))
            let ma = (b.value - p.value) / max(b.time - p.time, h) * h, mb = (q.value - a.value) / max(q.time - a.time, h) * h
            let (x2, x3) = (x * x, x * x * x)
            out.append((2 * x3 - 3 * x2 + 1) * a.value + (x3 - 2 * x2 + x) * ma + (3 * x2 - 2 * x3) * b.value + (x3 - x2) * mb)
        }
        let base = average(average(out, 151), 151)
        out = average(zip(out, base).map { $0 - $1 }, 7)
        // Sườn tâm thu luôn dốc hơn sườn xuống, nên dấu của tổng lập phương đạo hàm cho biết chiều sóng.
        let slope = zip(out, out.dropFirst()).reduce(0.0) { $0 + pow($1.1 - $1.0, 3) }
        return (slope < 0 ? out.map(-) : out, first.time)
    }

    /// Hai đường trung bình trượt (Elgendi 2013) tìm đỉnh; mốc của nhịp là điểm giữa sườn lên, bền hơn đỉnh khi tần số lấy mẫu thấp.
    private static func findBeats(_ v: [Double], from start: Double) -> [Double] {
        let power = v.map { $0 > 0 ? $0 * $0 : 0 }
        guard let mean = Stats.mean(power), mean > 0 else { return [] }
        let short = average(power, 11), long = average(power, 67)
        var out: [Double] = [], lastPeak = -1000, i = 0
        while i < v.count {
            guard short[i] > long[i] + 0.02 * mean else { i += 1; continue }
            var end = i
            while end < v.count, short[end] > long[end] + 0.02 * mean { end += 1 }
            defer { i = end }
            guard end - i >= 8, end < v.count, let peak = (i..<end).max(by: { v[$0] < v[$1] }), peak - lastPeak >= 30 else { continue }
            guard let foot = (max(0, peak - 40)...peak).min(by: { v[$0] < v[$1] }), foot > 0, foot < peak else { continue }
            let mid = (v[foot] + v[peak]) / 2
            guard let up = (foot..<peak).last(where: { v[$0] <= mid && v[$0 + 1] > mid }) else { continue }
            out.append(start + (Double(up) + (mid - v[up]) / (v[up + 1] - v[up])) / rate)
            lastPeak = peak
        }
        return out
    }

    /// Trung bình trượt canh giữa.
    private static func average(_ v: [Double], _ width: Int) -> [Double] {
        var sum = [0.0]
        for x in v { sum.append(sum.last! + x) }
        return v.indices.map { i in
            let a = max(0, i - width / 2), b = min(v.count, i + width / 2 + 1)
            return (sum[b] - sum[a]) / Double(b - a)
        }
    }
}

/// Sóng mạch giả đúng định dạng gói của vòng, cho chế độ dữ liệu mẫu và cho test.
struct PulseDemo {
    private(set) var beats: [Double] = [0.4]
    var samplesPerHalf = 13
    var isInverted = false
    var noise = 0.0
    private var rng: SeededRandom
    private var half = 0

    init(seconds: Double = 70, seed: UInt64 = 7) {
        rng = SeededRandom(seed: seed)
        while beats.last! < seconds {
            let breathing = 0.045 * sin(2 * .pi * beats.last! / 4.5)
            beats.append(beats.last! + 0.95 + breathing + Double.random(in: -0.012...0.012, using: &rng))
        }
    }

    /// Bốn gói của nửa giây kế tiếp.
    mutating func next() -> [Bytes] {
        let count = UInt8(truncatingIfNeeded: half), start = Double(half) / 2
        var light: Bytes = [1, count], force: Bytes = [0, count]
        for i in 0..<samplesPerHalf {
            let t = start + Double(i) * 0.5 / Double(samplesPerHalf)
            var v = 0.15 * sin(t * 0.7)
            for b in beats where t - b > -0.5 && t - b < 1.2 {
                v += exp(-pow((t - b - 0.15) / 0.06, 2) / 2) + 0.38 * exp(-pow((t - b - 0.42) / 0.09, 2) / 2)
            }
            if noise > 0 { v += Double.random(in: -noise...noise, using: &rng) }
            light += .le(UInt32(500_000 + (isInverted ? -1 : 1) * v * 20_000))
            force += .le(UInt16(0)) + .le(UInt16(0)) + .le(UInt16(4100))
        }
        let ms = UInt64(1_790_000_000_000 + half * 500)
        half += 1
        func stamp(_ target: UInt8) -> Bytes { [7, count, target] + .le(UInt32(truncatingIfNeeded: ms)) + .le(UInt32(ms >> 32)) }
        return [stamp(0), force, stamp(1), light]
    }
}
