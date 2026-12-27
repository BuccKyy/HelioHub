import Foundation

/// Sao lưu cục bộ lịch sử, nhật ký, kỷ lục, tiến hóa, tùy chọn và dữ liệu đã đọc từ vòng.
/// Không bao giờ chứa khóa của vòng (Keychain) hay dữ liệu gốc Apple Health.
struct LocalBackup: Codable, Equatable {
    static let currentVersion = 1
    /// Lúc xuất tệp gần nhất, tính bằng giây từ 1970; 0 là chưa lần nào.
    static let lastKey = "lastBackup"

    var version = Self.currentVersion
    var exportedAt: Date
    var history: Data?
    var journal: Data?
    var records: Data?
    var recordsFormula: Int?
    var growth: Data?
    var maxHR: Int?
    var level: Int?
    /// Tệp của bản cũ không có mục này.
    var strap: Data?

    static func make(from defaults: UserDefaults, strap: StrapData?, now: Date = Date()) throws -> LocalBackup {
        try LocalBackup(
            exportedAt: now,
            history: defaults.data(forKey: "history.live"),
            journal: defaults.data(forKey: "journal.live"),
            records: defaults.data(forKey: "records.live"),
            recordsFormula: defaults.object(forKey: "records.live.formula") as? Int,
            growth: defaults.data(forKey: "growth.live"),
            maxHR: defaults.object(forKey: "maxHR") as? Int,
            level: defaults.object(forKey: "level") as? Int,
            strap: strap.map { try JSONEncoder().encode($0) }
        )
    }

    static func encode(from defaults: UserDefaults, strap: StrapData?, now: Date = Date()) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(make(from: defaults, strap: strap, now: now))
    }

    /// Kiểm tra định dạng và tính hợp lệ từng ngăn trước khi ghi đè vào UserDefaults.
    /// Trả về dữ liệu vòng (nếu có) để `StrapSync` gộp vào tệp của nó.
    static func restore(_ data: Data, into defaults: UserDefaults) throws -> StrapData? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let backup = try decoder.decode(LocalBackup.self, from: data)
        guard backup.version == currentVersion else {
            throw BackupError.unsupportedVersion
        }
        if let history = backup.history {
            _ = try JSONDecoder().decode(History.self, from: history)
        }
        if let journal = backup.journal {
            _ = try JSONDecoder().decode(Journal.self, from: journal)
        }
        if let records = backup.records {
            _ = try JSONDecoder().decode(Records.self, from: records)
        }
        if let growth = backup.growth {
            _ = try JSONDecoder().decode(Growth.self, from: growth)
        }
        let strap = try backup.strap.map { try JSONDecoder().decode(StrapData.self, from: $0) }
        if let maxHR = backup.maxHR, !(150...220).contains(maxHR) {
            throw BackupError.invalidValue("maxHR")
        }
        if let level = backup.level, !(1...99).contains(level) {
            throw BackupError.invalidValue("level")
        }

        if let history = backup.history { defaults.set(history, forKey: "history.live") }
        if let journal = backup.journal { defaults.set(journal, forKey: "journal.live") }
        if let records = backup.records { defaults.set(records, forKey: "records.live") }
        if let formula = backup.recordsFormula { defaults.set(formula, forKey: "records.live.formula") }
        if let growth = backup.growth { defaults.set(growth, forKey: "growth.live") }
        if let maxHR = backup.maxHR { defaults.set(maxHR, forKey: "maxHR") }
        if let level = backup.level { defaults.set(level, forKey: "level") }
        return strap
    }

    enum BackupError: LocalizedError, Equatable {
        case unsupportedVersion
        case invalidValue(String)

        var errorDescription: String? {
            switch self {
            case .unsupportedVersion: String(localized: "Phiên bản tệp sao lưu không được hỗ trợ.")
            case .invalidValue(let field): String(localized: "Giá trị không hợp lệ trong sao lưu (\(field)).")
            }
        }
    }
}
