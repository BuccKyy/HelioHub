import Foundation

enum SleepStage: String, CaseIterable, Codable, Sendable {
    // Thứ tự là độ ưu tiên khi các segment chồng nhau.
    case deep, rem, core, awake, inBed
}

struct SleepSegment: Codable, Equatable, Sendable {
    let start: Date
    let end: Date
    let stage: SleepStage
}

struct HeartRatePoint: Sendable {
    let date: Date
    let bpm: Double
}

enum WorkoutKind: Equatable, Sendable {
    case basketball, running, walking, cycling, swimming, strength
    /// Môn có bóng hoặc cầu khác, và mọi loại còn lại; giữ tên để hiện.
    case sport(String), other(String)
}

struct WorkoutEntry: Identifiable, Sendable {
    let id: String
    var kind: WorkoutKind
    let start: Date
    let end: Date
    var avgHR: Double?
    var maxHR: Double?
    var activeCalories: Double?
    var distanceKm: Double?

    var minutes: Double { end.timeIntervalSince(start) / 60 }
}

enum MetricSource: String, Codable, Sendable {
    case appleHealth, strap, live

    var shortLabel: String {
        switch self {
        case .appleHealth: "AH"
        case .strap: String(localized: "Vòng")
        case .live: "Live"
        }
    }
}

/// Chỉ số tổng hợp của một ngày. Mọi trường đều có thể thiếu.
struct DailySummary: Sendable {
    let day: Date
    var steps: Double?
    var activeCalories: Double?
    var restingHR: Double?
    var hrvAvgMs: Double?
    var spo2Avg: Double?
    var respiratoryRate: Double?
    var skinTempDelta: Double?
    /// Các số dưới đây chỉ có khi đọc thẳng từ vòng.
    var rmssdMs: Double?
    var skinTempC: Double?
    var peakHR: Double?
    var readiness: StrapReadiness?
    /// Nguồn dữ liệu cuối cùng cho từng chỉ số (hrv, rmssd, restingHR, breath, sleep, skinTemp, peakHR, heart).
    var sources: [String: MetricSource] = [:]
}

/// Dữ liệu thô từ một nguồn (Mock hoặc Apple Health), chưa chấm điểm.
struct HealthSnapshot: Sendable {
    var dailies: [DailySummary] = []
    var heartRate: [HeartRatePoint] = []  // sắp theo thời gian
    var sleep: [SleepSegment] = []
    var workouts: [WorkoutEntry] = []  // sắp theo thời gian
    var vitals: [Vital: [VitalPoint]] = [:]
    /// Zepp ghi RMSSD vào Apple Health, nên mọi số HRV theo đêm ở đây đều là RMSSD.
    var hrvIsRMSSD = false
}

struct Scores: Sendable {
    var strain: Double?
    var recovery: Double?
    var sleep: Double?
    var energyCurrent: Double?
    var baselineReady = false
}

/// Năng lượng ở cuối giờ `hour`; nil trước khi thức dậy và ở tương lai.
struct EnergyPoint: Identifiable, Sendable {
    let hour: Int
    let value: Double?
    var id: Int { hour }
}
