import Foundation

/// Ngôn ngữ đang hiển thị. Theo cài đặt của iOS; máy không dùng tiếng Việt thì app hiện tiếng Anh.
enum Language {
    static let isVietnamese = Bundle.main.preferredLocalizations.first?.hasPrefix("vi") ?? false
    /// Số, ngày và thứ viết đúng thứ tiếng của giao diện, giữ vùng mà người dùng chọn cho tiếng Anh.
    static let locale = isVietnamese ? Locale(identifier: "vi_VN") : english(region: Locale.current.region?.identifier ?? "US")
    /// Cả app dùng giờ 24, nên vùng quen giờ 12 như Mỹ cũng phải ra 22:00 chứ không phải 10:00.
    static func english(region: String) -> Locale { Locale(identifier: "en_\(region)@hours=h23") }
}
