import Foundation
import simd

typealias Point = SIMD3<Double>

/// Tư thế của một vận động viên đứng hai chân, mặt quay về +x, sàn ở y = 0. Phần tử 0 là bên phải (+z), 1 là bên trái.
struct Pose: Sendable {
    static let thigh = 0.5, shin = 0.5, torso = 0.8, upperArm = 0.42, forearm = 0.42, shoulder = 0.31, hip = 0.16

    var hips = Point(0, 0.97, 0)
    /// Gập thân về trước, nghiêng sang phải và xoay vai, tính bằng radian.
    var lean = 0.05, roll = 0.0, twist = 0.0
    var hands = [Point(0.16, 0.98, 0.46), Point(0.16, 0.98, -0.46)]
    var feet = [Point(0, 0, 0.18), Point(0, 0, -0.18)]
    /// Hướng gập của khuỷu tay và đầu gối; z là phía ngoài thân.
    var elbow = Point(-1, -0.4, 0.4), knee = Point(1, 0.1, 0.12)
    /// Ngẩng (+) hay cúi (−) đầu so với phương ngang.
    var look = 0.0

    var up: Point { simd_normalize(Point(sin(lean), cos(lean) * cos(roll), sin(roll))) }
    var side: Point {
        let raw = Point(-sin(twist), 0, cos(twist))
        return simd_normalize(raw - up * simd_dot(raw, up))
    }
    var neck: Point { hips + up * Self.torso }
    func shoulder(_ i: Int) -> Point { neck - up * 0.06 + side * (i == 0 ? Self.shoulder : -Self.shoulder) }
    func hip(_ i: Int) -> Point { hips + side * (i == 0 ? Self.hip : -Self.hip) }

    func arm(_ i: Int) -> (joint: Point, end: Point) {
        Self.bend(from: shoulder(i), to: hands[i], Self.upperArm, Self.forearm, hint: elbow * Point(1, 1, i == 0 ? 1 : -1))
    }
    func leg(_ i: Int) -> (joint: Point, end: Point) {
        // Cổ chân cao hơn đế giày một chút.
        Self.bend(from: hip(i), to: feet[i] + Point(0, 0.1, 0), Self.thigh, Self.shin, hint: knee * Point(1, 1, i == 0 ? 1 : -1))
    }

    /// Hai khúc xương nối `from` tới `to`; với không tới thì duỗi thẳng về phía đó.
    static func bend(from a: Point, to b: Point, _ l1: Double, _ l2: Double, hint: Point) -> (joint: Point, end: Point) {
        let raw = b - a, length = simd_length(raw), dir = length > 1e-6 ? raw / length : Point(0, -1, 0)
        let d = min(max(length, abs(l1 - l2) + 0.02), l1 + l2 - 0.002)
        var out = hint - dir * simd_dot(hint, dir)
        if simd_length(out) < 1e-3 { out = Point(0.3, 0.2, 1) - dir * simd_dot(Point(0.3, 0.2, 1), dir) }
        let along = (l1 * l1 - l2 * l2 + d * d) / (2 * d)
        return (a + dir * along + simd_normalize(out) * sqrt(max(0, l1 * l1 - along * along)), a + dir * d)
    }

    static func mix(_ a: Pose, _ b: Pose, _ k: Double) -> Pose {
        var p = Pose()
        p.hips = simd_mix(a.hips, b.hips, Point(repeating: k))
        (p.lean, p.roll, p.twist, p.look) = (lerp(a.lean, b.lean, k), lerp(a.roll, b.roll, k), lerp(a.twist, b.twist, k), lerp(a.look, b.look, k))
        for i in 0..<2 {
            p.hands[i] = simd_mix(a.hands[i], b.hands[i], Point(repeating: k))
            p.feet[i] = simd_mix(a.feet[i], b.feet[i], Point(repeating: k))
        }
        p.elbow = simd_mix(a.elbow, b.elbow, Point(repeating: k))
        p.knee = simd_mix(a.knee, b.knee, Point(repeating: k))
        return p
    }

    func with(_ change: (inout Pose) -> Void) -> Pose { var p = self; change(&p); return p }
    /// Cả hai tay (hoặc chân) đối xứng qua giữa thân.
    static func pair(_ x: Double, _ y: Double, _ z: Double) -> [Point] { [Point(x, y, z), Point(x, y, -z)] }
}

func lerp(_ a: Double, _ b: Double, _ k: Double) -> Double { a + (b - a) * k }
func smooth(_ x: Double) -> Double { let k = min(1, max(0, x)); return k * k * (3 - 2 * k) }
/// Phần đã đi từ `a` tới `b`, 0–1.
func part(_ t: Double, _ a: Double, _ b: Double) -> Double { min(1, max(0, (t - a) / (b - a))) }
private func fract(_ x: Double) -> Double { x - x.rounded(.down) }

/// Một người trên sân: đang đứng đâu, quay hướng nào, tư thế gì, vợt chỉ hướng nào.
struct Athlete: Sendable {
    var pose = Pose()
    var at = Point.zero
    var yaw = 0.0
    var racket: Point?
}

/// Mọi thứ cử động trên sân ở một thời điểm.
struct Act: Sendable {
    var lead = Athlete()
    var mate: Athlete?
    var ball: Point?
    var spin = 0.0
    /// Lưới rung sau khi bóng vào, 0–1.
    var net = 0.0
    /// Chỗ bốc bụi hoặc bắn nước.
    var puff: Point?
    /// Quãng đường đã đi, để cảnh vật trôi khớp với bàn chân.
    var travel = 0.0
    /// Góc bàn đạp, góc dây nhảy, hoặc độ lắc của bao cát.
    var turn = 0.0, mateTurn = 0.0
    /// Tạ đòn trong hệ tọa độ của trạm tạ.
    var bar: Point?
}

/// Sân ứng với môn tập.
enum Arena: Equatable, Sendable {
    case court, goal, rally(hasRacket: Bool), road(isWalk: Bool), bike, pool, gym, circuit, rope, mat, bag

    init(_ kind: WorkoutKind) {
        self = switch kind {
        case .basketball: .court
        case .running: .road(isWalk: false)
        case .walking: .road(isWalk: true)
        case .cycling: .bike
        case .swimming: .pool
        case .strength: .gym
        case .sport("Bóng đá"): .goal
        case .sport("Bóng chuyền"): .rally(hasRacket: false)
        case .sport("Golf"), .sport("Bóng chày"): .circuit
        case .sport: .rally(hasRacket: true)
        case .other("Leo núi"): .road(isWalk: true)
        case .other("Nhảy dây"): .rope
        case .other("Boxing"), .other("Võ thuật"): .bag
        case .other("Yoga"), .other("Pilates"), .other("Giãn cơ"): .mat
        case .other: .circuit
        }
    }

    /// `t` tính bằng giây và chạy nhanh hơn khi nhịp tim cao; `effort` 0–1.
    func act(_ t: Double, effort: Double) -> Act {
        switch self {
        case .court: Moves.court(t)
        case .goal: Moves.goal(t)
        case .rally(let hasRacket): Moves.rally(t, hasRacket: hasRacket)
        case .road(let isWalk): Moves.road(t, isWalk: isWalk, effort: effort)
        case .bike: Moves.bike(t, effort: effort)
        case .pool: Moves.pool(t)
        case .gym: Moves.gym(t)
        case .circuit: Moves.pairUp(t, Moves.circuit)
        case .rope: Moves.rope(t)
        case .mat: Moves.pairUp(t, Moves.mat)
        case .bag: Moves.bag(t)
        }
    }
}

enum Moves {
    // MARK: Mảnh ghép chung

    /// Chuỗi tư thế, mỗi cái kèm số giây để chuyển sang cái kế tiếp; hết thì quay lại đầu.
    static func keys(_ list: [(seconds: Double, pose: Pose)], _ t: Double) -> Pose {
        var left = t.truncatingRemainder(dividingBy: list.reduce(0) { $0 + $1.seconds })
        for (i, key) in list.enumerated() {
            if left < key.seconds { return .mix(key.pose, list[(i + 1) % list.count].pose, smooth(left / key.seconds)) }
            left -= key.seconds
        }
        return list[0].pose
    }

    struct Gait { let length, stance, lift, bounce, lean, knee: Double }
    static let run = Gait(length: 0.92, stance: 0.36, lift: 0.5, bounce: 0.09, lean: 0.22, knee: 0.94)
    static let jog = Gait(length: 0.6, stance: 0.45, lift: 0.26, bounce: 0.05, lean: 0.12, knee: 0.93)
    static let walk = Gait(length: 0.72, stance: 0.6, lift: 0.14, bounce: 0.03, lean: 0.05, knee: 0.97)

    /// Quãng đường của một chu kỳ hai bước, để bàn chân bám đất chứ không trượt.
    static func reach(_ g: Gait) -> Double { g.length / g.stance }

    /// Bước chạy hoặc đi. `p` đếm chu kỳ, âm là lùi.
    static func gait(_ g: Gait, _ p: Double) -> Pose {
        var pose = Pose()
        for i in 0..<2 {
            let q = fract(p + 0.5 * Double(i)), z = i == 0 ? 0.13 : -0.13
            if q < g.stance {
                pose.feet[i] = Point(g.length * (0.5 - q / g.stance), 0, z)
            } else {
                let k = (q - g.stance) / (1 - g.stance)
                // Gót đá lên phía sau rồi gối đưa ra trước.
                pose.feet[i] = Point(g.length * (smooth(k) - 0.5), g.lift * sin(.pi * pow(k, 0.75)), z)
            }
            let swing = sin(2 * .pi * (p + 0.5 * Double(i)) - 0.6), wide = g.lift > 0.2 ? 1.0 : 0.6
            pose.hands[i] = Point(0.12 - 0.4 * wide * swing, 1.2 - 0.16 * swing * wide - (g.lift > 0.2 ? 0 : 0.22), i == 0 ? 0.36 : -0.36)
        }
        pose.hips.y = g.knee + g.bounce * cos(4 * .pi * (p - g.stance / 2) + .pi)
        pose.lean = g.lean
        pose.twist = 0.18 * sin(2 * .pi * p - 0.6) * (g.lift > 0.2 ? 1 : 0.5)
        return pose
    }

    /// Đường bay cong từ `a` tới `b`, vồng thêm `arc` ở giữa.
    static func fly(_ a: Point, _ b: Point, _ k: Double, arc: Double) -> Point {
        simd_mix(a, b, Point(repeating: k)) + Point(0, arc * 4 * k * (1 - k), 0)
    }
    /// Đổi một điểm từ hệ của người sang hệ của sân.
    static func world(_ p: Point, _ f: Athlete) -> Point {
        f.at + Point(p.x * cos(f.yaw) + p.z * sin(f.yaw), p.y, -p.x * sin(f.yaw) + p.z * cos(f.yaw))
    }
    static func pairUp(_ t: Double, _ move: (Double) -> Pose) -> Act {
        Act(lead: Athlete(pose: move(t), at: [-1.15, 0, 0.5], yaw: -0.75), mate: Athlete(pose: move(t + 0.35), at: [1.45, 0, -0.75], yaw: -0.95))
    }

    // MARK: Bóng rổ

    static let rim = Point(2.3, 3.35, 0)
    private static let crouch = Pose().with {
        $0.hips = [-0.12, 0.76, 0]; $0.lean = 0.42; $0.feet = [[0.06, 0, 0.36], [0.1, 0, -0.36]]; $0.look = 0.05
    }

    /// Dẫn bóng, qua người, rồi lần lượt ném xa, lên rổ và úp rổ; xong thì lùi về nhận bóng.
    static func court(_ time: Double) -> Act {
        let cycle = Int(time / 9), t = time - Double(cycle) * 9, shot = cycle % 3
        let home = -2.3, spot = [-0.5, 0.75, 0.75][shot]
        var act = Act()
        act.lead.at = [home, 0, 0.35]
        let radius = 0.24, high = 0.98

        // Bóng nảy theo rơi tự do; bàn tay chỉ chạm bóng ở nửa trên.
        func dribble(_ beat: Double, _ from: Double, _ to: Double) -> (ball: Point, hand: Double) {
            let k = fract(beat), v = k < 0.5 ? 2 * k : 2 * (1 - k)
            let y = radius + (high - radius) * (1 - v * v)
            return ([0.42, y, lerp(from, to, smooth(k))], max(0.74, y + 0.16))
        }

        if t < 2.7 {
            // Đổi tay qua lại trước mặt.
            let beat = t * 2.2, sides = [0.42, 0.42, -0.42, 0.42, -0.42, 0.42, 0.42], n = min(5, Int(beat))
            let d = dribble(beat, sides[n], sides[n + 1]), hand = d.ball.z >= 0 ? 0 : 1
            act.lead.pose = crouch.with {
                $0.hands = [[0.3, 0.9, 0.5], [0.45, 1.0, -0.5]]
                $0.hands[hand] = [d.ball.x - 0.04, d.hand, d.ball.z * 0.96]
                $0.twist = d.ball.z * -0.35
                $0.hips.z = d.ball.z * 0.12
                $0.hips.y += 0.03 * cos(2 * .pi * beat)
            }
            act.ball = world(d.ball, act.lead)
        } else if t < 4 {
            let k = part(t, 2.7, 4), x = lerp(home, spot, k * k * (2 - k))
            act.lead.at.x = x
            act.lead.at.z = 0.35 + 0.35 * sin(.pi * k)
            let d = dribble(t * 2.2, 0.42, 0.42)
            act.lead.pose = .mix(crouch, gait(run, (x - home) / reach(run)), smooth(k * 5)).with {
                $0.hands[0] = [0.4, d.hand, 0.44]
                $0.lean = 0.42
            }
            act.ball = world(d.ball, act.lead)
        } else {
            act.lead.at = [spot, 0, 0.35 * (1 - part(t, 4, 4.6))]
            finish(&act, t, shot, spot)
            // Vớt quả bóng đang nảy lên hai tay.
            if t < 4.2, let held = act.ball { act.ball = simd_mix(Point(spot + 0.42, 0.86, 0.77), held, Point(repeating: smooth(part(t, 4, 4.2)))) }
            if t > 5.6 {
                // Lùi về, mắt vẫn nhìn rổ, rồi đưa tay đón bóng.
                let k = part(t, 5.6, 8.1), x = lerp(act.lead.at.x, home, smooth(k))
                let back = gait(jog, (x - spot) / reach(jog)), ready = crouch.with { $0.hands = [[0.55, 1.15, 0.2], [0.55, 1.15, -0.2]] }
                act.lead.pose = .mix(.mix(act.lead.pose, back, smooth((t - 5.6) * 4)), ready, part(t, 7.7, 8.3))
                act.lead.at = [x, act.lead.at.y, 0.35 * k]
            }
        }

        // Người kèm: trượt ngang theo bóng, bị vượt qua, bật lên cản cú ném.
        let slide = sin(t * 3.1) * 0.22, passed = smooth(part(t, 2.9, 3.7)) * (1 - smooth(part(t, 6, 8)))
        var guardian = Athlete(pose: crouch.with {
            $0.hands = [[0.42, 1.45, 0.62], [0.42, 1.25, -0.66]]
            $0.feet[0].x += 0.1 * sin(t * 6.2); $0.feet[1].x -= 0.1 * sin(t * 6.2)
            $0.feet[0].y = max(0, 0.1 * sin(t * 6.2)); $0.feet[1].y = max(0, -0.1 * sin(t * 6.2))
        }, at: [lerp(-0.6, shot == 0 ? 0.55 : 0.2, passed), 0, lerp(0.2 + slide, shot == 0 ? 0.1 : -1.0, passed)], yaw: .pi)
        let leap = sin(.pi * part(t, 4.45, 5.15))
        guardian.at.y = 0.55 * leap
        guardian.pose = .mix(guardian.pose, Pose().with {
            $0.hips.y = 0.98; $0.hands = [[0.35, 2.6, 0.16], [0.2, 2.35, -0.3]]; $0.feet = [[-0.15, 0.1, 0.16], [0.05, 0, -0.16]]; $0.look = 0.5
        }, smooth(leap * 1.6))
        act.mate = guardian
        act.spin = time * 7
        return act
    }

    /// Từ lúc gom bóng tới lúc bóng lăn về.
    private static func finish(_ act: inout Act, _ t: Double, _ shot: Int, _ spot: Double) {
        let gather = crouch.with { $0.hands = [[0.42, 0.95, 0.16], [0.42, 0.95, -0.16]]; $0.hips.y = 0.66 }
        let home = -2.3
        let dropped: Double  // lúc bóng rời vành xuống đất
        if shot == 0 {
            // Ném xa: nhún, bật, thả bóng ở đỉnh, giữ cổ tay.
            let air = part(t, 4.3, 5.1), release = Pose().with {
                $0.hips.y = 1.0; $0.hands = [[0.38, 2.5, 0.08], [0.24, 2.3, -0.2]]; $0.feet = [[-0.12, 0.05, 0.14], [-0.05, 0, -0.14]]
                $0.elbow = [0.6, -0.6, 0.5]; $0.look = 0.4; $0.lean = -0.04
            }
            act.lead.at.y = 0.6 * sin(.pi * air)
            act.lead.pose = t < 4.3 ? .mix(crouch, gather, smooth(part(t, 4, 4.25))) : .mix(gather, release, smooth(part(t, 4.3, 4.6)))
            if t > 5.1 { act.lead.pose = .mix(release, Pose(), smooth(part(t, 5.2, 5.6))) }
            let hold = world([0.5, 2.62, 0], Athlete(at: [spot, 0.56, 0]))
            dropped = 5.7
            if t < 4.62 {
                let hands = act.lead.pose.hands
                act.ball = act.lead.at + (hands[0] + hands[1]) / 2 + Point(0.12, 0.1, 0)
            } else if t < dropped {
                act.ball = fly(hold, rim, part(t, 4.62, dropped), arc: 1.25)
            }
        } else {
            let isDunk = shot == 2
            let launch = gait(run, 0.1).with { $0.hands = gather.hands }
            let reachUp = Pose().with {
                $0.hips = [0, 1.0, 0]; $0.look = 0.55; $0.lean = isDunk ? -0.12 : 0.1
                $0.hands = isDunk ? [[0.42, 2.45, 0.2], [0.42, 2.45, -0.2]] : [[0.5, 2.45, 0.05], [0.35, 1.5, -0.4]]
                $0.feet = [[0.3, 0.5, 0.14], [-0.4, 0.15, -0.14]]; $0.elbow = [0.4, -0.5, 0.8]
            }
            let score = isDunk ? 4.62 : 4.85
            act.lead.at.x = lerp(spot, isDunk ? 1.72 : 1.6, smooth(part(t, 4, 4.7)))
            act.lead.pose = .mix(launch, reachUp, smooth(part(t, 4, 4.45)))
            if isDunk {
                // Úp bằng hai tay, đu trên vành một nhịp rồi thả người.
                let rise = sin(.pi / 2 * part(t, 4.05, 4.5)), fall = part(t, 5.35, 5.6)
                act.lead.at.y = 1.12 * rise * (1 - fall * fall)
                if t > 4.6 {
                    let swing = sin((t - 4.6) * 5) * exp(-(t - 4.6))
                    let hang = reachUp.with {
                        $0.hands = [[0.5, 2.3, 0.3], [0.5, 2.3, -0.3]]; $0.feet = [[0.1 + 0.5 * swing, 0.12, 0.14], [0.02 + 0.5 * swing, 0.02, -0.14]]
                        $0.hips.x = 0.12 * swing; $0.lean = 0.15 - 0.2 * swing
                    }
                    act.lead.pose = .mix(.mix(reachUp, hang, smooth(part(t, 4.6, 4.75))), Pose(), smooth(fall))
                    act.net = max(act.net, 0.6 * exp(-(t - 4.6) * 2))
                }
            } else {
                act.lead.at.y = 0.72 * sin(.pi * part(t, 4.05, 5.0))
                if t > 4.85 { act.lead.pose = .mix(reachUp, Pose(), smooth(part(t, 4.9, 5.3))) }
            }
            dropped = score
            if t < (isDunk ? score : 4.5) {
                let hands = act.lead.pose.hands
                act.ball = act.lead.at + (isDunk ? (hands[0] + hands[1]) / 2 : simd_mix((hands[0] + hands[1]) / 2, hands[0], Point(repeating: part(t, 4.15, 4.35)))) + Point(0.1, 0.18, 0)
            } else if t < dropped {
                // Đập bảng nhẹ rồi vào rổ.
                let from = Point(1.95, 3.2, 0), glass = Point(2.62, 3.85, 0), k = part(t, 4.5, dropped)
                act.ball = k < 0.6 ? fly(from, glass, k / 0.6, arc: 0.1) : fly(glass, rim, (k - 0.6) / 0.4, arc: 0)
            }
        }
        if t >= dropped {
            act.net = max(act.net, exp(-(t - dropped) * 4))
            // Rơi qua lưới, rồi ba lần nảy thấp dần về phía người ném.
            let down = part(t, dropped, dropped + 0.55), floor = 0.24
            if down < 1 {
                act.ball = [rim.x, rim.y - (rim.y - floor) * down * down, 0]
                if down > 0.94 { act.puff = [rim.x, 0.05, 0] }
            } else {
                let stops = [rim.x, 0.5, -0.9, home + 0.45], ends = [0, 0.42, 0.72, 1.0], k = part(t, dropped + 0.55, 8.4)
                let n = k < ends[1] ? 0 : k < ends[2] ? 1 : 2, q = part(k, ends[n], ends[n + 1]), last = n == 2
                act.ball = fly([stops[n], floor, 0.12 * Double(n)], [stops[n + 1], last ? 1.05 : floor, 0.12 * Double(n + 1)], q, arc: [1.5, 0.9, 0.35][n])
            }
            if t > 8.4 { act.ball = simd_mix([home + 0.45, 1.05, 0.36], [home + 0.42, 0.98, 0.77], Point(repeating: part(t, 8.4, 9))) }
        }
    }

    // MARK: Bóng đá

    static func goal(_ time: Double) -> Act {
        let cycle = Int(time / 8), t = time - Double(cycle) * 8, scores = cycle % 3 != 2, corner = cycle % 2 == 0 ? 0.95 : -0.95
        let floor = 0.22, mark = Point(-0.6, floor, 0)
        var act = Act()
        act.lead.at = [-1.6, 0, 0]
        let ready = Pose().with { $0.hips.y = 0.92; $0.lean = 0.12; $0.hands = [[0.1, 1.15, 0.62], [0.1, 1.15, -0.62]] }
        if t < 2.8 {
            // Tâng bóng bốn nhịp, đổi chân.
            let beat = t / 0.7, n = Int(beat), k = beat - Double(n), foot = n % 2, z = foot == 0 ? 0.16 : -0.16
            let kick = max(0, 1 - min(k, 1 - k) * 5), next = k > 0.5 ? 1 - foot : foot
            act.lead.pose = ready.with {
                $0.feet[next] = simd_mix($0.feet[next], [0.5, 0.42, next == 0 ? 0.14 : -0.14], Point(repeating: smooth(kick)))
                $0.look = -0.35; $0.hips.y -= 0.03 * kick
            }
            act.ball = world(fly([0.55, 0.72, z], [0.55, 0.72, -z], k, arc: 0.95), act.lead)
        } else if t < 4.3 {
            // Đặt bóng xuống, lùi hai bước rồi chạy đà.
            let away = smooth(part(t, 2.9, 3.5)), run = part(t, 3.55, 4.3)
            act.lead.at.x = lerp(-1.6, -2.7, away) + 1.75 * run * run
            act.lead.pose = gait(run > 0 ? Moves.run : jog, act.lead.at.x / reach(run > 0 ? Moves.run : jog))
            if run > 0.6 {
                act.lead.pose = .mix(act.lead.pose, wound, smooth(part(run, 0.6, 1)))
            }
            act.ball = t < 3.2 ? fly([-1.05, 0.72, 0], mark, part(t, 2.8, 3.2), arc: 0.1) : mark
        } else {
            act.lead.at.x = -0.95
            let through = ready.with { $0.feet[0] = [0.85, 0.62, 0.05]; $0.lean = -0.18; $0.hands = [[-0.3, 1.2, 0.6], [0.4, 1.4, -0.55]]; $0.twist = 0.4 }
            act.lead.pose = .mix(.mix(wound, through, smooth(part(t, 4.3, 4.42))), ready, smooth(part(t, 4.6, 5)))
            if t < 4.4 { act.puff = [mark.x, 0.05, 0] }
            let target = Point(scores ? 3.15 : 2.45, 1.25, corner), k = part(t, 4.36, 4.9)
            act.ball = t < 4.9 ? fly(mark, target, k, arc: 0.45)
                : scores ? { let d = part(t, 4.9, 5.4); return Point(3.15 - 0.2 * d, 1.25 - (1.25 - floor) * d * d, corner) }()
                : fly(target, [0.9, floor, corner * 1.6], part(t, 4.9, 5.6), arc: 0.8)
            if scores, t > 4.9 { act.net = exp(-(t - 4.9) * 3) }
            if t > 5, t < 7 {
                // Ghi bàn thì nhảy ăn mừng, bị cản thì ôm đầu.
                let k = smooth(part(t, 5, 5.3)) * (1 - smooth(part(t, 6.6, 7))), jump = abs(sin((t - 5) * 5))
                let mood = scores
                    ? Pose().with { $0.hands = [[0.05, 2.5, 0.35], [0.05, 2.5, -0.35]]; $0.look = 0.3; $0.elbow = [0, -0.5, 1] }
                    : Pose().with { $0.hands = [[0.12, 2.0, 0.24], [0.12, 2.0, -0.24]]; $0.elbow = [0.7, 0.1, 1]; $0.lean = 0.3; $0.look = -0.5 }
                act.lead.pose = .mix(act.lead.pose, mood, k)
                if scores { act.lead.at.y = 0.42 * jump * k }
            }
            if t > 7 {
                let k = part(t, 7, 8), rest = Point(scores ? 2.95 : 0.9, floor, scores ? corner : corner * 1.6)
                act.ball = fly(rest, [-1.05, 0.72, 0.16], k, arc: 1.3)
                act.lead.at.x = lerp(-0.95, -1.6, smooth(k))
                act.lead.pose = .mix(gait(jog, act.lead.at.x / reach(jog)), ready, smooth(k * 1.4 - 0.4))
            }
        }
        // Thủ môn: nhún chờ, rồi đổ người về góc bóng tới.
        let dive = smooth(part(t, 4.4, 4.85)) * (1 - smooth(part(t, 5.8, 6.6))), toward = scores ? corner * 0.75 : corner
        var keeper = Athlete(pose: crouch.with { $0.hands = [[0.3, 1.05, 0.7], [0.3, 1.05, -0.7]]; $0.hips.y += 0.05 * sin(t * 6) }, at: [2.45, 0, 0.35 * sin(t * 1.9) * (1 - dive)], yaw: .pi)
        // Thủ môn quay mặt ra sân nên bên phải của họ là phía −z.
        let s = toward > 0 ? -1.0 : 1.0
        keeper.pose = .mix(keeper.pose, Pose().with {
            $0.hips = [0, 0.85, s * 0.35]; $0.roll = s * 1.15; $0.lean = 0
            $0.hands = [[0.2, 1.35, s * 1.75], [0.2, 1.15, s * 1.75]]; $0.feet = [[0, 0.35, s * -0.5], [0, 0.1, s * -0.6]]
        }, dive)
        keeper.at.z += toward * 0.25 * dive
        act.mate = keeper
        act.spin = time * 6
        return act
    }
    private static let wound = Pose().with {
        $0.hips.y = 0.9; $0.lean = 0.25; $0.feet = [[-0.62, 0.42, 0.18], [0.28, 0, -0.16]]; $0.hands = [[0.4, 1.25, 0.5], [-0.35, 1.35, -0.6]]; $0.twist = -0.35; $0.look = -0.25
    }

    // MARK: Đánh qua lưới

    private struct Stroke { let seconds, arc, contact, z: Double }
    /// Một pha cầu: phông cao, bỏ nhỏ, hất lên, đập, đỡ. Mỗi cú là đường bay tới người kia.
    private static let strokes = [
        Stroke(seconds: 1.25, arc: 1.5, contact: 2.75, z: 0.55), Stroke(seconds: 1.05, arc: 0.75, contact: 2.7, z: -0.5),
        Stroke(seconds: 1.3, arc: 2.1, contact: 0.9, z: 0.35), Stroke(seconds: 0.55, arc: 0.12, contact: 2.8, z: -0.25),
        Stroke(seconds: 1.25, arc: 2.0, contact: 0.85, z: 0.6), Stroke(seconds: 1.15, arc: 1.1, contact: 2.75, z: -0.55),
    ]

    static func rally(_ time: Double, hasRacket: Bool) -> Act {
        let total = strokes.reduce(0) { $0 + $1.seconds }
        var t = time.truncatingRemainder(dividingBy: total), n = 0
        while t >= strokes[n].seconds { t -= strokes[n].seconds; n = (n + 1) % strokes.count }
        let now = strokes[n], next = strokes[(n + 1) % strokes.count], k = t / now.seconds, turn = n % 2 == 0 ? -1.0 : 1.0
        // Điểm chạm của người đánh cú này và của người sẽ đỡ.
        func contact(_ s: Stroke, _ side: Double) -> Point { [side * (s.contact > 2 ? 1.75 : 1.5), s.contact - (hasRacket ? 0 : 0.25), s.z] }
        let from = contact(now, turn), to = contact(next, -turn)
        var act = Act()
        // Cầu lông bay chậm dần: phần đầu nhanh, phần cuối rơi.
        act.ball = fly(from, to, hasRacket ? lerp(k, 1 - pow(1 - k, 1.7), 0.5) : k, arc: now.arc)
        act.spin = time * 5

        func player(_ side: Double) -> Athlete {
            let hits = side == turn, s = hits ? now : next, previous = strokes[(n + strokes.count - 1) % strokes.count]
            // 0 lúc chờ, 1 đúng lúc chạm.
            let swing = hits ? 1 - smooth(part(k, 0.12, 0.5)) : smooth(part(k, 0.35, 0.8)), over = s.contact > 2
            let z = hits ? s.z : lerp(previous.contact > 0 ? previous.z : 0, s.z, smooth(part(k, 0.05, 0.75)))
            let mirror = side < 0 ? 1.0 : -1.0
            var f = Athlete(at: [side * 2.1, 0, z - mirror * 0.3], yaw: side < 0 ? 0 : .pi)
            let ready = crouch.with { $0.hands = [[0.5, 1.25, 0.35], [0.4, 1.2, -0.4]]; $0.feet[0].y = 0.07 * max(0, sin(time * 9)); $0.feet[1].y = 0.07 * max(0, -sin(time * 9)) }
            let back = over
                ? Pose().with { $0.hands = [[-0.42, 1.95, 0.42], [0.45, 2.3, -0.3]]; $0.lean = -0.18; $0.twist = -0.6; $0.feet = [[-0.42, 0, 0.2], [0.25, 0, -0.18]]; $0.elbow = [-0.8, 0.4, 0.8]; $0.look = 0.5 }
                : crouch.with { $0.hands = [[-0.3, 0.75, 0.6], [0.4, 1.2, -0.5]]; $0.feet[1].x = 0.35 }
            let hit = over
                ? Pose().with { $0.hands = [[0.22, 2.42, 0.3], [0.1, 1.1, -0.4]]; $0.lean = 0.12; $0.twist = 0.35; $0.feet = [[0.12, 0, 0.18], [-0.35, 0.12, -0.18]]; $0.elbow = [0, -0.4, 1]; $0.look = 0.45 }
                : crouch.with { $0.hands = [[0.62, 0.85, 0.35], [-0.3, 1.2, -0.5]]; $0.feet = [[0.62, 0, 0.26], [-0.45, 0.05, -0.26]]; $0.hips = [0.12, 0.62, 0] }
            let follow = over
                ? Pose().with { $0.hands = [[0.55, 0.85, -0.2], [0, 1.1, -0.45]]; $0.lean = 0.5; $0.twist = 0.7; $0.feet = [[0.4, 0, 0.18], [-0.35, 0.1, -0.18]] }
                : hit.with { $0.hands[0] = [0.45, 1.95, -0.1]; $0.hips.y = 0.85 }
            if hits {
                f.pose = k < 0.14 ? .mix(hit, follow, smooth(k / 0.14)) : .mix(follow, ready, 1 - swing)
                f.racket = simd_normalize(simd_mix(over ? [0.35, 1, 0] : [0.8, -0.3, 0], over ? [0.6, -0.7, -0.3] : [0.2, 1, -0.2], Point(repeating: smooth(k / 0.14))))
                if k > 0.14 { f.racket = simd_normalize(simd_mix(f.racket!, [0.5, 0.9, 0], Point(repeating: 1 - swing))) }
            } else {
                f.pose = k < 0.86 ? .mix(ready, back, swing) : .mix(back, hit, smooth(part(k, 0.86, 1)))
                let wound = over ? Point(-0.6, -0.5, 0.2) : Point(-0.5, 0.5, 0.4)
                f.racket = simd_normalize(simd_mix(simd_mix([0.5, 0.9, 0], wound, Point(repeating: swing)), over ? [0.35, 1, 0] : [0.8, -0.3, 0], Point(repeating: smooth(part(k, 0.86, 1)))))
            }
            // Bật nhảy khi đập.
            if s.seconds < 0.7 { f.at.y = 0.45 * (hits ? cos(.pi / 2 * part(k, 0, 0.5)) : sin(.pi / 2 * part(k, 0.75, 1))) }
            if !hasRacket {
                f.racket = nil
                f.pose.hands[1] = f.pose.hands[0] * Point(1, 1, -1)
                f.pose.twist *= 0.2
            }
            return f
        }
        act.lead = player(-1)
        act.mate = player(1)
        return act
    }

    // MARK: Đường chạy, xe đạp, bể bơi

    static func road(_ t: Double, isWalk: Bool, effort: Double) -> Act {
        let g = isWalk ? walk : run, p = t * (isWalk ? 0.95 : 1.4)
        var act = Act(travel: p * reach(g))
        act.lead = Athlete(pose: gait(g, p).with { $0.lean += 0.1 * effort }, at: [0.45 + 0.25 * sin(t * 0.4), 0, 0.75])
        // Bạn chạy bám ngay phía sau, có lúc vượt lên.
        act.mate = Athlete(pose: gait(g, p + 0.37), at: [-0.85 + 0.9 * sin(t * 0.23), 0, -0.25])
        let strike = fract(p * 2)
        if !isWalk, strike < 0.18 { act.puff = act.lead.at + Point(0.3, 0.05, 0) }
        return act
    }

    /// Yên, ghi-đông và trục bàn đạp, theo gốc của xe.
    static let saddle = Point(-0.42, 1.32, 0), grips = Point(0.62, 1.42, 0.28), crank = Point(-0.05, 0.6, 0), crankLength = 0.2

    static func bike(_ t: Double, effort: Double) -> Act {
        func rider(_ turn: Double, _ stands: Double) -> Pose {
            let sway = stands * 0.12 * sin(turn)
            return Pose().with {
                $0.hips = saddle + Point(0.3 * stands, 0.1 + 0.05 * stands, sway * 0.5)
                $0.lean = lerp(0.76, 0.92, stands); $0.roll = -sway * 0.4; $0.look = 0.15
                $0.hands = [grips, grips * Point(1, 1, -1)]; $0.elbow = [-0.4, -0.6, 0.6]
                $0.feet = [0, 1].map { i in
                    let a = -turn + .pi * Double(i)
                    return crank + Point(cos(a) * crankLength, sin(a) * crankLength - 0.02, i == 0 ? 0.17 : -0.17)
                }
            }
        }
        let turn = t * 2 * .pi * 1.35, second = turn * 0.96 + 1.4
        // Tim lên cao thì đứng hẳn dậy đạp, xe lắc theo.
        let stands = smooth(part(effort, 0.55, 0.75)) * smooth(0.5 + 1.5 * sin(t * 0.7))
        return Act(
            lead: Athlete(pose: rider(turn, stands), at: [0.45 + 0.35 * sin(t * 0.35), 0, 0.7]),
            mate: Athlete(pose: rider(second, 0), at: [-0.75 + 0.5 * sin(t * 0.27), 0, -0.45]),
            travel: turn * 0.62, turn: turn, mateTurn: second)
    }

    static let waterLine = 0.7

    static func pool(_ t: Double) -> Act {
        func swimmer(_ t: Double, lane: Double, isBreast: Bool) -> (Athlete, Point?) {
            let half = 6.5, lap = Int(t / half), k = fract(t / half), away = lap % 2 == 0
            let x = lerp(-2.05, 2.05, k), turn = smooth(part(k, 0.93, 1)) + (away ? 0 : 1)
            var f = Athlete(at: [away ? x : -x, waterLine, lane], yaw: turn * .pi), wet: Point?
            let p = t * (isBreast ? 0.75 : 0.95)
            f.pose.hips = [-0.35, 0, 0]
            f.pose.knee = [0.1, -1, 0.3]
            if isBreast {
                // Ếch: quạt tay ra hai bên, nhô đầu thở, đạp chân, lướt.
                let q = fract(p), pull = sin(.pi * part(q, 0.05, 0.5)), kick = sin(.pi * part(q, 0.4, 0.8))
                f.pose.lean = 1.5 - 0.4 * pull; f.pose.look = 0.1 + 0.35 * pull
                f.pose.hands = Pose.pair(1.2 - 0.65 * pull, 0.02 - 0.12 * pull, 0.12 + 0.5 * pull)
                f.pose.feet = Pose.pair(-1.32 + 0.42 * kick, -0.12, 0.12 + 0.42 * kick)
                f.at.y += 0.08 * pull
                if kick > 0.8 { wet = world([-1.2, 0.1, 0], f) }
            } else {
                // Sải: hai tay quay ngược pha, thân lăn theo, chân đập nhanh.
                f.pose.lean = 1.52; f.pose.look = 0.05
                f.pose.twist = 0
                for i in 0..<2 {
                    let a = .pi - 2 * .pi * fract(p + 0.5 * Double(i))
                    f.pose.hands[i] = [0.42 + 0.8 * cos(a), 0.08 + 0.72 * sin(a) * (sin(a) > 0 ? 1 : 0.75), (i == 0 ? 0.34 : -0.34)]
                    f.pose.feet[i] = [-1.32, -0.1 + 0.16 * sin(2 * .pi * p * 3 + .pi * Double(i)), i == 0 ? 0.11 : -0.11]
                    if abs(a) < 0.35 { wet = world(f.pose.hands[i] + Point(0, 0.08, 0), f) }
                }
                f.pose.elbow = [0, 1, 0.5]
                f.pose.hips.y = 0.02 * sin(2 * .pi * p)
            }
            return (f, wet)
        }
        let (lead, wet) = swimmer(t, lane: 0.8, isBreast: Int(t / 26) % 2 == 1), (mate, _) = swimmer(t * 0.88 + 3.2, lane: -0.85, isBreast: true)
        return Act(lead: lead, mate: mate, puff: wet)
    }

    // MARK: Phòng tập

    /// Bốn trạm: xà đơn, chống đẩy, xà kép, tạ đòn. Dụng cụ dựng theo đúng hệ tọa độ của trạm.
    static let stations: [(at: Point, yaw: Double)] = [([-1.5, 0, -1.35], -1.0), ([-1.05, 0, 1.35], -0.25), ([1.75, 0, -0.95], -0.75), ([1.25, 0, 1.35], -1.25)]
    static let highBar = 2.95, dipBar = 1.35, barRest = Point(0.3, 0.34, 0)

    private static let pullUp: [(Double, Pose)] = {
        let hang = Pose().with { $0.hips = [-0.05, 1.42, 0]; $0.lean = 0.02; $0.hands = Pose.pair(0, highBar, 0.46); $0.feet = Pose.pair(-0.4, 0.62, 0.1); $0.elbow = [0.3, -1, 1]; $0.look = 0.3 }
        let top = hang.with { $0.hips = [-0.2, 2.0, 0]; $0.lean = 0.12; $0.feet = Pose.pair(-0.6, 1.25, 0.1); $0.look = 0.1 }
        return [(0.7, hang), (0.25, top), (0.85, top), (0.2, hang)]
    }()
    private static let pushUp: [(Double, Pose)] = {
        let high = Pose().with { $0.hips = [-0.12, 0.52, 0]; $0.lean = 1.2; $0.hands = Pose.pair(0.62, 0.05, 0.42); $0.feet = Pose.pair(-1.02, 0.05, 0.12); $0.elbow = [-0.8, 0.6, 1]; $0.look = -0.25 }
        let low = high.with { $0.hips = [-0.1, 0.27, 0]; $0.lean = 1.5 }
        return [(0.65, high), (0.12, low), (0.5, low), (0.12, high)]
    }()
    private static let dip: [(Double, Pose)] = {
        let high = Pose().with { $0.hips = [0, 1.42, 0]; $0.hands = Pose.pair(0.05, dipBar + 0.06, 0.42); $0.feet = Pose.pair(-0.42, 0.72, 0.1); $0.elbow = [-1, 0.2, 0.25]; $0.lean = 0.12 }
        let low = high.with { $0.hips = [-0.12, 1.02, 0]; $0.lean = 0.42; $0.feet = Pose.pair(-0.55, 0.42, 0.1) }
        return [(0.75, high), (0.15, low), (0.65, low), (0.2, high)]
    }()
    /// Kéo tạ khỏi sàn, lật lên vai, đẩy qua đầu, rồi hạ xuống.
    private static let press: [(Double, Pose)] = {
        let floor = Pose().with { $0.hips = [-0.34, 0.6, 0]; $0.lean = 0.95; $0.hands = Pose.pair(barRest.x, barRest.y, 0.42); $0.feet = Pose.pair(0.05, 0, 0.24); $0.look = 0.15 }
        let stand = Pose().with { $0.hips = [-0.04, 0.97, 0]; $0.hands = Pose.pair(0.22, 0.94, 0.42); $0.feet = floor.feet }
        let rack = stand.with { $0.hips = [-0.12, 0.76, 0]; $0.hands = Pose.pair(0.26, 1.5, 0.42); $0.elbow = [1, -0.2, 0.3] }
        let over = stand.with { $0.hands = Pose.pair(0.04, 2.56, 0.44); $0.elbow = [0.4, -0.4, 1]; $0.look = 0.15 }
        return [(0.7, floor), (0.4, stand), (0.35, rack), (0.5, rack.with { $0.hips.y = 0.9; $0.hands = Pose.pair(0.26, 1.64, 0.42) }), (0.7, over), (0.5, over), (0.6, rack), (0.7, stand), (0.25, floor)]
    }()

    static func gym(_ t: Double) -> Act {
        let work = 7.2, move = 1.6, slot = work + move
        func one(_ time: Double) -> (Athlete, station: Int, isWorking: Bool) {
            let n = Int(time / slot), i = n % 4, local = time - Double(n) * slot, next = (i + 1) % 4
            let list = [pullUp, pushUp, dip, press][i]
            // Dừng đúng cuối một lần lặp, để tay rời dụng cụ khi đang ở tư thế bắt đầu.
            let rep = list.reduce(0) { $0 + $1.0 }, reps = (work / rep).rounded(.down), active = min(local / work * reps * rep, reps * rep - 0.001)
            let pose = keys(list, active), here = stations[i], there = stations[next]
            guard local > work else { return (Athlete(pose: .mix(gait(walk, 0), pose, smooth(local * 3)), at: here.at, yaw: here.yaw), i, true) }
            let k = (local - work) / move, path = there.at - here.at, distance = simd_length(path), go = smooth(part(k, 0.12, 0.88))
            var heading = atan2(-path.z, path.x)
            // Xoay theo đường ngắn.
            while heading - here.yaw > .pi { heading -= 2 * .pi }
            while heading - here.yaw < -.pi { heading += 2 * .pi }
            let yaw = k < 0.5 ? lerp(here.yaw, heading, smooth(k * 4)) : lerp(heading, there.yaw, smooth((k - 0.75) * 4))
            let steps = gait(walk, go * distance / reach(walk))
            return (Athlete(pose: .mix(pose, steps, smooth(k * 6)), at: here.at + path * go, yaw: yaw), i, false)
        }
        let (lead, i, works) = one(t), (mate, j, mateWorks) = one(t + slot * 2)
        var act = Act(lead: lead, mate: mate, bar: barRest)
        // Hai người không bao giờ ở cùng một trạm, nên tạ chỉ theo tay một người.
        for (f, station, isWorking) in [(lead, i, works), (mate, j, mateWorks)] where station == 3 && isWorking {
            let hands = [f.pose.arm(0).end, f.pose.arm(1).end], y = (hands[0].y + hands[1].y) / 2
            if y > barRest.y { act.bar = [(hands[0].x + hands[1].x) / 2, y, 0] }
        }
        return act
    }

    // MARK: Tại chỗ

    /// Bật tay chân, chạy nâng gối, burpee, bật đổi chân.
    static func circuit(_ time: Double) -> Pose {
        // Đổi bài thì đứng thẳng lại một nhịp ngắn, để không giật.
        let t = time.truncatingRemainder(dividingBy: 17.6), edges = [0, 4, 8, 13.6, 17.6]
        let near = edges.map { abs(t - $0) }.min()!
        return .mix(Pose(), exercise(t), smooth(near / 0.3))
    }

    private static func exercise(_ t: Double) -> Pose {
        if t < 4 {
            let k = 0.5 - 0.5 * cos(2 * .pi * t / 0.8), hop = 0.14 * abs(sin(2 * .pi * t / 0.8))
            return Pose().with {
                $0.hips.y = 0.95 + hop; $0.feet = Pose.pair(0, hop, 0.14 + 0.36 * k); $0.elbow = [0.2, 0, 1]
                $0.hands = Pose.pair(0.08, 1.72 + 0.78 * sin(-.pi / 2 + .pi * k), 0.4 + 0.45 * sin(.pi * k))
            }
        }
        if t < 8 {
            let p = (t - 4) * 1.7
            return Pose().with {
                for i in 0..<2 {
                    let up = max(0, sin(2 * .pi * (p + 0.5 * Double(i))))
                    $0.feet[i] = [0.3 * up, 0.62 * up, i == 0 ? 0.15 : -0.15]
                    $0.hands[1 - i] = [0.1 + 0.4 * up, 1.1 + 0.4 * up, i == 0 ? -0.34 : 0.34]
                }
                $0.hips.y = 0.97 + 0.05 * abs(sin(2 * .pi * p)); $0.lean = -0.04
            }
        }
        if t < 13.6 {
            let squat = Pose().with { $0.hips = [-0.15, 0.42, 0]; $0.lean = 0.9; $0.hands = Pose.pair(0.45, 0.05, 0.3); $0.feet = Pose.pair(0, 0, 0.2) }
            let fly = Pose().with { $0.hips.y = 1.5; $0.hands = Pose.pair(0.05, 3.05, 0.25); $0.feet = Pose.pair(-0.05, 0.5, 0.16); $0.elbow = [0.2, 0, 1]; $0.look = 0.3 }
            return keys([(0.35, Pose()), (0.35, squat), (0.3, pushUp[0].1), (0.35, pushUp[1].1), (0.35, pushUp[0].1), (0.35, squat), (0.35, fly), (0.4, Pose())], t - 8)
        }
        let k = fract((t - 13.6) / 1), n = Int(t - 13.6) % 2, hop = sin(.pi * part(k, 0.65, 1)), a = n == 0 ? 1.0 : -1.0, s = lerp(a, -a, part(k, 0.65, 1))
        return Pose().with {
            $0.hips = [0, 0.66 + 0.5 * hop, 0]; $0.lean = 0.08
            $0.feet = [[0.48 * s, 0.4 * hop, 0.14], [-0.48 * s, 0.4 * hop, -0.14]]
            $0.hands = [[-0.3 * s, 1.2, 0.36], [0.3 * s, 1.2, -0.36]]
        }
    }

    /// Cây, chiến binh, chó úp mặt, rắn hổ mang, em bé.
    static func mat(_ t: Double) -> Pose {
        let tree = Pose().with { $0.hands = Pose.pair(0.02, 2.6, 0.04); $0.feet[0] = [0.12, 0.5, 0.02]; $0.knee = [0.35, 0, 1]; $0.elbow = [0, 0, 1]; $0.hips.z = -0.12 }
        let warrior = Pose().with { $0.hips = [0.05, 0.68, 0]; $0.feet = [[0.72, 0, 0.06], [-0.72, 0, -0.06]]; $0.twist = -1.35; $0.hands = [[1.05, 1.44, 0], [-0.98, 1.44, 0]]; $0.lean = 0; $0.elbow = [0, -0.2, 0.2] }
        let dog = Pose().with { $0.hips = [-0.05, 0.98, 0]; $0.lean = 2.15; $0.hands = Pose.pair(1.05, 0.05, 0.3); $0.feet = Pose.pair(-0.55, 0, 0.18); $0.look = -1.5; $0.elbow = [0, 0.4, 1] }
        let cobra = Pose().with { $0.hips = [0, 0.16, 0]; $0.lean = 0.85; $0.hands = Pose.pair(0.5, 0.05, 0.36); $0.feet = Pose.pair(-0.98, 0.02, 0.12); $0.look = 0.45; $0.elbow = [-1, 0.2, 0.3] }
        let child = Pose().with { $0.hips = [-0.35, 0.36, 0]; $0.lean = 1.45; $0.hands = Pose.pair(1.15, 0.06, 0.26); $0.feet = Pose.pair(-0.6, 0.04, 0.2); $0.look = -0.7; $0.knee = [1, 0.5, 0.6] }
        let breathe = { (p: Pose, up: Double) in p.with { $0.hips.y += up } }
        return keys([
            (1.2, Pose()), (2.2, tree), (1.2, breathe(tree, 0.02)), (1.4, Pose()), (2.4, warrior), (1.2, breathe(warrior, -0.05)),
            (2.2, dog), (1.4, breathe(dog, 0.03)), (2.2, cobra), (1.4, cobra), (2.4, child), (1.6, child),
        ], t)
    }

    static func rope(_ t: Double) -> Act {
        func skipper(_ t: Double, steps: Bool) -> (Pose, Double) {
            let p = t * 2, k = fract(p), air = max(0, sin(.pi * part(k, 0.25, 0.85))), foot = Int(p) % 2
            // Dây chạm sàn đúng lúc chân rời đất cao nhất.
            return (Pose().with {
                $0.hips.y = 0.94 + 0.2 * air; $0.feet = Pose.pair(-0.03, 0.2 * air, 0.11); $0.elbow = [-1, -0.2, 0.2]
                if steps { $0.feet[foot] = [-0.25, 0.38 * air + 0.05, foot == 0 ? 0.12 : -0.12] }
                let a = 2 * .pi * p
                $0.hands = Pose.pair(0.16 + 0.05 * cos(a), 0.98 + 0.05 * sin(a), 0.52)
            }, 2 * .pi * (p + 0.45))
        }
        let (a, turn) = skipper(t, steps: Int(t / 5) % 2 == 1), (b, other) = skipper(t * 0.93 + 0.4, steps: false)
        return Act(
            lead: Athlete(pose: a, at: [-1.2, 0, 0.6], yaw: -0.4), mate: Athlete(pose: b, at: [1.5, 0, -0.7], yaw: -2.6),
            puff: fract(t * 2) > 0.85 ? [-1.2, 0.05, 0.6] : nil, turn: turn, mateTurn: other)
    }

    /// Đấm thẳng trái, thẳng phải, móc trái, đá vòng. Mỗi cú chạm làm bao cát lắc rồi tắt dần.
    static func bag(_ time: Double) -> Act {
        let t = time.truncatingRemainder(dividingBy: 4.4)
        let stance = Pose().with { $0.hips = [0, 0.88, 0]; $0.lean = 0.14; $0.hands = [[0.3, 1.62, 0.2], [0.45, 1.62, -0.2]]; $0.feet = [[-0.3, 0, 0.22], [0.3, 0, -0.18]]; $0.elbow = [-0.2, -1, 0.3] }
        let jab = stance.with { $0.hands[1] = [1.02, 1.72, -0.04]; $0.twist = -0.55; $0.hips.x = 0.08 }
        let cross = stance.with { $0.hands[0] = [1.06, 1.7, 0.02]; $0.twist = 0.75; $0.hips.x = 0.14; $0.feet[0].y = 0.05 }
        let hook = stance.with { $0.hands[1] = [0.92, 1.55, 0.05]; $0.twist = -0.95; $0.elbow = [0, 0.3, 1.2]; $0.hips = [0.12, 0.82, 0.05] }
        let kick = stance.with { $0.feet[0] = [0.98, 1.12, 0.05]; $0.lean = -0.4; $0.twist = 0.5; $0.hands = [[-0.35, 1.3, 0.4], [0.35, 1.7, -0.3]]; $0.hips = [0.05, 0.97, -0.05]; $0.knee = [0.6, 0.5, 0.8] }
        let list: [(Double, Pose)] = [(0.13, stance), (0.17, jab), (0.12, stance), (0.14, cross), (0.24, cross), (0.2, stance), (0.16, hook), (0.44, hook), (0.5, stance), (0.24, kick), (0.3, kick), (1.76, stance)]
        let hits = [(0.13, 0.05), (0.42, 0.1), (0.96, 0.09), (2.1, 0.2)]
        var swing = 0.0
        for back in 0..<2 {
            for (at, force) in hits {
                let age = t + Double(back) * 4.4 - at
                if age > 0 { swing += force * sin(age * 4.2) * exp(-age * 1.1) }
            }
        }
        var act = Act(turn: swing)
        // Nhún chân qua lại khi chờ.
        let bounce = 0.035 * abs(sin(time * 6))
        act.lead = Athlete(pose: keys(list, t).with { $0.hips.y += bounce }, at: [-0.2, 0, 0.25], yaw: 0)
        if let hit = hits.first(where: { t > $0.0 && t < $0.0 + 0.08 }) { act.puff = [0.68, hit.1 > 0.15 ? 1.2 : 1.7, 0.25] }
        return act
    }
}
