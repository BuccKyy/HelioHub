import Foundation

/// Các đường dữ liệu của vòng. Giá trị là 4 ký tự phân biệt trong UUID của Huami.
enum StrapPort: String, CaseIterable {
    case control = "0016", data = "0017", history = "0005", sensorControl = "0001", sensor = "0002"
    /// Thiếu hai đường cảm biến thô thì vẫn đọc được lịch sử.
    static let required: Set<StrapPort> = [.control, .data, .history]
}

@MainActor
protocol StrapTransport: AnyObject {
    func subscribe(_ port: StrapPort) async throws
    func write(_ data: Bytes, to port: StrapPort)
}

enum StrapError: Error, Equatable {
    case bluetoothOff, denied, unsupported, notFound, disconnected
    case noReply(String)
    case rejected(UInt8)
    case broken(String)
    /// App khác trên iPhone (thường là Zepp) đang đọc vòng cùng lúc.
    case busy
}

/// Một phiên với vòng: xác thực rồi đọc lịch sử. Chỉ đọc, không đổi cài đặt nào của vòng.
@MainActor
final class StrapSession {
    private enum Event {
        case version(Bytes)
        case message(StrapMessage)
        case bulk(Bytes)
        case sensor(Bytes)
    }
    /// Câu trả lời hoặc dữ liệu không phải của yêu cầu mình gửi.
    private struct Crossed: Error {}
    private enum Endpoint {
        static let services: UInt16 = 0x0000, connect: UInt16 = 0x0015, history: UInt16 = 0x004B, auth: UInt16 = 0x0082,
            readiness: UInt16 = 0x0049
    }

    private let transport: any StrapTransport
    private let log: (String) -> Void
    /// Chờ bấy nhiêu giây trước lần thử lại đầu tiên khi vòng đang bận với app khác.
    var retryDelay = 3.0
    /// Gói cảm biến thô trong lúc đo sóng mạch.
    var onSensor: (Bytes) -> Void = { _ in }
    private var events: [Event] = []
    private var waiter: CheckedContinuation<Void, Never>?
    private var failure: (any Error)?
    private var reassembler = StrapReassembler()
    private var nextSession: UInt8 = 0
    /// Endpoint vòng hỗ trợ → có bắt buộc mã hóa không.
    private var services: [UInt16: Bool] = [:]

    init(transport: any StrapTransport, log: @escaping (String) -> Void = { _ in }) {
        self.transport = transport
        self.log = log
    }

    // MARK: Nhận

    func receive(_ bytes: Bytes, on port: StrapPort) {
        guard !bytes.isEmpty else { return }
        switch port {
        case .control:
            if bytes[0] == 2 { push(.version(bytes)) }  // còn lại là xác nhận gói, không cần dùng
        case .history:
            push(.bulk(bytes))
        case .sensorControl:
            push(.sensor(bytes))
        case .sensor:
            onSensor(bytes)
        case .data:
            let (message, ack) = reassembler.accept(bytes)
            if let ack { transport.write(ack, to: .data) }
            guard let message else { return }
            // Vòng hỏi thăm định kỳ; không đáp thì nó ngắt kết nối.
            if message.endpoint == Endpoint.connect, message.payload.first == 3 {
                send([4], to: Endpoint.connect, ack: false)
            } else {
                push(.message(message))
            }
        }
    }

    func fail(_ error: any Error) {
        failure = failure ?? error
        wake()
    }

    private func push(_ event: Event) {
        events.append(event)
        wake()
    }

    private func wake() {
        waiter?.resume()
        waiter = nil
    }

    /// Lấy sự kiện đầu tiên khớp `pick`; bỏ qua những sự kiện đứng trước nó.
    private func next<T>(_ stage: String, within seconds: Double, _ pick: (Event) -> T?) async throws -> T {
        let deadline = ContinuousClock.now + .seconds(seconds)
        while true {
            while !events.isEmpty {
                if let hit = pick(events.removeFirst()) { return hit }
            }
            if let failure { throw failure }
            guard ContinuousClock.now < deadline else { throw StrapError.noReply(stage) }
            let alarm = Task {
                try await Task.sleep(until: deadline, clock: .continuous)
                wake()
            }
            await withCheckedContinuation { waiter = $0 }
            alarm.cancel()
        }
    }

    // MARK: Gửi

    private func send(_ payload: Bytes, to endpoint: UInt16, ack: Bool = true) {
        let session = nextSession
        nextSession &+= 1
        let encrypt = services[endpoint] == true && reassembler.cipher != nil
        let body = encrypt ? reassembler.cipher!.encrypt(payload, session: session) : payload
        for chunk in StrapChunk.split(
            body, length: payload.count, endpoint: endpoint, session: session, encrypted: encrypt, ack: ack || encrypt)
        { transport.write(chunk, to: .control) }
    }

    private func reply(_ stage: String, from endpoint: UInt16, prefix: Bytes, atLeast size: Int, within seconds: Double) async throws -> Bytes {
        try await next(stage, within: seconds) {
            if case .message(let m) = $0, m.endpoint == endpoint, m.payload.starts(with: prefix), m.payload.count >= size { m.payload } else { nil }
        }
    }

    // MARK: Bước 1 – xác thực

    func authenticate(key: Bytes, privateKey: B163.Field = B163.randomPrivateKey()) async throws {
        try await transport.subscribe(.control)
        transport.write([1], to: .control)
        let version = try await next(String(localized: "phiên bản kênh"), within: 5) { if case .version(let v) = $0 { v } else { nil } }
        log(String(localized: "Kênh phiên bản \(version.count > 1 ? version[1] : 0)"))
        guard version.count > 2, version[1] == 2 else { throw StrapError.broken(String(localized: "phiên bản kênh lạ")) }

        try await transport.subscribe(.data)
        send([3], to: Endpoint.services, ack: false)
        let list = try await reply(String(localized: "danh sách dịch vụ"), from: Endpoint.services, prefix: [4], atLeast: 3, within: 5)
        for i in 0..<min(Int(list.u16(1)), (list.count - 3) / 3) { services[list.u16(3 + i * 3)] = list[5 + i * 3] != 0 }
        log(String(localized: "Vòng có \(services.count) dịch vụ"))
        guard services[Endpoint.auth] != nil, services[Endpoint.history] != nil else { throw StrapError.broken(String(localized: "thiếu dịch vụ cần dùng")) }

        let publicKey = await Task.detached { B163.publicKey(privateKey) }.value
        send([4, 2, 0, 2] + publicKey, to: Endpoint.auth)
        let hello = try await reply(String(localized: "trao đổi khóa"), from: Endpoint.auth, prefix: [0x10, 4], atLeast: 3, within: 15)
        guard hello[2] == 1 else { throw StrapError.rejected(hello[2]) }
        guard hello.count >= 67 else { throw StrapError.broken(String(localized: "trao đổi khóa bị cắt ngắn")) }
        let (random, peer) = (Bytes(hello[3..<19]), Bytes(hello[19..<67]))
        guard let shared = await Task.detached(operation: { B163.sharedSecret(privateKey, peer: peer) }).value else {
            throw StrapError.broken(String(localized: "khóa của vòng không hợp lệ"))
        }
        let cipher = StrapCipher(shared: shared, authKey: key)
        send([5] + StrapCrypto.aes(random, key: key) + StrapCrypto.aes(random, key: cipher.sessionKey), to: Endpoint.auth)
        let verdict = try await reply(String(localized: "xác nhận khóa"), from: Endpoint.auth, prefix: [0x10, 5], atLeast: 3, within: 15)
        guard verdict[2] == 1 else { throw StrapError.rejected(verdict[2]) }
        reassembler.cipher = cipher
        log(String(localized: "Đã xác thực"))
    }

    // MARK: Bước 2 – đọc lịch sử

    func openHistory() async throws { try await transport.subscribe(.history) }

    /// Một lượt đọc từ mốc `since`, kèm giờ của bản ghi đầu tiên. Rỗng nghĩa là vòng không còn gì mới.
    func fetch(_ type: UInt8, since: Date, timeZone: TimeZone) async throws -> (data: Bytes, start: Date) {
        // Zepp dùng chung kết nối Bluetooth nên hai app nhận cả câu trả lời của nhau.
        for attempt in 1...4 {
            do {
                let out = try await transfer(type, since: since, timeZone: timeZone)
                await acknowledge()
                return out
            } catch StrapError.busy {
                // Lượt đang mở là của app kia; khép lại lúc này là cắt ngang nó.
                log(String(localized: "Loại \(type): vòng bận, lần \(attempt)"))
            } catch is Crossed {
                log(String(localized: "Loại \(type): lẫn dữ liệu của app khác, lần \(attempt)"))
                if failure == nil { await acknowledge() }
            } catch {
                // Lượt lỗi cũng phải khép lại, nếu không vòng từ chối mọi lượt sau.
                if failure == nil { await acknowledge() }
                throw error
            }
            if let failure { throw failure }
            if attempt < 4 { try await Task.sleep(for: .seconds(retryDelay * Double(attempt))) }
        }
        throw StrapError.busy
    }

    private func transfer(_ type: UInt8, since: Date, timeZone: TimeZone) async throws -> (data: Bytes, start: Date) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let c = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: since)
        let quarter = Int8(timeZone.secondsFromGMT(for: since) / 900)
        events.removeAll()  // câu trả lời còn sót là của yêu cầu khác
        send(
            [1, type] + .le(UInt16(c.year!)) + [c.month!, c.day!, c.hour!, c.minute!, c.second!].map { UInt8($0) } + [UInt8(bitPattern: quarter)],
            to: Endpoint.history)
        let start = try await reply(String(localized: "lịch sử loại \(type)"), from: Endpoint.history, prefix: [0x10, 1], atLeast: 3, within: 20)
        if start[2] == 5 { throw StrapError.busy }
        guard start[2] == 1 else { throw StrapError.broken(String(localized: "loại \(type) bị từ chối, mã \(start[2])")) }
        guard start.count >= 7 else { throw StrapError.broken(String(localized: "loại \(type) trả lời thiếu")) }
        let size = Int(start.u32(3))
        guard size > 0 else { return ([], since) }
        guard start.count < 16 || start[15] != 1 else { throw StrapError.broken(String(localized: "loại \(type) bị nén")) }

        send([2], to: Endpoint.history)
        var data = Bytes()
        var last: Bytes?
        var done: Bytes?
        while done == nil || data.count < size {
            let event = try await next(String(localized: "dữ liệu loại \(type)"), within: done == nil ? 20 : 1) { (e: Event) -> Event? in
                switch e {
                case .bulk: e
                case .message(let m) where m.endpoint == Endpoint.history && m.payload.starts(with: [0x10, 2]) || m.payload.starts(with: [0x10, 1]): e
                default: nil
                }
            }
            switch event {
            case .bulk(let packet):
                if packet == last { continue }
                guard packet[0] == last.map({ $0[0] &+ 1 }) ?? 0 else { throw StrapError.broken(String(localized: "loại \(type) mất gói")) }
                data += packet[1...]
                last = packet
            case .message(let m):
                // Thêm một câu trả lời START nghĩa là có app khác vừa xin dữ liệu; không biết phần nào của ai.
                if m.payload[1] == 1 { throw Crossed() }
                done = m.payload
            case .version, .sensor: break
            }
        }
        guard let done, done.count >= 7, done[2] == 1 else { throw StrapError.broken(String(localized: "loại \(type) kết thúc lỗi")) }
        guard data.crc32 == done.u32(3) else { throw StrapError.broken(String(localized: "loại \(type) sai mã kiểm tra")) }
        let first = Self.date(start) ?? since
        guard StrapCheck.fits(type, data, start: first, since: since) else { throw Crossed() }
        return (data, first)
    }

    /// Giờ bắt đầu trong câu trả lời: `năm u16, tháng, ngày, giờ, phút, giây, múi giờ (15 phút)` từ byte 7.
    private static func date(_ reply: Bytes) -> Date? {
        guard reply.count >= 15, let zone = TimeZone(secondsFromGMT: Int(Int8(bitPattern: reply[14])) * 900) else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let c = DateComponents(
            year: Int(reply.u16(7)), month: Int(reply[9]), day: Int(reply[10]), hour: Int(reply[11]), minute: Int(reply[12]), second: Int(reply[13]))
        return c.isValidDate(in: calendar) ? calendar.date(from: c) : nil
    }

    /// `03 09`: đã nhận nhưng vẫn giữ trên vòng, để Zepp còn đồng bộ được như thường.
    private func acknowledge() async {
        send([3, 9], to: Endpoint.history)
        _ = try? await reply(String(localized: "xác nhận"), from: Endpoint.history, prefix: [0x10, 3], atLeast: 2, within: 10)
    }

    // MARK: Điểm Readiness của vòng

    /// Rỗng khi vòng không có dịch vụ này hoặc chưa có điểm.
    func readiness(since: Date, calendar: Calendar = .current) async throws -> [Date: StrapReadiness] {
        guard services[Endpoint.readiness] != nil else { return [:] }
        events.removeAll()
        send([8] + .le(UInt32(max(0, since.timeIntervalSince1970))), to: Endpoint.readiness)
        let answer = try await reply(String(localized: "điểm Readiness"), from: Endpoint.readiness, prefix: [9], atLeast: 2, within: 10)
        return StrapReadiness.parse(answer, calendar: calendar)
    }

    // MARK: Sóng mạch thô

    /// Bật cảm biến quang và gia tốc; vòng tự dừng sau 60 giây. Trả về khi vòng báo xong.
    func streamSensors(onStart: () -> Void) async throws {
        try await transport.subscribe(.sensorControl)
        try await transport.subscribe(.sensor)
        events.removeAll()
        for command: Bytes in [[1, 3, 0x19], [1, 3, 0, 0, 0, 0x19], [2]] {
            transport.write(command, to: .sensorControl)
            let answer = try await sensorReply(String(localized: "bật cảm biến"), prefix: [0x10, command[0]], within: 5)
            if command[0] == 2, answer.count < 3 || answer[2] != 1 { throw StrapError.broken(String(localized: "vòng không cho đo sóng mạch")) }
        }
        onStart()
        _ = try await sensorReply(String(localized: "kết thúc đo"), prefix: [0x10, 2, 7], within: 75)
    }

    func stopSensors() { transport.write([3], to: .sensorControl) }

    private func sensorReply(_ stage: String, prefix: Bytes, within seconds: Double) async throws -> Bytes {
        try await next(stage, within: seconds) { if case .sensor(let b) = $0, b.starts(with: prefix) { b } else { nil } }
    }
}
