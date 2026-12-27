import Foundation

protocol HealthDataProvider: Sendable {
    /// Dữ liệu đủ để chấm điểm `days` ngày gần nhất, tính cả hôm nay.
    func snapshot(days: Int, now: Date, calendar: Calendar) async throws -> HealthSnapshot
    /// Các buổi tập kèm nhịp tim của từng buổi, mới nhất trước.
    func sessions(days: Int, now: Date, calendar: Calendar) async throws -> [TrainingSession]
}
