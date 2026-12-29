import SwiftUI

struct PlayerHeader: View {
    let report: DayReport?
    let level: Int
    let isMock: Bool
    let isToday: Bool
    let maxHR: Int
    @Environment(LiveHeartMonitor.self) private var live
    @AppStorage("playerName") private var playerName = ""
    @AppStorage("playerBuild") private var playerBuild = "Basketball Build"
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
        VStack(spacing: 14) {
            HStack(spacing: 14) {
                Avatar(level: level, bpm: pulse, maxHR: maxHR, revision: avatarRevision)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(playerName.isEmpty ? "HELIO" : playerName).font(.heading(.title3, weight: .bold))
                        Text("LV \(level)").monospacedDigit()
                    }
                    Text(playerBuild.isEmpty ? "Basketball Build" : playerBuild).foregroundStyle(Theme.muted)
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
                            .font(.system(size: 11, weight: .bold).monospacedDigit())
                            .foregroundStyle(Color(hex: 0x181613))
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(Color(hex: 0xFCEB78))
                            .overlay { Rectangle().strokeBorder(Color(hex: 0x181613).opacity(0.8), lineWidth: 0.8) }
                            .rotationEffect(.degrees(-1.5))
                    }
                }
                NavigationLink { SettingsView() } label: {
                    Image(systemName: "gearshape").font(.body).foregroundStyle(Theme.ink).frame(width: 44, height: 44).contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Cài đặt")
                .padding(.trailing, -10)
            }
            .font(.footnote)
            .lineLimit(1)
            ExpBar(report: report)
        }
        .padding(.top, 8)
    }
}

/// Bốn nguồn EXP cộng lần lượt; dòng chữ bên dưới gọi tên nguồn đang cộng.
private struct ExpBar: View {
    let report: DayReport?
    @State private var parts: [Int] = [0, 0, 0, 0]
    @State private var adding: Int?
    @State private var showsBreakdown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let sources: [(source: PlayerStats.Source, label: String, color: Color)] = [
        (.recovery, Beast.phoenix.stat, Theme.recovery), (.sleep, Beast.turtle.stat, Theme.sleep),
        (.strain, "Vận động", Theme.strain), (.workout, String(localized: "Buổi tập"), Theme.amber),
    ]
    private var target: [Int] { Self.sources.map { s in report.map { PlayerStats.exp(from: s.source, in: $0) } ?? 0 } }
    private var total: Int { parts.reduce(0, +) }

    var body: some View {
        VStack(spacing: 5) {
            GeometryReader { geo in
                Rectangle().fill(Theme.track)
                HStack(spacing: 1) {
                    ForEach(Self.sources.indices, id: \.self) { i in
                        if parts[i] > 0 {
                            Rectangle().fill(Self.sources[i].color)
                                .frame(width: max(2, geo.size.width * Double(parts[i]) / Double(PlayerStats.dailyGoal) - 1))
                                .brightness(adding == i ? 0.2 : 0)
                        }
                    }
                }
            }
            .frame(height: 8)
            HStack {
                if let adding {
                    Text("+\(target[adding]) \(Self.sources[adding].label)")
                        .fontWeight(.bold).foregroundStyle(Self.sources[adding].color)
                        .id(adding)
                        .transition(.push(from: .bottom).combined(with: .opacity))
                } else {
                    Text("EXP trong ngày").foregroundStyle(Theme.muted).transition(.opacity)
                }
                Spacer()
                HStack(spacing: 0) {
                    RollingNumber(value: Double(total))
                    Text(" / \(PlayerStats.dailyGoal)")
                }
                .monospacedDigit()
            }
            .font(.caption)
            .clipped()
            if showsBreakdown {
                HStack(spacing: 10) {
                    ForEach(Self.sources.indices, id: \.self) { i in
                        HStack(spacing: 4) {
                            Rectangle().fill(Self.sources[i].color).frame(width: 6, height: 6)
                            Text("\(Self.sources[i].label) +\(target[i])")
                        }
                    }
                }
                .font(.caption2.monospacedDigit()).foregroundStyle(Theme.muted)
                .lineLimit(1).minimumScaleFactor(0.75)
                .frame(maxWidth: .infinity, alignment: .leading)
                .transition(.opacity)
            }
        }
        .contentShape(.rect)
        .onTapGesture { withAnimation(.easeOut(duration: 0.2)) { showsBreakdown.toggle() } }
        .task(id: StageKey(visible: true, day: report?.day ?? .distantPast, values: target.map(Double.init))) { await play() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("EXP trong ngày \(target.reduce(0, +)) trên \(PlayerStats.dailyGoal)")
        .accessibilityHint("Chạm để xem chi tiết từng nguồn EXP")
        .accessibilityAddTraits(.isButton)
    }

    private func play() async {
        let target = target
        guard !reduceMotion else { parts = target; return }
        withAnimation(.easeIn(duration: 0.2)) { (parts, adding) = ([0, 0, 0, 0], nil) }
        do {
            try await Task.sleep(for: .seconds(0.3))
            for i in target.indices where target[i] > 0 {
                withAnimation(.spring(duration: 0.55, bounce: 0.2)) { (parts[i], adding) = (target[i], i) }
                try await Task.sleep(for: .seconds(0.65))
            }
            withAnimation(Motion.settle) { adding = nil }
        } catch {}  // đổi ngày giữa chừng: lần chạy mới sẽ đặt lại từ đầu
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
        .accessibilityElement()
        .accessibilityLabel("Cấp độ \(level)")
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
