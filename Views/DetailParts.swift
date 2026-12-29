import Charts
import SwiftUI

// Mảnh ghép chung của hai trang chi tiết Giấc ngủ và Nhịp tim.

struct Block<Content: View>: View {
    let title: String
    var note: String?
    /// Có thì hiện nút mở tín hiệu này ra cả màn hình.
    var lab: LabSignal?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Divider().overlay(Theme.ink)
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(title).font(.heading(.title3, weight: .bold)).accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 8)
                    if let lab { LabButton(signal: lab) }
                }
                if let note {
                    Text(note).font(.footnote).monospacedDigit().foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct DetailLink: View {
    let text: String
    var body: some View {
        HStack {
            Text(text).fontWeight(.semibold)
            Spacer()
            Image(systemName: "arrow.right")
        }
        .font(.subheadline)
        .frame(minHeight: 44)
        .overlay(alignment: .top) { Rectangle().fill(Theme.line).frame(height: 1) }
        .contentShape(.rect)
    }
}

/// Số lớn cạnh nhãn nhỏ, dùng cho các con số đứng cạnh nhau.
struct Figure: View {
    let label: String
    let value: String?
    var unit = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.footnote).foregroundStyle(Theme.muted)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value ?? String(localized: "Chưa có")).font(value == nil ? .subheadline : .heading(.title3, weight: .semibold))
                    .foregroundStyle(value == nil ? Theme.muted : Theme.ink)
                if value != nil, !unit.isEmpty { Text(unit).font(.footnote).foregroundStyle(Theme.muted) }
            }
        }
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

struct FlagLabel: View {
    let flag: Reference.Flag
    var iconOnly = false

    private var text: String {
        switch flag {
        case .low: String(localized: "Thấp")
        case .within: String(localized: "Trong khoảng")
        case .high: String(localized: "Cao")
        }
    }
    private var icon: String {
        switch flag {
        case .low: "arrow.down"
        case .within: "checkmark"
        case .high: "arrow.up"
        }
    }

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: icon).font(.caption2.weight(.bold)).foregroundStyle(flag == .within ? Theme.recovery : Theme.strain)
            if !iconOnly { Text(text) }
        }
        .accessibilityElement()
        .accessibilityLabel(text)
    }
}

extension LabMetric {
    var text: String? {
        guard let value else { return nil }
        if unit == String(localized: "phút"), value >= 60 { return Format.duration(value) }
        return Format.number(value, digits: digits).map { unit == "%" ? "\($0)%" : "\($0) \(unit)" }
    }
}

/// Một chỉ số trên thước: dải sáng là khoảng tham chiếu, vạch đậm là kết quả.
struct RangeRow: View {
    let metric: LabMetric
    let color: Color
    var extra: String?
    var missing = String(localized: "Chưa có")

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(metric.name).font(.subheadline)
                Spacer(minLength: 4)
                if let extra { Text(extra).font(.footnote).foregroundStyle(Theme.muted) }
                Text(metric.text ?? missing)
                    .font(metric.value == nil ? .footnote : .subheadline.weight(.semibold))
                    .foregroundStyle(metric.value == nil ? Theme.muted : Theme.ink)
            }
            if let value = metric.value { ruler(value) }
            HStack {
                Text("\(metric.reference.isAppTarget ? String(localized: "Mục tiêu") : String(localized: "Tham chiếu")) \(metric.reference.text)").foregroundStyle(Theme.muted)
                Spacer(minLength: 4)
                if let flag = metric.flag { FlagLabel(flag: flag) }
            }
            .font(.footnote)
        }
        .monospacedDigit()
        .accessibilityElement(children: .combine)
    }

    private func ruler(_ value: Double) -> some View {
        let scale = metric.reference.scale
        return GeometryReader { geo in
            let x = { (v: Double) in
                (min(max(v, scale.lowerBound), scale.upperBound) - scale.lowerBound) / (scale.upperBound - scale.lowerBound) * geo.size.width
            }
            let lo = x(metric.reference.lo ?? scale.lowerBound), hi = x(metric.reference.hi ?? scale.upperBound)
            Rectangle().fill(Theme.track).frame(height: 6)
            Rectangle().fill(color.opacity(0.75)).frame(width: hi - lo, height: 6).offset(x: lo)
            Rectangle().fill(Theme.ink).frame(width: 3, height: 16)
                .offset(x: min(max(0, x(value) - 1.5), geo.size.width - 3), y: -5)
        }
        .frame(height: 6)
        .padding(.vertical, 5)
        .accessibilityHidden(true)
    }
}

/// Chỉ số 14 ngày so với chính người dùng: dải mờ là trung bình ± 1 độ lệch chuẩn.
struct TrendRow: View {
    let label: String
    let unit: String
    let points: [(day: Date, value: Double)]
    let day: Date
    let days: [Date]
    let color: Color
    var digits = 0

    private var usual: ClosedRange<Double>? {
        guard points.count >= 7 else { return nil }
        let mean = points.reduce(0) { $0 + $1.value } / Double(points.count)
        let sd = sqrt(points.reduce(0) { $0 + pow($1.value - mean, 2) } / Double(points.count - 1))
        return (mean - sd)...(mean + sd)
    }

    var body: some View {
        let usual = usual
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Figure(label: label, value: Format.number(points.first { $0.day == day }?.value, digits: digits), unit: unit)
                if let usual, let lo = Format.number(usual.lowerBound, digits: digits), let hi = Format.number(usual.upperBound, digits: digits) {
                    Text("Thường \(lo)–\(hi)").font(.footnote).monospacedDigit().foregroundStyle(Theme.muted)
                }
            }
            .frame(width: 132)
            if points.count >= 2 {
                chart(usual).frame(height: 56).accessibilityHidden(true)
            } else {
                Text("Chưa đủ ngày để vẽ xu hướng.").font(.footnote).foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func chart(_ usual: ClosedRange<Double>?) -> some View {
        Chart {
            if let usual {
                RectangleMark(yStart: .value("Từ", usual.lowerBound), yEnd: .value("Đến", usual.upperBound))
                    .foregroundStyle(color.opacity(0.16))
            }
            ForEach(points, id: \.day) { p in
                // Ít điểm thì không nối, vì đường nối sẽ bịa ra xu hướng giữa các ngày trống.
                if usual != nil {
                    LineMark(x: .value("Ngày", p.day, unit: .day), y: .value(label, p.value))
                        .foregroundStyle(color.opacity(0.8))
                        .lineStyle(StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                }
                PointMark(x: .value("Ngày", p.day, unit: .day), y: .value(label, p.value))
                    .foregroundStyle(p.day == day ? Theme.ink : color)
                    .symbolSize(p.day == day ? 55 : usual != nil ? 10 : 28)
            }
        }
        .chartXScale(domain: DayAxis.domain(days))
        .chartYScale(domain: .automatic(includesZero: false))
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
    }
}

struct LegendDot: View {
    let color: Color
    let text: String
    var body: some View {
        HStack(spacing: 5) {
            Rectangle().fill(color).frame(width: 8, height: 8)
            Text(text).font(.footnote).foregroundStyle(Theme.muted)
        }
    }
}

struct AxisText: View {
    let text: String
    var body: some View {
        Text(text).foregroundStyle(Theme.muted).frame(width: SleepAxis.labelWidth, alignment: .leading)
    }
}

enum DayAxis {
    static func domain(_ days: [Date]) -> ClosedRange<Date> {
        (days.first ?? .now)...(days.last ?? .now).addingTimeInterval(86_400)
    }
}

extension View {
    /// Trục 14 ngày; chạm một cột để chọn ngày.
    func dayAxis(_ days: [Date], picked: Binding<Date?>) -> some View {
        chartXScale(domain: DayAxis.domain(days))
            // chartXSelection trong khung cuộn chỉ nhận chạm giữ, nên bắt cú chạm riêng.
            .chartOverlay { proxy in
                GeometryReader { geo in
                    Color.clear.contentShape(.rect).onTapGesture { point in
                        guard let plot = proxy.plotFrame.map({ geo[$0] }) else { return }
                        picked.wrappedValue = proxy.value(atX: point.x - plot.minX, as: Date.self)
                    }
                }
            }
            .chartXAxis {
                AxisMarks(values: .stride(by: .day, count: 2)) { value in
                    AxisValueLabel(centered: true) {
                        Text((value.as(Date.self) ?? .now).formatted(.dateTime.day())).foregroundStyle(Theme.muted)
                    }
                }
            }
    }

    /// Khung cuộn, nền, tiêu đề và việc đổi ngày của một trang chi tiết.
    func detailPage(_ title: String, picked: Binding<Date?>) -> some View { modifier(DetailPage(title: title, picked: picked)) }
}

private struct DetailPage: ViewModifier {
    @Environment(DashboardViewModel.self) private var model
    let title: String
    @Binding var picked: Date?

    func body(content: Content) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                Text(model.selectedDay.formatted(.dateTime.weekday(.wide).day().month(.wide).year().locale(Language.locale)))
                    .font(.subheadline).foregroundStyle(Theme.muted)
                    .padding(.bottom, -20)
                content
            }
            .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
        .background { Theme.background }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .onChange(of: picked) {
            guard let picked else { return }
            let day = Calendar.current.startOfDay(for: picked)
            if day != model.selectedDay, model.days.contains(day) {
                withAnimation(.easeOut(duration: 0.25)) { model.selectedDay = day }
            }
        }
        .sensoryFeedback(.selection, trigger: model.selectedDay)
    }
}
