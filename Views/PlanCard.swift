import SwiftUI

/// Một dòng trên Home: hôm nay nên tập tới đâu và lên giường lúc nào. Chạm để xem đủ kế hoạch.
struct TodayPlanRow: View {
    let plan: DayPlan
    let strain: Double?
    @AppStorage("sleepMode") private var sleepMode = SleepMode.peak
    @State private var isOpen = false

    var body: some View {
        let bed = plan.usualWake == nil ? nil : plan.schedule(for: sleepMode, strain: strain)?.bed
        if plan.strain != nil || bed != nil {
            Button { isOpen = true } label: {
                HStack(alignment: .top, spacing: 12) {
                    if let target = plan.strain {
                        item(String(localized: "Vận động nên nhắm"), "\(Int(target.lowerBound))–\(Int(target.upperBound))", status(target))
                    }
                    if let bed { item(String(localized: "Lên giường lúc"), PlanCard.clock(bed), sleepMode.label) }
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(Theme.muted).frame(maxHeight: .infinity)
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(14)
                .foregroundStyle(Theme.ink)
                .overlay { Rectangle().strokeBorder(Theme.ink) }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityHint("Mở kế hoạch hôm nay")
            .sheet(isPresented: $isOpen) {
                ScrollView { PlanCard(plan: plan, strain: strain).padding(20) }
                    .background { Theme.background }
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
            }
        }
    }

    private func item(_ name: String, _ value: String, _ note: String?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(name).font(.footnote).foregroundStyle(Theme.muted)
            Text(value).font(.heading(.title2, weight: .semibold).monospacedDigit())
            if let note { Text(note).font(.footnote) }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func status(_ target: ClosedRange<Double>) -> String? {
        guard let strain else { return nil }
        let now = Int(strain.rounded())
        return strain > target.upperBound ? String(localized: "Đang \(now), nên nghỉ") : strain >= target.lowerBound ? String(localized: "Đang \(now), đã đủ") : String(localized: "Đang \(now), còn tập được")
    }
}

struct PlanCard: View {
    let plan: DayPlan
    let strain: Double?
    @AppStorage("sleepMode") private var sleepMode = SleepMode.peak

    var body: some View {
        EditorialSection(title: String(localized: "Kế hoạch hôm nay"), icon: "scope", color: Theme.amber) {
            if let target = plan.strain {
                HStack(alignment: .center, spacing: 10) {
                    HandSketch(kind: .courtBall, size: 48)
                    Text("Vận động nên nhắm").font(.subheadline)
                    Spacer(minLength: 8)
                    Text("\(Int(target.lowerBound))–\(Int(target.upperBound))").font(.heading(.title2, weight: .semibold).monospacedDigit())
                }
                bar(target)
                Text(progress(target)).font(.footnote).foregroundStyle(Theme.muted)
            } else {
                EmptyHint(text: String(localized: "Chưa có Hồi phục hôm nay nên app chưa gợi ý mức Vận động."))
            }
            Divider().overlay(Theme.line)
            if let scheduled = plan.schedule(for: sleepMode, strain: strain), let wake = plan.usualWake {
                Choice(selection: $sleepMode, options: SleepMode.allCases.map { ($0, $0.label) })
                HStack(alignment: .center, spacing: 10) {
                    HandSketch(kind: .sleepMoon, size: 48)
                    Text("Lên giường lúc").font(.subheadline)
                    Spacer(minLength: 8)
                    Text(Self.clock(scheduled.bed)).font(.heading(.title2, weight: .semibold).monospacedDigit())
                }
                Text("Chế độ \(sleepMode.label): ngủ \(Format.duration(scheduled.need)) (có tính phụ tải Vận động) để dậy khoảng \(Self.clock(wake)).").font(.footnote).foregroundStyle(Theme.muted)
                if let countdown = bedtimeCountdown(scheduled.bed) {
                    Text(countdown)
                        .font(.system(.caption, weight: .semibold).monospacedDigit())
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

    static func clock(_ minutes: Double) -> String { Format.clock(hour: (minutes / 60 + 24).truncatingRemainder(dividingBy: 24)) }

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
