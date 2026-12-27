import CommonCrypto
import Foundation

// Kênh dữ liệu của vòng: chia gói 20 byte, ghép gói, mã hóa. Thuần tính toán, không đụng Bluetooth.
// Theo tài liệu của unstrap (MIT, © 2026 OpenStrap contributors).

typealias Bytes = [UInt8]

extension Array where Element == UInt8 {
    /// Đọc số little-endian; người gọi đảm bảo đủ độ dài.
    func u16(_ at: Int) -> UInt16 { UInt16(self[at]) | UInt16(self[at + 1]) << 8 }
    func i16(_ at: Int) -> Int { Int(Int16(bitPattern: u16(at))) }
    func u32(_ at: Int) -> UInt32 { UInt32(u16(at)) | UInt32(u16(at + 2)) << 16 }

    static func le(_ v: UInt16) -> Bytes { [UInt8(truncatingIfNeeded: v), UInt8(v >> 8)] }
    static func le(_ v: UInt32) -> Bytes { (0..<4).map { UInt8(truncatingIfNeeded: v >> UInt32(8 * $0)) } }

    var crc32: UInt32 {
        ~reduce(UInt32.max) { crc, byte in
            (0..<8).reduce(crc ^ UInt32(byte)) { c, _ in c >> 1 ^ (c & 1 == 1 ? 0xEDB8_8320 : 0) }
        }
    }
}

enum StrapCrypto {
    /// AES-128-ECB không đệm; `data` phải chia hết cho 16.
    static func aes(_ data: Bytes, key: Bytes, decrypt: Bool = false) -> Bytes {
        precondition(key.count == 16 && data.count % 16 == 0)
        var out = Bytes(repeating: 0, count: data.count)
        var moved = 0
        let status = CCCrypt(
            CCOperation(decrypt ? kCCDecrypt : kCCEncrypt), CCAlgorithm(kCCAlgorithmAES), CCOptions(kCCOptionECBMode),
            key, 16, nil, data, data.count, &out, out.count, &moved)
        precondition(status == kCCSuccess && moved == data.count)
        return out
    }
}

/// Mã hóa của một phiên, suy từ bí mật chung ECDH và khóa của vòng.
struct StrapCipher {
    let sessionKey: Bytes
    private(set) var sent: UInt32
    private(set) var received: UInt32

    init(shared: Bytes, authKey: Bytes) {
        sessionKey = zip(shared[8..<24], authKey).map { $0 ^ $1 }
        sent = shared.u32(0)
        received = shared.u32(4)
    }

    static func size(_ plain: Int) -> Int { (plain + 8 + 15) / 16 * 16 }

    mutating func encrypt(_ payload: Bytes, session: UInt8) -> Bytes {
        var plain = payload + .le(sent)
        plain += .le(plain.crc32)
        plain += Bytes(repeating: 0, count: Self.size(payload.count) - plain.count)
        sent = UInt32((UInt64(sent) + 1) % 0xFFFF_FFFF)
        return StrapCrypto.aes(plain, key: sessionKey.map { $0 ^ session })
    }

    /// nil khi sai CRC hoặc bộ đếm lùi lại (gói cũ bị phát lại).
    mutating func decrypt(_ data: Bytes, length: Int, session: UInt8) -> Bytes? {
        guard data.count == Self.size(length) else { return nil }
        let plain = StrapCrypto.aes(data, key: sessionKey.map { $0 ^ session }, decrypt: true)
        let counter = plain.u32(length)
        guard Bytes(plain[..<(length + 4)]).crc32 == plain.u32(length + 4),
            (UInt64(counter) + 0xFFFF_FFFF - UInt64(received)) % 0xFFFF_FFFF <= 100_000
        else { return nil }
        received = counter
        return Bytes(plain[..<length])
    }
}

struct StrapMessage: Equatable {
    let endpoint: UInt16
    let payload: Bytes
}

enum StrapChunk {
    static let mtu = 20
    static let first: UInt8 = 1, last: UInt8 = 2, wantsAck: UInt8 = 4, encrypted: UInt8 = 8

    /// `length` là độ dài trước khi mã hóa.
    static func split(_ body: Bytes, length: Int, endpoint: UInt16, session: UInt8, encrypted: Bool, ack: Bool) -> [Bytes] {
        var chunks: [Bytes] = []
        var at = 0
        repeat {
            let index = chunks.count
            let header: Bytes = index == 0 ? .le(UInt32(length)) + .le(endpoint) : []
            let end = min(body.count, at + mtu - 5 - header.count)
            var flags: UInt8 = encrypted ? Self.encrypted : 0
            if index == 0 { flags |= first }
            if end == body.count { flags |= last }
            if ack, end == body.count || index % 16 == 15 { flags |= wantsAck }
            chunks.append([3, flags, 0, session, UInt8(truncatingIfNeeded: index)] + header + body[at..<end])
            at = end
        } while at < body.count
        return chunks
    }
}

/// Ghép các gói vòng gửi thành tin nhắn, và cho biết phải trả lời xác nhận gì.
struct StrapReassembler {
    private struct Partial {
        let session: UInt8, endpoint: UInt16, length: Int, encrypted: Bool
        var index: UInt8
        var data: Bytes
        var expected: Int { encrypted ? StrapCipher.size(length) : length }
    }
    private enum Status: UInt8 { case ok = 1, wrongSession = 2, lost = 3, badLength = 4, badCRC = 10 }

    var cipher: StrapCipher?
    private var partial: Partial?

    mutating func accept(_ chunk: Bytes) -> (message: StrapMessage?, ack: Bytes?) {
        guard chunk.count >= 5, chunk[0] == 3, chunk[2] == 0 else { return (nil, nil) }
        let (message, status) = take(chunk)
        let needsAck = chunk[1] & StrapChunk.wantsAck != 0 || status != .ok
        return (message, needsAck ? [4, 0, chunk[3], status.rawValue, chunk[4]] : nil)
    }

    private mutating func take(_ chunk: Bytes) -> (StrapMessage?, Status) {
        let (flags, session, index) = (chunk[1], chunk[3], chunk[4])
        if flags & StrapChunk.first != 0 {
            partial = nil
            guard chunk.count >= 11, chunk.u32(5) <= 1 << 20 else { return (nil, .badLength) }
            partial = Partial(
                session: session, endpoint: chunk.u16(9), length: Int(chunk.u32(5)),
                encrypted: flags & StrapChunk.encrypted != 0, index: index, data: Bytes(chunk[11...]))
        } else {
            guard let p = partial, p.session == session else { return (nil, .wrongSession) }
            guard index == p.index &+ 1 else {
                partial = nil
                return (nil, .lost)
            }
            partial!.index = index
            partial!.data += chunk[5...]
        }
        guard flags & StrapChunk.last != 0, let p = partial else { return (nil, .ok) }
        partial = nil
        guard p.data.count == p.expected else { return (nil, .badLength) }
        guard p.encrypted else { return (StrapMessage(endpoint: p.endpoint, payload: p.data), .ok) }
        guard let plain = cipher?.decrypt(p.data, length: p.length, session: p.session) else { return (nil, .badCRC) }
        return (StrapMessage(endpoint: p.endpoint, payload: plain), .ok)
    }
}
