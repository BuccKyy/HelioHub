import SwiftUI

/// Linh thú gợi ý một việc nhỏ; chạm để đánh dấu đã làm, chạm lại để bỏ.
struct MorningCard: View {
    let note: MorningNote
    @Environment(DashboardViewModel.self) private var model
    @Environment(\.showsBeasts) private var showsBeasts
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var cheers = 0

    var body: some View {
        // Đã làm rồi thì giữ đúng việc ấy, dù số đo trong ngày có đổi.
        let done = model.careDone, reason = done ?? note.reason, beast = reason.beast
        Button {
            model.toggleCare(reason)
            if done == nil { cheers += 1 }
        } label: {
            HStack(spacing: 14) {
                if showsBeasts {
                    BeastPortrait(beast: beast, look: model.looks[beast] ?? Look(), pixel: 4, isGuarding: reason.isRest && done == nil)
                        .overlay(alignment: .topTrailing) {
                            if reason.isRest, done == nil { Image(systemName: "zzz").font(.caption.weight(.bold)).foregroundStyle(Theme.muted) }
                        }
                        .keyframeAnimator(initialValue: 0.0, trigger: reduceMotion ? 0 : cheers) { view, lift in
                            view.offset(y: -lift)
                        } keyframes: { _ in
                            KeyframeTrack { for hop in [12.0, 0, 8, 0] { CubicKeyframe(hop, duration: 0.14) } }
                        }
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(done != nil ? (showsBeasts ? String(localized: "\(beast.name) cảm ơn bạn!") : String(localized: "Đã làm hôm nay"))
                        : showsBeasts ? String(localized: "\(beast.name) rủ bạn") : String(localized: "Việc nhỏ hôm nay"))
                        .font(.footnote).foregroundStyle(Theme.muted)
                    Text(reason.task).font(.headline).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: done == nil ? "circle" : "checkmark.circle.fill")
                    .font(.title2).foregroundStyle(done == nil ? Theme.ink : Theme.recovery)
                    .contentTransition(.symbolEffect(.replace))
            }
            .padding(14)
            .foregroundStyle(Theme.ink)
            .overlay { Rectangle().strokeBorder(Theme.ink) }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(done == nil ? [] : .isSelected)
        .accessibilityHint(done == nil ? "Chạm hai lần khi đã làm xong" : "Chạm hai lần để bỏ đánh dấu")
        .sensoryFeedback(.success, trigger: cheers)
    }
}
