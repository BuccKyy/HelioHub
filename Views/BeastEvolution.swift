import SwiftUI

private extension Growth {
    /// Phần đường đã đi tới dạng kế tiếp; nil khi đã là thần thú.
    func next(_ beast: Beast) -> (form: Int, have: Int, need: Int)? {
        let form = form(beast) + 1
        return form < Look.needs.count ? (form, total(beast), Look.needs[form]) : nil
    }
}

/// Linh thú đứng tại chỗ. Có `tint` thì chỉ còn cái bóng.
struct BeastPortrait: View {
    let beast: Beast
    let look: Look
    let pixel: Double
    var tint: Color?
    var isGuarding = false
    @State private var visible = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if tint == nil {
                CoreLoop(key: "\(beast) \(look.form) \(look.hasAura) \(scheme) \(Season.isOn)", speed: visible && !reduceMotion && !isGuarding ? 1 : 0) { layer, size, _ in
                    let body = BeastSprite.layer(beast, look, isDark: scheme == .dark, pixel: pixel, stepsPerSecond: 0.8)
                    body.position = CGPoint(x: size.width / 2, y: size.height)
                    layer.addSublayer(body)
                }
            } else {
                Canvas { context, size in
                    beast.draw(in: context, look: look, feet: CGPoint(x: size.width / 2, y: size.height), pixel: pixel, stride: 0, tint: tint)
                }
            }
        }
        .frame(width: 17 * pixel, height: 15 * pixel)
        .onVisible($visible)
        .accessibilityHidden(true)
    }
}

/// Số ngày đã tích trên số ngày cần, mỗi ngày một ô.
private struct DayPips: View {
    let have: Int
    let need: Int
    let color: Color

    var body: some View {
        HStack(spacing: need > 12 ? 1 : 2) {
            ForEach(0..<need, id: \.self) { i in Rectangle().fill(i < have ? color : Theme.track) }
        }
        .frame(height: 6)
        .accessibilityHidden(true)
    }
}

struct EvolutionCard: View {
    @Environment(DashboardViewModel.self) private var model
    @Environment(\.looks) private var looks

    var body: some View {
        let signals = model.bodySignals.state
        let isGuarding = signals == .alert || signals == .watch
        let challenge = model.weeklyChallenge
        EditorialSection(title: String(localized: "Tứ linh"), icon: "sparkles", color: Theme.amber) {
            HStack(alignment: .bottom, spacing: 10) {
                ForEach(Beast.allCases) { beast in
                    let look = looks[beast] ?? Look(), next = model.growth.next(beast)
                    VStack(spacing: 4) {
                        BeastPortrait(beast: beast, look: look, pixel: 4, isGuarding: isGuarding)
                        Text(beast.name).font(.subheadline.bold())
                        Text(mood(for: beast)).font(.caption2).foregroundStyle(Theme.muted)
                        DayPips(have: next?.have ?? 1, need: next?.need ?? 1, color: beast.body)
                    }
                    .lineLimit(1).minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .combine)
                    .accessibilityValue(next.map { "\($0.have) trên \($0.need) ngày" } ?? "")
                }
            }
            if isGuarding {
                EmptyHint(text: String(localized: "Tín hiệu đêm đang lệch khỏi mức quen — Tứ linh đang giữ thế nghỉ."))
            }
            Divider().overlay(Theme.line)
            HStack(spacing: 12) {
                Text("Tuần này").font(.caption).foregroundStyle(Theme.muted)
                Spacer(minLength: 4)
                Text("\(min(challenge.sleepNights, 4))/4 đêm ≥ 7,5h")
                Text("·").foregroundStyle(Theme.muted)
                Text("\(min(challenge.hardWorkouts, 2))/2 buổi V4–5")
            }
            .font(.caption.monospacedDigit())
            DetailLink(text: String(localized: "Xem tiến hóa"))
        }
    }

    private func mood(for beast: Beast) -> String {
        guard let report = model.report else { return Look.names[(looks[beast] ?? Look()).form] }
        switch beast {
        case .phoenix:
            guard let r = report.scores.recovery else { return String(localized: "Chờ nền") }
            return r >= 67 ? String(localized: "Sải cánh") : r >= 34 ? String(localized: "Ổn định") : String(localized: "Thu cánh")
        case .dragon:
            guard let s = report.scores.strain else { return String(localized: "Đang nghỉ") }
            return s >= 60 ? String(localized: "Rực lửa") : s >= 30 ? String(localized: "Ấm máy") : String(localized: "Khói nhẹ")
        case .qilin:
            guard let e = report.scores.energyCurrent else { return String(localized: "Chờ số") }
            return e >= 65 ? String(localized: "Sung sức") : e >= 35 ? String(localized: "Bền bỉ") : String(localized: "Tiết kiệm")
        case .turtle:
            if (model.sleepDebt?.minutes ?? 0) >= 300 { return String(localized: "Nợ ngủ 2 tuần") }
            guard let s = report.sleep?.asleepMinutes else { return String(localized: "Chưa ngủ") }
            return s >= 480 ? String(localized: "Lặn sâu") : s >= 450 ? String(localized: "Đủ giấc") : String(localized: "Ngủ ngắn")
        }
    }
}

struct EvolutionView: View {
    @Environment(DashboardViewModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var beast = Beast.phoenix
    @State private var visible = false

    var body: some View {
        let growth = model.growth, look = model.looks[beast] ?? Look()
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                Statement(head: "\(beast.name): \(Look.names[look.form].lowercased()).", rest: goal(growth))
                HStack(spacing: -1) {
                    ForEach(Beast.allCases) { b in
                        Button { beast = b } label: { Text(b.name).frame(maxWidth: .infinity).boxed(b == beast) }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(b == beast ? .isSelected : [])
                    }
                }
                VStack(spacing: 0) {
                    BeastStatue(beast: beast, look: look, isPlaying: visible && !reduceMotion)
                        .frame(height: 250)
                        .onVisible($visible)
                        .accessibilityElement()
                        .accessibilityLabel("\(beast.name) dạng \(Look.names[look.form]), hình 3D")
                    Text("Kéo ngang để xoay.").font(.footnote).foregroundStyle(Theme.muted).padding(.bottom, 16)
                }
                .frame(maxWidth: .infinity)
                .background(Theme.slab)
                .doubleFrame()
                .environment(\.colorScheme, .dark)
                path(growth)
                food(growth)
            }
            .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
        .background { Theme.background }
        .navigationTitle("Tứ linh")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .sensoryFeedback(.selection, trigger: beast)
    }

    private func goal(_ growth: Growth) -> String {
        growth.next(beast).map { String(localized: "Còn \($0.need - $0.have) ngày tốt nữa để thành \(Look.names[$0.form].lowercased()).") } ?? String(localized: "Đã đi hết đường tiến hóa.")
    }

    private func path(_ growth: Growth) -> some View {
        Block(title: String(localized: "Đường tiến hóa"), note: String(localized: "Chạm một dạng đã đạt để xem lại lúc tiến hóa. Dạng đã đạt thì không mất.")) {
            HStack(alignment: .bottom, spacing: 6) {
                ForEach(Look.names.indices, id: \.self) { form in
                    let isOwned = form <= growth.form(beast)
                    Button { model.evolutions.append(.init(beast: beast, form: form)) } label: {
                        VStack(spacing: 5) {
                            BeastPortrait(beast: beast, look: Look(form: form), pixel: 4.2, tint: isOwned ? nil : Theme.line)
                            Text(Look.names[form]).font(.caption.weight(form == growth.form(beast) ? .bold : .regular))
                            Text("\(Look.needs[form]) ngày").font(.caption).monospacedDigit().foregroundStyle(Theme.muted)
                        }
                        .lineLimit(1).minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .allowsHitTesting(isOwned && form > 0)
                    .accessibilityLabel("\(Look.names[form]), \(Look.needs[form]) ngày, \(isOwned ? String(localized: "đã đạt") : String(localized: "chưa đạt"))")
                }
            }
        }
    }

    private func food(_ growth: Growth) -> some View {
        let recent = growth.recent(beast, today: model.today)
        return Block(title: String(localized: "Thế nào là ngày tốt"), note: Growth.rule(beast) + " " + String(localized: "Làm việc nhỏ linh thú rủ cũng được tính.")) {
            HStack(spacing: 4) {
                ForEach(model.days, id: \.self) { day in
                    let isGood = growth.has(beast, on: day)
                    VStack(spacing: 4) {
                        Rectangle().fill(isGood ? beast.body : .clear).overlay { Rectangle().strokeBorder(isGood ? beast.body : Theme.line) }.frame(height: 22)
                        Text(day.formatted(.dateTime.day())).font(.caption2).monospacedDigit().foregroundStyle(Theme.muted)
                    }
                }
            }
            .accessibilityElement()
            .accessibilityLabel("\(model.days.filter { growth.has(beast, on: $0) }.count) ngày tốt trong 14 ngày qua")
            MetricRow(label: String(localized: "Tổng ngày tốt"), value: "\(growth.total(beast))")
            MetricRow(label: String(localized: "7 ngày gần nhất"), value: "\(recent)/\(Look.auraWindow)")
            EmptyHint(text: recent >= Look.auraDays
                ? String(localized: "Hào quang đang sáng. Nghỉ một hai ngày cũng không sao.")
                : String(localized: "Có \(Look.auraDays) ngày tốt trong 7 ngày là hào quang sáng, không cần liền nhau."))
        }
    }
}

/// Cảnh tiến hóa: bóng cũ và bóng mới thay nhau, rồi dạng mới hiện ra giữa các tia sáng.
struct EvolutionScene: View {
    let evolution: DashboardViewModel.Evolution
    let onDone: () -> Void
    @State private var start = Date()
    @State private var isRevealed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let suspense = 2.6

    var body: some View {
        let beast = evolution.beast, name = Look.names[evolution.form]
        VStack(spacing: 18) {
            Spacer()
            TimelineView(.animation(paused: reduceMotion)) { timeline in
                Canvas { context, size in
                    draw(in: context, size: size, t: reduceMotion ? Self.suspense + 9 : timeline.date.timeIntervalSince(start))
                }
            }
            .frame(height: 360)
            .accessibilityHidden(true)
            VStack(spacing: 6) {
                Text(isRevealed ? "\(beast.name) đã lên dạng \(name)" : "\(beast.name) đang tiến hóa").font(.heading(.title, weight: .bold))
                Text("Nhờ \(Look.needs[evolution.form]) ngày \(beast.stat) tốt.").foregroundStyle(Theme.muted).opacity(isRevealed ? 1 : 0)
            }
            .multilineTextAlignment(.center)
            Spacer()
            Button(action: onDone) { Text(isRevealed ? "Tiếp tục" : "Bỏ qua").frame(maxWidth: .infinity).boxed(isRevealed) }.buttonStyle(.plain)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(Theme.ink)
        .background { Theme.slab.ignoresSafeArea() }
        .environment(\.colorScheme, .dark)
        .statusBarHidden()
        .accessibilityAddTraits(.isModal)
        .sensoryFeedback(.success, trigger: isRevealed)
        .task {
            if !reduceMotion { try? await Task.sleep(for: .seconds(Self.suspense)) }
            withAnimation(.easeOut(duration: 0.3)) { isRevealed = true }
        }
    }

    private func draw(in context: GraphicsContext, size: CGSize, t: Double) {
        let beast = evolution.beast, pixel = 14.0
        let feet = CGPoint(x: size.width / 2, y: size.height - 70)
        let center = CGPoint(x: feet.x, y: feet.y - 6 * pixel)
        let gold = beast.color("G")
        guard t >= Self.suspense else {
            // Đổi bóng tối đa ba lần mỗi giây, để không thành đèn chớp.
            let isNew = t > 0.8 && Int((t - 0.8) * 3) % 2 == 0
            beast.draw(in: context, look: Look(form: isNew ? evolution.form : evolution.form - 1), feet: feet, pixel: pixel, stride: 0, tint: beast.body)
            // Ánh sáng tụ dần vào thân.
            for i in 0..<24 {
                let p = (t * 0.7 + Double(i) * 0.31).truncatingRemainder(dividingBy: 1), a = Double(i) * 2.4
                let r = 190 * (1 - p)
                context.fill(Path(CGRect(x: center.x + cos(a) * r - 3, y: center.y + sin(a) * r - 3, width: 6, height: 6)), with: .color(gold.opacity(p)))
            }
            return
        }
        let after = t - Self.suspense
        var rays = context
        rays.translateBy(x: center.x, y: center.y)
        rays.rotate(by: .radians(after * 0.15))
        for _ in 0..<12 {
            rays.rotate(by: .degrees(30))
            let reach = 230 * min(1, after * 2.5)
            rays.fill(Path { $0.addLines([.zero, CGPoint(x: reach, y: -17), CGPoint(x: reach, y: 17)]) }, with: .color(gold.opacity(0.13)))
        }
        for i in 0..<40 where after < 1.4 {
            let a = Double(i) * 2.4, r = (90 + Double(i * 37 % 130)) * (1 - pow(1 - after / 1.4, 3))
            let color = i % 2 == 0 ? gold : beast.body
            context.fill(
                Path(CGRect(x: center.x + cos(a) * r - 4, y: center.y + sin(a) * r - 4, width: 8, height: 8)), with: .color(color.opacity(1 - after / 1.4)))
        }
        let hop = after < 0.6 ? 34 * sin(.pi * after / 0.6) : 0
        beast.draw(in: context, look: Look(form: evolution.form, hasAura: true), feet: feet, pixel: pixel, stride: after * 0.8, lift: hop)
    }
}
