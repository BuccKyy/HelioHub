import Foundation

/// Phần của một ngày mà widget cần. Lưu trong kho chung và đọc được cả khi máy đang khóa.
struct WidgetSnapshot: Codable, Equatable {
    var day: Date
    var updated: Date
    var isSample: Bool
    var maxHR: Double
    var recovery, strain, energy, sleep: Double?
    var bpm, restingHR, hrv, steps, sleepMinutes: Double?
    var bpmDate: Date?
    /// Nhịp tim trung bình từng giờ; nil là giờ không có số.
    var hours: [Double?] = []
    var growth: Growth?

    init(report: DayReport, updated: Date, isSample: Bool, maxHR: Double, growth: Growth? = nil) {
        self.growth = growth
        (day, self.updated, self.isSample, self.maxHR) = (report.day, updated, isSample, maxHR)
        (recovery, strain) = (report.scores.recovery, report.scores.strain)
        (energy, sleep) = (report.scores.energyCurrent, report.scores.sleep)
        (bpm, bpmDate) = (report.heartRate.last?.bpm, report.heartRate.last?.date)
        (restingHR, hrv, steps) = (report.daily.restingHR, report.daily.hrvAvgMs, report.daily.steps)
        sleepMinutes = report.sleep?.asleepMinutes
        hours = report.hourly
    }

    var isEmpty: Bool { [recovery, strain, energy, sleep, bpm, steps].allSatisfy { $0 == nil } }

    /// Qua ngày mới thì bỏ số của hôm qua, không để nó trông như số hôm nay.
    func valid(on date: Date, calendar: Calendar = .current) -> WidgetSnapshot {
        guard !calendar.isDate(date, inSameDayAs: day) else { return self }
        var out = self
        out.day = calendar.startOfDay(for: date)
        (out.recovery, out.strain, out.energy, out.sleep) = (nil, nil, nil, nil)
        (out.bpm, out.bpmDate, out.restingHR, out.hrv, out.steps, out.sleepMinutes) = (nil, nil, nil, nil, nil, nil)
        out.hours = []
        return out
    }

    private static var url: URL { Shared.folder.appending(path: "widget.json") }

    static func load(from url: URL? = nil) -> WidgetSnapshot? {
        try? JSONDecoder().decode(WidgetSnapshot.self, from: Data(contentsOf: url ?? Self.url))
    }

    func save(to url: URL? = nil) {
        let target = url ?? Self.url
        if (try? JSONEncoder().encode(self).write(to: target, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])) != nil {
            Shared.excludeFromBackup(target)
        }
    }

    /// Widget tự lấy số mới. Máy khóa thì Apple Health đóng lại, khi đó giữ bản đã lưu.
    static func refreshed(now: Date = Date(), calendar: Calendar = .current) async -> WidgetSnapshot? {
        guard let saved = load() else { return nil }
        guard !saved.isSample, now.timeIntervalSince(saved.updated) > 120, StrapData.isReadable,
              let health = try? await HealthKitProvider(asksPermission: false).snapshot(days: 1, now: now, calendar: calendar)
        else { return saved }
        let report = DayReport(
            day: now, snapshot: health.combinedWithStrap(calendar: calendar), now: now, maxHR: saved.maxHR, calendar: calendar)
        let fresh = WidgetSnapshot(report: report, updated: now, isSample: false, maxHR: saved.maxHR, growth: saved.growth)
        guard !fresh.isEmpty else { return saved }
        fresh.save()
        return fresh
    }
}
