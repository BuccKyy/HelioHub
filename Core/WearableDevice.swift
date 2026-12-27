import Foundation

/// Thiết bị đeo chính mà người dùng đồng bộ vào Apple Health.
/// Giúp app tự điều chỉnh hướng dẫn đồng bộ và mở rộng cho Apple Watch, Garmin, Oura ngoài Amazfit Helio Strap.
enum WearableDevice: String, CaseIterable, Identifiable, Sendable {
    case helioStrap
    case appleWatch
    case garmin
    case oura
    case other

    var id: String { rawValue }

    var label: String {
        switch self {
        case .helioStrap: "Helio Strap"
        case .appleWatch: "Apple Watch"
        case .garmin: "Garmin"
        case .oura: "Oura Ring"
        case .other: "Thiết bị khác"
        }
    }

    var syncHint: String {
        switch self {
        case .helioStrap:
            "Apple Health chưa có dữ liệu. Trong Zepp, bật đồng bộ Apple Health. Sau đó mở Sức khỏe → ảnh hồ sơ → Ứng dụng → Helio Hub và cho phép đọc."
        case .appleWatch:
            "Đeo Apple Watch khi ngủ và tập luyện. Mở Sức khỏe → ảnh hồ sơ → Ứng dụng → Helio Hub và bật quyền đọc để app tự đồng bộ."
        case .garmin:
            "Trong Garmin Connect, bật Kết nối với Apple Health. Sau đó mở Sức khỏe → ảnh hồ sơ → Ứng dụng → Helio Hub để cho phép đọc."
        case .oura:
            "Trong app Oura, bật tích hợp Apple Health. Sau đó mở Sức khỏe → ảnh hồ sơ → Ứng dụng → Helio Hub để cho phép đọc."
        case .other:
            "Đảm bảo ứng dụng của vòng/đồng hồ đã bật ghi sang Apple Health, rồi cấp quyền đọc cho Helio Hub trong ứng dụng Sức khỏe."
        }
    }

    var supportsDirectStrap: Bool { self == .helioStrap }
}
