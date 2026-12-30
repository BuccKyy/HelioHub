import SwiftUI

struct PlayerHeader: View {
    let report: DayReport?
    let level: Int
    let isMock: Bool
    let isToday: Bool
    let maxHR: Int
    @Environment(LiveHeartMonitor.self) private var live
    @AppStorage("playerName") private var playerName = ""
    @AppStorage("avatarRevision") private var avatarRevision = 0

    static var avatarURL: URL { URL.applicationSupportDirectory.appending(path: "avatar.jpg") }

    private var recovery: Double? { report?.scores.recovery }
    /// Nhịp gần nhất của hôm nay; ngày cũ không có "hiện tại" nên không có hào quang.
    private var pulse: Double? { isToday ? live.bpm ?? report?.heartRate.last?.bpm : nil }

    private var statusColor: Color {
        guard let recovery else { return Theme.muted }
        return recovery >= 67 ? Theme.recovery : recovery >= 34 ? Theme.amber : Theme.strain
    }

    var body: some View {
        HStack(spacing: 14) {
            Avatar(level: level, bpm: pulse, maxHR: maxHR, revision: avatarRevision)
            VStack(alignment: .leading, spacing: 3) {
                Text(playerName.isEmpty ? "HELIO" : playerName).font(.heading(.title3, weight: .bold))
                Text(isToday ? String(localized: "Hôm nay") : String(localized: "Tổng quan ngày"))
                    .foregroundStyle(Theme.muted)
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 4) {
                Label {
                    Text(PlayerStats.status(recovery: recovery)).fontWeight(.semibold)
                } icon: {
                    Rectangle().fill(statusColor).frame(width: 8, height: 8)
                }
                if isMock {
                    Text("MẪU")
                        .font(.caption2.weight(.bold).monospacedDigit())
                        .foregroundStyle(Color(hex: 0x181613))
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Color(hex: 0xFCEB78))
                        .overlay { Rectangle().strokeBorder(Color(hex: 0x181613).opacity(0.8), lineWidth: 0.8) }
                        .rotationEffect(.degrees(-1.5))
                }
            }
        }
        .font(.footnote)
        .lineLimit(1)
        .padding(.top, 8)
    }
}

/// Thả ảnh PNG vào Assets → PlayerAvatar hoặc chọn trực tiếp trong Cài đặt.
private struct Avatar: View {
    let level: Int
    let bpm: Double?
    let maxHR: Int
    let revision: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var customImage: UIImage? {
        _ = revision
        return (try? Data(contentsOf: PlayerHeader.avatarURL)).flatMap(UIImage.init(data:)) ?? UIImage(named: "PlayerAvatar")
    }

    var body: some View {
        Group {
            if let photo = customImage {
                Image(uiImage: photo).resizable().scaledToFill()
            } else {
                Image(systemName: "figure.basketball").font(.heading(.title2, weight: .semibold)).foregroundStyle(Theme.ink)
            }
        }
        .frame(width: 52, height: 52)
        .clipped()
        .doubleFrame()
        .background { aura }
        .accessibilityHidden(true)
    }

    /// Khung lan ra theo BPM gần nhất.
    @ViewBuilder private var aura: some View {
        if let bpm, !reduceMotion {
            // Làm tròn 4 nhịp để không dựng lại mỗi giây.
            let beat = max(30, (bpm / 4).rounded() * 4), color = UIColor(Motion.zoneColor(bpm, maxHR: maxHR))
            CoreLoop(key: "\(beat) \(color)") { layer, size, traits in
                let frame = CAShapeLayer(), grow = CABasicAnimation(keyPath: "transform.scale"), fade = CABasicAnimation(keyPath: "opacity"), both = CAAnimationGroup()
                frame.frame = CGRect(origin: .zero, size: size)
                frame.path = CGPath(rect: frame.bounds, transform: nil)
                frame.fillColor = nil
                frame.strokeColor = color.resolvedColor(with: traits).cgColor
                frame.lineWidth = 2
                frame.opacity = 0
                grow.toValue = 1.26
                (fade.fromValue, fade.toValue) = (0.9, 0)
                fade.timingFunction = CAMediaTimingFunction(name: .easeOut)
                both.animations = [grow, fade]
                frame.loop(both, every: 60 / beat)
                layer.addSublayer(frame)
            }
        }
    }
}
