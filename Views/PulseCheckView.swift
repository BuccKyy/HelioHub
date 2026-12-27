import SwiftUI

/// Đo HRV chủ động: xem sóng mạch từ cảm biến quang của vòng trong 60 giây rồi tính RMSSD. Không lưu, không vào Recovery.
struct PulseCheckView: View {
    /// Dùng sóng giả khi app đang ở chế độ dữ liệu mẫu.
    let isSample: Bool
    @Environment(StrapSync.self) private var strap
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum Phase: Equatable { case connecting, measuring(Date), done, failed(String) }
    @State private var phase = Phase.connecting
    @State private var stream = PulseStream()
    @State private var reading: PulseReading?
    @State private var lastPacket = Date()
    @State private var round = 0

    private static let length = 60.0, visible = 5.0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    Text("Đo HRV").font(.system(.title2, design: .serif, weight: .bold)).accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button { dismiss() } label: { Image(systemName: "xmark").boxed() }.buttonStyle(.plain).accessibilityLabel("Đóng")
                }
                headline
                wave
                if let reading, reading.intervals.count >= 2 { rhythm(reading) }
                footer
            }
            .padding(20)
        }
        .scrollIndicators(.hidden)
        .foregroundStyle(Theme.ink)
        .background { Theme.slab.ignoresSafeArea() }
        .environment(\.colorScheme, .dark)
        .statusBarHidden()
        .task(id: round) { await measure() }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    // MARK: Đo

    private func measure() async {
        (phase, stream, reading) = (.connecting, PulseStream(), nil)
        do {
            // Mỗi giây tính lại một lần; phân tích 60 giây sóng mỗi khi có gói thì thừa.
            let ticker = Task {
                while !Task.isCancelled {
                    try await Task.sleep(for: .seconds(1))
                    if case .measuring = phase { reading = PulseReading(stream) }
                }
            }
            defer { ticker.cancel() }
            if isSample {
                try await playSample()
            } else {
                try await strap.measurePulse(onStart: { phase = .measuring(Date()) }, onPacket: receive)
            }
            reading = PulseReading(stream)
            phase = .done
        } catch is CancellationError {
        } catch {
            phase = .failed(StrapSync.message(error as? StrapError))
        }
    }

    private func receive(_ packet: Bytes) {
        stream.accept(packet)
        lastPacket = Date()
    }

    private func playSample() async throws {
        var demo = PulseDemo()
        phase = .measuring(Date())
        for _ in 0..<Int(Self.length * 2) {
            demo.next().forEach(receive)
            try await Task.sleep(for: .milliseconds(500))
        }
    }

    // MARK: Hiện

    @ViewBuilder private var headline: some View {
        VStack(alignment: .leading, spacing: 8) {
            switch phase {
            case .connecting:
                HStack(spacing: 10) { ProgressView(); Text("Đang nối với vòng") }.font(.headline)
                EmptyHint(text: String(localized: "Ngồi yên, đặt tay đeo vòng lên bàn và thở bình thường."))
            case .measuring(let start):
                number(reading?.bpm.map { "\(Int($0.rounded()))" } ?? "––", unit: "bpm")
                TimelineView(.periodic(from: start, by: 1)) { context in
                    let left = max(0, Self.length - context.date.timeIntervalSince(start))
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Còn \(Int(left.rounded(.up))) giây").font(.system(.subheadline, design: .monospaced)).monospacedDigit()
                        GeometryReader { box in
                            Rectangle().fill(Theme.track)
                            Rectangle().fill(Theme.heart).frame(width: box.size.width * (1 - left / Self.length))
                        }
                        .frame(height: 6)
                        .accessibilityHidden(true)
                    }
                }
                Text(stream.shake > 0.03 ? "Tay đang cử động. Giữ yên để đo đúng." : "Giữ yên như vậy.")
                    .font(.footnote).foregroundStyle(stream.shake > 0.03 ? Theme.amber : Theme.muted)
            case .done:
                if let rmssd = reading?.rmssd {
                    number("\(Int(rmssd.rounded()))", unit: "ms RMSSD")
                    if let bpm = reading?.bpm { Text("Nhịp tim \(Int(bpm.rounded())) bpm").font(.subheadline) }
                } else {
                    Text("Sóng chưa đủ sạch để tính HRV.").font(.headline)
                    EmptyHint(text: String(localized: "Đặt tay lên bàn, siết dây vừa khít rồi đo lại."))
                }
                Text("\(Int(((reading?.clean ?? 0) * 100).rounded()))% khoảng nhịp dùng được").font(.footnote).foregroundStyle(Theme.muted)
            case .failed(let message):
                Label(message, systemImage: "exclamationmark.triangle.fill").font(.subheadline).foregroundStyle(Theme.strain)
            }
        }
        .monospacedDigit()
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .doubleFrame()
    }

    private func number(_ value: String, unit: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(value).font(.system(size: 72, weight: .bold, design: .monospaced)).foregroundStyle(Theme.heart)
            Text(unit).font(.headline).foregroundStyle(Theme.muted)
        }
        .accessibilityElement(children: .combine)
    }

    private var isMeasuring: Bool { if case .measuring = phase { true } else { false } }

    private var wave: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Sóng mạch, 5 giây gần nhất").font(.subheadline.weight(.semibold))
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !isMeasuring || reduceMotion)) { context in
                Canvas { ctx, size in draw(ctx, size, now: context.date) }
            }
            .frame(height: 170)
            .padding(6)
            .overlay { Rectangle().strokeBorder(Theme.line) }
            .accessibilityHidden(true)
        }
    }

    /// Dữ liệu tới từng nửa giây; lùi khung nhìn lại 0,6 giây để đường trôi đều.
    private func draw(_ ctx: GraphicsContext, _ size: CGSize, now: Date) {
        for part in 1..<5 {
            let x = size.width * CGFloat(part) / 5
            ctx.stroke(Path { $0.move(to: CGPoint(x: x, y: 0)); $0.addLine(to: CGPoint(x: x, y: size.height)) }, with: .color(Theme.line), lineWidth: 0.6)
        }
        guard let last = stream.samples.last?.time else { return }
        let glide = isMeasuring && !reduceMotion ? min(0.6, max(0, now.timeIntervalSince(lastPacket))) - 0.6 : 0
        let end = last + glide, from = end - Self.visible
        let shown = PulseReading.filtered(stream.samples.filter { $0.time > from - 2 })
        let points = shown.values.enumerated().map { (time: shown.start + Double($0) / 100, value: $1) }.filter { $0.time >= from && $0.time <= end }
        guard let low = points.map(\.value).min(), let high = points.map(\.value).max(), high > low else { return }
        func place(_ time: Double, _ value: Double) -> CGPoint {
            CGPoint(x: size.width * (time - from) / Self.visible, y: 10 + (size.height - 20) * (1 - (value - low) / (high - low)))
        }
        var line = Path()
        for (i, p) in points.enumerated() { if i == 0 { line.move(to: place(p.time, p.value)) } else { line.addLine(to: place(p.time, p.value)) } }
        ctx.stroke(line, with: .color(Theme.heart), style: StrokeStyle(lineWidth: 2.2, lineJoin: .round))
        for beat in reading?.beats ?? [] where beat >= from && beat <= end {
            if let p = points.min(by: { abs($0.time - beat) < abs($1.time - beat) }) {
                let c = place(p.time, p.value)
                ctx.fill(Path(CGRect(x: c.x - 4, y: c.y - 4, width: 8, height: 8)), with: .color(Theme.ink))
            }
        }
        if let tip = points.last {
            let c = place(tip.time, tip.value)
            ctx.fill(Path(CGRect(x: c.x - 6, y: c.y - 5, width: 10, height: 10)), with: .color(Theme.heart))
        }
    }

    /// Mỗi cột là khoảng giữa hai nhịp; độ cao thấp khác nhau chính là HRV.
    private func rhythm(_ r: PulseReading) -> some View {
        let clean = r.intervals.filter(\.isClean).map(\.ms), low = clean.min() ?? 600, high = clean.max() ?? 1200
        return VStack(alignment: .leading, spacing: 8) {
            Text("Khoảng cách từng nhịp").font(.subheadline.weight(.semibold))
            Canvas { ctx, size in
                let width = size.width / CGFloat(max(40, r.intervals.count))
                for (i, item) in r.intervals.enumerated() {
                    let share = high > low ? min(1, max(0, (item.ms - low) / (high - low))) : 0.5
                    let tall = item.isClean ? size.height * (0.2 + 0.8 * share) : size.height * 0.08
                    ctx.fill(
                        Path(CGRect(x: CGFloat(i) * width, y: size.height - tall, width: max(1, width - 2), height: tall)),
                        with: .color(item.isClean ? Theme.heart : Theme.muted))
                }
            }
            .frame(height: 70)
            .accessibilityHidden(true)
            EmptyHint(text: clean.isEmpty ? String(localized: "Chưa có nhịp nào đủ sạch.") : String(localized: "Từ \(Int(low)) đến \(Int(high)) ms. Cột càng so le thì HRV càng cao. Cột xám là nhịp bị loại vì nhiễu."))
        }
    }

    @ViewBuilder private var footer: some View {
        switch phase {
        case .done, .failed:
            Button { round += 1 } label: { Text("Đo lại").frame(maxWidth: .infinity).boxed(true) }.buttonStyle(.plain)
        default: EmptyView()
        }
        if isSample { EmptyHint(text: String(localized: "Đang dùng dữ liệu mẫu, không phải nhịp tim của bạn.")) }
        EmptyHint(text: String(localized: "Tính năng thử nghiệm, chưa so với ECG. Số đo lúc thức khác với HRV trong đêm nên đừng so hai số với nhau. Kết quả không được lưu và không vào Recovery."))
    }
}
