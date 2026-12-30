import SwiftUI

/// Ảnh dọc 1080 × 1920 của một ngày.
struct ShareCard: View {
    static let size = CGSize(width: 360, height: 640)
    let report: DayReport
    let hero: Beast
    let looks: [Beast: Look]
    var isDark = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                HStack(spacing: 6) {
                    HandSketch(kind: .cherry, size: 20)
                    Text("Helio Hub").fontWeight(.bold)
                }
                Spacer()
                Text(report.day.formatted(.dateTime.day().month(.wide).year().locale(Language.locale))).foregroundStyle(Theme.muted)
            }
            .font(.system(size: 13))
            ZStack {
                SkyView(hour: hour)
                Canvas { context, size in
                    context.fill(Path(CGRect(x: 0, y: size.height - 26, width: size.width, height: 26)), with: .color(Theme.slab))
                    hero.draw(in: context, look: looks[hero] ?? Look(), feet: CGPoint(x: size.width / 2, y: size.height - 24), pixel: 13, stride: 0.1)
                }
            }
            .environment(\.colorScheme, .dark)
            .frame(height: 236)
            .doubleFrame()
            Text(headline).font(.heading(size: 27, weight: .bold)).tracking(-0.4).lineLimit(2).minimumScaleFactor(0.8)
            HStack(spacing: 0) {
                ForEach(Beast.allCases) { beast in
                    VStack(alignment: .leading, spacing: 1) {
                        Text(beast.stat).font(.system(size: 12)).foregroundStyle(Theme.muted)
                        Text(beast.score(in: report).map { "\(Int($0.rounded()))" } ?? "–")
                            .font(.heading(size: 27, weight: .semibold).monospacedDigit()).foregroundStyle(beast.body)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            heart
            HStack {
                fact(String(localized: "Ngủ"), report.sleep.map { Format.duration($0.asleepMinutes) })
                Spacer()
                fact("HRV", Format.number(report.hrv.value).map { "\($0) ms" })
                Spacer()
                fact(String(localized: "Nhịp nghỉ"), Format.number(report.daily.restingHR).map { "\($0) bpm" })
            }
        }
        .padding(24)
        .foregroundStyle(Theme.ink)
        .frame(width: Self.size.width, height: Self.size.height)
        .background {
            ZStack {
                isDark ? Theme.slab : Theme.paper
                PaperGrain()
            }
        }
        .overlay { Rectangle().inset(by: 9).strokeBorder(Theme.ink) }
        .overlay { Rectangle().inset(by: 12).strokeBorder(Theme.ink) }
        .environment(\.colorScheme, isDark ? .dark : .light)
        .dynamicTypeSize(.large)
    }

    private var headline: String {
        guard let score = hero.score(in: report) else { return String(localized: "Một ngày cùng \(hero.name).") }
        return String(localized: "\(hero.stat) \(Int(score.rounded())) trên 100.")
    }

    /// Trời của mỗi linh thú: sáng sớm cho hồi phục, trưa cho năng lượng, chiều cho vận động, đêm cho giấc ngủ.
    private var hour: Double {
        switch hero {
        case .phoenix: 6.4
        case .qilin: 11
        case .dragon: 17.6
        case .turtle: 22
        }
    }

    private var heart: some View {
        VStack(alignment: .leading, spacing: 3) {
            Canvas { context, size in
                let marks = report.pulse
                guard let low = marks.map(\.bpm).min(), let high = marks.map(\.bpm).max(), high > low else { return }
                var line = Path(), run: Int?
                for m in marks {
                    let p = CGPoint(x: m.hour / 24 * size.width, y: size.height - 2 - (m.bpm - low) / (high - low) * (size.height - 4))
                    if m.run == run { line.addLine(to: p) } else { line.move(to: p) }
                    run = m.run
                }
                context.stroke(line, with: .color(Theme.heart), style: StrokeStyle(lineWidth: 1.6, lineJoin: .round))
            }
            .frame(maxHeight: .infinity)
            Text(report.heart.map { "Nhịp tim cả ngày, \(Int($0.low.bpm.rounded()))–\(Int($0.peak.bpm.rounded())) bpm" } ?? "Chưa có nhịp tim")
                .font(.system(size: 12)).foregroundStyle(Theme.muted)
        }
    }

    private func fact(_ label: String, _ value: String?) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label).font(.system(size: 12)).foregroundStyle(Theme.muted)
            Text(value ?? String(localized: "Chưa có")).font(.system(size: 14, weight: .semibold))
        }
    }

    @MainActor static func render<V: View>(_ view: V) -> Image? {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 3
        renderer.isOpaque = true
        return renderer.uiImage.map(Image.init(uiImage:))
    }
}

/// Lời nhắn buổi sáng để đăng Story 1080 × 1920. Mặc định không ghi số đo nào.
struct MorningShareCard: View {
    let note: MorningNote
    let day: Date
    let look: Look
    var showsNumbers = false
    var isDark = false

    var body: some View {
        let beast = note.reason.beast
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                HStack(spacing: 6) {
                    HandSketch(kind: .cherry, size: 20)
                    Text("Helio Hub").fontWeight(.bold)
                }
                Spacer()
                Text(day.formatted(.dateTime.day().month(.wide).locale(Language.locale))).foregroundStyle(Theme.muted)
            }
            .font(.system(size: 13))
            ZStack {
                SkyView(hour: 6.4)
                Canvas { context, size in
                    context.fill(Path(CGRect(x: 0, y: size.height - 34, width: size.width, height: 34)), with: .color(Theme.slab))
                    beast.draw(in: context, look: look, feet: CGPoint(x: size.width / 2, y: size.height - 32), pixel: 16, stride: 0.1)
                }
            }
            .environment(\.colorScheme, .dark)
            .frame(maxHeight: .infinity)
            .doubleFrame()
            Text(showsNumbers ? note.why : note.reason.mood)
                .font(.heading(size: showsNumbers ? 26 : 36, weight: .bold)).tracking(-0.4).lineLimit(4).minimumScaleFactor(0.7)
                .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 3) {
                Text("\(beast.name) rủ mình").font(.system(size: 14)).foregroundStyle(Theme.muted)
                Text(note.reason.task).font(.system(size: 19, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(28)
        .foregroundStyle(Theme.ink)
        .frame(width: ShareCard.size.width, height: ShareCard.size.height)
        .background {
            ZStack {
                isDark ? Theme.slab : Theme.paper
                PaperGrain()
            }
        }
        .overlay { Rectangle().inset(by: 9).strokeBorder(Theme.ink) }
        .overlay { Rectangle().inset(by: 12).strokeBorder(Theme.ink) }
        .environment(\.colorScheme, isDark ? .dark : .light)
        .dynamicTypeSize(.large)
    }
}

/// Biên lai phòng đo 1080 × 1920: mã vạch 24h nhịp tim + dấu mộc linh thú + 4 điểm số.
struct ReceiptCard: View {
    let report: DayReport
    let hero: Beast
    let looks: [Beast: Look]
    var isDark = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("HELIO HUB // PHIẾU ĐO").font(.system(size: 13, weight: .bold).monospacedDigit())
                    Text(report.day.formatted(.dateTime.weekday(.wide).day().month(.defaultDigits).year().locale(Language.locale)))
                        .font(.system(size: 11).monospacedDigit()).foregroundStyle(Theme.muted)
                }
                Spacer()
                Canvas { context, size in
                    hero.draw(in: context, look: looks[hero] ?? Look(), feet: CGPoint(x: size.width / 2, y: size.height), pixel: 3, stride: 0.1)
                }
                .frame(width: 52, height: 46)
                .overlay { Rectangle().strokeBorder(Theme.ink, lineWidth: 1) }
            }
            dashedLine
            VStack(spacing: 8) {
                ForEach(Beast.allCases) { b in
                    HStack {
                        Text(b.stat.uppercased())
                        Spacer()
                        Text(b.score(in: report).map { "\(Int($0.rounded())) / 100" } ?? "CHƯA CÓ")
                            .fontWeight(.bold).foregroundStyle(b.body)
                    }
                    .font(.system(size: 14).monospacedDigit())
                }
            }
            dashedLine
            VStack(spacing: 6) {
                receiptRow(String(localized: "NGỦ THỰC"), report.sleep.map { Format.duration($0.asleepMinutes) } ?? "—")
                receiptRow(String(localized: "HRV ĐÊM"), Format.number(report.hrv.value).map { "\($0) ms (\(report.hrv.isRMSSD ? "RMSSD" : "SDNN"))" } ?? "—")
                receiptRow(String(localized: "NHỊP NGHỈ"), Format.number(report.daily.restingHR).map { "\($0) bpm" } ?? "—")
                receiptRow(String(localized: "ĐỈNH TIM"), Format.number(report.peakHR).map { "\($0) bpm" } ?? "—")
                receiptRow(String(localized: "ĐỘ ĐỀU SRI"), Format.number(report.regularity) ?? "—")
            }
            dashedLine
            VStack(alignment: .leading, spacing: 6) {
                Text("MÃ VẠCH NHỊP TIM 24 GIỜ").font(.system(size: 11, weight: .bold).monospacedDigit()).foregroundStyle(Theme.muted)
                barcode
                    .frame(height: 110)
                HStack {
                    Text("00:00"); Spacer(); Text("06:00"); Spacer(); Text("12:00"); Spacer(); Text("18:00"); Spacer(); Text("24:00")
                }
                .font(.system(size: 10).monospacedDigit()).foregroundStyle(Theme.muted)
            }
            Spacer(minLength: 0)
            dashedLine
            HStack {
                Text("DẤU MỘC: \(hero.name.uppercased())")
                Spacer()
                Text("LOCAL · NO CLOUD")
                    .padding(.horizontal, 5).padding(.vertical, 2)
                    .overlay { Rectangle().strokeBorder(Theme.ink.opacity(0.6), lineWidth: 0.8) }
            }
            .font(.system(size: 10).monospacedDigit()).foregroundStyle(Theme.muted)
        }
        .padding(24)
        .foregroundStyle(Theme.ink)
        .frame(width: ShareCard.size.width, height: ShareCard.size.height)
        .background {
            ZStack {
                isDark ? Theme.slab : Theme.paper
                PaperGrain()
            }
        }
        .overlay { Rectangle().inset(by: 9).strokeBorder(Theme.ink) }
        .overlay { Rectangle().inset(by: 12).strokeBorder(Theme.ink) }
        .environment(\.colorScheme, isDark ? .dark : .light)
        .dynamicTypeSize(.large)
    }

    private var dashedLine: some View {
        Rectangle().fill(.clear).frame(height: 1)
            .overlay {
                Path { p in p.move(to: .zero); p.addLine(to: CGPoint(x: 312, y: 0)) }
                    .stroke(Theme.ink.opacity(0.45), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
            }
    }

    private func receiptRow(_ k: String, _ v: String) -> some View {
        HStack {
            Text(k).foregroundStyle(Theme.muted)
            Spacer()
            Text(v).fontWeight(.semibold)
        }
        .font(.system(size: 12).monospacedDigit())
    }

    private var barcode: some View {
        Canvas { context, size in
            let hours = report.hourly
            let known = hours.compactMap { $0 }
            let lo = (known.min() ?? 45) - 5, hi = max(lo + 20, (known.max() ?? 120) + 5)
            let w = size.width / 24
            for i in 0..<24 {
                guard let bpm = hours[i] else {
                    context.fill(Path(CGRect(x: Double(i) * w + 1, y: size.height - 3, width: max(1, w - 2), height: 3)), with: .color(Theme.line))
                    continue
                }
                let frac = max(0.08, min(1, (bpm - lo) / (hi - lo)))
                let h = frac * size.height
                let barW = max(2, (w - 2) * (0.45 + 0.55 * frac))
                context.fill(Path(CGRect(x: Double(i) * w + (w - barW) / 2, y: size.height - h, width: barW, height: h)), with: .color(Theme.ink))
            }
        }
    }
}

/// Phiếu tổng kết 7 ngày 1080 × 1920: cột ngủ 7 đêm + HRV/RHR/Strain trung bình + tổng buổi tập + hồi phục TB.
struct WeeklyDigestCard: View {
    let reports: [DayReport]
    let hero: Beast
    let looks: [Beast: Look]
    var isDark = false

    private var week: [DayReport] { Array(reports.suffix(7)) }
    private var avgSleep: Double? { Stats.mean(week.compactMap { $0.sleep?.asleepMinutes }) }
    private var avgRecovery: Double? { Stats.mean(week.compactMap(\.scores.recovery)) }
    private var avgHRV: Double? { Stats.mean(week.compactMap(\.hrv.value)) }
    private var avgRHR: Double? { Stats.mean(week.compactMap(\.daily.restingHR)) }
    private var avgStrain: Double? { Stats.mean(week.compactMap(\.scores.strain)) }
    private var workouts: [WorkoutEntry] { week.flatMap(\.workouts) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        HandSketch(kind: .cherry, size: 20)
                        Text("HELIO HUB // TỔNG KẾT 7 NGÀY").font(.system(size: 13, weight: .bold).monospacedDigit())
                    }
                    Text(spanLabel).font(.system(size: 11).monospacedDigit()).foregroundStyle(Theme.muted)
                }
                Spacer()
                Canvas { context, size in
                    hero.draw(in: context, look: looks[hero] ?? Look(), feet: CGPoint(x: size.width / 2, y: size.height), pixel: 3, stride: 0.1)
                }
                .frame(width: 52, height: 46)
                .overlay { Rectangle().strokeBorder(Theme.ink, lineWidth: 1) }
            }
            Text(headline).font(.heading(size: 24, weight: .bold)).tracking(-0.3).lineLimit(2).minimumScaleFactor(0.8)
            sleepBars
            HStack(spacing: 0) {
                metric(String(localized: "HRV TB"), Format.number(avgHRV).map { "\($0) ms" }, Theme.recovery)
                metric(String(localized: "NHỊP NGHỈ"), Format.number(avgRHR).map { "\($0) bpm" }, Theme.heart)
                metric(String(localized: "STRAIN TB"), Format.number(avgStrain), Theme.strain)
            }
            VStack(spacing: 6) {
                row(String(localized: "BUỔI TẬP TRONG TUẦN"), workouts.isEmpty ? String(localized: "Chưa có") : String(localized: "\(workouts.count) buổi · \(Format.duration(workouts.reduce(0) { $0 + $1.minutes }))"))
                row(String(localized: "NGỦ TRUNG BÌNH"), avgSleep.map(Format.duration) ?? String(localized: "Chưa có"))
                row(String(localized: "HỒI PHỤC TB"), Format.number(avgRecovery).map { "\($0) / 100" } ?? String(localized: "Chưa có"))
            }
            Spacer(minLength: 0)
            HStack {
                Text("DẤU MỘC: \(hero.name.uppercased())")
                Spacer()
                Text("LOCAL · NO CLOUD")
                    .padding(.horizontal, 5).padding(.vertical, 2)
                    .overlay { Rectangle().strokeBorder(Theme.ink.opacity(0.6), lineWidth: 0.8) }
            }
            .font(.system(size: 10).monospacedDigit()).foregroundStyle(Theme.muted)
        }
        .padding(24)
        .foregroundStyle(Theme.ink)
        .frame(width: ShareCard.size.width, height: ShareCard.size.height)
        .background {
            ZStack {
                isDark ? Theme.slab : Theme.paper
                PaperGrain()
            }
        }
        .overlay { Rectangle().inset(by: 9).strokeBorder(Theme.ink) }
        .overlay { Rectangle().inset(by: 12).strokeBorder(Theme.ink) }
        .environment(\.colorScheme, isDark ? .dark : .light)
        .dynamicTypeSize(.large)
    }

    private var spanLabel: String {
        guard let first = week.first?.day, let last = week.last?.day else { return String(localized: "7 ngày gần nhất") }
        let fmt = Date.FormatStyle().day().month(.defaultDigits).locale(Language.locale)
        return "\(first.formatted(fmt)) – \(last.formatted(fmt))"
    }

    private var headline: String {
        if let sleep = avgSleep {
            return String(localized: "Ngủ trung bình \(Format.duration(sleep)) trong 7 đêm.")
        }
        return String(localized: "Nhịp sống 7 ngày cùng \(hero.name).")
    }

    private var sleepBars: some View {
        let nights = week.map { ($0.day, $0.sleep?.asleepMinutes ?? 0) }
        let maxMin = max(540.0, nights.map(\.1).max() ?? 480)
        return VStack(alignment: .leading, spacing: 6) {
            Text("GIẤC NGỦ 7 ĐÊM (MỐC 7G30)").font(.system(size: 10, weight: .bold).monospacedDigit()).foregroundStyle(Theme.muted)
            ZStack(alignment: .bottomLeading) {
                GeometryReader { geo in
                    let yGoal = geo.size.height * (1 - 450.0 / maxMin)
                    Path { p in
                        p.move(to: CGPoint(x: 0, y: yGoal))
                        p.addLine(to: CGPoint(x: geo.size.width, y: yGoal))
                    }
                    .stroke(Theme.ink.opacity(0.35), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                }
                HStack(alignment: .bottom, spacing: 8) {
                    ForEach(Array(nights.enumerated()), id: \.offset) { _, item in
                        VStack(spacing: 4) {
                            Spacer(minLength: 0)
                            Rectangle()
                                .fill(item.1 > 0 ? Theme.sleep : Theme.line)
                                .frame(height: max(3, CGFloat(item.1 / maxMin) * 110))
                            Text(item.0.formatted(.dateTime.weekday(.narrow).locale(Language.locale)))
                                .font(.system(size: 10).monospacedDigit()).foregroundStyle(Theme.muted)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
            .frame(height: 132)
        }
        .padding(12)
        .overlay { Rectangle().strokeBorder(Theme.line) }
    }

    private func metric(_ label: String, _ value: String?, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.system(size: 10).monospacedDigit()).foregroundStyle(Theme.muted)
            Text(value ?? "–").font(.system(size: 18, weight: .bold).monospacedDigit()).foregroundStyle(value == nil ? Theme.muted : color)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func row(_ k: String, _ v: String) -> some View {
        HStack {
            Text(k).foregroundStyle(Theme.muted)
            Spacer()
            Text(v).fontWeight(.semibold)
        }
        .font(.system(size: 11).monospacedDigit())
    }
}

struct ShareSheet: View {
    private enum Style: String, CaseIterable { case morning, card, receipt, week }

    let report: DayReport
    /// Chỉ có khi đang xem hôm nay.
    var note: MorningNote?
    @Environment(DashboardViewModel.self) private var model
    @Environment(\.looks) private var looks
    @Environment(\.dismiss) private var dismiss
    @State private var hero: Beast?
    @State private var picked: Style?
    @State private var showsNumbers = false
    @State private var isDark = false

    var body: some View {
        let hero = hero ?? Beast.allCases.max { ($0.score(in: report) ?? -1) < ($1.score(in: report) ?? -1) } ?? .phoenix
        let window = model.reports.filter { $0.day <= report.day }
        let style = picked ?? (note == nil ? .card : .morning)
        let days: [(value: Style, label: String)] = [(.card, String(localized: "Thẻ ngày")), (.receipt, String(localized: "Biên lai")), (.week, String(localized: "7 ngày"))]
        let image: Image? = switch style {
        case .morning: note.flatMap { ShareCard.render(MorningShareCard(note: $0, day: report.day, look: looks[$0.reason.beast] ?? Look(), showsNumbers: showsNumbers, isDark: isDark)) }
        case .card: ShareCard.render(ShareCard(report: report, hero: hero, looks: looks, isDark: isDark))
        case .receipt: ShareCard.render(ReceiptCard(report: report, hero: hero, looks: looks, isDark: isDark))
        case .week: ShareCard.render(WeeklyDigestCard(reports: window.isEmpty ? [report] : window, hero: hero, looks: looks, isDark: isDark))
        }
        VStack(spacing: 12) {
            HStack {
                Text("Chia sẻ").font(.heading(.title3, weight: .bold))
                Spacer()
                Button { dismiss() } label: { Image(systemName: "xmark").boxed() }.buttonStyle(.plain).accessibilityLabel("Đóng")
            }
            Choice(selection: Binding { style } set: { picked = $0 }, options: (note == nil ? [] : [(.morning, String(localized: "Buổi sáng"))]) + days)
            Choice(selection: $isDark, options: [(false, String(localized: "Giấy sáng")), (true, String(localized: "Espresso tối"))])
            if let image {
                image.resizable().scaledToFit().frame(maxHeight: .infinity).accessibilityLabel("Ảnh xem trước")
            }
            if style == .morning {
                Choice(selection: $showsNumbers, options: [(false, String(localized: "Ẩn số đo")), (true, String(localized: "Hiện số đo"))])
            } else {
                HStack(spacing: -1) {
                    ForEach(Beast.allCases) { b in
                        Button { self.hero = b } label: { Text(b.name).frame(maxWidth: .infinity).boxed(b == hero) }
                            .buttonStyle(.plain).accessibilityAddTraits(b == hero ? .isSelected : [])
                    }
                }
            }
            if let image {
                ShareLink(item: image, preview: SharePreview("Helio Hub", image: image)) {
                    Label("Lưu hoặc gửi ảnh", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity).boxed(true)
                }
                .buttonStyle(.plain)
            }
            Text(style == .morning && !showsNumbers ? String(localized: "Ảnh này không ghi số đo nào. App chỉ tạo ảnh trên máy, bạn chọn gửi cho ai.")
                : String(localized: "Ảnh có số đo sức khỏe của bạn. App chỉ tạo ảnh trên máy, bạn chọn gửi cho ai.")).font(.footnote).foregroundStyle(Theme.muted).multilineTextAlignment(.center)
        }
        .padding(20)
        .foregroundStyle(Theme.ink)
        .background { Theme.background }
    }
}
