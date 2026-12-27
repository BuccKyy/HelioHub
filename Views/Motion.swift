import SwiftUI

/// Ba tầng chuyển động của app:
/// 1. Sống: tim và hào quang đập theo BPM, chạy liên tục khi đang nhìn thấy.
/// 2. Theo chặng: Strain, Energy, EXP chạy từng bước khi giá trị đổi.
/// 3. Buff đầu ngày: Recovery, Sleep chuyển mức một lần rồi đứng yên.
enum Motion {
    static let buff = Animation.spring(duration: 1.3, bounce: 0.12)
    static let settle = Animation.easeOut(duration: 0.7)
    static let surge = Animation.spring(duration: 0.9, bounce: 0.32)

    /// Nhịp "lub-dub": 0 lúc nghỉ, gần 1 ở nhịp chính.
    static func beat(_ phase: Double) -> Double {
        func bump(_ center: Double, _ width: Double) -> Double { exp(-pow((phase - center) / width, 2)) }
        return bump(0.1, 0.055) + 0.5 * bump(0.32, 0.06)
    }

    static func zoneColor(_ bpm: Double, maxHR: Int) -> Color {
        let share = bpm / Double(maxHR)
        return share >= 0.8 ? Theme.heart : share >= 0.6 ? Theme.amber : Theme.energy
    }
}

/// Cộng dồn pha theo BPM, để nhịp không giật khi BPM đổi giữa chừng.
private final class BeatClock {
    private var phase = 0.0
    private var last: Date?

    func advance(to date: Date, bpm: Double) -> Double {
        let dt = last.map { min(0.1, max(0, date.timeIntervalSince($0))) } ?? 0
        last = date
        phase = (phase + dt * bpm / 60).truncatingRemainder(dividingBy: 1)
        return phase
    }
}

/// Vẽ lại theo từng nhịp tim. `content` nhận (độ co bóp, pha 0–1, thời điểm).
struct BeatTimeline<Content: View>: View {
    let bpm: (Date) -> Double?
    let active: Bool
    @ViewBuilder let content: (Double, Double, Date) -> Content
    @State private var clock = BeatClock()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 40, paused: !active || reduceMotion)) { timeline in
            let phase = reduceMotion ? 1 : clock.advance(to: timeline.date, bpm: bpm(timeline.date) ?? 0)
            content(reduceMotion ? 0 : Motion.beat(phase), phase, timeline.date)
        }
    }
}

/// Chuyển động lặp mãi bằng lớp Core Animation. Hoạt ảnh lặp của SwiftUI bắt app duyệt lại cả trang ở mọi khung nên tốn pin.
/// Để Core Animation tự chạy thì màn hình được ghép 60 lần/giây, nên mọi lớp dừng giờ riêng và đi theo một đồng hồ chung 30 khung/giây.
/// `key` đổi thì dựng lại.
struct CoreLoop: UIViewRepresentable {
    let key: String
    /// Nhanh chậm so với lúc dựng; đổi giữa chừng không làm hình nhảy cóc, 0 là đứng lại.
    var speed = 1.0
    /// Đổi số thì gọi `poke`.
    var pokes = 0
    var poke: (CALayer) -> Void = { _ in }
    let build: (CALayer, CGSize, UITraitCollection) -> Void

    func makeUIView(context: Context) -> Host {
        let view = Host()
        view.isUserInteractionEnabled = false
        view.accessibilityElementsHidden = true
        return view
    }
    func updateUIView(_ view: Host, context: Context) {
        view.build = build
        view.key = key
        view.pace(speed)
        if view.pokes != pokes {
            view.pokes = pokes
            poke(view.layer)
        }
    }

    final class Host: UIView {
        var build: ((CALayer, CGSize, UITraitCollection) -> Void)?
        var key = "" { didSet { if key != oldValue { setNeedsLayout() } } }
        var pokes = 0
        private var built: (key: String, size: CGSize, style: UIUserInterfaceStyle)?

        private var speed = 1.0

        override init(frame: CGRect) {
            super.init(frame: frame)
            layer.speed = 0
            layer.timeOffset = 1
        }
        required init?(coder: NSCoder) { nil }

        func pace(_ speed: Double) {
            self.speed = speed
            Metronome.shared.follow(self, speed > 0 && window != nil)
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            pace(speed)
        }

        fileprivate func advance(_ seconds: Double) { layer.timeOffset += seconds * speed }

        override func layoutSubviews() {
            super.layoutSubviews()
            let now = (key, bounds.size, traitCollection.userInterfaceStyle)
            guard bounds.height > 0, built.map({ $0 != now }) ?? true else { return }
            built = now
            layer.sublayers?.forEach { $0.removeFromSuperlayer() }
            build?(layer, bounds.size, traitCollection)
        }
        override func traitCollectionDidChange(_ previous: UITraitCollection?) {
            super.traitCollectionDidChange(previous)
            setNeedsLayout()
        }
    }
}

/// Đồng hồ chung của mọi `CoreLoop`; không còn hình nào chạy thì tự nghỉ.
@MainActor
private final class Metronome {
    static let shared = Metronome()
    private let hosts = NSHashTable<CoreLoop.Host>.weakObjects()
    private var link: CADisplayLink?
    private var last = 0.0

    func follow(_ host: CoreLoop.Host, _ on: Bool) {
        if on { hosts.add(host) } else { hosts.remove(host) }
        if on, link == nil {
            last = 0
            let link = CADisplayLink(target: self, selector: #selector(tick))
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 15, maximum: 30, preferred: 30)
            link.add(to: .main, forMode: .common)
            self.link = link
        }
    }

    @objc private func tick(_ link: CADisplayLink) {
        let playing = hosts.allObjects
        guard !playing.isEmpty else {
            link.invalidate()
            self.link = nil
            return
        }
        let step = last == 0 ? 0 : min(0.1, link.timestamp - last)
        last = link.timestamp
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for host in playing { host.advance(step) }
        CATransaction.commit()
    }
}

/// Số chạy qua các giá trị ở giữa khi có animation.
struct RollingNumber: View, Animatable {
    var value: Double
    var animatableData: Double {
        get { value }
        set { value = newValue }
    }
    var body: some View { Text("\(Int(value.rounded()))") }
}

extension View {
    /// Theo dõi thẻ có đang nằm trong màn hình không, để hiệu ứng chạy đúng lúc người dùng cuộn tới
    /// và nghỉ hẳn khi sang tab khác.
    func onVisible(_ visible: Binding<Bool>) -> some View { modifier(VisibleTracker(visible: visible)) }
}

private struct VisibleTracker: ViewModifier {
    @Binding var visible: Bool
    @State private var isInFrame = false
    @State private var isShown = true

    func body(content: Content) -> some View {
        content.background {
            GeometryReader { geo in
                let frame = geo.frame(in: .scrollView)
                let height = geo.bounds(of: .scrollView)?.height ?? .infinity
                let margin = min(90, frame.height / 2)
                Color.clear.onChange(of: frame.maxY > margin && frame.minY < height - margin, initial: true) { _, now in
                    isInFrame = now
                }
            }
        }
        .onAppear { isShown = true }
        .onDisappear { isShown = false }
        .onChange(of: isInFrame && isShown, initial: true) { _, now in visible = now }
    }
}

/// Khóa chạy lại hiệu ứng: chỉ khi thẻ hiện ra, đổi ngày hoặc giá trị thật sự đổi.
struct StageKey: Equatable {
    let visible: Bool
    let day: Date
    let values: [Double?]
}

/// Hiệu ứng giải mã ký tự ASCII nhanh (~260ms, cảm hứng Kou Yamamoto / telemetry) khi số hoặc trạng thái đổi.
/// Tự bỏ qua ngay lập tức nếu người dùng bật Giảm chuyển động.
struct GlyphScrambleText: View {
    let text: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown: String
    private static let glyphs = Array("░▒▓#0123456789/+-")

    init(_ text: String) {
        self.text = text
        _shown = State(initialValue: text)
    }

    var body: some View {
        Text(shown)
            .task(id: text) {
                guard !reduceMotion, !text.isEmpty else {
                    shown = text
                    return
                }
                let chars = Array(text)
                let steps = 7
                var seed = UInt64(bitPattern: Int64(text.hashValue)) ^ 0xA5A5_1337
                for step in 0..<steps {
                    if Task.isCancelled { return }
                    let locked = Int(Double(chars.count) * Double(step) / Double(steps))
                    var out = ""
                    out.reserveCapacity(chars.count)
                    for i in chars.indices {
                        if i < locked || chars[i] == " " || chars[i] == "·" || chars[i] == "/" {
                            out.append(chars[i])
                        } else {
                            seed = seed &* 6364136223846793005 &+ 1442695040888963407
                            out.append(Self.glyphs[Int((seed >> 33) % UInt64(Self.glyphs.count))])
                        }
                    }
                    shown = out
                    try? await Task.sleep(for: .milliseconds(34))
                }
                if !Task.isCancelled { shown = text }
            }
    }
}
