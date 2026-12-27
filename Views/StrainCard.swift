import SwiftUI

struct StrainCard: View {
    let report: DayReport
    @State private var visible = false
    @State private var shown = 0.0
    @State private var surges = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var strain: Double? { report.scores.strain }
    private var base: Double { min(report.strainWithoutWorkouts ?? 0, strain ?? 0) }
    private var gained: Int { Int((strain ?? 0).rounded()) - Int(base.rounded()) }

    var body: some View {
        StatCard(title: "Strain", subtitle: "Stamina", icon: "flame.fill", color: Theme.strain, beast: .dragon, score: strain) {
            ZStack {
                Gauge(fraction: 1).stroke(Theme.track, style: stroke)
                Gauge(fraction: shown / 100)
                    .stroke(Theme.strain, style: stroke)
                    .opacity(shown > 0.5 ? 1 : 0)
                SurgeRing(trigger: surges)
                VStack(spacing: 0) {
                    BigNumber(value: strain.map { _ in shown }, size: 34)
                    if strain != nil {
                        Text("\(Format.number(Scoring.strain21(shown), digits: 1) ?? "") / 21")
                            .font(.caption).fontDesign(.monospaced).foregroundStyle(Theme.muted)
                    }
                }
            }
            .padding(6)
            .aspectRatio(1, contentMode: .fit)
            .frame(height: 136)
            .frame(maxWidth: .infinity)

            Spacer(minLength: 0)
            VStack(spacing: 6) {
                MetricRow(
                    label: report.workouts.isEmpty ? String(localized: "Buổi tập") : String(localized: "\(report.workouts.count) buổi tập"),
                    value: report.workouts.isEmpty ? "0" : "+\(gained)")
                MetricRow(label: String(localized: "Vận động"), value: Format.number(report.daily.activeCalories), unit: "kcal")
                MetricRow(label: String(localized: "Bước"), value: Format.number(report.daily.steps))
            }
        }
        .onVisible($visible)
        .task(id: StageKey(visible: visible, day: report.day, values: [strain, base])) { await play() }
    }

    /// Hai chặng: mức nền trong ngày, rồi vọt lên nhờ buổi tập.
    private func play() async {
        guard visible, shown != strain ?? 0 else { return }
        guard !reduceMotion else { shown = strain ?? 0; return }
        withAnimation(Motion.settle) { shown = base }
        guard gained > 0 else { return }
        try? await Task.sleep(for: .seconds(base < 1 ? 0.4 : 0.85))
        guard !Task.isCancelled else { return }
        withAnimation(Motion.surge) { shown = strain ?? 0 }
        surges += 1
    }

    private var stroke: StrokeStyle { StrokeStyle(lineWidth: 10, lineCap: .butt, lineJoin: .miter) }
}

/// Vòng đo hình vuông, hở ở đáy. Là Shape riêng để độ dài chạy mượt khi có animation.
private struct Gauge: Shape {
    var fraction: Double
    var animatableData: Double {
        get { fraction }
        set { fraction = newValue }
    }
    func path(in r: CGRect) -> Path {
        var path = Path()
        path.addLines([
            CGPoint(x: r.minX + r.width * 0.3, y: r.maxY), CGPoint(x: r.minX, y: r.maxY), CGPoint(x: r.minX, y: r.minY),
            CGPoint(x: r.maxX, y: r.minY), CGPoint(x: r.maxX, y: r.maxY), CGPoint(x: r.maxX - r.width * 0.3, y: r.maxY),
        ])
        return path.trimmedPath(from: 0, to: min(1, max(0, fraction)))
    }
}

/// Khung bung ra một lần khi buổi tập đẩy Strain lên.
private struct SurgeRing: View {
    let trigger: Int
    private struct Frame { var scale = 1.0; var opacity = 0.0 }

    var body: some View {
        Rectangle().stroke(Theme.amber, lineWidth: 3)
            .keyframeAnimator(initialValue: Frame(), trigger: trigger) { ring, frame in
                ring.scaleEffect(frame.scale).opacity(frame.opacity)
            } keyframes: { _ in
                KeyframeTrack(\.scale) {
                    MoveKeyframe(0.9)
                    CubicKeyframe(1.35, duration: 0.8)
                }
                KeyframeTrack(\.opacity) {
                    MoveKeyframe(0)
                    LinearKeyframe(0.9, duration: 0.12)
                    LinearKeyframe(0, duration: 0.68)
                }
            }
            .accessibilityHidden(true)
    }
}
