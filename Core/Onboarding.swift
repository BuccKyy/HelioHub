import Foundation

/// Hướng dẫn chỉ hiện ở lần đầu; người đã dùng app trước khi có hướng dẫn thì không thấy.
enum Onboarding {
    static let key = "needsOnboarding"

    /// Gọi một lần lúc mở app, trước khi có gì được lưu. Lần sau giữ nguyên câu trả lời đã ghi.
    static func prepare(_ defaults: UserDefaults = .standard) {
        guard defaults.object(forKey: key) == nil else { return }
        let used = ["source", "history.live", "history.mock"].contains { defaults.object(forKey: $0) != nil }
        defaults.set(!used, forKey: key)
        // Tên mặc định cũ là "DUC" và không được lưu, nên ghi lại cho máy đã dùng app trước khi mặc định thành trống.
        if used, defaults.object(forKey: "playerName") == nil { defaults.set("DUC", forKey: "playerName") }
    }
}
