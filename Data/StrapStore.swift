import Foundation
import Security

/// Dữ liệu đã đọc từ vòng, cất trên iPhone. Số liệu và mốc đọc tiếp nằm chung một tệp nên luôn khớp nhau.
struct StrapData: Codable, Equatable {
    var cursors: [UInt8: Date] = [:]
    var hrv: [Date: Double] = [:]
    /// Theo ngày thức dậy.
    var nights: [Date: [SleepSegment]] = [:]
    var lastSync: Date?
    var rmssd: [Date: Double] = [:]
    var breath: [Date: Double] = [:]
    var restingHR: [Date: Double] = [:]
    var peakHR: [Date: Double] = [:]
    var temperature = MinuteSeries()
    var heart = MinuteSeries()
    var readiness: [Date: StrapReadiness] = [:]

    private static var url: URL { Shared.folder.appending(path: "strap.json") }

    /// Sai khi tệp có đó nhưng máy đang khóa nên chưa mở được.
    static var isReadable: Bool { !FileManager.default.fileExists(atPath: url.path) || (try? Data(contentsOf: url)) != nil }

    static func load(from url: URL? = nil) -> StrapData {
        (try? JSONDecoder().decode(StrapData.self, from: Data(contentsOf: url ?? Self.url))) ?? StrapData()
    }

    func save(to url: URL? = nil) throws {
        let url = url ?? Self.url
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(self).write(to: url, options: [.atomic, .completeFileProtectionUnlessOpen])
        Shared.excludeFromBackup(url)
    }

    static func delete() { try? FileManager.default.removeItem(at: url) }

    /// Để sao lưu: nil khi chưa đọc vòng lần nào. Tệp có mà không đọc được thì báo lỗi, không lặng lẽ bỏ qua.
    static func forBackup(from url: URL? = nil) throws -> StrapData? {
        let url = url ?? Self.url
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        return try JSONDecoder().decode(StrapData.self, from: Data(contentsOf: url))
    }

    /// Gộp bản sao lưu vào dữ liệu đang có; chỗ nào cả hai cùng có thì giữ số đang có.
    mutating func fill(from backup: StrapData) {
        cursors.merge(backup.cursors, uniquingKeysWith: max)
        hrv.merge(backup.hrv) { ours, _ in ours }
        nights.merge(backup.nights) { ours, _ in ours }
        lastSync = [lastSync, backup.lastSync].compactMap { $0 }.max()
        rmssd.merge(backup.rmssd) { ours, _ in ours }
        breath.merge(backup.breath) { ours, _ in ours }
        restingHR.merge(backup.restingHR) { ours, _ in ours }
        peakHR.merge(backup.peakHR) { ours, _ in ours }
        temperature.fill(from: backup.temperature)
        heart.fill(from: backup.heart)
        readiness.merge(backup.readiness) { ours, _ in ours }
    }

    mutating func add(_ kind: StrapByte, _ data: Bytes) -> Date? {
        let (values, last) = kind.parse(data)
        switch kind {
        case .rmssd: rmssd.merge(values) { $1 }
        case .breath: breath.merge(values) { $1 }
        case .restingHR: restingHR.merge(values) { $1 }
        case .peakHR: peakHR.merge(values) { $1 }
        }
        return last
    }

    mutating func add(_ records: [StrapHRV]) {
        for r in records where r.isPlausible && StrapCheck.isPast(r.date) { hrv[r.date] = r.sdnn }
    }

    mutating func add(_ records: [StrapNight]) {
        for r in records where StrapCheck.isPast(r.day) { nights[r.day] = r.segments.isEmpty ? nil : r.segments }
    }

    func hrvByDay(_ calendar: Calendar) -> [Date: Double] {
        Dictionary(grouping: hrv) { calendar.startOfDay(for: $0.key) }
            .mapValues { $0.reduce(0) { $0 + $1.value } / Double($0.count) }
    }

    /// Các đêm có cả ba: HRV của Apple Health, SDNN và RMSSD của vòng.
    func hrvNights(in snapshot: HealthSnapshot, calendar: Calendar) -> [(health: Double, sdnn: Double, rmssd: Double)] {
        nights.keys.compactMap { day in
            let window = snapshot.nightWindow(of: day)
            func mean(_ samples: [Date: Double]) -> Double? { Stats.mean(samples.filter { window.contains($0.key) }.map(\.value)) }
            guard let health = Stats.mean((snapshot.vitals[.hrv] ?? []).filter { window.contains($0.date) }.map(\.value)),
                let sdnn = mean(hrv), let rmssd = mean(rmssd)
            else { return nil }
            return (health, sdnn, rmssd)
        }
    }

    /// Mỗi chỉ số của một ngày chỉ lấy từ một nguồn: vòng nếu có, không thì giữ Apple Health.
    /// `healthHRV` là loại HRV mà Zepp ghi vào Apple Health, khi đã biết.
    func merged(into snapshot: HealthSnapshot, calendar: Calendar, healthHRV: HealthHRV? = nil) -> HealthSnapshot {
        var out = snapshot
        var sleepDays = Set<Date>()
        for (day, segments) in nights {
            // Cùng khung giờ đêm với `DayReport`.
            let night = day.addingTimeInterval(-6 * 3600)..<day.addingTimeInterval(12 * 3600)
            let ours = segments.filter { night.contains($0.start) }
            guard !ours.isEmpty else { continue }
            out.sleep.removeAll { night.contains($0.start) }
            out.sleep += ours
            sleepDays.insert(day)
        }
        // HRV tính trong lúc ngủ, nên phải làm sau khi đã chốt giấc ngủ.
        out.vitals[.rmssd] = []
        if healthHRV == .rmssd {
            // Mọi đêm đều theo RMSSD, để nền không trộn hai cách tính.
            out.hrvIsRMSSD = true
            out.vitals[.rmssd] = out.vitals[.hrv]
            out.vitals[.hrv] = []
        }
        for i in out.dailies.indices {
            let day = out.dailies[i].day
            if sleepDays.contains(day) { out.dailies[i].sources["sleep"] = .strap }
            let window = out.nightWindow(of: day)
            /// Đưa các mẫu trong đêm vào ảnh chụp thay cho mẫu của Apple Health, trả về trung bình đã bỏ mẫu lạc.
            func night(_ vital: Vital, _ samples: [Date: Double], floor: Double) -> Double? {
                let ours = samples.filter { window.contains($0.key) }.map { VitalPoint(date: $0.key, value: $0.value) }
                if !ours.isEmpty, out.vitals[vital] != nil {
                    out.vitals[vital]!.removeAll { window.contains($0.date) }
                    out.vitals[vital]! += ours
                }
                return HealthSnapshot.robustMean(ours.map(\.value), floor: floor)
            }
            if let mean = night(.hrv, hrv, floor: 3.0) {
                out.dailies[i].hrvAvgMs = mean
                out.dailies[i].sources["hrv"] = .strap
            }
            if let mean = night(.breathing, breath, floor: 0.5) {
                out.dailies[i].respiratoryRate = mean
                out.dailies[i].sources["breath"] = .strap
            }
            let fromHealth = out.hrvIsRMSSD ? HealthSnapshot.robustMean(out.vitals[.rmssd]!.filter { window.contains($0.date) }.map(\.value), floor: 3.0) : nil
            if let mean = night(.rmssd, rmssd, floor: 3.0) {
                out.dailies[i].rmssdMs = mean
                out.dailies[i].sources["rmssd"] = .strap
            } else {
                out.dailies[i].rmssdMs = fromHealth
            }
            out.dailies[i].readiness = readiness[day]
            let skinPoints = temperature.values(in: window).map { VitalPoint(date: $0.date, value: $0.value / 100) }
            if skinPoints.count >= 30 {
                out.dailies[i].skinTempC = HealthSnapshot.robustMean(skinPoints.map(\.value), floor: 0.15)
                out.dailies[i].sources["skinTemp"] = .strap
                if out.vitals[.temperature] != nil {
                    out.vitals[.temperature]!.removeAll { window.contains($0.date) }
                    out.vitals[.temperature]! += skinPoints
                } else {
                    out.vitals[.temperature] = skinPoints
                }
            }

            func ofDay(_ samples: [Date: Double]) -> [Double] {
                samples.filter { calendar.isDate($0.key, inSameDayAs: day) }.sorted { $0.key < $1.key }.map(\.value)
            }
            // Vòng và Zepp có thể định nghĩa nhịp nghỉ khác nhau, nên chỉ lấp ngày Apple Health không có.
            if out.dailies[i].restingHR == nil, let rhr = ofDay(restingHR).last {
                out.dailies[i].restingHR = rhr
                out.dailies[i].sources["restingHR"] = .strap
            }
            if let peak = ofDay(peakHR).max() {
                out.dailies[i].peakHR = peak
                out.dailies[i].sources["peakHR"] = .strap
            }
        }
        for vital in out.vitals.keys { out.vitals[vital]!.sort { $0.date < $1.date } }

        // Chỉ lấp phút Apple Health chưa có, trong khoảng ngày đang tải.
        guard let first = out.dailies.first?.day else { return out }
        let minutes = heart.all.filter { $0.date >= first }
        let before = out.heartRate.count
        out = LiveLog(minutes: Dictionary(uniqueKeysWithValues: minutes.map { ($0.date, $0.value) })).merged(into: out, calendar: calendar)
        if out.heartRate.count > before {
            for i in out.dailies.indices where out.dailies[i].sources["heart"] == .live {
                out.dailies[i].sources["heart"] = .strap
            }
        }
        return out
    }
}

extension StrapData {
    /// Tệp của bản cũ thiếu các mục mới; thiếu thì coi như trống, không được bỏ cả tệp.
    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func read<T: Decodable>(_ key: CodingKeys, _ empty: T) throws -> T { try c.decodeIfPresent(T.self, forKey: key) ?? empty }
        self.init(
            cursors: try read(.cursors, [:]), hrv: try read(.hrv, [:]), nights: try read(.nights, [:]),
            lastSync: try c.decodeIfPresent(Date.self, forKey: .lastSync),
            rmssd: try read(.rmssd, [:]), breath: try read(.breath, [:]), restingHR: try read(.restingHR, [:]),
            peakHR: try read(.peakHR, [:]), temperature: try read(.temperature, MinuteSeries()), heart: try read(.heart, MinuteSeries()),
            readiness: try read(.readiness, [:]))
    }
}

/// Khóa của vòng, chỉ nằm trong Keychain của iPhone này.
enum StrapKey {
    private static let query: [CFString: Any] = [
        kSecClass: kSecClassGenericPassword, kSecAttrService: "com.duc.HelioHub.strap", kSecAttrAccount: "authKey",
    ]

    /// Nhận 32 ký tự hex, có hoặc không có `0x` ở đầu.
    static func parse(_ text: String) -> Bytes? {
        var hex = text.filter { !$0.isWhitespace }.lowercased()
        if hex.hasPrefix("0x") { hex.removeFirst(2) }
        let digits = hex.compactMap { $0.isASCII ? $0.hexDigitValue : nil }
        guard hex.count == 32, digits.count == 32 else { return nil }
        return stride(from: 0, to: 32, by: 2).map { UInt8(digits[$0] << 4 | digits[$0 + 1]) }
    }

    static func load() -> Bytes? {
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query.merging([kSecReturnData: true]) { $1 } as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data, data.count == 16 else { return nil }
        return Bytes(data)
    }

    static func save(_ key: Bytes) -> Bool {
        delete()
        let item = query.merging([
            kSecValueData: Data(key), kSecAttrAccessible: kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
        ]) { $1 }
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }

    static func delete() { SecItemDelete(query as CFDictionary) }
}
