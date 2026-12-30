import Foundation

/// Một câu cho hôm nay và một việc nhỏ, do linh thú gần nhất với lý do ấy nói. Luật cố định, không dùng AI.
struct MorningNote: Equatable, Sendable {
    enum Reason: String, Sendable {
        case tired, shortSleep, fastHeart, ready, steady

        var beast: Beast {
            switch self {
            case .tired, .fastHeart: .phoenix
            case .shortSleep: .turtle
            case .ready: .dragon
            case .steady: .qilin
            }
        }
        /// Ngày cần nghỉ thì linh thú cũng nghỉ cùng.
        var isRest: Bool { self == .tired || self == .shortSleep || self == .fastHeart }
        /// Câu để khoe với bạn bè: không số đo, không nói lý do sức khỏe.
        var mood: String {
            switch self {
            case .tired: String(localized: "Hôm nay mình sống chậm.")
            case .shortSleep: String(localized: "Hôm nay mình cứ từ từ.")
            case .fastHeart: String(localized: "Hôm nay mình thở thật sâu.")
            case .ready: String(localized: "Hôm nay mình sẵn sàng.")
            case .steady: String(localized: "Hôm nay mình đi đều bước.")
            }
        }
        var task: String {
            switch self {
            case .tired: String(localized: "Giãn cơ nhẹ 5 phút")
            case .shortSleep: String(localized: "Đi bộ nhẹ 10 phút")
            case .fastHeart: String(localized: "Thở chậm 2 phút")
            case .ready: String(localized: "Vận động 30 phút theo cách bạn thích")
            case .steady: String(localized: "Đi bộ 20 phút")
            }
        }
    }

    let reason: Reason
    /// Lý do kèm số đo. Ảnh chia sẻ mặc định dùng `Reason.mood` để không lộ số.
    let why: String

    /// Hồi phục dùng đúng ba vùng 34 và 67 của app. Lệch 30 phút ngủ là lựa chọn của app, 3 nhịp là mốc sẵn có ở tab Tim.
    /// `usualSleep` là trung bình các đêm trước, nil khi chưa đủ đêm để so. Thiếu cả hai số thì không nói gì.
    init?(recovery: Double?, asleep: Double?, usualSleep: Double?, resting: Double?, restingBase: Double?) {
        guard recovery != nil || asleep != nil else { return nil }
        let score = recovery.map { Int($0.rounded()) }
        let missing = asleep.flatMap { a in usualSleep.map { Int(($0 - a).rounded()) } } ?? 0
        let faster = resting.flatMap { r in restingBase.map { Int(r.rounded()) - Int($0.rounded()) } } ?? 0
        if let recovery, let score, recovery < 34 {
            (reason, why) = (.tired, String(localized: "Hồi phục đang thấp, \(score)/100. Hôm nay cứ nhẹ nhàng thôi."))
        } else if let recovery, let score, recovery >= 67 {
            (reason, why) = (.ready, String(localized: "Hồi phục tốt, \(score)/100. Cơ thể sẵn sàng cho hôm nay."))
        } else if missing >= 30 {
            let gap = String(format: "%d:%02d", missing / 60, missing % 60)
            (reason, why) = (.shortSleep, String(localized: "Đêm qua bạn ngủ ít hơn thường lệ \(gap) giờ. Hôm nay vừa sức thôi."))
        } else if faster >= 3 {
            (reason, why) = (.fastHeart, String(localized: "Nhịp tim nghỉ cao hơn mức nền \(faster) nhịp. Hôm nay vừa sức thôi."))
        } else if let score {
            (reason, why) = (.steady, String(localized: "Hồi phục ở mức vừa, \(score)/100. Hôm nay vận động vừa phải là đẹp."))
        } else {
            let total = Int((asleep ?? 0).rounded()), slept = String(format: "%d:%02d", total / 60, total % 60)
            (reason, why) = (.steady, String(localized: "Đêm qua bạn ngủ \(slept) giờ. Bắt đầu ngày mới nhẹ nhàng nhé."))
        }
    }
}
