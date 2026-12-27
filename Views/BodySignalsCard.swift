import SwiftUI

/// Đêm đang xem có gì khác mức quen không. Chỉ nói về số đo, không gọi tên bệnh.
struct BodySignalsCard: View {
    let signals: BodySignals

    var body: some View {
        EditorialSection(title: String(localized: "Lệch khỏi mức quen"), icon: "waveform.path.ecg", color: signals.state == .alert ? Theme.strain : Theme.amber) {
            if signals.state == .alert {
                TapedNote(tone: .rose, tilt: -0.5) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(head).font(.system(.headline, design: .serif, weight: .bold)).fixedSize(horizontal: false, vertical: true)
                        if let note {
                            Text(note).font(.footnote).opacity(0.85).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            } else {
                Text(head).font(.headline).fixedSize(horizontal: false, vertical: true)
            }
            VStack(spacing: 10) { ForEach(signals.signals, id: \.kind) { row($0) } }
            if signals.state != .alert, let note { EmptyHint(text: note) }
            HStack {
                Spacer()
                LabButton(signal: .night)
            }
        }
        .accessibilityElement(children: .contain)
    }

    private var head: String {
        switch signals.state {
        case .noNight: String(localized: "Chưa có số đo của đêm này.")
        case .learning: String(localized: "Đang học mức quen của bạn.")
        case .steady: String(localized: "Các chỉ số trong đêm vẫn như thường lệ.")
        case .watch: String(localized: "Có một chỉ số cao hơn thường lệ.")
        case .alert: signals.signals.filter(\.isHigh).count >= 2 ? String(localized: "Nhiều chỉ số cùng cao hơn thường lệ.") : String(localized: "Nhịp tim khi ngủ cao hơn thường lệ hai đêm liền.")
        }
    }

    private var note: String? {
        switch signals.state {
        case .noNight: String(localized: "Đeo vòng khi ngủ rồi đồng bộ để có số đo.")
        case .learning: String(localized: "Cần \(BodySignals.minNights) đêm trong khoảng từ 6 đến 33 ngày trước để biết đâu là bình thường với bạn.")
        case .steady: nil
        case .watch: String(localized: "Một đêm lẻ thường không nói lên nhiều. App sẽ nhắc rõ hơn nếu đêm sau vẫn vậy.")
        case .alert: String(localized: "Tập nặng, rượu bia, ngủ kém, đi xa hoặc cơ thể đang mệt đều có thể gây ra. Nên tập nhẹ hôm nay. Nếu thấy không khỏe, hãy hỏi bác sĩ. Đây không phải chẩn đoán.")
        }
    }

    private func row(_ s: BodySignals.Signal) -> some View {
        let (label, unit, digits) = switch s.kind {
        case .heart: (String(localized: "Nhịp tim khi ngủ"), "bpm", 0)
        case .temperature: (String(localized: "Nhiệt độ da"), "°C", 1)
        case .breathing: (String(localized: "Nhịp thở"), String(localized: "lần/phút"), 1)
        }
        var suffix = unit
        if let value = s.value {
            if let usual = s.usual {
                let gap = ((value - usual) * 10).rounded() / 10 + 0  // + 0 để không hiện "-0"
                suffix += " (\(gap > 0 ? "+" : "")\(Format.number(gap, digits: 1) ?? ""))"
            } else {
                suffix += String(localized: ", đã có \(s.nights)/\(BodySignals.minNights) đêm")
            }
        }
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Rectangle().fill(s.isHigh ? Theme.strain : Theme.track).frame(width: 6, height: 14)
                MetricRow(label: label, value: Format.number(s.value, digits: digits), unit: suffix)
            }
            if let value = s.value, let usual = s.usual, let spread = s.spread, spread > 0 {
                gauge(value: value, usual: usual, spread: spread, isHigh: s.isHigh)
            }
        }
    }

    /// Thước nhỏ: vùng giữa là mức quen ± ngưỡng; vạch đậm là đêm đang xem.
    private func gauge(value: Double, usual: Double, spread: Double, isHigh: Bool) -> some View {
        let span = spread * 2
        let frac = min(1, max(0, (value - (usual - span)) / (2 * span)))
        return GeometryReader { geo in
            Rectangle().fill(Theme.track).frame(height: 4).offset(y: 3)
            Rectangle().fill(Theme.ink.opacity(0.22)).frame(width: geo.size.width * 0.5, height: 4).offset(x: geo.size.width * 0.25, y: 3)
            Rectangle().fill(isHigh ? Theme.strain : Theme.ink).frame(width: 3, height: 10).offset(x: max(0, min(geo.size.width - 3, frac * geo.size.width - 1.5)))
        }
        .frame(height: 10)
        .padding(.leading, 12)
        .accessibilityHidden(true)
    }
}
