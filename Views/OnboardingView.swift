import SwiftUI

/// Ba bước cho lần đầu mở app: chọn thiết bị, nối Apple Health, xem đã có gì. Chưa có dữ liệu vẫn vào được bằng dữ liệu mẫu.
struct OnboardingView: View {
    let onDone: () -> Void

    private enum Step: Int { case device = 1, health, result }

    @Environment(DashboardViewModel.self) private var model
    @Environment(LiveHeartMonitor.self) private var live
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("wearableDevice") private var device = WearableDevice.helioStrap
    @State private var step = Step.device
    @AccessibilityFocusState private var isTitleFocused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Bước \(step.rawValue)/3")
                    .font(.caption.monospacedDigit()).foregroundStyle(Theme.muted)
                switch step {
                case .device: deviceStep
                case .health: healthStep
                case .result: resultStep
                }
            }
            .frame(maxWidth: 560, alignment: .leading)
            .frame(maxWidth: .infinity)
            .padding(20)
            .id(step)
            .transition(.opacity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .coversStatusBar()
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 8) { buttons }
                .frame(maxWidth: 560)
                .padding(.horizontal, 20).padding(.vertical, 12)
                .frame(maxWidth: .infinity)
                .background(Theme.paper, ignoresSafeAreaEdges: .bottom)
                .overlay(alignment: .top) { Rectangle().fill(Theme.line).frame(height: 1) }
        }
        .background { Theme.background }
    }

    // MARK: Ba bước

    @ViewBuilder private var deviceStep: some View {
        LazyVGrid(columns: [GridItem(), GridItem()], spacing: 10) {
            ForEach(Beast.allCases, id: \.self) { beast in
                VStack(spacing: 4) {
                    BeastWalk(beast: beast, score: 70)
                    Text("\(beast.name) · \(beast.stat)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
        }
        .padding(14)
        .doubleFrame()
        title("Sống khỏe, bốn linh thú lớn lên")
        text("Giấc ngủ, hồi phục, vận động và năng lượng của bạn, mỗi thứ nuôi một con.")
        Text("Bạn đang đeo gì?").font(.headline).accessibilityAddTraits(.isHeader)
        VStack(spacing: -1) {
            ForEach(WearableDevice.allCases) { d in
                Button { device = d } label: {
                    HStack {
                        Text(d.label)
                        Spacer()
                        if device == d { Image(systemName: "checkmark") }
                    }
                    .boxed(device == d)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(device == d ? .isSelected : [])
            }
        }
        .sensoryFeedback(.selection, trigger: device)
    }

    @ViewBuilder private var healthStep: some View {
        title("Nối với Apple Health")
        text(device.setupHint)
        VStack(alignment: .leading, spacing: 14) {
            point("eye", "Chỉ đọc giấc ngủ, nhịp tim, HRV, buổi tập và vận động. Không ghi gì vào Apple Health.")
            point("iphone", "Dữ liệu ở lại trên iPhone. Không cần tài khoản, không có máy chủ.")
            point("checklist", "Ngay sau đây iPhone sẽ hỏi quyền. Mục nào không cho đọc thì điểm liên quan ghi Chưa có.")
        }
        .padding(18)
        .doubleFrame()
    }

    @ViewBuilder private var resultStep: some View {
        if let message = model.errorMessage {
            title("Chưa đọc được dữ liệu")
            text(message)
        } else if model.isLoading || model.reports.isEmpty {
            title("Đang đọc Apple Health")
            ProgressView().tint(Theme.ink).frame(maxWidth: .infinity).padding(.vertical, 40)
        } else if model.hasNoData {
            title("Chưa thấy dữ liệu nào")
            text(device.syncHint)
            text("Bạn có thể xem app bằng dữ liệu mẫu trước, rồi đổi lại trong Cài đặt.")
        } else {
            let found = [TrendMetric.asleep, .hrv, .restingHR].map { (metric: $0, days: model.trend($0, last: 28).count) }
            let isPartial = found.contains { $0.days == 0 }
            title(isPartial ? "Mới có một phần dữ liệu" : "Đã đọc được dữ liệu của bạn")
            VStack(spacing: 12) {
                ForEach(found, id: \.metric) { metric, days in
                    HStack {
                        Text(metric.name)
                        Spacer()
                        Text(days > 0 ? String(localized: "\(days) ngày") : String(localized: "Chưa có"))
                            .monospacedDigit().fontWeight(.semibold)
                            .foregroundStyle(days > 0 ? Theme.ink : Theme.muted)
                    }
                    .font(.subheadline)
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(18)
            .doubleFrame()
            if isPartial { text(device.setupHint) }
            text("Hồi phục cần \(Scoring.minBaselineDays) ngày HRV hoặc nhịp nghỉ để có mốc so sánh. Điểm nào thiếu số thì ghi Chưa có, app không đoán.")
        }
    }

    // MARK: Nút

    @ViewBuilder private var buttons: some View {
        switch step {
        case .device:
            if HealthKitProvider.isAvailable {
                button("Tiếp tục", isMain: true) { go(.health) }
                button("Xem trước bằng dữ liệu mẫu", action: useSample)
            } else {
                button("Xem bằng dữ liệu mẫu", isMain: true, action: useSample)
            }
        case .health:
            button("Tiếp tục", isMain: true) {
                go(.result)
                read()
            }
            button("Quay lại") { go(.device) }
        case .result:
            let isWaiting = model.errorMessage == nil && (model.isLoading || model.reports.isEmpty)
            if !isWaiting, model.errorMessage != nil || model.hasNoData {
                button("Xem bằng dữ liệu mẫu", isMain: true, action: useSample)
                HStack(spacing: 8) {
                    button("Đọc lại", action: read)
                    button("Vào app", action: onDone)
                }
            } else {
                button("Vào Helio Hub", isMain: true, action: onDone).disabled(isWaiting).opacity(isWaiting ? 0.4 : 1)
            }
        }
    }

    private func go(_ next: Step) {
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { step = next }
        isTitleFocused = true
    }

    /// Lần đọc đầu tiên cũng là lúc iPhone hỏi quyền Apple Health.
    private func read() {
        // Thiết bị khác thường không phát nhịp tim, nên khỏi hỏi quyền Bluetooth; vẫn bật lại được ở thẻ nhịp tim.
        if !device.supportsDirectStrap { live.setEnabled(false) }
        model.source = .live
        Task { await model.refresh() }
    }

    private func useSample() {
        model.source = .mock
        onDone()
    }

    // MARK: Mảnh dùng chung

    private func title(_ key: LocalizedStringKey) -> some View {
        Text(key).font(.heading(.title, weight: .bold))
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
            .accessibilityFocused($isTitleFocused)
    }

    private func text(_ key: LocalizedStringKey) -> some View { text(Text(key)) }
    @_disfavoredOverload private func text(_ string: String) -> some View { text(Text(string)) }
    private func text(_ content: Text) -> some View {
        content.font(.body).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
    }

    private func point(_ icon: String, _ key: LocalizedStringKey) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: icon).frame(minWidth: 22).accessibilityHidden(true)
            Text(key).font(.subheadline).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func button(_ key: LocalizedStringKey, isMain: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(key).frame(maxWidth: .infinity).boxed(isMain) }.buttonStyle(.plain)
    }
}
