import SwiftUI
import XCTest
@testable import HelioHub

final class RecordTests: XCTestCase {
    private let today = Calendar.current.startOfDay(for: Date())
    private func day(_ back: Int) -> Date { Calendar.current.date(byAdding: .day, value: -back, to: today)! }
    /// Mỗi phần tử là số bước của một ngày, ngày cuối cách hôm nay `ending` ngày.
    private func reports(_ steps: [Double?], ending: Int = 0) -> [DayReport] {
        steps.enumerated().map { i, value in
            let d = day(steps.count - 1 - i + ending)
            return DayReport(day: d, snapshot: HealthSnapshot(dailies: [DailySummary(day: d, steps: value)]), now: Date(), maxHR: 197, calendar: .current)
        }
    }

    func testAnnouncesOnlyANewBestOnce() {
        var records = Records()
        XCTAssertEqual(records.update(reports([5, 9, 7, 6], ending: 1)), [], "Lần đầu chỉ ghi, không báo")
        XCTAssertEqual(records[.steps], Record(value: 9, day: day(3)))
        XCTAssertEqual(records.update(reports([5, 9, 7, 6, 9])), [], "Bằng thì chưa phải phá")
        XCTAssertEqual(records.update(reports([5, 9, 7, 6, 10])), [.steps])
        XCTAssertEqual(records.update(reports([5, 9, 7, 6, 12])), [], "Cùng ngày đi thêm thì không báo lại")
        XCTAssertEqual(records[.steps]?.value, 12)
    }

    func testKeepsOldBestAndFollowsCorrections() {
        var records = Records()
        _ = records.update(reports([50, 9, 7, 6], ending: 10))
        _ = records.update(reports([5, 6, 7, 8]))
        XCTAssertEqual(records[.steps]?.value, 50, "Ngày ra khỏi cửa sổ vẫn giữ")
        _ = records.update(reports([20, 9, 7, 6], ending: 10))
        XCTAssertEqual(records[.steps]?.value, 20, "Nguồn sửa số thì kỷ lục sửa theo")
        _ = records.update(reports([nil, nil, nil, nil], ending: 10))
        XCTAssertEqual(records[.steps]?.value, 20, "Mất dữ liệu tạm thời thì không mất kỷ lục")
    }

    func testRestingHeartRateRecordIsTheLowest() {
        XCTAssertTrue(RecordKind.restingHR.isBetter(48, than: 50))
        XCTAssertTrue(RecordKind.hrv.isBetter(80, than: 70))
    }

    func testSkyRunsThroughTheDay() {
        XCTAssertGreaterThan(Sky.at(12).top.z, Sky.at(0).top.z)
        XCTAssertEqual(Sky.at(24).top, Sky.at(0).top)
        XCTAssertEqual(Sky.darkness(12), 0)
        XCTAssertEqual(Sky.darkness(23), 1)
        for h in stride(from: 0.0, through: 24, by: 0.1) { XCTAssertTrue(Sky.at(h).light.isFinite) }
    }

    func testCourtReadsRealHeartRate() {
        let samples = [(0.0, 100.0), (60, 160)].map { HeartRatePoint(date: today.addingTimeInterval($0.0), bpm: $0.1) }
        XCTAssertEqual(CourtView.bpm(in: samples, at: today.addingTimeInterval(30)), 130)
        XCTAssertEqual(CourtView.bpm(in: samples, at: today.addingTimeInterval(500)), 160)
        XCTAssertEqual([90, 99, 119, 138, 158, 178].map { CourtView.zone($0, maxHR: 197) }, [0, 1, 2, 3, 4, 5])
    }

    @MainActor func testShareImageIsFullSize() throws {
        let card = ShareCard(report: reports([4])[0], hero: .turtle, looks: [:])
        let renderer = ImageRenderer(content: card)
        renderer.scale = 3
        let image = try XCTUnwrap(renderer.uiImage)
        XCTAssertEqual([image.size.width * image.scale, image.size.height * image.scale], [1080, 1920])
    }
}
