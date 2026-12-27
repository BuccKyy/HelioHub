import Foundation

/// Gói tin nhịp tim chuẩn Bluetooth (Heart Rate Measurement, 0x2A37).
struct HeartRateMeasurement: Equatable {
    let bpm: Int
    /// nil khi thiết bị không báo có chạm da hay không.
    let onSkin: Bool?

    init?(_ data: Data) {
        let bytes = [UInt8](data)
        guard let flags = bytes.first else { return nil }
        // Bit 0: BPM dài 16 bit (little-endian) thay vì 8 bit.
        if flags & 0x01 != 0 {
            guard bytes.count >= 3 else { return nil }
            bpm = Int(bytes[1]) | Int(bytes[2]) << 8
        } else {
            guard bytes.count >= 2 else { return nil }
            bpm = Int(bytes[1])
        }
        // Bit 2: có cảm biến chạm da; bit 1: đang chạm.
        onSkin = flags & 0x04 != 0 ? flags & 0x02 != 0 : nil
        // 0 nghĩa là chưa đo được, không phải nhịp tim thật.
        guard (25...250).contains(bpm) else { return nil }
    }
}
