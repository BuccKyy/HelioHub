import Foundation

/// ECDH trên đường cong NIST B-163, loại mà vòng dùng khi xác thực. iOS không có sẵn đường cong này.
/// Theo tài liệu và mã tham khảo của unstrap (MIT, © 2026 OpenStrap contributors).
enum B163 {
    /// Đa thức trên GF(2), tối đa 192 bit.
    struct Field: Equatable {
        var lo: UInt64 = 0, mid: UInt64 = 0, hi: UInt64 = 0

        static let zero = Field()
        static let one = Field(lo: 1)

        var isZero: Bool { lo | mid | hi == 0 }
        var bitWidth: Int {
            if hi != 0 { return 192 - hi.leadingZeroBitCount }
            if mid != 0 { return 128 - mid.leadingZeroBitCount }
            return 64 - lo.leadingZeroBitCount
        }
        func bit(_ i: Int) -> Bool { ((i < 64 ? lo : i < 128 ? mid : hi) >> UInt64(i % 64)) & 1 == 1 }

        static func ^ (a: Field, b: Field) -> Field { Field(lo: a.lo ^ b.lo, mid: a.mid ^ b.mid, hi: a.hi ^ b.hi) }
        static func << (a: Field, n: Int) -> Field {
            var (r, n) = (a, n)
            while n >= 64 { (r, n) = (Field(lo: 0, mid: r.lo, hi: r.mid), n - 64) }
            guard n > 0 else { return r }
            let (l, d) = (UInt64(n), UInt64(64 - n))
            return Field(lo: r.lo << l, mid: r.mid << l | r.lo >> d, hi: r.hi << l | r.mid >> d)
        }

        /// 24 byte, byte thấp trước.
        init(bytes: some Collection<UInt8>) {
            for (i, b) in bytes.enumerated() { self = self ^ (Field(lo: UInt64(b)) << (8 * i)) }
        }
        init(lo: UInt64 = 0, mid: UInt64 = 0, hi: UInt64 = 0) { (self.lo, self.mid, self.hi) = (lo, mid, hi) }
        var bytes: [UInt8] { [lo, mid, hi].flatMap { w in (0..<8).map { UInt8(truncatingIfNeeded: w >> UInt64(8 * $0)) } } }
    }

    struct Point: Equatable { var x: Field, y: Field }

    private static let degree = 163
    private static let modulus = Field(lo: 0xC9, hi: 1 << 35)  // x^163 + x^7 + x^6 + x^3 + 1
    private static let b = hex("20a601907b8c953ca1481eb10512f78744a3205fd")
    static let generator = Point(x: hex("3f0eba16286a2d57ea0991168d4994637e8343e36"), y: hex("0d51fbc6c71a0094fa2cdd545b11c5c0c797324f1"))

    private static func hex(_ s: String) -> Field {
        s.reduce(.zero) { ($0 << 4) ^ Field(lo: UInt64($1.hexDigitValue!)) }
    }

    static func multiply(_ a: Field, _ b: Field) -> Field {
        var (out, x) = (Field.zero, a)
        for i in 0..<b.bitWidth {
            if b.bit(i) { out = out ^ x }
            x = x << 1
            if x.bit(degree) { x = x ^ modulus }
        }
        return out
    }

    /// Nghịch đảo bằng thuật toán Euclid mở rộng; `a` phải khác 0.
    static func inverse(_ a: Field) -> Field {
        var (u, v, g, h) = (a, modulus, Field.one, Field.zero)
        while u != .one {
            var shift = u.bitWidth - v.bitWidth
            if shift < 0 { (u, v, g, h, shift) = (v, u, h, g, -shift) }
            u = u ^ (v << shift)
            g = g ^ (h << shift)
        }
        return g
    }

    static func isOnCurve(_ p: Point) -> Bool {
        guard p.x.bitWidth <= degree, p.y.bitWidth <= degree else { return false }
        let x2 = multiply(p.x, p.x)
        return multiply(p.y, p.y) ^ multiply(p.x, p.y) == multiply(x2, p.x) ^ x2 ^ b
    }

    /// nil là điểm vô cực.
    private static func double(_ p: Point?) -> Point? {
        guard let p, !p.x.isZero else { return nil }
        let l = p.x ^ multiply(p.y, inverse(p.x))
        let x = multiply(l, l) ^ l ^ .one
        return Point(x: x, y: multiply(p.x, p.x) ^ multiply(l ^ .one, x))
    }

    private static func add(_ p: Point?, _ q: Point) -> Point? {
        guard let p else { return q }
        if p.x == q.x { return p.y == q.y ? double(p) : nil }
        let l = multiply(p.y ^ q.y, inverse(p.x ^ q.x))
        let x = multiply(l, l) ^ l ^ p.x ^ q.x ^ .one
        return Point(x: x, y: multiply(l, p.x ^ x) ^ x ^ p.y)
    }

    static func multiply(_ k: Field, _ p: Point) -> Point? {
        var out: Point?
        for i in (0..<k.bitWidth).reversed() {
            out = double(out)
            if k.bit(i) { out = add(out, p) }
        }
        return out
    }

    /// Mọi số khác 0 dưới 2^162 đều nhỏ hơn bậc của nhóm nên dùng làm khóa riêng được.
    static func randomPrivateKey() -> Field {
        while true {
            let k = Field(lo: .random(in: 0 ... .max), mid: .random(in: 0 ... .max), hi: .random(in: 0..<(1 << 34)))
            if !k.isZero { return k }
        }
    }

    static func publicKey(_ k: Field) -> [UInt8] {
        let p = multiply(k, generator)!
        return p.x.bytes + p.y.bytes
    }

    /// nil khi khóa của bên kia không nằm trên đường cong.
    static func sharedSecret(_ k: Field, peer: [UInt8]) -> [UInt8]? {
        guard peer.count == 48 else { return nil }
        let p = Point(x: Field(bytes: peer[0..<24]), y: Field(bytes: peer[24..<48]))
        guard isOnCurve(p) else { return nil }
        return multiply(k, p)?.x.bytes
    }
}
