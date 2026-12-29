import SwiftUI

/// Ghi nhật ký hôm nay ngay trên Home: ba thói quen hay ghi nhất, "Không có gì", và lối sang trang đầy đủ.
struct QuickLog: View {
    let onOpenJournal: () -> Void
    @Environment(DashboardViewModel.self) private var model

    var body: some View {
        let logged = model.habits(on: model.today), habits = model.frequentHabits
        let hidden = (logged ?? []).subtracting(habits).count + model.customHabits(on: model.today).count
        VStack(alignment: .leading, spacing: 8) {
            Text("Hôm nay có gì?").font(.subheadline.weight(.semibold)).accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(habits) { h in
                    let isOn = logged?.contains(h) == true
                    chip(h.name, h.icon, isOn: isOn) {
                        // Bỏ ô cuối cùng là chưa ghi, không phải "không có gì".
                        let next = (logged ?? []).symmetricDifference([h])
                        model.log(next.isEmpty && hidden == 0 ? nil : next, on: model.today)
                    }
                }
                let isNothing = logged == [] && hidden == 0
                chip(String(localized: "Không có gì"), "circle.slash", isOn: isNothing) { model.log(isNothing ? nil : [], on: model.today) }
                    .disabled(hidden > 0)
                    .opacity(hidden > 0 ? 0.4 : 1)
                Button(action: onOpenJournal) { label(hidden > 0 ? String(localized: "Thêm (\(hidden))") : String(localized: "Thêm…"), "square.and.pencil", isOn: false) }
                    .accessibilityHint("Mở nhật ký đầy đủ")
            }
            .buttonStyle(.plain)
            Text(logged == nil ? "Chạm những gì đã có, kể cả khi không có gì." : "Đã ghi. App sẽ so với số đo sáng mai.")
                .font(.footnote).foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .sensoryFeedback(.selection, trigger: logged)
    }

    private func chip(_ text: String, _ icon: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) { label(text, icon, isOn: isOn) }.accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private func label(_ text: String, _ icon: String, isOn: Bool) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
            Text(text).multilineTextAlignment(.leading)
        }
        .font(.footnote.weight(.semibold))
        .lineLimit(2).minimumScaleFactor(0.8)
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity, minHeight: 48)
        .foregroundStyle(isOn ? Theme.paper : Theme.ink)
        .background(isOn ? Theme.ink : .clear)
        .overlay { Rectangle().strokeBorder(Theme.ink) }
        .contentShape(.rect)
    }
}
