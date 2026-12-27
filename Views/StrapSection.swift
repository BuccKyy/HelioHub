import SwiftUI
import UIKit

/// Mục "Đọc thẳng từ vòng" trong Cài đặt.
struct StrapSection: View {
    @Environment(DashboardViewModel.self) private var model
    @Environment(StrapSync.self) private var strap
    @State private var keyText = ""
    @State private var keyError: String?
    @State private var asksToForget = false
    @State private var copiedLog = false

    var body: some View {
        StatCard(title: String(localized: "Đọc thẳng từ vòng")) {
            if strap.hasKey { status } else { keyField }
            EmptyHint(text: strap.hasKey
                ? String(localized: "Giấc ngủ, HRV, nhịp thở, nhiệt độ da và nhịp tim lấy từ vòng; phần nào vòng không có thì dùng Apple Health. Lần đọc đầu có thể mất vài phút, hãy để app mở. App chỉ đọc, không đổi cài đặt của vòng. Đừng hủy ghép vòng trong Zepp vì khóa sẽ mất hiệu lực.")
                : String(localized: "Khóa gồm 32 ký tự, lấy từ tài khoản Zepp của bạn. Khóa chỉ được cất trong Keychain của iPhone này; hãy giữ kín như mật khẩu."))
        }
    }

    @ViewBuilder private var keyField: some View {
        SecureField("Dán khóa của vòng", text: $keyText)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .font(.subheadline)
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .overlay { Rectangle().strokeBorder(Theme.ink) }
            .onChange(of: keyText) { if !keyText.isEmpty { keyError = nil } }
        if let keyError {
            Label(keyError, systemImage: "exclamationmark.triangle.fill").font(.subheadline)
                .foregroundStyle(Theme.strain)
        }
        Button {
            let pasted = keyText
            keyError = strap.saveKey(pasted)
            keyText = ""
            if keyError == nil {
                // Xóa khóa khỏi clipboard nếu người dùng vừa dán vào từ clipboard.
                if UIPasteboard.general.string == pasted { UIPasteboard.general.items = [] }
                sync()
            }
        } label: {
            Text("Lưu khóa và kết nối").frame(maxWidth: .infinity).boxed(!keyText.isEmpty)
        }
        .buttonStyle(.plain)
        .disabled(keyText.isEmpty)
    }

    private var healthHRV: String {
        switch HealthHRV.known {
        case .rmssd: "RMSSD"
        case .sdnn: "SDNN"
        case nil: HealthHRV.comparedNights < HealthHRV.minNights ? String(localized: "Đã so \(HealthHRV.comparedNights)/\(HealthHRV.minNights) đêm") : String(localized: "Chưa rõ")
        }
    }

    @ViewBuilder private var status: some View {
        switch strap.state {
        case .syncing(let step):
            HStack(spacing: 10) {
                ProgressView()
                Text(step).font(.subheadline)
            }
        case .failed(let message):
            Label(message, systemImage: "exclamationmark.triangle.fill").font(.subheadline).foregroundStyle(Theme.strain)
        case .idle:
            if let last = strap.lastSync {
                MetricRow(label: String(localized: "Lần đọc gần nhất"), value: last.formatted(.dateTime.day().month().hour().minute().locale(Language.locale)))
            } else {
                Text("Đã lưu khóa, chưa đọc lần nào").font(.subheadline)
            }
        }
        if strap.lastSync != nil {
            MetricRow(label: String(localized: "Đã có"), value: String(localized: "\(strap.nights) đêm ngủ, \(strap.hrvDays) ngày HRV"))
        }
        if strap.lastSync != nil { MetricRow(label: String(localized: "HRV Zepp ghi vào Apple Health"), value: healthHRV) }
        if !strap.log.isEmpty || !strap.cursors.isEmpty {
            DisclosureGroup("Chi tiết lần đọc") {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(strap.log.enumerated()), id: \.offset) {
                        Text($1).font(.system(.caption, design: .monospaced)).monospacedDigit().foregroundStyle(Theme.muted)
                    }
                    if !strap.log.isEmpty {
                        Button {
                            UIPasteboard.general.string = strap.logText
                            copiedLog = true
                        } label: {
                            Label(copiedLog ? "Đã chép log" : "Chép log (chỉ số byte/giây)", systemImage: copiedLog ? "checkmark" : "doc.on.doc")
                                .font(.caption).boxed()
                        }
                        .buttonStyle(.plain)
                    }
                    if !strap.cursors.isEmpty {
                        Divider().overlay(Theme.line)
                        Text("Đặt lại mốc đọc theo loại").font(.caption).foregroundStyle(Theme.muted)
                        ScrollView(.horizontal) {
                            HStack(spacing: 6) {
                                ForEach(strap.cursors.keys.sorted(), id: \.self) { type in
                                    Button("Đọc lại \(type)") { strap.resetCursor(type) }
                                        .font(.system(.caption, design: .monospaced)).boxed()
                                        .buttonStyle(.plain)
                                }
                            }
                        }
                        .scrollIndicators(.hidden)
                    }
                }
                .padding(.top, 6)
            }
        }
        HStack(spacing: 8) {
            Button(action: sync) { Text("Đọc ngay").frame(maxWidth: .infinity).boxed(!isSyncing) }
                .disabled(isSyncing)
            Button { asksToForget = true } label: { Text("Xóa khóa").foregroundStyle(Theme.strain).boxed() }
            .confirmationDialog("Xóa khóa và dữ liệu đã đọc từ vòng?", isPresented: $asksToForget, titleVisibility: .visible) {
                Button("Xóa", role: .destructive) {
                    Task {
                        await strap.forget()
                        await model.refresh()
                    }
                }
            } message: {
                Text("App sẽ chỉ dùng Apple Health. Dữ liệu trên vòng và trong Zepp không bị ảnh hưởng.")
            }
        }
        .buttonStyle(.plain)
    }

    private var isSyncing: Bool { if case .syncing = strap.state { true } else { false } }

    private func sync() {
        Task { if await strap.sync() { await model.refresh() } }
    }
}
