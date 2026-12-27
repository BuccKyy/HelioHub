import Foundation
import Observation

/// Đồng bộ thẳng từ vòng: nối, xác thực, đọc phần mới rồi ngắt. Chỉ chạy khi app đang mở.
@MainActor @Observable
final class StrapSync {
    enum State: Equatable {
        case idle
        case syncing(String)
        case failed(String)
    }

    private(set) var state = State.idle
    private(set) var hasKey: Bool
    private(set) var lastSync: Date?
    private(set) var nights = 0
    private(set) var hrvDays = 0
    private(set) var cursors: [UInt8: Date] = [:]
    /// Các bước của lần chạy gần nhất, để tìm lỗi. Không chứa khóa hay số đo.
    private(set) var log: [String] = []
    /// Văn bản gọn để chép gửi chẩn đoán (chỉ có loại dữ liệu, số byte, số giây).
    var logText: String { log.joined(separator: "\n") }

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var lastTry: Date?
    @ObservationIgnored private var task: Task<Bool, Never>?
    /// Đang đo sóng mạch; đọc lịch sử lúc này sẽ lẫn câu trả lời.
    @ObservationIgnored private var isMeasuring = false
    /// Vòng đã từ chối khóa: không tự thử lại cho tới khi người dùng yêu cầu.
    private var isRejected: Bool {
        get { defaults.bool(forKey: "strapRejected") }
        set { defaults.set(newValue, forKey: "strapRejected") }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        hasKey = StrapKey.load() != nil
        show(StrapData.load())
    }

    private func show(_ data: StrapData) {
        lastSync = data.lastSync
        nights = data.nights.count
        hrvDays = data.hrvByDay(.current).count
        cursors = data.cursors
    }

    /// Xóa mốc đọc tiếp của một loại bản ghi để lần đọc kế tiếp lấy lại từ đầu khoảng 28 ngày.
    func resetCursor(_ type: UInt8, file: URL? = nil) {
        var data = StrapData.load(from: file)
        data.cursors.removeValue(forKey: type)
        if (try? data.save(to: file)) != nil {
            show(data)
            log.append(String(localized: "Đã đặt lại mốc đọc loại \(type)"))
        }
    }

    /// Trả về lời báo lỗi, hoặc nil khi đã lưu.
    func saveKey(_ text: String) -> String? {
        guard let key = StrapKey.parse(text) else { return String(localized: "Khóa phải có đúng 32 ký tự 0–9 và a–f.") }
        guard StrapKey.save(key) else { return String(localized: "iPhone không lưu được khóa vào Keychain. Mở khóa máy rồi thử lại.") }
        hasKey = true
        isRejected = false
        state = .idle
        return nil
    }

    /// Bỏ khóa và dữ liệu đã đọc; app trở lại chỉ dùng Apple Health.
    func forget() async {
        cancel()
        _ = await task?.value
        StrapKey.delete()
        StrapData.delete()
        hasKey = false
        isRejected = false
        (state, log) = (.idle, [])
        show(StrapData())
    }

    /// Gộp dữ liệu vòng từ bản sao lưu. Dừng lượt đang đọc trước, vì lượt đó sẽ ghi đè cả tệp.
    func restore(_ backup: StrapData, file: URL? = nil) async throws {
        cancel()
        _ = await task?.value
        var data = try StrapData.forBackup(from: file) ?? StrapData()
        data.fill(from: backup)
        try data.save(to: file)
        show(data)
    }

    func cancel() { task?.cancel() }

    /// Tự chạy khi mở app nếu đã có khóa, cách nhau ít nhất 10 phút kể cả khi lần trước hỏng. Trả về true nếu có dữ liệu mới để hiện.
    func syncIfDue(now: Date = Date()) async -> Bool {
        guard hasKey, !isRejected else { return false }
        if let last = [lastSync, lastTry].compactMap({ $0 }).max(), now.timeIntervalSince(last) < 600 { return false }
        lastTry = now
        return await sync()
    }

    func sync() async -> Bool {
        if let task { return await task.value }
        guard !isMeasuring, let key = StrapKey.load() else { return false }
        let task = Task { await run(key) }
        self.task = task
        defer { self.task = nil }
        return await task.value
    }

    private func run(_ key: Bytes) async -> Bool {
        log = []
        state = .syncing(String(localized: "Đang tìm vòng"))
        let link = StrapLink()
        let session = StrapSession(transport: link) { [weak self] in self?.log.append($0) }
        link.onReceive = { [weak session] in session?.receive($0, on: $1) }
        link.onLost = { [weak session] in session?.fail(StrapError.disconnected) }
        defer { link.close() }
        return await withTaskCancellationHandler {
            do {
                try await link.open()
                log.append(String(localized: "Đã nối"))
                state = .syncing(String(localized: "Đang xác thực"))
                try await session.authenticate(key: key)
                isRejected = false
                try await session.openHistory()
                state = .syncing(String(localized: "Đang đọc giấc ngủ và HRV"))
                let data = try await StrapReader(
                    session: session, log: { [weak self] in self?.log.append($0) }, step: { [weak self] in self?.state = .syncing(String(localized: "Đang đọc \($0)")) }
                ).read()
                show(data)
                state = .idle
                return true
            } catch is CancellationError {
                state = .idle
            } catch {
                let error = error as? StrapError
                if case .rejected(let status) = error, status != 5 { isRejected = true }
                log.append(String(localized: "Dừng: \(error.map { "\($0)" } ?? String(localized: "không lưu được dữ liệu"))"))
                state = .failed(Self.message(error))
            }
            // Phần đọc xong trước khi lỗi đã được lưu.
            let saved = StrapData.load()
            defer { show(saved) }
            return saved.nights.count != nights || saved.hrvByDay(.current).count != hrvDays
        } onCancel: {
            Task { @MainActor in
                session.fail(CancellationError())
                link.close()
            }
        }
    }

    /// Đo sóng mạch 60 giây. Trả về khi vòng tự dừng; hủy tác vụ thì dừng ngay.
    func measurePulse(onStart: @escaping () -> Void, onPacket: @escaping (Bytes) -> Void) async throws {
        guard let key = StrapKey.load() else { throw StrapError.broken(String(localized: "chưa có khóa của vòng")) }
        guard !isMeasuring else { throw StrapError.busy }
        isMeasuring = true
        defer { isMeasuring = false }
        if let task { _ = await task.value }
        try Task.checkCancellation()
        let link = StrapLink()
        let session = StrapSession(transport: link)
        link.onReceive = { [weak session] in session?.receive($0, on: $1) }
        link.onLost = { [weak session] in session?.fail(StrapError.disconnected) }
        session.onSensor = onPacket
        defer { link.close() }
        try await withTaskCancellationHandler {
            try await link.open()
            try await session.authenticate(key: key)
            try await session.streamSensors(onStart: onStart)
        } onCancel: {
            Task { @MainActor in
                session.stopSensors()
                try? await Task.sleep(for: .milliseconds(300))  // để lệnh dừng kịp đi trước khi ngắt
                session.fail(CancellationError())
                link.close()
            }
        }
    }

    static func message(_ error: StrapError?) -> String {
        switch error {
        case .bluetoothOff: String(localized: "Bluetooth đang tắt. Bật Bluetooth rồi thử lại.")
        case .denied: String(localized: "Helio Hub chưa được dùng Bluetooth. Mở Cài đặt → Helio Hub → Bluetooth.")
        case .unsupported: String(localized: "Thiết bị này không có Bluetooth.")
        case .notFound: String(localized: "Không thấy vòng. Đeo vòng lại gần iPhone, hoặc tắt Bluetooth của Zepp trong Cài đặt rồi thử lại.")
        case .disconnected, .noReply: String(localized: "Vòng ngừng trả lời, có thể vì Zepp đang dùng nó. Tắt Bluetooth của Zepp trong Cài đặt rồi thử lại.")
        case .rejected(5): String(localized: "Vòng đang ghi buổi tập. Kết thúc buổi tập rồi thử lại.")
        case .rejected(7): String(localized: "Vòng không còn giữ khóa, thường vì đã hủy ghép trong Zepp. Ghép lại rồi lấy khóa mới.")
        case .rejected(0x25), .rejected(0x26): String(localized: "Khóa không đúng với vòng này. Xóa khóa rồi dán lại.")
        case .rejected(let status): String(localized: "Vòng từ chối xác thực (mã \(status)).")
        case .busy: String(localized: "Zepp đang đọc vòng cùng lúc nên dữ liệu bị lẫn. Đóng Zepp hoặc tắt Bluetooth của Zepp trong Cài đặt rồi thử lại.")
        case .broken(let what): String(localized: "Không đọc được dữ liệu từ vòng: \(what).")
        case nil: String(localized: "Không lưu được dữ liệu trên iPhone. Kiểm tra dung lượng trống rồi thử lại.")
        }
    }
}

/// Đọc lần lượt từng loại, lưu xong mỗi lượt mới xin lượt kế tiếp.
@MainActor
struct StrapReader {
    let session: StrapSession
    var file: URL?
    var calendar = Calendar.current
    var now = Date()
    var log: (String) -> Void = { _ in }
    var step: (String) -> Void = { _ in }

    /// Đủ cho số ngày hiện trên màn hình cộng các ngày làm đường cơ sở.
    private var oldest: Date { calendar.date(byAdding: .day, value: -28, to: calendar.startOfDay(for: now))! }

    func read() async throws -> StrapData {
        var data = StrapData.load(from: file)
        // Vòng gửi lại cả ngày khi giấc ngủ thay đổi, nên luôn xem lại hai ngày gần nhất.
        let recent = now.addingTimeInterval(-2 * 86400)
        if let cursor = data.cursors[StrapNight.type], cursor > recent { data.cursors[StrapNight.type] = recent }
        try await read(StrapNight.type, into: &data) { bytes, _, data in
            let records = StrapNight.parse(bytes, calendar: calendar)
            data.add(records)
            return records.last { StrapCheck.isPast($0.recorded) }?.recorded
        }
        try await read(StrapHRV.type, into: &data) { bytes, _, data in
            let records = StrapHRV.parse(bytes)
            data.add(records)
            return records.last { StrapCheck.isPast($0.date) }?.date
        }
        // Giấc ngủ và HRV đã lưu xong; loại nào dưới đây vòng không đưa thì bỏ qua loại đó.
        try await readExtras(into: &data)
        data.lastSync = now
        try data.save(to: file)
        return data
    }

    /// Nhịp tim từng giây nặng khoảng 86 KB mỗi ngày nên đọc cuối.
    private func readExtras(into data: inout StrapData) async throws {
        data.temperature.drop(before: oldest.addingTimeInterval(-86400))
        data.heart.drop(before: oldest.addingTimeInterval(-86400))
        data.readiness = data.readiness.filter { $0.key >= oldest }
        let bytes: [(StrapByte, String)] = [(.rmssd, "RMSSD"), (.restingHR, String(localized: "nhịp nghỉ")), (.peakHR, String(localized: "nhịp cao nhất")), (.breath, String(localized: "nhịp thở"))]
        do {
            for (kind, name) in bytes {
                step(name)
                try await optional(kind.rawValue, into: &data) { bytes, _, data in data.add(kind, bytes) }
            }
            step(String(localized: "điểm của vòng"))
            do {
                let scores = try await session.readiness(since: now.addingTimeInterval(-5 * 86400), calendar: calendar)
                data.readiness.merge(scores) { $1 }
                log(String(localized: "Readiness: \(scores.count) ngày"))
            } catch StrapError.noReply { log(String(localized: "Bỏ qua: vòng không đưa Readiness")) }
            step(String(localized: "nhiệt độ da"))
            try await optional(StrapTemperature.type, into: &data) { StrapTemperature.add($0, from: $1, to: &$2.temperature) }
            step(String(localized: "nhịp tim từng giây"))
            // Loại 87 chỉ còn khoảng 52 giờ; phần cũ hơn lấy từ loại 85. Ghi mốc trước, để bị ngắt giữa chừng thì lần sau đọc tiếp.
            let recent = now.addingTimeInterval(-StrapHeart.kept), oldestPlain = now.addingTimeInterval(-StrapHeart.plainKept)
            let left = data.cursors[StrapHeart.type] ?? oldestPlain
            if data.cursors[StrapHeart.plainType] == nil, left < recent { data.cursors[StrapHeart.plainType] = left }
            data.cursors[StrapHeart.type] = max(left, recent)
            try await optional(StrapHeart.type, into: &data) { bytes, _, data in StrapHeart.add(bytes, to: &data.heart) }
            if let gap = data.cursors[StrapHeart.plainType] {
                step(String(localized: "nhịp tim các ngày trước"))
                data.cursors[StrapHeart.plainType] = max(gap, oldestPlain)
                try await optional(StrapHeart.plainType, into: &data, until: recent) { bytes, _, data in StrapHeart.addPlain(bytes, to: &data.heart) }
                data.cursors[StrapHeart.plainType] = nil
            }
        } catch StrapError.noReply(let stage) {
            log(String(localized: "Vòng ngừng đáp ở \(stage)"))  // không thử tiếp các loại còn lại, mỗi loại lại phải chờ 20 giây
        } catch StrapError.busy {
            log(String(localized: "App khác đang đọc vòng; phần còn lại để lần sau"))
        }
    }

    private func optional(
        _ type: UInt8, into data: inout StrapData, until end: Date = .distantFuture, _ add: (Bytes, Date, inout StrapData) -> Date?
    ) async throws {
        do { try await read(type, into: &data, until: end, add) } catch StrapError.broken(let what) { log(String(localized: "Bỏ qua: \(what)")) }
    }

    private func read(_ type: UInt8, into data: inout StrapData, until end: Date = .distantFuture, _ add: (Bytes, Date, inout StrapData) -> Date?) async throws {
        var bytes = 0
        var dirty = false
        let saveEvery = (type == StrapHeart.type || type == StrapHeart.plainType || type == StrapTemperature.type) ? 10 : 1
        let began = ContinuousClock.now
        defer {
            if dirty { try? data.save(to: file) }
        }
        for round in 1...60 {
            let since = data.cursors[type] ?? oldest
            let chunk = try await session.fetch(type, since: since, timeZone: calendar.timeZone)
            guard !chunk.data.isEmpty, let last = add(chunk.data, chunk.start, &data) else { break }
            bytes += chunk.data.count
            // Mốc không tiến nghĩa là vòng gửi lặp lại; dừng để khỏi quay vòng mãi.
            let next = min(last.addingTimeInterval(1), now)
            if next > since { data.cursors[type] = next }
            dirty = true
            if round % saveEvery == 0 || next <= since {
                try data.save(to: file)
                dirty = false
            }
            if next <= since || next >= end { break }
        }
        if dirty {
            try data.save(to: file)
            dirty = false
        }
        log(String(localized: "Loại \(type): \(bytes) byte, \((ContinuousClock.now - began).components.seconds) giây"))
    }
}
