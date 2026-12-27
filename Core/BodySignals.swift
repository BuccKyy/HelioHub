import Foundation

/// So nhịp tim khi ngủ, nhiệt độ da và nhịp thở của một đêm với mức quen của chính người đeo.
/// Ngưỡng nhịp tim theo NightSignal (Alavi 2022): +4 nhịp hai đêm liền. Đây là chỉ số theo dõi, không phải chẩn đoán.
struct BodySignals: Equatable, Sendable {
    enum Kind: CaseIterable, Sendable {
        case heart, temperature, breathing

        /// Mức chênh tối thiểu để tính là lệch, và độ dao động nhỏ nhất được phép dùng (sai số của cảm biến).
        fileprivate var limits: (rise: Double, floor: Double) {
            switch self {
            case .heart: (4, 2)
            case .temperature: (0.5, 0.15)
            case .breathing: (2, 0.5)
            }
        }
        fileprivate func value(_ p: DayPoint) -> Double? {
            switch self {
            case .heart: p.sleepHR
            case .temperature: p.skinTemp
            case .breathing: p.breath
            }
        }
    }

    struct Signal: Equatable, Sendable {
        let kind: Kind
        let value: Double?
        /// nil khi chưa đủ đêm.
        let usual: Double?
        let spread: Double?
        let nights: Int
        let isHigh: Bool
    }

    enum State: Sendable { case noNight, learning, steady, watch, alert }

    static let minNights = 14
    /// 28 đêm làm nền, bỏ 5 đêm gần nhất vì cơ thể có thể đã bắt đầu đổi từ mấy đêm trước.
    private static let base = 6...33

    let signals: [Signal]
    let state: State

    init(history: History, day: Date, calendar: Calendar) {
        func read(_ kind: Kind, _ day: Date) -> Signal {
            let value = history[day, calendar].flatMap(kind.value)
            let past = history.values(Self.base, before: day, calendar: calendar, kind.value)
            guard past.count >= Self.minNights, let usual = Stats.usual(past, floor: kind.limits.floor) else {
                return Signal(kind: kind, value: value, usual: nil, spread: nil, nights: past.count, isHigh: false)
            }
            let threshold = max(kind.limits.rise, 2 * usual.spread)
            let isHigh = value.map { $0 - usual.center >= threshold } ?? false
            return Signal(kind: kind, value: value, usual: usual.center, spread: threshold, nights: past.count, isHigh: isHigh)
        }
        signals = Kind.allCases.map { read($0, day) }

        // Đêm liền trước; bỏ qua được một đêm không đeo.
        let before = (1...2).lazy.map { read(.heart, calendar.date(byAdding: .day, value: -$0, to: day)!) }.first { $0.value != nil }
        let high = signals.filter(\.isHigh)
        state = if high.count >= 2 || (signals[0].isHigh && before?.isHigh == true) { .alert }
            else if !high.isEmpty { .watch }
            else if signals.contains(where: { $0.value != nil && $0.usual != nil }) { .steady }
            else if signals.contains(where: { $0.value != nil }) { .learning }
            else { .noNight }
    }
}
