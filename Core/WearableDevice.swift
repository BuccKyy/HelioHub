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
        case .other: String(localized: "Thiết bị khác")
        }
    }

    var syncHint: String {
        switch self {
        case .helioStrap:
            String(localized: "Apple Health chưa có dữ liệu. Trong Zepp, bật đồng bộ Apple Health. Sau đó mở Sức khỏe → ảnh hồ sơ → Ứng dụng → Helio Hub và cho phép đọc.")
        case .appleWatch:
            String(localized: "Đeo Apple Watch khi ngủ và tập luyện. Mở Sức khỏe → ảnh hồ sơ → Ứng dụng → Helio Hub và bật quyền đọc để app tự đồng bộ.")
        case .garmin:
            String(localized: "Trong Garmin Connect, bật Kết nối với Apple Health. Sau đó mở Sức khỏe → ảnh hồ sơ → Ứng dụng → Helio Hub để cho phép đọc.")
        case .oura:
            String(localized: "Trong app Oura, bật tích hợp Apple Health. Sau đó mở Sức khỏe → ảnh hồ sơ → Ứng dụng → Helio Hub để cho phép đọc.")
        case .other:
            String(localized: "Đảm bảo ứng dụng của vòng/đồng hồ đã bật ghi sang Apple Health, rồi cấp quyền đọc cho Helio Hub trong ứng dụng Sức khỏe.")
        }
    }

    /// Việc cần làm trước khi Helio Hub hỏi quyền đọc.
    var setupHint: String {
        switch self {
        case .helioStrap: String(localized: "Trong Zepp, bật đồng bộ với Apple Health. Zepp chuyển số đo sang đó, rồi Helio Hub đọc.")
        case .appleWatch: String(localized: "Đeo Apple Watch khi ngủ và khi tập. Số đo tự vào Apple Health, rồi Helio Hub đọc.")
        case .garmin: String(localized: "Trong Garmin Connect, bật kết nối với Apple Health. Garmin chuyển số đo sang đó, rồi Helio Hub đọc.")
        case .oura: String(localized: "Trong app Oura, bật Apple Health. Oura chuyển số đo sang đó, rồi Helio Hub đọc.")
        case .other: String(localized: "Trong app của vòng hoặc đồng hồ, bật ghi sang Apple Health, rồi Helio Hub đọc từ đó.")
        }
    }

    var supportsDirectStrap: Bool { self == .helioStrap }
}
