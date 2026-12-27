import SwiftUI

/// Hít thở khung vuông 4–4–4–4: vẽ viền chạy 4 cạnh kèm rung nhẹ mỗi góc và nhịp tim trực tiếp từ vòng (nếu bật 0x180D).
struct BoxBreathingView: View {
    @Environment(LiveHeartMonitor.self) private var live
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var isRunning = false
    @State private var startedAt: Date?
    @State private var startBPM: Double?
    @State private var lastPhase = -1

    private static let phaseSeconds = 4.0
    private static let phases = [String(localized: "Hít vào"), String(localized: "Giữ hơi"), String(localized: "Thở ra"), String(localized: "Giữ hơi")]

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !isRunning)) { timeline in
            let elapsed = isRunning ? max(0, timeline.date.timeIntervalSince(startedAt ?? timeline.date)) : 0
            let cycle = Int(elapsed / (Self.phaseSeconds * 4))
            let inCycle = elapsed.truncatingRemainder(dividingBy: Self.phaseSeconds * 4)
            let phaseIndex = Int(inCycle / Self.phaseSeconds) % 4
            let phaseFrac = (inCycle - Double(phaseIndex) * Self.phaseSeconds) / Self.phaseSeconds
            let remain = max(1, Int(ceil(Self.phaseSeconds - (inCycle - Double(phaseIndex) * Self.phaseSeconds))))

            VStack(spacing: 24) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Thở khung vuông").font(.title3.bold())
                        Text("4 giây mỗi cạnh · giảm nhịp giao cảm").font(.caption).foregroundStyle(Theme.muted)
                    }
                    Spacer()
                    Button { dismiss() } label: { Image(systemName: "xmark").boxed() }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Đóng")
                }

                Spacer(minLength: 8)

                ZStack {
                    DotMatrixBreathingField(
                        phase: phaseIndex,
                        progress: reduceMotion ? 0.5 : phaseFrac,
                        isRunning: isRunning,
                        reduceMotion: reduceMotion
                    )
                    Rectangle().strokeBorder(Theme.line, lineWidth: 1)
                    Rectangle().inset(by: 5).strokeBorder(Theme.line, lineWidth: 1)
                    if isRunning {
                        BoxProgressCanvas(phase: phaseIndex, progress: reduceMotion ? 1 : phaseFrac)
                    }
                    VStack(spacing: 10) {
                        GlyphScrambleText(isRunning ? Self.phases[phaseIndex] : String(localized: "Sẵn sàng"))
                            .font(.system(.title2, design: .serif, weight: .bold))
                        Text(isRunning ? "\(remain)" : "4–4–4–4")
                            .font(.system(size: 52, weight: .semibold, design: .monospaced)).monospacedDigit()
                        if let bpm = live.bpm {
                            liveReadout(bpm)
                        } else {
                            Text("Bật Heart Rate Broadcast trong Zepp để xem nhịp tim trực tiếp")
                                .font(.caption2).foregroundStyle(Theme.muted).multilineTextAlignment(.center)
                                .padding(.horizontal, 24)
                        }
                    }
                    .padding(.vertical, 12).padding(.horizontal, 16)
                    .background(Theme.paper.opacity(0.84))
                    .overlay { Rectangle().strokeBorder(Theme.line.opacity(0.7), lineWidth: 0.75) }
                }
                .frame(width: 272, height: 272)
                .onChange(of: phaseIndex) { _, next in
                    if isRunning { lastPhase = next }
                }
                .sensoryFeedback(.impact(weight: .medium), trigger: lastPhase)

                HStack(spacing: 24) {
                    VStack(spacing: 2) {
                        Text("Chu kỳ").font(.caption).foregroundStyle(Theme.muted)
                        Text("\(cycle)").font(.system(.title3, design: .monospaced, weight: .bold))
                    }
                    VStack(spacing: 2) {
                        Text("Thời gian").font(.caption).foregroundStyle(Theme.muted)
                        Text(Format.duration(elapsed / 60)).font(.system(.title3, design: .monospaced, weight: .bold))
                    }
                }
                .monospacedDigit()

                Spacer(minLength: 8)

                Button {
                    if isRunning {
                        isRunning = false
                    } else {
                        startedAt = Date()
                        startBPM = live.bpm
                        lastPhase = 0
                        isRunning = true
                    }
                } label: {
                    Text(isRunning ? "Dừng" : "Bắt đầu").frame(maxWidth: .infinity).boxed(!isRunning)
                }
                .buttonStyle(.plain)
            }
            .padding(24)
            .foregroundStyle(Theme.ink)
            .background { Theme.background }
        }
    }

    private func liveReadout(_ bpm: Double) -> some View {
        let delta = startBPM.map { Int(bpm.rounded()) - Int($0.rounded()) }
        return HStack(spacing: 6) {
            Text("\(Int(bpm.rounded())) bpm")
                .font(.system(.subheadline, design: .monospaced, weight: .bold))
                .foregroundStyle(Theme.heart)
            if let delta, isRunning {
                Text(delta == 0 ? "0" : "\(delta > 0 ? "+" : "")\(delta)")
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(delta <= 0 ? Theme.recovery : Theme.amber)
            }
        }
        .monospacedDigit()
    }
}

private struct BoxProgressCanvas: View {
    let phase: Int
    let progress: Double

    var body: some View {
        Canvas { context, size in
            let inset = 2.5
            let tl = CGPoint(x: inset, y: inset)
            let tr = CGPoint(x: size.width - inset, y: inset)
            let br = CGPoint(x: size.width - inset, y: size.height - inset)
            let bl = CGPoint(x: inset, y: size.height - inset)
            let edges = [(tl, tr), (tr, br), (br, bl), (bl, tl)]

            var path = Path()
            for i in 0...phase {
                let (a, b) = edges[i]
                let frac = i < phase ? 1.0 : max(0, min(1, progress))
                let end = CGPoint(x: a.x + (b.x - a.x) * frac, y: a.y + (b.y - a.y) * frac)
                if i == 0 { path.move(to: a) }
                path.addLine(to: end)
            }
            context.stroke(path, with: .color(Theme.ink), style: StrokeStyle(lineWidth: 3, lineCap: .square, lineJoin: .miter))

            let (a, b) = edges[phase]
            let head = CGPoint(x: a.x + (b.x - a.x) * progress, y: a.y + (b.y - a.y) * progress)
            context.fill(Path(CGRect(x: head.x - 4, y: head.y - 4, width: 8, height: 8)), with: .color(Theme.amber))
        }
        .accessibilityHidden(true)
    }
}

/// Trường chấm ma trận biến thiên theo nhịp thở 4–4–4–4 (cảm hứng nghệ thuật hình học / halftone).
private struct DotMatrixBreathingField: View {
    let phase: Int
    let progress: Double
    let isRunning: Bool
    let reduceMotion: Bool

    var body: some View {
        Canvas { ctx, size in
            let cols = 11, rows = 11
            let pad: CGFloat = 18
            let stepX = (size.width - pad * 2) / CGFloat(cols - 1)
            let stepY = (size.height - pad * 2) / CGFloat(rows - 1)
            let cx = CGFloat(cols - 1) / 2.0
            let cy = CGFloat(rows - 1) / 2.0
            let maxDist = hypot(cx, cy)

            let breath: Double = {
                guard isRunning, !reduceMotion else { return 0.35 }
                switch phase {
                case 0: return progress                       // Hít vào: lan tỏa ra ngoài
                case 1: return 1.0 - 0.08 * sin(progress * .pi * 2) // Giữ hơi trên
                case 2: return 1.0 - progress                 // Thở ra: thu gọn vào tâm
                default: return 0.12 + 0.05 * sin(progress * .pi)   // Giữ hơi dưới
                }
            }()

            for r in 0..<rows {
                for c in 0..<cols {
                    let dist = hypot(CGFloat(c) - cx, CGFloat(r) - cy) / maxDist
                    let wave = max(0, 1.0 - abs(Double(dist) - breath) * 2.1)
                    let radius = 1.1 + CGFloat(wave) * 3.1
                    let alpha = 0.1 + wave * 0.42
                    let x = pad + CGFloat(c) * stepX
                    let y = pad + CGFloat(r) * stepY
                    let rect = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
                    ctx.fill(Path(rect), with: .color(Theme.ink.opacity(alpha)))
                }
            }
        }
        .accessibilityHidden(true)
    }
}
