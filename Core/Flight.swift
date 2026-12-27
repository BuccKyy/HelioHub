import Foundation

/// Đường bay của linh thú trên widget: cộng vài vòng tròn quay đều. Hai vòng quay ngược chiều nhau cộng lại
/// thành một nhịp qua lại, chậm dần ở hai đầu. iOS tự quay từng vòng (`Spin`) nên chuyển động không cần lịch.
struct Flight: Equatable {
    /// Một vòng tròn: vị trí lúc bắt đầu ngày và số vòng quay trong 24 giờ (âm là quay ngược).
    /// Số vòng là số nguyên nên qua nửa đêm không giật.
    struct Arm: Equatable {
        var x, y: Double
        var turns: Int
    }
    var arms: [Arm] = []

    static let day = 86_400.0

    /// Qua lại theo chiều ngang (`width`) hoặc chiều dọc (`height`), biên độ tính từ giữa.
    static func swing(width: Double = 0, height: Double = 0, turns: Int, phase: Double) -> Flight {
        let c = cos(phase * 2 * .pi) / 2, s = sin(phase * 2 * .pi) / 2
        return Flight(arms: [
            Arm(x: width * c - height * s, y: width * s + height * c, turns: turns),
            Arm(x: width * c + height * s, y: -width * s + height * c, turns: -turns),
        ])
    }

    static func + (a: Flight, b: Flight) -> Flight { Flight(arms: a.arms + b.arms) }

    func position(at seconds: Double) -> (x: Double, y: Double) {
        arms.reduce((0, 0)) { sum, arm in
            let angle = 2 * .pi * Double(arm.turns) * seconds / Self.day
            return (sum.0 + arm.x * cos(angle) - arm.y * sin(angle), sum.1 + arm.x * sin(angle) + arm.y * cos(angle))
        }
    }

    /// Các lần quay phải lồng nhau từ trong ra ngoài. Lần đầu quay ngược để con vật luôn đứng thẳng.
    var nested: [(turns: Int, arm: Arm?)] {
        var result: [(Int, Arm?)] = [], inner = 0
        for arm in arms.reversed() {
            result.append((inner - arm.turns, arm))
            inner = arm.turns
        }
        return result + [(inner, nil)]
    }
}

/// Tính nết của từng con: bay hay chạy, nhanh hay chậm. Các nhịp ngang và dọc không chia hết cho nhau
/// nên đường bay đổi liên tục, hơn 10 phút mới lặp lại.
struct Gait {
    /// Số lượt qua lại, số nhịp lên xuống và số chu kỳ bước chân trong 24 giờ.
    let across, bob, steps: Int
    let phase: Double
    /// Cao thấp khi bay, tính theo khoảng trời; con dưới đất là 0.
    let sky: ClosedRange<Double>?
    let scale: Double
    /// 0 là đứng xa, 1 là đứng gần mép dưới.
    let depth: Double

    init(_ beast: Beast) {
        switch beast {
        case .phoenix: (across, bob, steps, phase, sky, scale, depth) = (4_700, 11_300, 108_000, 0.05, 0.22...0.88, 0.95, 0.2)
        case .dragon: (across, bob, steps, phase, sky, scale, depth) = (3_700, 9_100, 86_400, 0.55, 0.12...0.8, 1.05, 0.5)
        case .qilin: (across, bob, steps, phase, sky, scale, depth) = (5_300, 108_000, 108_000, 0.3, nil, 0.95, 0.5)
        case .turtle: (across, bob, steps, phase, sky, scale, depth) = (1_300, 43_200, 43_200, 0.8, nil, 0.9, 1)
        }
    }

    /// Đường ngang, gốc ở giữa khoảng trời.
    func stroll(reach: Double) -> Flight { .swing(width: reach, turns: across, phase: phase) }

    /// Đường đi trọn vẹn. `rise` là quãng cao nhất bay lên được tính từ mặt đất; y âm là lên trên.
    func flight(reach: Double, rise: Double, hop: Double) -> (path: Flight, lift: Double) {
        let low = sky.map { $0.lowerBound * rise } ?? 0, high = sky.map { $0.upperBound * rise } ?? hop
        return (stroll(reach: reach) + .swing(height: (high - low) / 2, turns: bob, phase: phase * 3), (high + low) / 2)
    }

    func facesLeft(at seconds: Double) -> Bool {
        sin(2 * .pi * (Double(across) * seconds / Flight.day + phase)) > 0
    }
}
