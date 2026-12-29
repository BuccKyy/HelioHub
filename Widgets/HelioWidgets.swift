import AppIntents
import SwiftUI
import WidgetKit

@main
struct HelioWidgets: WidgetBundle {
    var body: some Widget {
        TeamWidget()
        StatWidget()
    }
}

// MARK: Chọn và chọc linh thú

extension Beast: AppEnum {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Linh thú"
    static let caseDisplayRepresentations: [Beast: DisplayRepresentation] = [
        .phoenix: "Phụng, Hồi phục", .dragon: "Rồng, Vận động", .qilin: "Lân, Năng lượng", .turtle: "Quy, Giấc ngủ",
    ]
}

struct PickBeast: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Chọn linh thú"
    @Parameter(title: "Linh thú", default: .phoenix) var beast: Beast
}

/// Chạm vào widget thì linh thú nhảy lên, không mở app.
struct PokeBeasts: AppIntent {
    static let title: LocalizedStringResource = "Chọc linh thú"
    static let isDiscoverable = false

    func perform() async throws -> some IntentResult {
        Shared.defaults.set(Self.count + 1, forKey: "pokes")
        Shared.defaults.set(Date(), forKey: "pokedAt")
        return .result()
    }

    static var count: Int { Shared.defaults.integer(forKey: "pokes") }
    static func isRecent(_ now: Date) -> Bool {
        (Shared.defaults.object(forKey: "pokedAt") as? Date).map { (0..<3).contains(now.timeIntervalSince($0)) } ?? false
    }
}

// MARK: Lịch hiện

struct HelioEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
    var beast = Beast.phoenix
    /// Số lần bị chọc; đổi số thì cả đàn nhảy một cái.
    var pokes = 0
    /// Giảm chuyển động hoặc nguồn điện thấp thì linh thú đứng yên.
    var isCalm = false

    /// Chuyển động do iOS tự quay (`Spin`), nên lịch chỉ để đổi buổi, dời mặt trời và lấy số mới.
    /// iOS cho mỗi widget chừng 40–70 lần làm mới một ngày. Ở đây xin nhiều nhất 36 lần: 30 phút một lần ban ngày, 2 giờ một lần ban đêm.
    /// Lịch vẫn xếp sẵn 8 giờ phòng khi iOS cho trễ.
    static func timeline(_ snapshot: WidgetSnapshot?, beast: Beast? = nil, now: Date, calendar: Calendar = .current) async -> Timeline<HelioEntry> {
        let isCalm = await UIAccessibility.isReduceMotionEnabled || ProcessInfo.processInfo.isLowPowerModeEnabled
        Season.refresh(now: now)
        let entries = (0..<24).map { i in
            let date = now.addingTimeInterval(Double(i) * 20 * 60)
            return HelioEntry(date: date, snapshot: snapshot?.valid(on: date), beast: beast ?? .phoenix, pokes: PokeBeasts.count, isCalm: isCalm)
        }
        let isNight = !(6..<23).contains(calendar.component(.hour, from: now))
        return Timeline(entries: entries, policy: .after(now.addingTimeInterval(isNight ? 2 * 3600 : 30 * 60)))
    }

    /// Vừa chạm thì dùng ngay số đã lưu để con vật nhảy không bị trễ.
    static func load(_ now: Date) async -> WidgetSnapshot? {
        PokeBeasts.isRecent(now) ? WidgetSnapshot.load() : await WidgetSnapshot.refreshed(now: now)
    }
}

struct TeamProvider: TimelineProvider {
    func placeholder(in context: Context) -> HelioEntry { HelioEntry(date: .now, snapshot: nil) }
    func getSnapshot(in context: Context, completion: @escaping (HelioEntry) -> Void) {
        Season.refresh()
        completion(HelioEntry(date: .now, snapshot: WidgetSnapshot.load()?.valid(on: .now)))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<HelioEntry>) -> Void) {
        Task {
            let now = Date()
            completion(await HelioEntry.timeline(await HelioEntry.load(now), now: now))
        }
    }
}

struct StatProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> HelioEntry { HelioEntry(date: .now, snapshot: nil) }
    func snapshot(for pick: PickBeast, in context: Context) async -> HelioEntry {
        Season.refresh()
        return HelioEntry(date: .now, snapshot: WidgetSnapshot.load()?.valid(on: .now), beast: pick.beast)
    }
    func timeline(for pick: PickBeast, in context: Context) async -> Timeline<HelioEntry> {
        let now = Date()
        return await HelioEntry.timeline(await HelioEntry.load(now), beast: pick.beast, now: now)
    }
}

// MARK: Widget

struct TeamWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "team", provider: TeamProvider()) { entry in
            TeamView(entry: entry).containerBackground(Color(hex: Palette(Daylight(entry.date)).sky[0]), for: .widget)
        }
        .configurationDisplayName("Tứ linh")
        .description("Bốn linh thú bay nhảy tự do, kèm bốn điểm trong ngày và nhịp tim.")
        .supportedFamilies([.systemMedium, .systemLarge, .accessoryRectangular])
        .contentMarginsDisabled()
    }
}

struct StatWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "stat", intent: PickBeast.self, provider: StatProvider()) { entry in
            StatView(entry: entry).containerBackground(Color(hex: Palette(Daylight(entry.date)).sky[0]), for: .widget)
        }
        .configurationDisplayName("Một linh thú")
        .description("Một linh thú bay nhảy tự do và điểm của nó. Giữ widget rồi bấm Sửa để đổi con.")
        .supportedFamilies([.systemSmall, .accessoryCircular, .accessoryInline])
        .contentMarginsDisabled()
    }
}
