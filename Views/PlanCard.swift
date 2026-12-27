import SwiftUI

struct PlanCard: View {
    let plan: DayPlan
    let strain: Double?
    @AppStorage("sleepMode") private var sleepMode = SleepMode.peak

    var body: some View {
        EditorialSection(title: String(localized: "Kế hoạch hôm nay"), icon: "scope", color: Theme.amber) {
            if let target = plan.strain {
                HStack(alignment: .center, spacing: 10) {
                    HandSketch(kind: .courtBall, size: 48)
                    Text("Strain nên nhắm").font(.subheadline)
                    Spacer(minLength: 8)
                    Text("\(Int(target.lowerBound))–\(Int(target.upperBound))").font(.system(.title2, design: .monospaced, weight: .semibold))
                }
                bar(target)
                Text(progress(target)).font(.footnote).foregroundStyle(Theme.muted)
            } else {
                EmptyHint(text: String(localized: "Chưa có Recovery hôm nay nên app chưa gợi ý mức Strain."))
            }
            Divider().overlay(Theme.line)
            if let scheduled = plan.schedule(for: sleepMode, strain: strain), let wake = plan.usualWake {
                Choice(selection: $sleepMode, options: SleepMode.allCases.map { ($0, $0.label) })
                HStack(alignment: .center, spacing: 10) {
                    HandSketch(kind: .sleepMoon, size: 48)
                    Text("Lên giường lúc").font(.subheadline)
                    Spacer(minLength: 8)
                    Text(clock(scheduled.bed)).font(.system(.title2, design: .monospaced, weight: .semibold))
                }
                Text("Chế độ \(sleepMode.label): ngủ \(Format.duration(scheduled.need)) (có tính phụ tải Strain) để dậy khoảng \(clock(wake)).").font(.footnote).foregroundStyle(Theme.muted)
                if let countdown = bedtimeCountdown(scheduled.bed) {
                    Text(countdown)
                        .font(.system(.caption, design: .monospaced, weight: .semibold))
                        .foregroundStyle(Theme.sleep)
                }
            } else {
                EmptyHint(text: String(localized: "Cần \(History.minNights) đêm trong 14 ngày để gợi ý giờ lên giường."))
            }
        }
        .monospacedDigit()
        .accessibilityElement(children: .combine)
    }

    private func bedtimeCountdown(_ bedMinutes: Double, now: Date = Date()) -> String? {
        let calendar = Calendar.current
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))!
        let target = tomorrow.addingTimeInterval(bedMinutes * 60)
        let minutes = target.timeIntervalSince(now) / 60
        guard minutes > 0, minutes <= 360 else { return nil }
        return String(localized: "Còn \(Format.duration(minutes)) tới giờ lên giường")
    }

    private func clock(_ minutes: Double) -> String { Format.clock(hour: (minutes / 60 + 24).truncatingRemainder(dividingBy: 24)) }

    private func progress(_ target: ClosedRange<Double>) -> String {
        let why = String(localized: "Dựa trên \(plan.reasons.joined(separator: ", ")).")
        guard let strain else { return why }
        let now = Int(strain.rounded())
        if strain > target.upperBound { return String(localized: "Đang ở \(now), đã vượt mức. Phần còn lại của ngày nên nghỉ. \(why)") }
        if strain >= target.lowerBound { return String(localized: "Đang ở \(now), đã đủ cho hôm nay. \(why)") }
        return String(localized: "Đang ở \(now). \(why)")
    }

    private func bar(_ target: ClosedRange<Double>) -> some View {
        GeometryReader { geo in
            let w = geo.size.width / 100
            Rectangle().fill(Theme.track).frame(height: 8)
            Rectangle().fill(Theme.strain.opacity(0.6)).frame(width: (target.upperBound - target.lowerBound) * w, height: 8).offset(x: target.lowerBound * w)
            if let strain {
                Rectangle().fill(Theme.ink).frame(width: 3, height: 18).offset(x: min(max(0, strain * w - 1.5), geo.size.width - 3), y: -5)
            }
        }
        .frame(height: 8)
        .padding(.vertical, 5)
        .accessibilityHidden(true)
    }
}
