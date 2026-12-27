import XCTest

@testable import HelioHub

final class OptimizationTests: XCTestCase {
    private let utc7: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(secondsFromGMT: 7 * 3600)!
        return c
    }()

    private func day(_ d: Int) -> Date {
        utc7.date(from: DateComponents(year: 2026, month: 12, day: d))!
    }

    func testRemindersExpiringSoonThreshold() {
        let now = day(25)
        XCTAssertTrue(Reminders.isExpiringSoon(expiry: now.addingTimeInterval(35 * 3600), now: now))
        XCTAssertTrue(Reminders.isExpiringSoon(expiry: now.addingTimeInterval(-60), now: now))
        XCTAssertFalse(Reminders.isExpiringSoon(expiry: now.addingTimeInterval(40 * 3600), now: now))
        XCTAssertFalse(Reminders.isExpiringSoon(expiry: nil, now: now))
    }

    func testLocalBackupRoundTripAndValidation() throws {
        let suiteA = "test.backup.a.\(UUID().uuidString)"
        let suiteB = "test.backup.b.\(UUID().uuidString)"
        let a = UserDefaults(suiteName: suiteA)!
        let b = UserDefaults(suiteName: suiteB)!
        defer {
            a.removePersistentDomain(forName: suiteA)
            b.removePersistentDomain(forName: suiteB)
        }

        var journal = Journal()
        journal[day(24), utc7] = [.alcohol]
        a.set(try JSONEncoder().encode(journal), forKey: "journal.live")
        a.set(195, forKey: "maxHR")
        a.set(5, forKey: "level")
        a.set(2, forKey: "records.live.formula")

        let data = try LocalBackup.encode(from: a, strap: nil, now: day(25))
        let text = String(decoding: data, as: UTF8.self)
        XCTAssertFalse(text.contains("authKey"), "không được xuất khóa vòng")

        XCTAssertNil(try LocalBackup.restore(data, into: b), "tệp cũ không có dữ liệu vòng vẫn khôi phục được")
        XCTAssertEqual(b.integer(forKey: "maxHR"), 195)
        XCTAssertEqual(b.integer(forKey: "level"), 5)
        XCTAssertEqual(b.integer(forKey: "records.live.formula"), 2)
        let restoredJournal = try JSONDecoder().decode(Journal.self, from: XCTUnwrap(b.data(forKey: "journal.live")))
        XCTAssertEqual(restoredJournal[day(24), utc7], [.alcohol])

        // Từ chối phiên bản lạ hoặc giá trị ngoài khoảng.
        var bad = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        bad["version"] = 99
        XCTAssertThrowsError(try LocalBackup.restore(JSONSerialization.data(withJSONObject: bad), into: b))

        bad["version"] = 1
        bad["maxHR"] = 500
        XCTAssertThrowsError(try LocalBackup.restore(JSONSerialization.data(withJSONObject: bad), into: b))
    }

    @MainActor
    func testBackupCarriesStrapDataAndMerges() async throws {
        let suite = "test.backup.strap.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        let file = FileManager.default.temporaryDirectory.appending(path: "strap-\(UUID().uuidString).json")
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: file) }
        XCTAssertNil(try StrapData.forBackup(from: file), "chưa đọc vòng lần nào")

        var old = StrapData()
        old.cursors = [73: day(24), 87: day(24)]
        old.lastSync = day(24)
        old.rmssd = [day(23): 40, day(24): 41]
        old.heart[day(24)] = 60
        old.heart[day(24).addingTimeInterval(60)] = 61
        let data = try LocalBackup.encode(from: defaults, strap: old, now: day(25))
        XCTAssertFalse(String(decoding: data, as: UTF8.self).contains("authKey"))
        let saved = try XCTUnwrap(LocalBackup.restore(data, into: defaults))
        XCTAssertEqual(saved, old)

        // Máy trống: nhận nguyên bản sao lưu.
        let sync = StrapSync(defaults: defaults)
        try await sync.restore(saved, file: file)
        XCTAssertEqual(try StrapData.forBackup(from: file), old)
        XCTAssertEqual(sync.lastSync, day(24))

        // Máy đã có số mới hơn: giữ số mới, chỉ lấp chỗ trống.
        var newer = StrapData()
        newer.cursors = [73: day(25)]
        newer.lastSync = day(25)
        newer.rmssd = [day(24): 50]
        newer.heart[day(24)] = 70
        try newer.save(to: file)
        try await sync.restore(saved, file: file)
        let merged = StrapData.load(from: file)
        XCTAssertEqual(merged.cursors, [73: day(25), 87: day(24)])
        XCTAssertEqual(merged.lastSync, day(25))
        XCTAssertEqual(merged.rmssd, [day(23): 40, day(24): 50])
        XCTAssertEqual(merged.heart[day(24)], 70)
        XCTAssertEqual(merged.heart[day(24).addingTimeInterval(60)], 61)

        // Tệp hỏng: báo lỗi, không coi như trống.
        try Data("x".utf8).write(to: file)
        XCTAssertThrowsError(try StrapData.forBackup(from: file))
        var bad = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        bad["strap"] = Data("x".utf8).base64EncodedString()
        bad["maxHR"] = 180
        XCTAssertThrowsError(try LocalBackup.restore(JSONSerialization.data(withJSONObject: bad), into: defaults))
        XCTAssertNil(defaults.object(forKey: "maxHR"), "ngăn vòng hỏng thì không ghi đè gì")
    }

    func testBackupReminderIsWeekly() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh")!
        func at(_ day: Int, _ hour: Int) -> Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))! }
        func dates(_ last: Date?, now: Date) -> [Date] {
            Reminders.items([.backup], bed: nil, hasLoggedToday: false, expiry: nil, lastBackup: last, now: now, calendar: calendar).map(\.date)
        }
        XCTAssertEqual(dates(nil, now: at(25, 9)), [at(27, 20)], "Chủ nhật 27/12")
        XCTAssertEqual(dates(at(20, 21), now: at(25, 9)), [at(27, 20)])
        XCTAssertEqual(dates(at(24, 9), now: at(25, 9)), [], "vừa sao lưu thì không nhắc")
        XCTAssertEqual(dates(nil, now: at(27, 21)), [calendar.date(from: DateComponents(year: 2027, month: 1, day: 3, hour: 20))!])
    }

    func testLiveLogExcludedFromBackupAndSourcesTagged() throws {
        let tmp = FileManager.default.temporaryDirectory.appending(path: "livelog-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: tmp) }
        let d = day(25).addingTimeInterval(9 * 3600)
        LiveLog.add(HeartRatePoint(date: d, bpm: 78), to: tmp)
        let values = try tmp.resourceValues(forKeys: [.isExcludedFromBackupKey])
        XCTAssertEqual(values.isExcludedFromBackup, true)

        let log = LiveLog.load(from: tmp)
        let merged = log.merged(into: HealthSnapshot(dailies: [DailySummary(day: day(25))]), calendar: utc7)
        XCTAssertEqual(merged.heartRate.count, 1)
        XCTAssertEqual(merged.dailies.first?.sources["heart"], .live)
    }

    func testWeeklySummaryAndSleepSpans() throws {
        var history = History()
        let base = day(25)
        var reports: [DayReport] = []
        let snapshot = HealthSnapshot(
            dailies: (11...25).map { DailySummary(day: day($0), hrvAvgMs: $0 >= 19 ? 60 : 50) }
        )
        for d in 11...25 {
            reports.append(DayReport(day: day(d), snapshot: snapshot, now: day(d).addingTimeInterval(12 * 3600), maxHR: 192, calendar: utc7))
        }
        history.add(reports, calendar: utc7)
        let summary = history.weeklySummary(today: base, calendar: utc7)
        XCTAssertEqual(try XCTUnwrap(summary.hrvAvg), 60, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(summary.hrvDelta), 10, accuracy: 0.01)

        let spans = history.sleepSpans(last: 7, today: base, calendar: utc7)
        XCTAssertEqual(spans.count, 7)
        XCTAssertEqual(spans.last?.day, base)
    }

    @MainActor
    func testStrapResetCursorOnlyRemovesTargetType() throws {
        let tmp = FileManager.default.temporaryDirectory.appending(path: "strap-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: tmp) }
        var data = StrapData()
        data.cursors[72] = day(24)
        data.cursors[78] = day(24)
        try data.save(to: tmp)

        let sync = StrapSync()
        sync.resetCursor(78, file: tmp)
        let after = StrapData.load(from: tmp)
        XCTAssertNotNil(after.cursors[72])
        XCTAssertNil(after.cursors[78])
    }

    func testStrapHeartAdvancesPastGapsAndMergesSplitMinute() throws {
        var series = MinuteSeries()
        let t0 = day(25).addingTimeInterval(10 * 3600)
        // Block 1: 30 giây đầu của phút là 60 bpm.
        let b1 = Bytes.le(UInt32(t0.timeIntervalSince1970)) + Bytes.le(UInt16(30)) + Bytes(repeating: 60, count: 30)
        let last1 = StrapHeart.add(b1, to: &series)
        XCTAssertEqual(last1, t0.addingTimeInterval(29))
        XCTAssertEqual(series[t0], 60)

        // Block 2: 30 giây sau của cùng phút là 100 bpm + 15 giây 0xFF ở cuối.
        let b2 = Bytes.le(UInt32(t0.addingTimeInterval(30).timeIntervalSince1970))
            + Bytes.le(UInt16(45))
            + Bytes(repeating: 100, count: 30)
            + Bytes(repeating: 0xFF, count: 15)
        let last2 = StrapHeart.add(b2, to: &series)
        XCTAssertEqual(last2, t0.addingTimeInterval(74), "mốc phải tiến qua cả đoạn 0xFF")
        XCTAssertEqual(series[t0], 80, "phút vắt ngang hai block phải gộp thành trung bình 80 bpm")
    }

    func testNightVitalsRobustMeanRejectsOutlierAndWindowsSkinTemp() throws {
        // 4 mẫu 98% và 1 mẫu nhiễu 80% do xê dịch vòng.
        let mean = try XCTUnwrap(HealthSnapshot.robustMean([98, 98, 98, 98, 80], floor: 1.0))
        XCTAssertEqual(mean, 98, accuracy: 0.01)

        // 35 đêm nhiệt độ: 7 đêm đầu 32°C, 28 đêm tiếp theo 35°C, đêm cuối 35°C -> nền 28 đêm phải là 35°C (lệch 0).
        let dailies = (0..<36).map { i -> DailySummary in
            var d = DailySummary(day: day(1).addingTimeInterval(Double(i) * 86_400))
            d.skinTempC = i < 7 ? 32.0 : 35.0
            return d
        }
        let out = HealthSnapshot(dailies: dailies, vitals: [.temperature: []]).withNightlyMeans()
        XCTAssertEqual(try XCTUnwrap(out.dailies.last?.skinTempDelta), 0.0, accuracy: 0.01)
    }

    func testLabStatsPercentilesAndCV() throws {
        let pts = [10.0, 20, 30, 40, 50].enumerated().map { LabPoint(x: Double($0), y: $1) }
        let s = try XCTUnwrap(LabStats(pts, timeWeighted: false))
        XCTAssertEqual(s.median, 30, accuracy: 0.01)
        XCTAssertEqual(s.p10, 14, accuracy: 0.01)
        XCTAssertEqual(s.p90, 46, accuracy: 0.01)
        XCTAssertGreaterThan(s.cv, 40)
    }

    func testScienceStampsUnlockOnRealMilestones() {
        let d = day(25)
        let sleep = [SleepSegment(start: d.addingTimeInterval(-1 * 3600), end: d.addingTimeInterval(7 * 3600), stage: .core)]
        let hr = (-60..<420).map { m in HeartRatePoint(date: d.addingTimeInterval(Double(m) * 60), bpm: 45) }
        let w = WorkoutEntry(id: "w1", kind: .running, start: d.addingTimeInterval(17 * 3600), end: d.addingTimeInterval(18 * 3600), maxHR: 180)
        let snap = HealthSnapshot(dailies: [DailySummary(day: d)], heartRate: hr, sleep: sleep, workouts: [w])
        let r = DayReport(day: d, snapshot: snap, now: d.addingTimeInterval(20 * 3600), maxHR: 192, calendar: utc7)
        let earned = ScienceStamp.earned(reports: [r], history: History(), today: d, maxHR: 192, calendar: utc7)
        XCTAssertTrue(earned.contains(.deepNightLow))
        XCTAssertTrue(earned.contains(.unbrokenSleep))
        XCTAssertTrue(earned.contains(.zone5Peak))
    }

    func testDayPlanEasesStrainWhenBodySignalsAlert() throws {
        // Tạo 34 ngày lịch sử với nhịp ngủ 55 bpm, riêng ngày 24 và 25 vọt lên 65 bpm → BodySignals.state == .alert.
        let base = day(25)
        var history = History()
        var reports: [DayReport] = []
        let dailies = (0...34).map { back -> DailySummary in
            let d = utc7.date(byAdding: .day, value: -back, to: base)!
            return DailySummary(day: d, restingHR: 55, hrvAvgMs: 70)
        }
        var sleep: [SleepSegment] = []
        var heart: [HeartRatePoint] = []
        for back in 0...34 {
            let d = utc7.date(byAdding: .day, value: -back, to: base)!
            let s = d.addingTimeInterval(-1 * 3600), e = d.addingTimeInterval(7 * 3600)
            sleep.append(SleepSegment(start: s, end: e, stage: .core))
            let bpm = back <= 1 ? 65.0 : 55.0
            for m in stride(from: 0, to: 420, by: 5) {
                heart.append(HeartRatePoint(date: s.addingTimeInterval(Double(m) * 60), bpm: bpm))
            }
        }
        let snap = HealthSnapshot(dailies: dailies.reversed(), heartRate: heart.sorted { $0.date < $1.date }, sleep: sleep)
        for back in (0...34).reversed() {
            let d = utc7.date(byAdding: .day, value: -back, to: base)!
            reports.append(DayReport(day: d, snapshot: snap, now: d.addingTimeInterval(12 * 3600), maxHR: 192, calendar: utc7))
        }
        history.add(reports, calendar: utc7)
        let signals = BodySignals(history: history, day: base, calendar: utc7)
        XCTAssertEqual(signals.state, .alert)
        XCTAssertNotNil(signals.signals.first?.spread)

        let todayReport = try XCTUnwrap(reports.last)
        let normal = DayPlan(report: todayReport, history: history, today: base, calendar: utc7, bodySignals: nil)
        let alerted = DayPlan(report: todayReport, history: history, today: base, calendar: utc7, bodySignals: signals)
        XCTAssertEqual(try XCTUnwrap(alerted.strain).upperBound, try XCTUnwrap(normal.strain).upperBound - 10, accuracy: 0.01)
        XCTAssertTrue(alerted.reasons.contains { $0.contains("tín hiệu đêm") })
    }

    func testNewJournalHabitsAndOutcomes() {
        XCTAssertTrue(Habit.allCases.contains(.lateWorkout))
        XCTAssertTrue(Habit.allCases.contains(.relax))
        XCTAssertTrue(Habit.allCases.contains(.nap))
        XCTAssertTrue(Outcome.allCases.contains(.sleepHR))
        XCTAssertTrue(Outcome.allCases.contains(.waso))
    }

    func testSleepPlannerModesAndStrainBonus() throws {
        let base = day(25)
        var history = History()
        var reports: [DayReport] = []
        var sleep: [SleepSegment] = []
        let dailies = (0..<10).map { back -> DailySummary in
            let d = utc7.date(byAdding: .day, value: -back, to: base)!
            return DailySummary(day: d, restingHR: 55, hrvAvgMs: 65)
        }
        for back in 0..<10 {
            let d = utc7.date(byAdding: .day, value: -back, to: base)!
            sleep.append(SleepSegment(start: d.addingTimeInterval(-1 * 3600), end: d.addingTimeInterval(6.5 * 3600), stage: .core))
        }
        let snap = HealthSnapshot(dailies: dailies.reversed(), sleep: sleep)
        for back in (0..<10).reversed() {
            let d = utc7.date(byAdding: .day, value: -back, to: base)!
            reports.append(DayReport(day: d, snapshot: snap, now: d.addingTimeInterval(12 * 3600), maxHR: 192, calendar: utc7))
        }
        history.add(reports, calendar: utc7)
        let plan = DayPlan(report: try XCTUnwrap(reports.last), history: history, today: base, calendar: utc7)
        let peakLow = try XCTUnwrap(plan.schedule(for: .peak, strain: 20))
        let peakHigh = try XCTUnwrap(plan.schedule(for: .peak, strain: 80))
        let getBy = try XCTUnwrap(plan.schedule(for: .getBy, strain: 20))
        XCTAssertGreaterThan(peakHigh.need, peakLow.need)
        XCTAssertLessThan(peakHigh.bed, peakLow.bed)
        XCTAssertLessThan(getBy.need, peakLow.need)
    }

    func testCustomJournalHabitsBackwardsCompatible() throws {
        // Giải mã dữ liệu Journal cũ không có khóa customNames / customDays.
        let legacyJSON = Data(#"{"days":{"2026-12-24":["coffee"]}}"#.utf8)
        var j = try JSONDecoder().decode(Journal.self, from: legacyJSON)
        XCTAssertEqual(j.count, 1)
        XCTAssertTrue(j.customNames.isEmpty)

        j.addCustom("Magnesium")
        j.toggleCustom("Magnesium", on: day(25), utc7)
        XCTAssertTrue(j.custom(on: day(25), utc7).contains("Magnesium"))
        let encoded = try JSONEncoder().encode(j)
        let decoded = try JSONDecoder().decode(Journal.self, from: encoded)
        XCTAssertEqual(decoded.customNames, ["Magnesium"])
        XCTAssertTrue(decoded.custom(on: day(25), utc7).contains("Magnesium"))
    }

    func testHealthReportPDFGeneratesValidDocument() {
        let d = day(25)
        let snap = HealthSnapshot(dailies: [DailySummary(day: d, restingHR: 54, hrvAvgMs: 68)])
        let r = DayReport(day: d, snapshot: snap, now: d.addingTimeInterval(12 * 3600), maxHR: 192, calendar: utc7)
        let pdf = HealthReportPDF.render(
            playerName: "DUC",
            deviceLabel: WearableDevice.helioStrap.label,
            reports: [r],
            history: History(),
            journal: Journal(),
            bodySignals: BodySignals(history: History(), day: d, calendar: utc7),
            today: d,
            maxHR: 192,
            calendar: utc7
        )
        XCTAssertGreaterThan(pdf.count, 1000)
        XCTAssertEqual(String(data: pdf.prefix(5), encoding: .ascii), "%PDF-")
    }

    func testWeeklyChallengeLinkRoundTrip() throws {
        let c = WeeklyChallenge(name: "DUC", beast: .dragon, form: 2, greenDays: 5, workouts: 4, sri: 84, sleepAvgMin: 462, weekKey: "2026-12-27")
        let link = try XCTUnwrap(c.shareLink)
        XCTAssertTrue(link.hasPrefix("heliohub://challenge?d="))
        XCTAssertEqual(WeeklyChallenge.decode(from: link), c)
        XCTAssertNil(WeeklyChallenge.decode(from: "https://example.com/not-a-challenge"))
    }
}
