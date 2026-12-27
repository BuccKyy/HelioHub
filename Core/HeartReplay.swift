import Foundation

/// Một điểm trên đường nhịp tim: trung bình 5 phút, hoặc 1 phút trong buổi tập để giữ được răng cưa.
struct PulseMark: Identifiable, Sendable {
    let hour: Double
    let bpm: Double
    let run: Int  // tăng khi hở quá 90 phút, để đường không nối qua chỗ thiếu dữ liệu
    let inWorkout: Bool
    var id: Double { hour }

    static func marks(from points: [HeartRatePoint], dayStart: Date, workouts: [WorkoutEntry]) -> [PulseMark] {
        struct Slot: Hashable { let minute: Int; let inWorkout: Bool }
        let slots = Dictionary(grouping: points) { p -> Slot in
            let minute = Int(p.date.timeIntervalSince(dayStart) / 60)
            let inWorkout = workouts.contains { p.date >= $0.start && p.date < $0.end }
            return Slot(minute: inWorkout ? minute : minute / 5 * 5, inWorkout: inWorkout)
        }
        var out: [PulseMark] = []
        for (slot, group) in slots.sorted(by: { ($0.key.minute, $0.key.inWorkout ? 1 : 0) < ($1.key.minute, $1.key.inWorkout ? 1 : 0) }) {
            let hour = (Double(slot.minute) + (slot.inWorkout ? 0.5 : 2.5)) / 60
            // Hai loại ô có thể chồng nhau ở mép buổi tập; giữ trục giờ luôn tăng.
            if let last = out.last, hour <= last.hour { continue }
            let gap = out.last.map { hour - $0.hour > 1.5 } ?? false
            out.append(PulseMark(
                hour: hour, bpm: group.reduce(0) { $0 + $1.bpm } / Double(group.count),
                run: (out.last?.run ?? 0) + (gap ? 1 : 0), inWorkout: slot.inWorkout))
        }
        return out
    }
}

/// Phát lại một ngày trong vài giây: lướt nhanh lúc thường, chậm lại trong buổi tập.
struct HeartReplay {
    static let secondsPerMark = (idle: 0.02, workout: 0.06)

    let marks: [PulseMark]
    private let times: [Double]

    init(_ marks: [PulseMark]) {
        self.marks = marks
        var t = 0.0
        times = marks.enumerated().map { i, m in
            if i > 0 { t += m.inWorkout ? Self.secondsPerMark.workout : Self.secondsPerMark.idle }
            return t
        }
    }

    var duration: Double { times.last ?? 0 }

    /// Giây mà con trỏ chạm tới giờ `hour`.
    func time(at hour: Double) -> Double {
        marks.firstIndex { $0.hour >= hour }.map { times[$0] } ?? duration
    }

    /// Vị trí tại giây thứ `elapsed`; `index` là điểm cuối cùng đã đi qua.
    func position(at elapsed: Double) -> (hour: Double, bpm: Double, index: Int)? {
        guard let first = marks.first, let last = marks.last else { return nil }
        guard elapsed > 0 else { return (first.hour, first.bpm, 0) }
        guard let next = times.firstIndex(where: { $0 > elapsed }), next > 0 else {
            return (last.hour, last.bpm, marks.count - 1)
        }
        let (a, b) = (marks[next - 1], marks[next])
        let f = (elapsed - times[next - 1]) / (times[next] - times[next - 1])
        return (a.hour + (b.hour - a.hour) * f, a.bpm + (b.bpm - a.bpm) * f, next - 1)
    }
}
