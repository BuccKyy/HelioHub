import Foundation

/// Kho chung của app và widget, chỉ nằm trên iPhone này.
enum Shared {
    static let group = Bundle.main.object(forInfoDictionaryKey: "AppGroup") as? String ?? ""
    static let folder = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) ?? .applicationSupportDirectory
    static let defaults = UserDefaults(suiteName: group) ?? .standard

    /// Bản trước cất dữ liệu vòng trong thư mục riêng của app, nơi widget không đọc được.
    static func migrate() {
        let old = URL.applicationSupportDirectory.appending(path: "strap.json"), new = folder.appending(path: "strap.json")
        guard old != new, !FileManager.default.fileExists(atPath: new.path) else { return }
        try? FileManager.default.moveItem(at: old, to: new)
        excludeFromBackup(new)
    }

    /// Tránh để tệp JSON sức khỏe lọt vào bản sao lưu Finder/iTunes.
    static func excludeFromBackup(_ url: URL) {
        var target = url
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? target.setResourceValues(values)
    }
}

/// Nhịp tim trực tiếp, gộp trung bình từng phút và giữ hai ngày, để lấp chỗ Apple Health chưa có.
struct LiveLog: Codable, Equatable {
    var minutes: [Date: Double] = [:]

    private static let lock = NSLock()
    private static var url: URL { Shared.folder.appending(path: "live.json") }

    static func minute(of date: Date) -> Date {
        Date(timeIntervalSinceReferenceDate: (date.timeIntervalSinceReferenceDate / 60).rounded(.down) * 60)
    }

    static func load(from url: URL? = nil) -> LiveLog {
        lock.withLock { loadUnlocked(from: url ?? Self.url) }
    }

    private static func loadUnlocked(from url: URL) -> LiveLog {
        (try? JSONDecoder().decode(LiveLog.self, from: Data(contentsOf: url))) ?? LiveLog()
    }

    static func add(_ point: HeartRatePoint, to url: URL? = nil) {
        lock.withLock {
            let target = url ?? Self.url
            var log = loadUnlocked(from: target)
            log.minutes[minute(of: point.date)] = point.bpm
            log.minutes = log.minutes.filter { point.date.timeIntervalSince($0.key) < 2 * 86400 }
            if (try? JSONEncoder().encode(log).write(to: target, options: [.atomic, .completeFileProtectionUnlessOpen])) != nil {
                Shared.excludeFromBackup(target)
            }
        }
    }

    /// Phút nào Apple Health đã có số thì giữ số đó, nên không phút nào bị tính hai lần.
    func merged(into snapshot: HealthSnapshot, calendar: Calendar = .current) -> HealthSnapshot {
        guard !minutes.isEmpty else { return snapshot }
        let known = Set(snapshot.heartRate.map { Self.minute(of: $0.date) })
        let added = minutes.filter { !known.contains($0.key) }.map { HeartRatePoint(date: $0.key, bpm: $0.value) }
        guard !added.isEmpty else { return snapshot }
        var out = snapshot
        out.heartRate += added
        out.heartRate.sort { $0.date < $1.date }
        let liveDays = Set(added.map { calendar.startOfDay(for: $0.date) })
        for i in out.dailies.indices where liveDays.contains(out.dailies[i].day) && out.dailies[i].sources["heart"] == nil {
            out.dailies[i].sources["heart"] = .live
        }
        return out
    }
}

extension HealthSnapshot {
    /// Apple Health cộng với những gì đã đọc thẳng từ vòng. App và widget đều đi qua đây nên luôn ra cùng một số.
    func combinedWithStrap(calendar: Calendar) -> HealthSnapshot {
        let strap = StrapData.load()
        HealthHRV.learn(strap.hrvNights(in: self, calendar: calendar))
        return LiveLog.load().merged(into: strap.merged(into: self, calendar: calendar, healthHRV: .known)).withNightlyMeans()
    }
}
