import CoreTransferable
import SwiftUI
import UniformTypeIdentifiers

struct JournalView: View {
    @Environment(DashboardViewModel.self) private var model
    @State private var picked: Date?
    @State private var habit = Habit.coffee
    @State private var selectedCustom: String?
    @State private var pendingDeleteCustom: String?
    @State private var newHabitText = ""

    private var day: Date { picked.flatMap { week.contains($0) ? $0 : nil } ?? model.today }
    private var week: [Date] { model.days.suffix(7) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                HStack(alignment: .top, spacing: 12) {
                    Statement(head: day == model.today ? String(localized: "Hôm nay của bạn?") : String(localized: "\(name(day)) của bạn?"), rest: String(localized: "Chạm những gì đã có. App so với số đo sáng hôm sau."))
                    HandSketch(kind: .journalPen, size: 64)
                        .padding(.top, 2)
                }
                .padding(.top, 8)
                strip
                if model.habits(on: day) != nil {
                    HStack(spacing: 10) {
                        HandSketch(kind: .cherry, size: 30)
                        Text("Đã nhận cherry nhật ký cho ngày này.")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Color(light: 0xC92A3E, dark: 0xEE4C62))
                        Spacer()
                    }
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .overlay { Rectangle().strokeBorder(Color(light: 0xC92A3E, dark: 0xEE4C62).opacity(0.5)) }
                }
                form
                results
                if model.journal.count > 0 {
                    ShareLink(item: JournalFile(csv: model.journal.csv), preview: SharePreview("Nhật ký Helio Hub")) {
                        Label("Xuất nhật ký", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity).boxed()
                    }
                    .buttonStyle(.plain)
                    EmptyHint(text: String(localized: "Nhật ký chỉ nằm trên iPhone này. Xóa app thì mất, nên hãy xuất ra tệp nếu muốn giữ."))
                }
            }
            .padding(.horizontal, 20).padding(.vertical, 16)
        }
        .scrollIndicators(.hidden)
        .coversStatusBar()
        .background { Theme.background }
    }

    private func name(_ day: Date) -> String {
        day.formatted(.dateTime.weekday(.wide).locale(Language.locale))
    }

    // MARK: Ghi

    private var strip: some View {
        HStack(spacing: -1) {
            ForEach(week, id: \.self) { d in
                let isOn = d == day, isLogged = model.habits(on: d) != nil
                Button { picked = d } label: {
                    VStack(spacing: 3) {
                        Text(d.formatted(.dateTime.weekday(.narrow).locale(Language.locale))).font(.caption2.weight(.medium))
                        Text(d.formatted(.dateTime.day())).font(.system(.callout, weight: .bold).monospacedDigit())
                        Image(systemName: "checkmark").font(.system(size: 9, weight: .black)).opacity(isLogged ? 1 : 0)
                    }
                    .frame(maxWidth: .infinity, minHeight: 60)
                    .foregroundStyle(isOn ? Theme.paper : Theme.ink)
                    .background(isOn ? Theme.ink : .clear)
                    .overlay { Rectangle().strokeBorder(isOn ? Theme.ink : Theme.line) }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(name(d)) ngày \(d.formatted(.dateTime.day()))\(isLogged ? String(localized: ", đã ghi") : "")")
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .sensoryFeedback(.selection, trigger: day)
    }

    private var form: some View {
        let logged = model.habits(on: day)
        let stressors: [Habit] = [.coffee, .alcohol, .lateMeal, .stress, .screen, .lateWorkout]
        let restorative: [Habit] = [.relax, .nap]
        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Yếu tố có thể làm giảm hồi phục").font(.caption).foregroundStyle(Theme.muted)
                VStack(spacing: -1) {
                    ForEach(stressors) { habitRow($0, logged: logged) }
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Phục hồi & nghỉ ngơi").font(.caption).foregroundStyle(Theme.muted)
                VStack(spacing: -1) {
                    ForEach(restorative) { habitRow($0, logged: logged) }
                    // Ngày "không có gì" cũng là dữ liệu: đó là nhóm để so.
                    Button { model.log(logged == [] ? nil : [], on: day) } label: {
                        row("circle.slash", String(localized: "Không có gì"), String(localized: "Vẫn cần ghi để có ngày so sánh"), isOn: logged == [])
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(logged == [] ? .isSelected : [])
                }
            }
            customSection
        }
        .sensoryFeedback(.selection, trigger: logged)
    }

    private var customSection: some View {
        let customs = model.journal.customNames
        let active = model.customHabits(on: day)
        return VStack(alignment: .leading, spacing: 8) {
            Text("Thói quen riêng của bạn").font(.caption).foregroundStyle(Theme.muted)
            if !customs.isEmpty {
                VStack(spacing: -1) {
                    ForEach(customs, id: \.self) { name in
                        let isOn = active.contains(name)
                        HStack(spacing: 0) {
                            Button { model.toggleCustomHabit(name, on: day) } label: {
                                row("tag", name, isOn ? String(localized: "Đã chọn") : String(localized: "Chạm để ghi"), isOn: isOn)
                            }
                            .buttonStyle(.plain)
                            Button {
                                pendingDeleteCustom = name
                            } label: {
                                Image(systemName: "trash").font(.footnote).foregroundStyle(Theme.muted)
                                    .frame(width: 44, height: 50)
                                    .overlay { Rectangle().strokeBorder(Theme.ink) }
                                    .contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Xóa thói quen \(name)")
                        }
                    }
                }
                .confirmationDialog(
                    pendingDeleteCustom.map { String(localized: "Xóa \"\($0)\"?") } ?? "",
                    isPresented: Binding(get: { pendingDeleteCustom != nil }, set: { if !$0 { pendingDeleteCustom = nil } }),
                    titleVisibility: .visible
                ) {
                    Button("Xóa thói quen", role: .destructive) {
                        if let name = pendingDeleteCustom {
                            if selectedCustom == name { selectedCustom = nil }
                            model.removeCustomHabit(name)
                        }
                        pendingDeleteCustom = nil
                    }
                    Button("Hủy", role: .cancel) { pendingDeleteCustom = nil }
                } message: {
                    Text("Các ngày đã ghi thói quen này cũng sẽ bị xóa khỏi lịch sử.")
                }
            }
            HStack(spacing: 8) {
                TextField("Thêm (VD: Magnesium, Giãn cơ, Tắm lạnh)", text: $newHabitText)
                    .font(.subheadline)
                    .padding(.horizontal, 12).frame(minHeight: 44)
                    .overlay { Rectangle().strokeBorder(Theme.line) }
                    .submitLabel(.done)
                    .onSubmit(addCustom)
                Button(action: addCustom) {
                    Text("Thêm").boxed(!newHabitText.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                .buttonStyle(.plain)
                .disabled(newHabitText.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
    }

    private func addCustom() {
        let trimmed = newHabitText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        model.addCustomHabit(trimmed)
        newHabitText = ""
    }

    private func habitRow(_ h: Habit, logged: Set<Habit>?) -> some View {
        let isOn = logged?.contains(h) == true
        return Button {
            // Bỏ ô cuối cùng là chưa ghi, không phải "không có gì".
            let next = (logged ?? []).symmetricDifference([h])
            model.log(next.isEmpty ? nil : next, on: day)
        } label: {
            row(h.icon, h.name, h.rule, isOn: isOn)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private func row(_ icon: String, _ name: String, _ rule: String, isOn: Bool) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).frame(width: 24)
            Text(name).font(.subheadline.weight(.semibold))
            Spacer(minLength: 4)
            Text(rule).font(.footnote).opacity(0.75)
        }
        .lineLimit(1).minimumScaleFactor(0.8)
        .padding(.horizontal, 14)
        .frame(minHeight: 50)
        .foregroundStyle(isOn ? Theme.paper : Theme.ink)
        .background(isOn ? Theme.ink : .clear)
        .overlay { Rectangle().strokeBorder(Theme.ink) }
        .contentShape(.rect)
    }

    // MARK: Kết quả

    private var clearHighlights: [(habit: Habit, outcome: Outcome, effect: Effect)] {
        Habit.allCases.flatMap { h in
            Outcome.allCases.compactMap { o in
                let e = model.effect(of: h, on: o)
                return e.isClear ? (h, o, e) : nil
            }
        }
    }

    private var results: some View {
        let highlights = clearHighlights
        return Block(title: String(localized: "Điều gì đi kèm"), note: String(localized: "Trung bình sáng hôm sau của những ngày có và không có thói quen, trong 90 ngày. Đi kèm không có nghĩa là gây ra: ngày tập nặng hay đi chơi cũng làm số thay đổi.")) {
            if !highlights.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Tác động rõ nhất với bạn").font(.caption.weight(.semibold)).foregroundStyle(Theme.amber)
                    ForEach(Array(highlights.prefix(4).enumerated()), id: \.offset) { _, item in
                        HStack {
                            Text("\(item.habit.name) → \(item.outcome.name)").font(.footnote)
                            Spacer(minLength: 8)
                            if let d = item.effect.difference {
                                Text(difference(d, item.outcome))
                                    .font(.system(.footnote, weight: .bold).monospacedDigit())
                            }
                        }
                    }
                }
                .padding(12)
                .overlay { Rectangle().strokeBorder(Theme.amber) }
            }
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    ForEach(Habit.allCases) { h in
                        let isOn = selectedCustom == nil && h == habit
                        Button { selectedCustom = nil; habit = h } label: { Text(h.name).boxed(isOn) }
                            .buttonStyle(.plain).accessibilityAddTraits(isOn ? .isSelected : [])
                    }
                    ForEach(model.journal.customNames, id: \.self) { name in
                        let isOn = selectedCustom == name
                        Button { selectedCustom = name } label: { Text(name).boxed(isOn) }
                            .buttonStyle(.plain).accessibilityAddTraits(isOn ? .isSelected : [])
                    }
                }
            }
            .scrollIndicators(.hidden)
            VStack(spacing: 0) {
                ForEach(Outcome.allCases) { o in
                    let eff = selectedCustom.map { model.effect(ofCustom: $0, on: o) } ?? model.effect(of: habit, on: o)
                    result(o, eff)
                }
            }
        }
    }

    private func result(_ outcome: Outcome, _ e: Effect) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(outcome.name).font(.subheadline.weight(.semibold))
                Spacer(minLength: 8)
                if let d = e.difference {
                    Text(difference(d, outcome)).font(.headline.monospacedDigit()).foregroundStyle(e.isClear ? Theme.ink : Theme.muted)
                } else {
                    Text("Chưa đủ").font(.subheadline).foregroundStyle(Theme.muted)
                }
            }
            HStack {
                if let a = Stats.mean(e.with), let b = Stats.mean(e.without), e.isReady {
                    Text("Có \(number(a, outcome)) (\(e.with.count) đêm), không \(number(b, outcome)) (\(e.without.count) đêm)")
                    Spacer(minLength: 4)
                    Text(e.isClear ? "Khác rõ" : "Có thể ngẫu nhiên")
                } else {
                    Text("Có \(e.with.count) đêm, không \(e.without.count) đêm. Mỗi bên cần \(Effect.minNights).")
                }
            }
            .font(.footnote).foregroundStyle(Theme.muted)
        }
        .monospacedDigit()
        .padding(.vertical, 12)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 1) }
        .accessibilityElement(children: .combine)
    }

    private func number(_ x: Double, _ o: Outcome) -> String { o.unit == String(localized: "phút") ? Format.hoursMinutes(x) : Format.number(x) ?? "" }
    private func difference(_ d: Double, _ o: Outcome) -> String { o.formatDelta(d) }
}

private struct JournalFile: Transferable {
    let csv: String
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .commaSeparatedText) { Data($0.csv.utf8) }.suggestedFileName("nhat-ky-helio.csv")
    }
}
