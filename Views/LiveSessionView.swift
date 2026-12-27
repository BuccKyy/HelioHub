import SwiftUI

/// Màn hình tập trực tiếp toàn màn hình (HUD TouchDesigner): nhịp tim BLE 1Hz, sóng 60 giây,
/// tích lũy 5 vùng HR và đồng hồ đo hạ nhịp tim 1 phút sau tập (HRR-1m). Chỉ chạy khi mở màn hình, không ghi Apple Health.
struct LiveSessionView: View {
    let maxHR: Int
    @Environment(LiveHeartMonitor.self) private var live
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var sessionStart = Date()
    @State private var zoneSeconds = Array(repeating: 0.0, count: Scoring.zones.count)
    @State private var belowSeconds = 0.0
    @State private var peakBPM: Double?
    @State private var lastSampleDate: Date?

    // Đo hạ nhịp 1 phút (HRR-1m) sau set / hiệp bóng rổ
    @State private var hrrStartAt: Date?
    @State private var hrrStartBPM: Double?
    @State private var hrrResult: (start: Double, end: Double)?

    private static let zoneNames = [String(localized: "Tối đa"), String(localized: "Nặng"), String(localized: "Vừa"), String(localized: "Nhẹ"), String(localized: "Rất nhẹ")]

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20, paused: reduceMotion && live.bpm == nil)) { timeline in
            let now = timeline.date
            let bpm = live.bpm
            let color = bpm.map { Motion.zoneColor($0, maxHR: maxHR) } ?? Theme.muted
            let hrrElapsed = hrrStartAt.map { max(0, now.timeIntervalSince($0)) } ?? 0
            let hrrRemain = max(0, 60.0 - hrrElapsed)

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header(bpm: bpm)
                    heroReadout(bpm: bpm, color: color)
                    waveformCard(now: now, color: color)
                    hrrCard(bpm: bpm, elapsed: hrrElapsed, remain: hrrRemain)
                    zonesCard
                }
                .padding(20)
            }
            .scrollIndicators(.hidden)
            .foregroundStyle(Theme.ink)
            .background {
                ZStack {
                    Theme.slab.ignoresSafeArea()
                    PaperGrain()
                }
            }
            .environment(\.colorScheme, .dark)
            .onChange(of: live.samples.last?.date) { _, newDate in
                guard let newDate, let current = live.bpm else { return }
                if let prev = lastSampleDate {
                    let dt = min(5.0, max(0, newDate.timeIntervalSince(prev)))
                    let pct = current / Double(maxHR)
                    if let idx = Scoring.zones.firstIndex(where: { pct >= $0.pct }) {
                        zoneSeconds[idx] += dt
                    } else {
                        belowSeconds += dt
                    }
                }
                lastSampleDate = newDate
                peakBPM = max(peakBPM ?? current, current)
                if let startAt = hrrStartAt, let startBPM = hrrStartBPM, newDate.timeIntervalSince(startAt) >= 60 {
                    hrrResult = (startBPM, current)
                    hrrStartAt = nil
                }
            }
        }
        .onAppear {
            if !live.isEnabled { live.setEnabled(true) }
            sessionStart = Date()
            lastSampleDate = live.samples.last?.date
            peakBPM = live.bpm
        }
    }

    private func header(bpm: Double?) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                GlyphScrambleText(bpm != nil ? "LIVE HUD // BLE 1HZ" : "LIVE HUD // WAITING")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(bpm != nil ? Theme.recovery : Theme.amber)
                Text("Tập trực tiếp · Bicep Telemetry").font(.system(.title3, design: .serif, weight: .bold))
            }
            Spacer()
            Button { dismiss() } label: { Image(systemName: "xmark").boxed() }
                .buttonStyle(.plain)
                .accessibilityLabel("Đóng")
        }
    }

    private func heroReadout(bpm: Double?, color: Color) -> some View {
        let pct = bpm.map { Int(($0 / Double(maxHR) * 100).rounded()) }
        let hz = bpm.map { String(format: "%.2f Hz", $0 / 60.0) }
        let zone = bpm.flatMap { b in Scoring.zones.firstIndex(where: { b / Double(maxHR) >= $0.pct }).map { String(localized: "Vùng \(5 - $0)") } } ?? String(localized: "Dưới V1")
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(bpm.map { "\(Int($0.rounded()))" } ?? "––")
                    .font(.system(size: 72, weight: .bold, design: .monospaced))
                    .foregroundStyle(color)
                    .monospacedDigit()
                Text("BPM")
                    .font(.system(.headline, design: .monospaced, weight: .semibold))
                    .foregroundStyle(Theme.muted)
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    Text(zone.uppercased())
                        .font(.system(.caption, design: .monospaced, weight: .bold))
                        .foregroundStyle(color)
                        .padding(.horizontal, 7).padding(.vertical, 3)
                        .overlay { Rectangle().strokeBorder(color, lineWidth: 1) }
                    if let pct, let hz {
                        Text("\(pct)% MAX · \(hz)")
                            .font(.system(.caption2, design: .monospaced))
                            .foregroundStyle(Theme.muted)
                    }
                }
            }
            HStack(spacing: 16) {
                statPill(String(localized: "Đỉnh phiên"), peakBPM.map { "\(Int($0.rounded())) bpm" } ?? "–")
                statPill(String(localized: "Thời lượng"), Format.duration(Date().timeIntervalSince(sessionStart) / 60))
                Spacer()
                Button {
                    sessionStart = Date()
                    zoneSeconds = Array(repeating: 0, count: Scoring.zones.count)
                    belowSeconds = 0
                    peakBPM = live.bpm
                } label: {
                    Text("Đặt lại").boxed()
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Đặt lại phiên tập trực tiếp")
            }
        }
        .padding(16)
        .doubleFrame()
    }

    private func waveformCard(now: Date, color: Color) -> some View {
        let cutoff = now.addingTimeInterval(-60)
        let recent = live.samples.filter { $0.date >= cutoff }
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("SÓNG 60 GIÂY GẦN NHẤT").font(.system(size: 11, weight: .bold, design: .monospaced)).foregroundStyle(Theme.muted)
                Spacer()
                Text("\(recent.count) mẫu").font(.system(size: 11, design: .monospaced)).foregroundStyle(Theme.muted)
            }
            if recent.count >= 2 {
                let bpms = recent.map(\.bpm)
                let lo = max(35, (bpms.min() ?? 60) - 6)
                let hi = max(lo + 20, (bpms.max() ?? 120) + 6)
                Canvas { ctx, size in
                    // Đường lưới ngang mờ
                    for frac in [0.25, 0.5, 0.75] {
                        let y = size.height * frac
                        ctx.stroke(Path { p in p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: size.width, y: y)) }, with: .color(Theme.line.opacity(0.45)), style: StrokeStyle(lineWidth: 0.6, dash: [3, 3]))
                    }
                    var path = Path()
                    for (i, s) in recent.enumerated() {
                        let x = size.width * (1.0 - max(0, min(60, now.timeIntervalSince(s.date))) / 60.0)
                        let y = size.height - 6 - (s.bpm - lo) / (hi - lo) * (size.height - 12)
                        let pt = CGPoint(x: x, y: y)
                        if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
                    }
                    ctx.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                    if let last = recent.last {
                        let y = size.height - 6 - (last.bpm - lo) / (hi - lo) * (size.height - 12)
                        ctx.fill(Path(CGRect(x: size.width - 5, y: y - 4, width: 8, height: 8)), with: .color(Theme.ink))
                    }
                }
                .frame(height: 110)
                .accessibilityElement()
                .accessibilityLabel("Biểu đồ nhịp tim 60 giây gần nhất, \(recent.count) mẫu")
            } else {
                Text("Đang chờ nhịp tim từ vòng Helio Strap (bật Heart Rate Broadcast trong Zepp)…")
                    .font(.footnote).foregroundStyle(Theme.muted).frame(height: 80, alignment: .center)
            }
        }
        .padding(14)
        .overlay { Rectangle().strokeBorder(Theme.line) }
    }

    private func hrrCard(bpm: Double?, elapsed: Double, remain: Double) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("ĐO HẠ NHỊP 1 PHÚT (HRR-1M)").font(.system(size: 11, weight: .bold, design: .monospaced)).foregroundStyle(Theme.amber)
                Spacer()
                if hrrStartAt != nil {
                    Text("\(Int(ceil(remain)))s").font(.system(.subheadline, design: .monospaced, weight: .bold)).foregroundStyle(Theme.amber)
                }
            }
            if let startBPM = hrrStartBPM, hrrStartAt != nil {
                GeometryReader { geo in
                    Rectangle().fill(Theme.track)
                    Rectangle().fill(Theme.amber).frame(width: geo.size.width * min(1, elapsed / 60.0))
                }
                .frame(height: 6)
                let liveDrop = bpm.map { Int((startBPM - $0).rounded()) }
                Text(String(localized: "Mốc dừng: \(Int(startBPM.rounded())) bpm") + (liveDrop.map { String(localized: " · đang hạ \($0) bpm") } ?? ""))
                    .font(.system(.footnote, design: .monospaced)).foregroundStyle(Theme.ink)
            } else if let res = hrrResult {
                let drop = Int((res.start - res.end).rounded())
                HStack(alignment: .firstTextBaseline) {
                    Text("−\(drop) bpm")
                        .font(.system(.title, design: .monospaced, weight: .bold))
                        .foregroundStyle(drop >= 20 ? Theme.recovery : Theme.amber)
                    Spacer()
                    Text("\(Int(res.start.rounded())) → \(Int(res.end.rounded())) bpm")
                        .font(.system(.footnote, design: .monospaced)).foregroundStyle(Theme.muted)
                }
            } else {
                Text("Bấm ngay khi vừa kết thúc hiệp bóng rổ hoặc set nặng, đứng thả lỏng 60 giây để đo tốc độ hồi tim.")
                    .font(.footnote).foregroundStyle(Theme.muted)
            }
            Button {
                if hrrStartAt != nil {
                    hrrStartAt = nil
                    hrrStartBPM = nil
                } else if let bpm {
                    hrrStartBPM = bpm
                    hrrStartAt = Date()
                    hrrResult = nil
                }
            } label: {
                Text(hrrStartAt != nil ? "Hủy đo HRR" : "Bắt đầu đo hạ nhịp 60 giây")
                    .frame(maxWidth: .infinity)
                    .boxed(hrrStartAt == nil && bpm != nil)
            }
            .buttonStyle(.plain)
            .disabled(hrrStartAt == nil && bpm == nil)
        }
        .padding(14)
        .overlay { Rectangle().strokeBorder(Theme.amber.opacity(0.7)) }
        .sensoryFeedback(.success, trigger: hrrResult?.end) { _, new in new != nil }
    }

    private var zonesCard: some View {
        let peak = max(10.0, zoneSeconds.max() ?? 10.0)
        return VStack(alignment: .leading, spacing: 10) {
            Text("TÍCH LŨY 5 VÙNG TRONG PHIÊN").font(.system(size: 11, weight: .bold, design: .monospaced)).foregroundStyle(Theme.muted)
            ForEach(Scoring.zones.indices, id: \.self) { i in
                let sec = zoneSeconds[i]
                let color = Motion.zoneColor(Scoring.zones[i].pct * Double(maxHR), maxHR: maxHR)
                HStack(spacing: 10) {
                    Text("V\(5 - i) · \(Self.zoneNames[i])")
                        .font(.system(.caption, design: .monospaced))
                        .frame(width: 84, alignment: .leading)
                    GeometryReader { geo in
                        Rectangle().fill(Theme.track)
                        Rectangle().fill(color).frame(width: geo.size.width * min(1, sec / peak))
                    }
                    .frame(height: 8)
                    Text(formatSeconds(sec))
                        .font(.system(.caption, design: .monospaced, weight: .semibold))
                        .monospacedDigit()
                        .frame(width: 44, alignment: .trailing)
                }
            }
            Text("Dưới Vùng 1: \(formatSeconds(belowSeconds))")
                .font(.system(.caption2, design: .monospaced)).foregroundStyle(Theme.muted)
        }
        .padding(14)
        .overlay { Rectangle().strokeBorder(Theme.line) }
    }

    private func statPill(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label).font(.caption2).foregroundStyle(Theme.muted)
            Text(value).font(.system(.footnote, design: .monospaced, weight: .semibold)).monospacedDigit()
        }
    }

    private func formatSeconds(_ s: Double) -> String {
        let total = Int(s.rounded())
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
