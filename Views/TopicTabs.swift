import SwiftUI

/// Khung chung của tab Ngủ và Tim: tên tab, dải chọn ngày, rồi tới nội dung của ngày đang xem.
struct TopicPage<Content: View>: View {
    let title: String
    @ViewBuilder let content: (DayReport) -> Content
    @Environment(DashboardViewModel.self) private var model

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    TopicHeader(title: title)
                    if let report = model.report {
                        content(report)
                    } else {
                        EmptyHint(text: String(localized: "Chưa có số đo. Mở Zepp để đồng bộ, rồi kéo xuống làm mới."))
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 16)
            }
            .scrollIndicators(.hidden)
            .coversStatusBar()
            .refreshable { await model.refresh() }
            .background { Theme.background }
            .toolbar(.hidden, for: .navigationBar)
        }
    }
}

struct TopicHeader: View {
    let title: String
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title).font(.heading(.title, weight: .bold)).accessibilityAddTraits(.isHeader)
            DayStrip()
        }
    }
}

struct SleepTab: View {
    @Environment(DashboardViewModel.self) private var model

    /// Đêm này so với trung bình 28 ngày; cần ít nhất 7 đêm có số.
    private func compare(_ asleep: Double) -> String {
        let nights = model.trend(.asleep, last: 28).map(\.value)
        guard nights.count >= History.minNights, let mean = Stats.mean(nights) else { return "" }
        let gap = Int((asleep - mean).rounded()), text = Format.duration(Double(abs(gap)))
        return abs(gap) < 10 ? String(localized: "Ngủ lâu như mọi đêm.") : gap > 0 ? String(localized: "Lâu hơn thường ngày \(text).") : String(localized: "Ít hơn thường ngày \(text).")
    }

    var body: some View {
        TopicPage(title: String(localized: "Ngủ")) { report in
            if let sleep = report.sleep, let verdict = report.sleepVerdict {
                Statement(head: "\(verdict).", rest: compare(sleep.asleepMinutes))
            }
            NavigationLink { SleepDetailView() } label: { SleepCard(report: report) }
                .buttonStyle(.plain)
                .accessibilityHint("Mở chi tiết giấc ngủ")
            TopicTrends(topic: .sleep)
        }
    }
}

struct HeartTab: View {
    @Environment(DashboardViewModel.self) private var model

    var body: some View {
        TopicPage(title: String(localized: "Tim")) { report in
            let text = report.restingStatement
            Statement(head: text.head, rest: text.rest)
            HeartCard(report: report, isToday: model.isToday, maxHR: model.maxHR)
            NavigationLink { ScoreDetailView(beast: .phoenix) } label: { RecoveryCard(report: report) }
                .buttonStyle(.plain)
                .accessibilityHint("Mở cách tính Hồi phục")
            BodySignalsCard(signals: model.bodySignals)
            if let oxygen = report.daily.breathing.first, oxygen.value != nil {
                Block(title: String(localized: "Oxy trong máu"), note: String(localized: "Trung bình trong đêm.")) {
                    RangeRow(metric: oxygen, color: Theme.heart)
                }
            }
            TopicTrends(topic: .heart)
        }
    }
}

/// Một ô trên Home: một số, một câu ngắn. Chạm thì sang tab cùng tên.
struct TopicTile: View {
    let title: String
    let icon: String
    let color: Color
    let value: String?
    var unit = ""
    let word: String
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 5) {
                    Image(systemName: icon).foregroundStyle(color)
                    Text(title).fontWeight(.semibold)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.caption2.weight(.semibold)).foregroundStyle(Theme.muted)
                }
                .font(.footnote)
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(value ?? "–").font(.heading(.title, weight: .semibold).monospacedDigit())
                    if value != nil, !unit.isEmpty { Text(unit).font(.caption).foregroundStyle(Theme.muted) }
                }
                .lineLimit(1).minimumScaleFactor(0.6)
                Text(word).font(.footnote).foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(10)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .foregroundStyle(Theme.ink)
            .overlay { Rectangle().strokeBorder(Theme.ink) }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel("\(title): \(value.map { "\($0) \(unit)" } ?? String(localized: "Chưa có")), \(word)")
    }
}

extension DayReport {
    /// Ngưỡng 75 là mốc "đêm ngủ tốt" sẵn có của app; 50 là lựa chọn của app.
    var sleepVerdict: String? {
        scores.sleep.map { $0 >= 75 ? String(localized: "Ngủ tốt") : $0 >= 50 ? String(localized: "Ngủ tạm ổn") : String(localized: "Ngủ chưa đủ") }
    }

    /// Lệch dưới 3 nhịp so với mức nền thì coi là như thường.
    var restingVerdict: String {
        guard let resting = daily.restingHR else { return String(localized: "Chưa có nhịp nghỉ") }
        guard let base = rhrBaseline else { return String(localized: "Nhịp nghỉ") }
        let gap = resting.rounded() - base.rounded()
        return gap >= 3 ? String(localized: "Nghỉ, cao hơn thường") : gap <= -3 ? String(localized: "Nghỉ, thấp hơn thường") : String(localized: "Nghỉ, như thường")
    }

    var restingStatement: (head: String, rest: String) {
        guard let resting = daily.restingHR else { return (String(localized: "Chưa có nhịp tim nghỉ."), "") }
        let head = String(localized: "Nhịp tim nghỉ \(Int(resting.rounded())) bpm.")
        guard let rhrBaseline else { return (head, String(localized: "Cần ít nhất 3 ngày để so với mức nền của bạn.")) }
        let base = Int(rhrBaseline.rounded()), gap = Int(resting.rounded()) - base
        return (head, gap == 0 ? String(localized: "Bằng mức nền của bạn.") : gap > 0 ? String(localized: "Cao hơn mức nền \(gap) nhịp (\(base) bpm).") : String(localized: "Thấp hơn mức nền \(-gap) nhịp (\(base) bpm)."))
    }
}
