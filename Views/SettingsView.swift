import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(DashboardViewModel.self) private var model
    @AppStorage("appearance") private var appearance = Appearance.light
    @AppStorage(Season.key, store: Shared.defaults) private var festive = true
    @AppStorage("showsBeasts") private var showsBeasts = true
    @AppStorage("appLock") private var appLock = false
    @AppStorage("playerName") private var playerName = ""
    @AppStorage("playerBuild") private var playerBuild = "Basketball Build"
    @AppStorage("avatarRevision") private var avatarRevision = 0
    @State private var avatarItem: PhotosPickerItem?

    var body: some View {
        @Bindable var model = model
        ScrollView {
            VStack(spacing: 24) {
                Text("Cài đặt").font(.system(.title, weight: .bold))
                    .frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader)
                StatCard(title: "Nguồn dữ liệu") {
                    Choice(selection: $model.source, options: [(.mock, "Dữ liệu mẫu"), (.live, "Apple Health")])
                        .disabled(!HealthKitProvider.isAvailable)
                    EmptyHint(text: HealthKitProvider.isAvailable
                        ? "Apple Health chỉ được đọc và mọi phép tính chạy trên iPhone. Đổi quyền trong Sức khỏe → ảnh hồ sơ → Ứng dụng → Helio Hub."
                        : "Thiết bị này không có Apple Health.")
                }
                if model.source == .live { StrapSection() }
                EditorialSection(title: "Giao diện") {
                    Choice(selection: $appearance, options: Appearance.allCases.map { ($0, $0.label) })
                    Text("Áo Giáng sinh").font(.subheadline)
                    Choice(selection: $festive, options: [(true, "Mặc"), (false, "Cất đi")])
                    EmptyHint(text: "Tự mặc cho app và widget suốt tháng 12, tự cất từ ngày 1 tháng 1.")
                    Text("Linh thú").font(.subheadline)
                    Choice(selection: $showsBeasts, options: [(true, "Hiện"), (false, "Ẩn")])
                    EmptyHint(text: "Ẩn linh thú và sân 3D để tiết kiệm pin. Nếu iPhone đang bật Giảm chuyển động thì chúng đứng yên.")
                }
                EditorialSection(title: "Riêng tư") {
                    HStack {
                        Text("Khóa bằng Face ID / mật mã").font(.subheadline)
                        Spacer(minLength: 8)
                        Choice(selection: $appLock, options: [(true, "Bật"), (false, "Tắt")]).frame(width: 140)
                    }
                    HStack(alignment: .center, spacing: 14) {
                        HandSketch(kind: .lockBook, size: 56)
                        EmptyHint(text: "Khi rời app, màn hình đa nhiệm luôn được che bằng giấy ngà trống. Bật khóa để đòi Face ID hoặc mật mã mỗi khi quay lại.")
                    }
                }
                BackupCard()
                ReminderCard()
                EditorialSection(title: "Chỉ số của bạn") {
                    CountRow(label: "Nhịp tim tối đa", unit: "bpm", value: $model.maxHR, range: 150...220)
                    if let higher = model.higherMaxHR {
                        EmptyHint(text: "Vòng đã ghi từ \(higher) bpm trở lên ở hai ngày khác nhau, cao hơn mức đang đặt.")
                        Button { model.maxHR = higher } label: { Text("Đổi thành \(higher) bpm").frame(maxWidth: .infinity).boxed() }.buttonStyle(.plain)
                    }
                    EmptyHint(text: "Dùng để chia 5 vùng nhịp tim khi tính Strain. Mặc định \(DashboardViewModel.defaultMaxHR) là ước tính theo tuổi 23 (208 − 0,7 × tuổi); nếu bạn từng đo được số cao hơn thì đặt theo số đó.")
                    Divider().overlay(Theme.line)
                    CountRow(label: "Cấp độ nhân vật", value: $model.level, range: 1...99)
                }
                EditorialSection(title: "Hồ sơ nhân vật") {
                    TextField("Tên hiển thị", text: $playerName)
                        .font(.subheadline)
                        .padding(.horizontal, 12).frame(minHeight: 40)
                        .overlay { Rectangle().strokeBorder(Theme.line) }
                    TextField("Môn chính / Build", text: $playerBuild)
                        .font(.subheadline)
                        .padding(.horizontal, 12).frame(minHeight: 40)
                        .overlay { Rectangle().strokeBorder(Theme.line) }
                    HStack(spacing: 8) {
                        PhotosPicker(selection: $avatarItem, matching: .images) {
                            Label("Chọn ảnh đại diện", systemImage: "photo").frame(maxWidth: .infinity).boxed()
                        }
                        if FileManager.default.fileExists(atPath: PlayerHeader.avatarURL.path) {
                            Button {
                                try? FileManager.default.removeItem(at: PlayerHeader.avatarURL)
                                avatarRevision += 1
                            } label: {
                                Text("Xóa ảnh").foregroundStyle(Theme.strain).boxed()
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    EmptyHint(text: "Ảnh đại diện chỉ lưu cục bộ trên máy này và không sao lưu lên đám mây.")
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 16)
        }
        .scrollIndicators(.hidden)
        .coversStatusBar()
        .scrollDismissesKeyboard(.interactively)
        .background { Theme.background }
        .onChange(of: model.maxHR) { Task { await model.rescore() } }
        .onChange(of: avatarItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let image = UIImage(data: data),
                   let jpeg = image.jpegData(compressionQuality: 0.8) {
                    let url = PlayerHeader.avatarURL
                    try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                    if (try? jpeg.write(to: url, options: [.atomic, .completeFileProtectionUnlessOpen])) != nil {
                        Shared.excludeFromBackup(url)
                        avatarRevision += 1
                    }
                }
                avatarItem = nil
            }
        }
    }
}

private struct BackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

private struct BackupCard: View {
    @Environment(DashboardViewModel.self) private var model
    @Environment(StrapSync.self) private var strap
    @AppStorage(LocalBackup.lastKey) private var lastBackup = 0.0
    @State private var isExporting = false
    @State private var isImporting = false
    @State private var exportDoc: BackupDocument?
    @State private var message: String?
    @State private var isError = false

    var body: some View {
        EditorialSection(title: "Sao lưu cục bộ") {
            HStack(spacing: 8) {
                Button(action: startExport) { Label("Xuất JSON", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity).boxed() }
                Button { isImporting = true } label: { Label("Khôi phục", systemImage: "square.and.arrow.down").frame(maxWidth: .infinity).boxed() }
            }
            .buttonStyle(.plain)
            MetricRow(label: "Lần sao lưu gần nhất", value: lastBackupText)
            if let message {
                Text(message).font(.footnote).foregroundStyle(isError ? Theme.strain : Theme.muted)
            }
            HStack(alignment: .center, spacing: 14) {
                HandSketch(kind: .localPhone, size: 58)
                EmptyHint(text: "Lưu lịch sử, nhật ký, kỷ lục, linh thú, nhịp tối đa và dữ liệu đã đọc từ vòng thành một tệp JSON để giữ lại nếu lỡ xóa app. Tệp có số đo sức khỏe và không mã hóa, nên cất ở nơi riêng tư. Không có khóa vòng hay dữ liệu gốc Apple Health.")
            }
        }
        .fileExporter(
            isPresented: $isExporting,
            document: exportDoc,
            contentType: .json,
            defaultFilename: "helio-hub-backup-\(DayKey.text(model.today, .current)).json"
        ) { result in
            switch result {
            case .success:
                lastBackup = Date().timeIntervalSince1970
                (isError, message) = (false, "Đã xuất tệp sao lưu JSON.")
            case .failure(let error):
                (isError, message) = (true, "Không xuất được: \(error.localizedDescription)")
            }
        }
        .fileImporter(isPresented: $isImporting, allowedContentTypes: [.json]) { result in
            switch result {
            case .success(let url):
                Task { await restore(from: url) }
            case .failure(let error):
                (isError, message) = (true, "Không mở được tệp: \(error.localizedDescription)")
            }
        }
    }

    private var lastBackupText: String? {
        guard lastBackup > 0 else { return nil }
        let date = Date(timeIntervalSince1970: lastBackup)
        return "\(Format.clock(date)) ngày \(date.formatted(.dateTime.day().month(.defaultDigits).locale(Locale(identifier: "vi_VN"))))"
    }

    private func startExport() {
        do {
            exportDoc = BackupDocument(data: try LocalBackup.encode(from: .standard, strap: StrapData.forBackup()))
            isExporting = true
            isError = false
            message = nil
        } catch {
            (isError, message) = (true, "Không tạo được sao lưu: \(error.localizedDescription)")
        }
    }

    private func restore(from url: URL) async {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url)
            if let saved = try LocalBackup.restore(data, into: .standard) { try await strap.restore(saved) }
            await model.reloadAfterRestore()
            (isError, message) = (false, "Đã khôi phục dữ liệu từ sao lưu.")
        } catch {
            (isError, message) = (true, "Khôi phục thất bại: \(error.localizedDescription)")
        }
    }
}

private struct ReminderCard: View {
    @State private var isBlocked = false

    var body: some View {
        EditorialSection(title: "Nhắc nhở") {
            ForEach(Reminders.Kind.allCases) { ReminderRow(kind: $0, isBlocked: $isBlocked) }
            if isBlocked {
                EmptyHint(text: "iPhone đang chặn thông báo của Helio Hub. Mở Cài đặt của iPhone → Thông báo → Helio Hub để cho phép, rồi bật lại ở đây.")
            }
            HStack(alignment: .center, spacing: 14) {
                HandSketch(kind: .bellTag, size: 56)
                EmptyHint(text: "Nhắc lên giường trước 30 phút, nhắc ghi nhật ký lúc \(Reminders.journalHour):00 nếu chưa ghi, nhắc trước khi app hết hạn 24 giờ và 3 giờ, và nhắc sao lưu lúc \(Reminders.backupHour):00 Chủ nhật nếu gần đây chưa sao lưu. Mở app ít nhất mỗi tuần một lần để lời nhắc được hẹn tiếp.")
            }
            if let expiry = Reminders.expiry {
                MetricRow(label: "Bản cài này dùng được đến", value: "\(Format.clock(expiry)) ngày \(expiry.formatted(.dateTime.day().month(.defaultDigits).locale(Locale(identifier: "vi_VN"))))")
            }
        }
    }
}

private struct ReminderRow: View {
    let kind: Reminders.Kind
    @Binding var isBlocked: Bool
    @AppStorage private var isOn: Bool

    init(kind: Reminders.Kind, isBlocked: Binding<Bool>) {
        self.kind = kind
        _isBlocked = isBlocked
        _isOn = AppStorage(wrappedValue: false, kind.key)
    }

    var body: some View {
        HStack {
            Text(kind.label).font(.subheadline)
            Spacer(minLength: 8)
            Choice(selection: Binding(get: { isOn }, set: change), options: [(true, "Bật"), (false, "Tắt")]).frame(width: 140)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(kind.label)
    }

    private func change(_ wanted: Bool) {
        guard wanted else { isOn = false; return }
        Task {
            // iOS chỉ hỏi một lần; đã từ chối thì trả về sai ngay.
            isOn = await Reminders.ask()
            isBlocked = !isOn
        }
    }
}

/// Chọn một trong vài mục, các ô vuông liền nhau.
struct Choice<Value: Hashable>: View {
    @Binding var selection: Value
    let options: [(value: Value, label: String)]

    var body: some View {
        HStack(spacing: -1) {
            ForEach(options, id: \.value) { option in
                let isOn = option.value == selection
                Button { selection = option.value } label: {
                    Text(option.label).frame(maxWidth: .infinity).boxed(isOn)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .sensoryFeedback(.selection, trigger: selection)
    }
}

private struct CountRow: View {
    let label: String
    var unit = ""
    @Binding var value: Int
    let range: ClosedRange<Int>

    var body: some View {
        HStack(spacing: 0) {
            Text(label).font(.subheadline)
            Spacer(minLength: 8)
            Text("\(value)").fontWeight(.semibold).fontDesign(.monospaced)
            if !unit.isEmpty { Text(" \(unit)").font(.footnote).foregroundStyle(Theme.muted) }
            HStack(spacing: -1) {
                step(-1, "minus")
                step(1, "plus")
            }
            .buttonRepeatBehavior(.enabled)
            .padding(.leading, 12)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue("\(value) \(unit)")
        .accessibilityAdjustableAction { change($0 == .increment ? 1 : -1) }
    }

    private func change(_ by: Int) { value = min(range.upperBound, max(range.lowerBound, value + by)) }

    private func step(_ by: Int, _ icon: String) -> some View {
        Button { change(by) } label: { Image(systemName: icon).frame(width: 16).boxed() }
            .buttonStyle(.plain)
            .disabled(!range.contains(value + by))
            .opacity(range.contains(value + by) ? 1 : 0.4)
    }
}
