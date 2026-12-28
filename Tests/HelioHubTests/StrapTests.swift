import XCTest

@testable import HelioHub

private func hex(_ s: String) -> Bytes {
    let d = s.compactMap(\.hexDigitValue)
    return stride(from: 0, to: d.count, by: 2).map { UInt8(d[$0] << 4 | d[$0 + 1]) }
}

final class StrapProtocolTests: XCTestCase {
    /// Kết quả lấy từ thư viện `cryptography` của Python (OpenSSL), độc lập với mã Swift.
    func testECDHMatchesOpenSSL() {
        let peer = hex("937878cb33ef17910c63b85ccdd84eedad4162c0060000006306d6f357dd20fb19a64af15133cc160519c2bf01000000")
        let cases = [
            ("ccbbaa998877665544332211f0debc9a7856341200000000",
             "bcba081c78867e150555aabc31b201ee88265ff501000000100d5a216694aeddb327fcdd3e9e003ebb6790d706000000",
             "8d8899b4820f39c666877ff766c2c38796a4b41205000000"),
            ("cdabffffffffffffffffffffffffffffffffffff03000000",
             "b9cd8b341b55af2eb3cff80df7720ac1bb254d0e0400000091faaf928d4683fd75b977541eac8ede3117432403000000",
             "7386a5ecb441abd2062ced5ffdcca2e93a49c01505000000"),
        ]
        for (k, pub, secret) in cases {
            let key = B163.Field(bytes: hex(k))
            XCTAssertEqual(B163.publicKey(key), hex(pub))
            XCTAssertEqual(B163.sharedSecret(key, peer: peer), hex(secret))
        }
        var bad = peer
        bad[0] ^= 1
        XCTAssertNil(B163.sharedSecret(.one, peer: bad))
    }

    func testPrimitives() {
        XCTAssertEqual(Bytes("123456789".utf8).crc32, 0xCBF4_3926)
        // FIPS-197, phụ lục C.1.
        let (key, plain) = (hex("000102030405060708090a0b0c0d0e0f"), hex("00112233445566778899aabbccddeeff"))
        let out = StrapCrypto.aes(plain, key: key)
        XCTAssertEqual(out, hex("69c4e0d86a7b0430d8cdb78070b4c55a"))
        XCTAssertEqual(StrapCrypto.aes(out, key: key, decrypt: true), plain)
        XCTAssertEqual(StrapKey.parse(" 0x00112233445566778899AABBCCDDEEFF\n"), plain)
        XCTAssertNil(StrapKey.parse("00112233"))
        XCTAssertNil(StrapKey.parse(String(repeating: "g", count: 32)))
    }

    func testChunksMatchTheStrap() {
        XCTAssertEqual(
            StrapChunk.split([3], length: 1, endpoint: 0, session: 0, encrypted: false, ack: true),
            [hex("0307000000010000000000 03")])
        let auth = StrapChunk.split(Bytes(repeating: 7, count: 52), length: 52, endpoint: 0x82, session: 1, encrypted: false, ack: true)
        XCTAssertEqual(auth.map(\.count), [20, 20, 20, 18])
        XCTAssertEqual(auth.map { $0[1] }, [1, 0, 0, 6])
    }

    func testReassembly() {
        let payload = Bytes(0..<100)
        let chunks = StrapChunk.split(payload, length: 100, endpoint: 0x4B, session: 9, encrypted: false, ack: true)
        var r = StrapReassembler()
        let results = chunks.map { r.accept($0) }
        XCTAssertEqual(results.compactMap(\.message), [StrapMessage(endpoint: 0x4B, payload: payload)])
        XCTAssertEqual(results.last?.ack, [4, 0, 9, 1, UInt8(chunks.count - 1)])
        // Mất một gói: báo lại cho vòng và không trả về tin nhắn sai.
        r = StrapReassembler()
        _ = r.accept(chunks[0])
        XCTAssertEqual(r.accept(chunks[2]).ack, [4, 0, 9, 3, 2])
        XCTAssertNil(r.accept(chunks[3]).message)
        XCTAssertNil(r.accept([3, 1]).message)
    }

    func testCipher() {
        let shared = hex("8d8899b4820f39c666877ff766c2c38796a4b41205000000")
        // Hai đầu dùng bộ đếm ngược nhau.
        let swapped = Bytes(shared[4..<8] + shared[0..<4] + shared[8...])
        var phone = StrapCipher(shared: shared, authKey: Bytes(0..<16))
        var strap = StrapCipher(shared: swapped, authKey: Bytes(0..<16))
        let first = phone.encrypt([1, 2, 3], session: 5)
        XCTAssertEqual(strap.decrypt(first, length: 3, session: 5), [1, 2, 3])
        XCTAssertNotNil(strap.decrypt(phone.encrypt([4], session: 6), length: 1, session: 6))
        XCTAssertNil(strap.decrypt(first, length: 3, session: 5), "gói cũ phát lại phải bị loại")
        var broken = phone.encrypt([4], session: 7)
        broken[0] ^= 1
        XCTAssertNil(strap.decrypt(broken, length: 1, session: 7))
    }
}

// MARK: Vòng giả lập

private let utc7: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(secondsFromGMT: 7 * 3600)!
    return c
}()

private func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
    utc7.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
}

private func seconds(_ d: Date) -> Bytes { .le(UInt32(d.timeIntervalSince1970)) }

private func hrvRecord(_ d: Date, _ ms: Double) -> Bytes { seconds(d) + [28] + .le(UInt32(ms * 100)) }

private func nightRecord(day: Int, stages: [(Int, Int, UInt8)], recorded: Date? = nil) -> Bytes {
    var r = Bytes(repeating: 0, count: 594)
    r.replaceSubrange(0..<4, with: seconds(recorded ?? date(day, 8)))
    r.replaceSubrange(4..<8, with: seconds(date(day, 0)))
    r[9] = stages.isEmpty ? 0 : 1
    r[84] = UInt8(stages.count)
    for (i, s) in stages.enumerated() {
        r.replaceSubrange((86 + i * 5)..<(91 + i * 5), with: .le(UInt16(s.0)) + .le(UInt16(s.1)) + [s.2])
    }
    return r
}

/// Làm phần việc của vòng: trả lời kênh, xác thực và lịch sử, đúng theo tài liệu giao thức.
@MainActor
private final class FakeStrap: StrapTransport {
    let key: Bytes
    let encryptsHistory: Bool
    var records: [UInt8: [(Date, Bytes)]] = [:]
    var perRound = 50
    var damage: ((Bytes) -> Bytes?)?
    var corruptsCRC = false
    var refuses: Set<UInt8> = []
    /// Chạy ngay trước khi vòng trả lời START, để giả app khác chen vào. Trả về true thì vòng báo bận.
    var intrude: ((UInt8) -> Bool)?
    var readiness: Bytes?
    private(set) var acks = 0
    private(set) var commands: [Bytes] = []
    weak var session: StrapSession?

    private let privateKey = B163.Field(bytes: Bytes(1...20))
    private let random = Bytes(100..<116)
    private var incoming = StrapReassembler()
    private var cipher: StrapCipher?
    private var nextSession: UInt8 = 0
    private var round = Bytes()

    init(key: Bytes, encryptsHistory: Bool = false) {
        self.key = key
        self.encryptsHistory = encryptsHistory
    }

    func subscribe(_ port: StrapPort) async throws {}

    func write(_ data: Bytes, to port: StrapPort) {
        guard port == .control else { return }
        if data == [1] { return session!.receive([2, 2, 1, 0, 0, 0], on: .control) }
        XCTAssertLessThanOrEqual(data.count, 20)
        if let m = incoming.accept(data).message { handle(m) }
    }

    func reply(_ payload: Bytes, _ endpoint: UInt16) {
        let encrypt = endpoint == 0x4B && encryptsHistory
        let body = encrypt ? cipher!.encrypt(payload, session: nextSession) : payload
        for c in StrapChunk.split(body, length: payload.count, endpoint: endpoint, session: nextSession, encrypted: encrypt, ack: true) {
            session!.receive(c, on: .data)
        }
        nextSession &+= 1
    }

    private func handle(_ m: StrapMessage) {
        switch (m.endpoint, m.payload.first) {
        case (0, 3):
            let score: Bytes = readiness == nil ? [] : [0x49, 0, 0]
            reply([4, readiness == nil ? 3 : 4, 0, 0x82, 0, 0, 0x4B, 0, encryptsHistory ? 1 : 0, 0x15, 0, 0] + score, 0)
        case (0x49, 8): reply(readiness!, 0x49)
        case (0x82, 4):
            let shared = B163.sharedSecret(privateKey, peer: Bytes(m.payload[4...]))!
            cipher = StrapCipher(shared: Bytes(shared[4..<8] + shared[0..<4] + shared[8...]), authKey: key)
            reply([0x10, 4, 1] + random + B163.publicKey(privateKey), 0x82)
        case (0x82, 5):
            let ok = Bytes(m.payload[1..<17]) == StrapCrypto.aes(random, key: key)
                && Bytes(m.payload[17..<33]) == StrapCrypto.aes(random, key: cipher!.sessionKey)
            incoming.cipher = cipher
            reply([0x10, 5, ok ? 1 : 0x26], 0x82)
        case (0x4B, _):
            commands.append(m.payload)
            history(m.payload)
        default: XCTFail("Lệnh lạ \(m)")
        }
    }

    /// Vòng báo giờ của bản ghi đầu tiên, không phải giờ được hỏi.
    private func stamp(_ d: Date) -> Bytes {
        let c = utc7.dateComponents([.year, .month, .day, .hour, .minute, .second], from: d)
        let year: Bytes = .le(UInt16(c.year!))
        let rest: Bytes = [c.month!, c.day!, c.hour!, c.minute!, c.second!, 28].map { UInt8($0) }
        return year + rest
    }

    private func history(_ p: Bytes) {
        switch p[0] {
        case 1:
            let since = utc7.date(from: DateComponents(
                year: Int(p.u16(2)), month: Int(p[4]), day: Int(p[5]), hour: Int(p[6]), minute: Int(p[7]), second: Int(p[8])))!
            XCTAssertEqual(p[9], 28)
            if refuses.contains(p[1]) { return reply([0x10, 1, 2], 0x4B) }
            if intrude?(p[1]) == true { return reply([0x10, 1, 5], 0x4B) }
            round = Bytes((records[p[1]] ?? []).filter { $0.0 >= since }.prefix(perRound).flatMap(\.1))
            reply([0x10, 1, 1] + .le(UInt32(round.count)) + (records[p[1]]?.first { $0.0 >= since }.map { stamp($0.0) } ?? Bytes(p[2...])) + [0], 0x4B)
        case 2:
            for (i, at) in stride(from: 0, to: round.count, by: 100).enumerated() {
                let packet = [UInt8(truncatingIfNeeded: i)] + round[at..<min(at + 100, round.count)]
                if let packet = damage == nil ? packet : damage!(packet) { session!.receive(packet, on: .history) }
            }
            reply([0x10, 2, 1] + .le(corruptsCRC ? 1 : round.crc32), 0x4B)
        case 3:
            XCTAssertEqual(p, [3, 9], "không bao giờ được bảo vòng bỏ dữ liệu")
            acks += 1
            reply([0x10, 3, 1], 0x4B)
        default: XCTFail("Lệnh lạ \(p)")
        }
    }
}

@MainActor
final class StrapSyncTests: XCTestCase {
    private let key = Bytes(200..<216)
    private var file: URL!

    override func setUp() async throws { file = .temporaryDirectory.appending(path: "\(UUID()).json") }
    override func tearDown() async throws { try? FileManager.default.removeItem(at: file) }

    private func connected(_ strap: FakeStrap, key: Bytes? = nil) async throws -> StrapSession {
        let session = StrapSession(transport: strap)
        session.retryDelay = 0.01
        strap.session = session
        try await session.authenticate(key: key ?? self.key)
        return session
    }

    func testWrongKeyIsRejected() async throws {
        do {
            _ = try await connected(FakeStrap(key: key), key: Bytes(repeating: 0, count: 16))
            XCTFail("phải bị từ chối")
        } catch { XCTAssertEqual(error as? StrapError, .rejected(0x26)) }
    }

    func testReadsNightsAndHRV() async throws {
        for encrypted in [false, true] {
            try? FileManager.default.removeItem(at: file)
            let strap = FakeStrap(key: key, encryptsHistory: encrypted)
            strap.records[78] = (0..<300).map { i in
                let d = date(20, 0).addingTimeInterval(Double(i) * 300)
                return (d, hrvRecord(d, 40 + Double(i % 10)))
            }
            // Bản đầu của ngày 21 còn dở; bản sau thay thế nó.
            func byte(_ d: Date, _ v: UInt8, _ extra: Bytes = []) -> (Date, Bytes) { (d, seconds(d) + [28, v] + extra) }
            strap.records[73] = [byte(date(21, 1), 45), byte(date(21, 2), 255), byte(date(21, 3), 55)]
            strap.records[56] = [byte(date(21, 1), 14, [9, 9]), byte(date(21, 3), 16, [9, 9])]
            strap.records[58] = [byte(date(21, 7), 52)]
            strap.records[61] = [byte(date(21, 20), 188)]
            // Mỗi phút một bản ghi, không có giờ riêng: 23:00 tới 23:59, phút 5 là chỗ trống.
            strap.records[46] = (0..<120).map { i -> (Date, Bytes) in
                let skin: Bytes = .le(UInt16(i == 5 ? 0x7FFF : 3450))
                var r: Bytes = [0xFF, 0x7F]
                r += skin
                r += [0x5A, 0x5A, 0x5A, 0x5A]
                return (date(20, 23).addingTimeInterval(Double(i) * 60), r)
            }
            func block(_ d: Date, _ runs: [(UInt8, Int)]) -> (Date, Bytes) {
                let beats: Bytes = runs.flatMap { Bytes(repeating: $0.0, count: $0.1) }
                let size: Bytes = .le(UInt16(beats.count))
                return (d, seconds(d) + size + beats)
            }
            strap.records[87] = [block(date(21, 1), [(60, 60), (80, 20), (0xFF, 10)]), block(date(21, 2), [(70, 60)])]
            strap.records[72] = [
                (date(21, 3), nightRecord(day: 21, stages: [(1380, 1400, 4)], recorded: date(21, 3))),
                (date(21, 8), nightRecord(day: 21, stages: [(1380, 1439, 4), (1440, 1499, 5), (1500, 1509, 7), (1510, 1800, 8)])),
                (date(22, 0), nightRecord(day: 22, stages: [], recorded: date(22, 0))),
            ]
            let session = try await connected(strap)
            let data = try await StrapReader(session: session, file: file, calendar: utc7, now: date(22, 9)).read()
            XCTAssertEqual(data.hrv.count, 300)
            XCTAssertEqual(data.nights.keys.sorted(), [date(21, 0)])
            let night = data.nights[date(21, 0)]!
            XCTAssertEqual(night.map(\.stage), [.core, .deep, .awake, .rem])
            XCTAssertEqual(night.first?.start, date(20, 23))
            XCTAssertEqual(night[1].start, date(21, 0))
            XCTAssertEqual(night.last?.end, date(21, 6, 1))
            XCTAssertEqual(strap.acks, strap.commands.filter { $0[0] == 1 }.count, "mỗi lượt phải được khép lại")
            XCTAssertEqual(StrapData.load(from: file), data)

            XCTAssertEqual(data.rmssd, [date(21, 1): 45, date(21, 3): 55])
            XCTAssertEqual(data.breath.count, 2)
            XCTAssertEqual(data.heart.all.map(\.value), [60, 80, 70])
            XCTAssertEqual(data.temperature.all.count, 119)
            XCTAssertEqual(data.temperature.all.first?.date, date(20, 23))
            let out = data.merged(into: HealthSnapshot(
                dailies: (19...22).map { DailySummary(day: date($0, 0), restingHR: $0 == 21 ? nil : 60) },
                heartRate: [HeartRatePoint(date: date(21, 1).addingTimeInterval(20), bpm: 99)], vitals: [.hrv: [], .breathing: []]), calendar: utc7)
            XCTAssertEqual(out.dailies[2].rmssdMs, 50)
            XCTAssertEqual(out.dailies[2].respiratoryRate, 15)
            XCTAssertEqual(try XCTUnwrap(out.dailies[2].skinTempC), 34.5, accuracy: 0.001)
            XCTAssertEqual(out.dailies.map(\.restingHR), [60, 60, 52, 60], "chỉ lấp ngày Apple Health thiếu")
            XCTAssertEqual(out.dailies[2].peakHR, 188)
            XCTAssertEqual(out.heartRate.map(\.bpm), [99, 80, 70], "phút Apple Health đã có thì giữ")

            // Lần sau chỉ xin phần mới và không nhân đôi dữ liệu.
            let again = try await StrapReader(session: session, file: file, calendar: utc7, now: date(22, 10)).read()
            XCTAssertEqual(again.hrv, data.hrv)
            XCTAssertEqual(again.nights, data.nights)
            XCTAssertEqual(again.temperature, data.temperature)
        }
    }

    /// Vòng không đưa một loại phụ thì vẫn đọc xong các loại khác.
    func testUnsupportedExtraIsSkipped() async throws {
        let strap = FakeStrap(key: key)
        strap.refuses = [73, 87]
        strap.records[56] = [(date(21, 1), seconds(date(21, 1)) + [28, 14, 0, 0])]
        let data = try await StrapReader(session: try await connected(strap), file: file, calendar: utc7, now: date(22, 9)).read()
        XCTAssertEqual(data.breath.count, 1)
        XCTAssertNotNil(data.lastSync)
    }

    /// Bản cập nhật không được làm mất dữ liệu của tệp cũ.
    func testReadsFileFromOlderVersion() throws {
        var data = StrapData()
        data.add([StrapHRV(date: date(21, 1), sdnn: 50)])
        data.lastSync = date(21, 2)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(data)) as? [String: Any])
        for key in ["rmssd", "breath", "restingHR", "peakHR", "temperature", "heart"] { XCTAssertNotNil(json.removeValue(forKey: key)) }
        try JSONSerialization.data(withJSONObject: json).write(to: file)
        XCTAssertEqual(StrapData.load(from: file), data)
    }

    func testBrokenTransferKeepsWhatWasSaved() async throws {
        let strap = FakeStrap(key: key)
        strap.records[78] = (0..<80).map { i in
            let d = date(20, 0).addingTimeInterval(Double(i) * 300)
            return (d, hrvRecord(d, 40))
        }
        let session = try await connected(strap)
        var packets = 0
        // Lượt đầu 450 byte là 5 gói; làm mất gói thứ hai của lượt sau.
        strap.damage = { p in
            packets += 1
            return packets == 7 ? nil : p
        }
        let reader = StrapReader(session: session, file: file, calendar: utc7, now: date(22, 9))
        do {
            _ = try await reader.read()
            XCTFail("phải báo lỗi")
        } catch { XCTAssertEqual(error as? StrapError, .broken("loại 78 mất gói")) }
        XCTAssertEqual(StrapData.load(from: file).hrv.count, 50)
        XCTAssertNil(StrapData.load(from: file).lastSync)
        strap.damage = nil
        let data = try await reader.read()
        XCTAssertEqual(data.hrv.count, 80)

        strap.corruptsCRC = true
        do {
            _ = try await session.fetch(78, since: date(20, 0), timeZone: utc7.timeZone)
            XCTFail("phải báo lỗi")
        } catch { XCTAssertEqual(error as? StrapError, .broken("loại 78 sai mã kiểm tra")) }
    }

    func testDisconnectEndsTheWait() async throws {
        let strap = FakeStrap(key: key)
        let session = try await connected(strap)
        strap.records[78] = [(date(20, 0), hrvRecord(date(20, 0), 40))]
        strap.damage = { [weak session] _ in
            session?.fail(StrapError.disconnected)
            return nil
        }
        do {
            _ = try await session.fetch(78, since: date(20, 0), timeZone: utc7.timeZone)
            XCTFail("phải báo lỗi")
        } catch { XCTAssertEqual(error as? StrapError, .disconnected) }
    }

    func testMergeUsesOneSourcePerDay() {
        var data = StrapData()
        data.add([StrapHRV(date: date(21, 1), sdnn: 50), StrapHRV(date: date(21, 2), sdnn: 70), StrapHRV(date: date(21, 3), sdnn: 0)])
        data.add(StrapNight.parse(nightRecord(day: 21, stages: [(1440, 1679, 5)]), calendar: utc7))
        let health = HealthSnapshot(
            dailies: [DailySummary(day: date(20, 0), hrvAvgMs: 30), DailySummary(day: date(21, 0), steps: 10, hrvAvgMs: 30)],
            sleep: [
                SleepSegment(start: date(20, 1), end: date(20, 5), stage: .core),
                SleepSegment(start: date(21, 1), end: date(21, 5), stage: .core),
            ])
        let out = data.merged(into: health, calendar: utc7)
        XCTAssertEqual(out.dailies.map(\.hrvAvgMs), [30, 60])
        XCTAssertEqual(out.dailies[1].steps, 10)
        XCTAssertEqual(out.sleep, [
            SleepSegment(start: date(20, 1), end: date(20, 5), stage: .core),
            SleepSegment(start: date(21, 0), end: date(21, 4), stage: .deep),
        ])
    }

    /// Zepp dùng chung kết nối: câu trả lời của nó không được thành số đo của app, và không được đẩy mốc đọc.
    func testOtherAppsRepliesAreRejected() async throws {
        let strap = FakeStrap(key: key)
        let session = try await connected(strap)
        let good = [(date(21, 1), seconds(date(21, 1)) + [28, 45])]
        strap.records[73] = good
        let since = date(20, 0)

        // Câu trả lời cũ còn nằm trong hàng đợi.
        strap.reply([0x10, 1, 1] + .le(UInt32(64)) + Bytes(repeating: 0, count: 9), 0x4B)
        var got = try await session.fetch(73, since: since, timeZone: utc7.timeZone)
        XCTAssertEqual(got.data, good[0].1)

        // Chen vào đúng lúc đang chờ.
        var times = 0
        strap.intrude = { [weak strap] _ in
            times += 1
            if times == 1 { strap!.reply([0x10, 1, 1] + .le(UInt32(64)) + Bytes(repeating: 0, count: 9), 0x4B) }
            return false
        }
        got = try await session.fetch(73, since: since, timeZone: utc7.timeZone)
        XCTAssertEqual(got.data, good[0].1)
        XCTAssertEqual(times, 2)

        // Vòng bận: chờ rồi thử lại, và không khép lượt của app kia.
        times = 0
        let acks = strap.acks
        strap.intrude = { _ in times += 1; return times < 3 }
        got = try await session.fetch(73, since: since, timeZone: utc7.timeZone)
        XCTAssertEqual(got.data, good[0].1)
        XCTAssertEqual(strap.acks, acks + 1)

        // Dữ liệu sai cỡ hoặc sai giờ thì thà báo lỗi.
        strap.intrude = nil
        for junk in [Bytes(repeating: 0xEE, count: 64), Bytes(repeating: 0xEE, count: 60)] {
            strap.records[73] = [(date(21, 1), junk)]
            do {
                _ = try await session.fetch(73, since: since, timeZone: utc7.timeZone)
                XCTFail("phải báo lỗi")
            } catch { XCTAssertEqual(error as? StrapError, .busy) }
        }
    }

    /// Một bản ghi có giờ ở tương lai không được làm app bỏ qua phần chưa đọc.
    func testFutureRecordDoesNotMoveTheCursor() {
        let far = Date().addingTimeInterval(400 * 86400)
        let (values, last) = StrapByte.rmssd.parse(seconds(date(21, 1)) + [28, 45] + seconds(far) + [28, 50])
        XCTAssertEqual(values, [date(21, 1): 45])
        XCTAssertEqual(last, date(21, 1))
    }

    /// Lâu không mở app: phần quá 52 giờ lấy từ loại 85, phần gần lấy từ loại 87; lần sau không đọc lại loại 85.
    func testOldHeartRateComesFromPlainRecords() async throws {
        let strap = FakeStrap(key: key)
        func plain(_ d: Date, _ bpm: UInt8) -> (Date, Bytes) { (d, seconds(d) + [bpm]) }
        strap.perRound = 100
        let old = (0..<120).map { plain(date(18, 1).addingTimeInterval(Double($0)), $0 < 60 ? 61 : 81) }
        strap.records[85] = old + (0..<60).map { plain(date(21, 12).addingTimeInterval(Double($0)), 99) }
        let beats = Bytes(repeating: 70, count: 60), size: Bytes = .le(UInt16(60))
        strap.records[87] = [(date(21, 12), seconds(date(21, 12)) + size + beats)]
        let session = try await connected(strap)
        let data = try await StrapReader(session: session, file: file, calendar: utc7, now: date(22, 9)).read()
        XCTAssertEqual(data.heart.all.map(\.value).prefix(2), [61, 81])
        XCTAssertNil(data.cursors[85])
        _ = try await StrapReader(session: session, file: file, calendar: utc7, now: date(22, 10)).read()
        let asked = strap.commands.filter { $0[0] == 1 && $0[1] == 85 }.count
        _ = try await StrapReader(session: session, file: file, calendar: utc7, now: date(23, 9)).read()
        XCTAssertEqual(strap.commands.filter { $0[0] == 1 && $0[1] == 85 }.count, asked, "đọc đều mỗi ngày thì không cần loại 85")
    }

    func testReadsReadiness() async throws {
        var record = Bytes(repeating: 0xFF, count: 44)
        record.replaceSubrange(0..<4, with: seconds(date(22, 0)))
        (record[15], record[18], record[19], record[20], record[21]) = (91, 89, 100, 86, 0xFF)
        let strap = FakeStrap(key: key)
        strap.readiness = [9, 0, 1] + record
        let data = try await StrapReader(session: try await connected(strap), file: file, calendar: utc7, now: date(22, 9)).read()
        XCTAssertEqual(data.readiness, [date(22, 0): StrapReadiness(score: 91, hrv: 89, restingHR: 86, temperature: 100, breathing: nil)])
        XCTAssertEqual(StrapReadiness.parse([9, 2]), [:])
        XCTAssertEqual(StrapReadiness.parse([9, 0, 2] + record), [:])
    }

    /// Zepp ghi RMSSD vào Apple Health thì mọi đêm dùng RMSSD, đêm có SDNN của vòng cũng vậy.
    func testHealthRMSSDIsNotMixedWithSDNN() {
        var data = StrapData()
        data.add([StrapHRV(date: date(21, 2), sdnn: 70)])
        _ = data.add(.rmssd, seconds(date(21, 2)) + [28, 45])
        let health = HealthSnapshot(
            dailies: (20...21).map { DailySummary(day: date($0, 0)) },
            vitals: [.hrv: [VitalPoint(date: date(20, 2), value: 40), VitalPoint(date: date(21, 2), value: 45)]])
        let mixed = data.merged(into: health, calendar: utc7).withNightlyMeans()
        XCTAssertEqual(mixed.dailies.map(\.hrvAvgMs), [40, 70])
        let same = data.merged(into: health, calendar: utc7, healthHRV: .rmssd).withNightlyMeans()
        XCTAssertEqual(same.dailies.map(\.hrvAvgMs), [40, 45])
        XCTAssertEqual(same.dailies.map(\.rmssdMs), [40, 45])
    }

    /// Cảm biến quang học đôi khi cho RMSSD cao gấp đôi; vài mẫu như vậy không được kéo HRV cả đêm lên.
    func testNightHRVIgnoresAFewFalselyHighSamples() throws {
        let real = (0..<37).map { [40.0, 42, 44, 46][$0 % 4] }, values = real + [130, 140, 150]
        var data = StrapData()
        data.add(values.enumerated().map { StrapHRV(date: date(21, 1).addingTimeInterval(Double($0) * 300), sdnn: $1) })
        for (i, v) in values.enumerated() {
            let at = date(21, 1).addingTimeInterval(Double(i) * 300)
            _ = data.add(.rmssd, seconds(at) + [28, UInt8(v)])
        }
        let health = HealthSnapshot(dailies: [DailySummary(day: date(21, 0))])
        let day = data.merged(into: health, calendar: utc7).dailies[0]
        XCTAssertEqual(try XCTUnwrap(day.rmssdMs), 43, accuracy: 0.5)
        XCTAssertEqual(try XCTUnwrap(day.hrvAvgMs), 43, accuracy: 0.5)
    }
}
