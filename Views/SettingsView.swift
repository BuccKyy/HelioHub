import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(DashboardViewModel.self) private var model
    @AppStorage("appearance") private var appearance = Appearance.light
    @AppStorage(Season.key, store: Shared.defaults) private var festive = true
    @AppStorage("showsBeasts") private var showsBeasts = true
    @AppStorage("appLock") private var appLock = false
    @AppStorage(Onboarding.key) private var needsOnboarding = false
    @AppStorage("wearableDevice") private var wearableDevice = WearableDevice.helioStrap
    @AppStorage("playerName") private var playerName = ""
    @AppStorage("avatarRevision") private var avatarRevision = 0
    @State private var avatarItem: PhotosPickerItem?
    @State private var showAdvanced = false

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    Text("Cài đặt").font(.heading(.title, weight: .bold))
                        .frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader)
                    StatCard(title: String(localized: "Nguồn dữ liệu")) {
                        Choice(selection: $model.source, options: [(.mock, String(localized: "Dữ liệu mẫu")), (.live, "Apple Health")])
                            .disabled(!HealthKitProvider.isAvailable)
                        Text("Thiết bị đang đeo").font(.subheadline)
                        ScrollView(.horizontal) {
                            HStack(spacing: -1) {
                                ForEach(WearableDevice.allCases) { d in
                                    Button { wearableDevice = d } label: { Text(d.label).boxed(wearableDevice == d) }
                                        .buttonStyle(.plain)
                                        .accessibilityAddTraits(wearableDevice == d ? .isSelected : [])
                                }
                            }
                        }
                        .scrollIndicators(.hidden)
                        EmptyHint(text: HealthKitProvider.isAvailable
                            ? wearableDevice.syncHint
                            : String(localized: "Thiết bị này không có Apple Health."))
                        Button { needsOnboarding = true } label: { Text("Xem lại hướng dẫn").frame(maxWidth: .infinity).boxed() }
                            .buttonStyle(.plain)
                    }
                    EditorialSection(title: String(localized: "Giao diện")) {
                        Choice(selection: $appearance, options: Appearance.allCases.map { ($0, $0.label) })
                        HStack {
                            Text("Ngôn ngữ").font(.subheadline)
                            Spacer(minLength: 8)
                            // iOS giữ ngôn ngữ của từng app, nên đổi ở đó thì widget và thông báo cũng đổi theo.
                            Button { URL(string: UIApplication.openSettingsURLString).map { UIApplication.shared.open($0) } } label: {
                                Label(String(Language.isVietnamese ? "Tiếng Việt" : "English"), systemImage: "globe").boxed()
                            }
                            .buttonStyle(.plain)
                            .accessibilityHint("Mở Cài đặt của iPhone để đổi ngôn ngữ")
                        }
                        Text("Áo lễ hội").font(.subheadline)
                        Choice(selection: $festive, options: [(true, String(localized: "Mặc")), (false, String(localized: "Cất đi"))])
                        EmptyHint(text: String(localized: "Giáng sinh: app và widget mặc suốt tháng 12. Tết: vườn cherry mặc từ một tuần trước mùng 1 tới hết mùng 7."))
                        Text("Linh thú").font(.subheadline)
                        Choice(selection: $showsBeasts, options: [(true, String(localized: "Hiện")), (false, String(localized: "Ẩn"))])
                        EmptyHint(text: String(localized: "Ẩn linh thú và sân 3D để tiết kiệm pin. Nếu iPhone đang bật Giảm chuyển động thì chúng đứng yên."))
                    }
                    ReminderCard()
                    EditorialSection(title: String(localized: "Riêng tư")) {
                        HStack {
                            Text("Khóa bằng Face ID / mật mã").font(.subheadline)
                            Spacer(minLength: 8)
                            Choice(selection: $appLock, options: [(true, String(localized: "Bật")), (false, String(localized: "Tắt"))]).frame(width: 140)
                        }
                        HStack(alignment: .center, spacing: 14) {
                            HandSketch(kind: .lockBook, size: 56)
                            EmptyHint(text: String(localized: "Khi rời app, màn hình đa nhiệm luôn được che bằng giấy ngà trống. Bật khóa để đòi Face ID hoặc mật mã mỗi khi quay lại."))
                        }
                    }
                    EditorialSection(title: String(localized: "Chỉ số của bạn")) {
                        CountRow(label: String(localized: "Nhịp tim tối đa"), unit: "bpm", value: $model.maxHR, range: 150...220)
                        if let higher = model.higherMaxHR {
                            EmptyHint(text: String(localized: "Vòng đã ghi từ \(higher) bpm trở lên ở hai ngày khác nhau, cao hơn mức đang đặt."))
                            Button { model.maxHR = higher } label: { Text("Đổi thành \(higher) bpm").frame(maxWidth: .infinity).boxed() }.buttonStyle(.plain)
                        }
                        EmptyHint(text: String(localized: "Dùng để chia 5 vùng nhịp tim khi tính Vận động. Mặc định \(DashboardViewModel.defaultMaxHR) là ước tính theo tuổi 23 (208 − 0,7 × tuổi); nếu bạn từng đo được số cao hơn thì đặt theo số đó."))
                    }
                    EditorialSection(title: String(localized: "Hồ sơ")) {
                        TextField("Tên hiển thị", text: $playerName)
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
                        EmptyHint(text: String(localized: "Ảnh đại diện chỉ lưu cục bộ trên máy này và không sao lưu lên đám mây."))
                    }
                    DisclosureGroup(isExpanded: $showAdvanced) {
                        VStack(spacing: 16) {
                            if model.source == .live, wearableDevice.supportsDirectStrap { StrapSection() }
                            PDFExport()
                            BackupCard()
                        }
                        .padding(.top, 12)
                    } label: {
                        Text("Nâng cao & Dữ liệu")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.ink)
                    }
                    .padding(14)
                    .overlay { Rectangle().strokeBorder(Theme.line) }
                    EditorialSection(title: String(localized: "Ủng hộ dự án")) {
                        HStack(alignment: .center, spacing: 14) {
                            CherryArt(form: .golden, size: 40)
                            EmptyHint(text: String(localized: "Helio Hub miễn phí và mã nguồn mở. Góp một ly cà phê trên Ko-fi để đạt mục tiêu $99/năm Apple Developer, đưa app lên TestFlight và App Store."))
                        }
                        if let url = URL(string: "https://ko-fi.com/bucckyy") {
                            Link(destination: url) {
                                Label(String(localized: "Mời ly cà phê trên Ko-fi"), systemImage: "cup.and.saucer.fill")
                                    .frame(maxWidth: .infinity)
                                    .boxed(true)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 16)
            }
            .scrollIndicators(.hidden)
            .coversStatusBar()
            .scrollDismissesKeyboard(.interactively)
            .background { Theme.background }
            .toolbar(.hidden, for: .navigationBar)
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
        EditorialSection(title: String(localized: "Sao lưu cục bộ")) {
            HStack(spacing: 8) {
                Button(action: startExport) { Label("Xuất JSON", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity).boxed() }
                Button { isImporting = true } label: { Label("Khôi phục", systemImage: "square.and.arrow.down").frame(maxWidth: .infinity).boxed() }
            }
            .buttonStyle(.plain)
            MetricRow(label: String(localized: "Lần sao lưu gần nhất"), value: lastBackupText)
            if let message {
                Text(message).font(.footnote).foregroundStyle(isError ? Theme.strain : Theme.muted)
            }
            HStack(alignment: .center, spacing: 14) {
                HandSketch(kind: .localPhone, size: 58)
                EmptyHint(text: String(localized: "Lưu lịch sử, nhật ký, kỷ lục, linh thú, nhịp tối đa và dữ liệu đã đọc từ vòng thành một tệp JSON để giữ lại nếu lỡ xóa app. Tệp có số đo sức khỏe và không mã hóa, nên cất ở nơi riêng tư. Không có khóa vòng hay dữ liệu gốc Apple Health."))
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
                (isError, message) = (false, String(localized: "Đã xuất tệp sao lưu JSON."))
            case .failure(let error):
                (isError, message) = (true, String(localized: "Không xuất được: \(error.localizedDescription)"))
            }
        }
        .fileImporter(isPresented: $isImporting, allowedContentTypes: [.json]) { result in
            switch result {
            case .success(let url):
                Task { await restore(from: url) }
            case .failure(let error):
                (isError, message) = (true, String(localized: "Không mở được tệp: \(error.localizedDescription)"))
            }
        }
    }

    private var lastBackupText: String? {
        guard lastBackup > 0 else { return nil }
        let date = Date(timeIntervalSince1970: lastBackup)
        return String(localized: "\(Format.clock(date)) ngày \(date.formatted(.dateTime.day().month(.defaultDigits).locale(Language.locale)))")
    }

    private func startExport() {
        do {
            exportDoc = BackupDocument(data: try LocalBackup.encode(from: .standard, strap: StrapData.forBackup()))
            isExporting = true
            isError = false
            message = nil
        } catch {
            (isError, message) = (true, String(localized: "Không tạo được sao lưu: \(error.localizedDescription)"))
        }
    }

    private func restore(from url: URL) async {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url)
            if let saved = try LocalBackup.restore(data, into: .standard) { try await strap.restore(saved) }
            await model.reloadAfterRestore()
            (isError, message) = (false, String(localized: "Đã khôi phục dữ liệu từ sao lưu."))
        } catch {
            (isError, message) = (true, String(localized: "Khôi phục thất bại: \(error.localizedDescription)"))
        }
    }
}

private struct ReminderCard: View {
    @State private var isBlocked = false
    @AppStorage(Reminders.Kind.morning.key) private var remindsMorning = false
    @AppStorage(Reminders.morningKey) private var morningMinute = Reminders.morningDefault

    private var morningTime: Binding<Date> {
        Binding {
            Calendar.current.date(bySettingHour: morningMinute / 60, minute: morningMinute % 60, second: 0, of: Date()) ?? Date()
        } set: {
            let at = Calendar.current.dateComponents([.hour, .minute], from: $0)
            morningMinute = (at.hour ?? 7) * 60 + (at.minute ?? 0)
        }
    }

    var body: some View {
        EditorialSection(title: String(localized: "Nhắc nhở")) {
            ForEach(Reminders.Kind.allCases) { kind in
                ReminderRow(kind: kind, isBlocked: $isBlocked)
                if kind == .morning, remindsMorning {
                    DatePicker("Giờ nhắc buổi sáng", selection: morningTime, displayedComponents: .hourAndMinute).font(.subheadline)
                }
            }
            if isBlocked {
                EmptyHint(text: String(localized: "iPhone đang chặn thông báo của Helio Hub. Mở Cài đặt của iPhone → Thông báo → Helio Hub để cho phép, rồi bật lại ở đây."))
            }
            HStack(alignment: .center, spacing: 14) {
                HandSketch(kind: .bellTag, size: 56)
                EmptyHint(text: String(localized: "Nhắc buổi sáng vào giờ bạn chọn, nhắc lên giường trước 30 phút, nhắc ghi nhật ký lúc \(Reminders.journalHour):00 nếu chưa ghi, nhắc trước khi app hết hạn 24 giờ và 3 giờ, và nhắc sao lưu lúc \(Reminders.backupHour):00 Chủ nhật nếu gần đây chưa sao lưu. Mở app ít nhất mỗi tuần một lần để lời nhắc được hẹn tiếp."))
            }
            if let expiry = Reminders.expiry {
                MetricRow(label: String(localized: "Bản cài này dùng được đến"), value: String(localized: "\(Format.clock(expiry)) ngày \(expiry.formatted(.dateTime.day().month(.defaultDigits).locale(Language.locale)))"))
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
            Choice(selection: Binding(get: { isOn }, set: change), options: [(true, String(localized: "Bật")), (false, String(localized: "Tắt"))]).frame(width: 140)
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
            Text("\(value)").fontWeight(.semibold).monospacedDigit()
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
