import SwiftUI
import WidgetKit

/// Chữ phụ nằm trên cảnh nhiều màu nên phải đậm hơn màu mờ của app.
private let quiet = Theme.ink.opacity(0.78)

extension Beast {
    func score(in snapshot: WidgetSnapshot?) -> Double? {
        switch self {
        case .phoenix: snapshot?.recovery
        case .dragon: snapshot?.strain
        case .qilin: snapshot?.energy
        case .turtle: snapshot?.sleep
        }
    }
    func spoken(_ snapshot: WidgetSnapshot?) -> String {
        String(localized: "\(stat): \(score(in: snapshot).map { String(localized: "\(Int($0.rounded())) trên 100") } ?? String(localized: "chưa có"))")
    }
}

private struct Score: View {
    let value: Double?
    let size: Double

    var body: some View {
        if let value {
            Text("\(Int(value.rounded()))").font(.heading(size: size, weight: .semibold).monospacedDigit())
                .contentTransition(.numericText(value: value))
        } else {
            Text("Chưa có").font(.system(size: min(13, size))).foregroundStyle(quiet)
        }
    }
}

/// Nhịp tim gần nhất kèm giờ đo, vì widget không phải số trực tiếp.
private struct Pulse: View {
    let snapshot: WidgetSnapshot?

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "heart.fill").foregroundStyle(Theme.heart).widgetAccentable()
            if let bpm = snapshot?.bpm, let date = snapshot?.bpmDate {
                Text("\(Int(bpm.rounded())) bpm").fontWeight(.semibold)
                Text("lúc \(Format.clock(date))").foregroundStyle(quiet)
            } else {
                Text(snapshot == nil ? "Mở Helio Hub để lấy số" : "Chưa có nhịp tim").foregroundStyle(quiet)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }
}

// MARK: Tứ linh

struct TeamView: View {
    let entry: HelioEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch family {
        case .accessoryRectangular: lock
        case .systemLarge: large
        default: medium
        }
    }

    private var lock: some View {
        VStack(spacing: 3) {
            Pulse(snapshot: entry.snapshot).font(.caption2)
            Rectangle().fill(.primary.opacity(0.25)).frame(height: 0.75)
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(Beast.allCases) { beast in
                    VStack(spacing: 0) {
                        Critter(beast: beast, entry: entry, pixel: 1.65)
                        Text(beast.score(in: entry.snapshot).map { "\(Int($0.rounded()))" } ?? "–")
                            .font(.system(size: 14, weight: .bold).monospacedDigit())
                        Text(shortCode(beast))
                            .font(.system(size: 11, weight: .semibold).monospacedDigit())
                            .lineLimit(1).minimumScaleFactor(0.85)
                            .opacity(0.72)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement()
                    .accessibilityLabel(beast.spoken(entry.snapshot))
                }
            }
        }
    }

    private func shortCode(_ beast: Beast) -> String {
        switch beast {
        case .phoenix: String(localized: "REC")
        case .dragon: String(localized: "STR")
        case .qilin: String(localized: "ENG")
        case .turtle: String(localized: "SLP")
        }
    }

    private var medium: some View {
        Sky(entry: entry, beasts: Beast.allCases, pixel: 3.1, ground: 50)
            .overlay(alignment: .top) {
                header.padding(.horizontal, 16).padding(.top, 13).padding(.bottom, 10)
                    .background(WidgetScrim(edge: .top))
            }
            .overlay(alignment: .bottom) {
                scores(size: 20).padding(.top, 12).padding(.bottom, 9)
                    .background(WidgetScrim(edge: .bottom))
            }
            .modifier(SceneLight(date: entry.date))
    }

    private var large: some View {
        Sky(entry: entry, beasts: Beast.allCases, pixel: 5, ground: 144)
            .overlay(alignment: .top) {
                header.padding(.horizontal, 18).padding(.top, 16).padding(.bottom, 12)
                    .background(WidgetScrim(edge: .top))
            }
            .overlay(alignment: .bottom) {
                VStack(spacing: 12) {
                    scores(size: 26)
                    HStack(spacing: 18) {
                        VStack(spacing: 6) {
                            row(String(localized: "Giấc ngủ"), entry.snapshot?.sleepMinutes.map(Format.duration))
                            row("HRV", Format.number(entry.snapshot?.hrv).map { "\($0) ms" })
                        }
                        VStack(spacing: 6) {
                            row(String(localized: "Nhịp nghỉ"), Format.number(entry.snapshot?.restingHR).map { "\($0) bpm" })
                            row(String(localized: "Bước"), Format.number(entry.snapshot?.steps))
                        }
                    }
                    .font(.footnote)
                    .padding(.horizontal, 18)
                }
                .padding(.top, 16)
                .padding(.bottom, 16)
                .background(WidgetScrim(edge: .bottom))
            }
            .modifier(SceneLight(date: entry.date))
    }

    private func row(_ label: String, _ value: String?) -> some View {
        HStack {
            Text(label).foregroundStyle(quiet)
            Spacer(minLength: 4)
            Text(value ?? String(localized: "Chưa có")).fontWeight(.semibold).monospacedDigit().minimumScaleFactor(0.7)
        }
        .lineLimit(1)
    }

    private var header: some View {
        HStack {
            Pulse(snapshot: entry.snapshot)
            Spacer(minLength: 4)
            if entry.snapshot?.isSample == true { SampleTag() }
        }
        .font(.footnote)
    }

    private func scores(size: Double) -> some View {
        HStack(spacing: 0) {
            ForEach(Beast.allCases) { beast in
                VStack(spacing: 0) {
                    Score(value: beast.score(in: entry.snapshot), size: size).frame(height: size * 1.1)
                    Text(beast.stat).font(.caption2).foregroundStyle(quiet)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement()
                .accessibilityLabel(beast.spoken(entry.snapshot))
            }
        }
        .padding(.horizontal, 8)
    }
}

private struct SampleTag: View {
    var body: some View {
        Text("MẪU")
            .font(.system(size: 11, weight: .bold).monospacedDigit())
            .foregroundStyle(Color(hex: 0x181613))
            .padding(.horizontal, 5).padding(.vertical, 1.5)
            .background(Color(hex: 0xFCEB78))
    }
}

/// Dải nền mờ nhẹ phía sau chữ trên widget có cảnh nền để đảm bảo tương phản ≥4.5:1 mọi khung giờ.
private struct WidgetScrim: View {
    let edge: VerticalEdge
    @Environment(\.showsWidgetContainerBackground) private var hasBackground

    var body: some View {
        if hasBackground {
            LinearGradient(
                colors: edge == .top
                    ? [Theme.paper.opacity(0.68), Theme.paper.opacity(0)]
                    : [Theme.paper.opacity(0), Theme.paper.opacity(0.76)],
                startPoint: .top,
                endPoint: .bottom
            )
            .allowsHitTesting(false)
        }
    }
}

/// Nhịp tim trung bình từng giờ trong ngày.
struct HourBars: View {
    let hours: [Double?]
    let maxHR: Double
    let tint: Color

    var body: some View {
        Canvas { context, size in
            let slot = size.width / 24
            for hour in 0..<24 {
                let bpm: Double? = hours.indices.contains(hour) ? hours[hour] : nil
                let height = bpm.map { (value: Double) -> Double in max(3, size.height * min(1, max(0, (value - 40) / (maxHR - 40)))) } ?? 0
                context.fill(
                    Path(CGRect(x: Double(hour) * slot, y: size.height - height, width: slot, height: height)),
                    with: .color(tint))
            }
        }
        .widgetAccentable()
        .accessibilityLabel("Nhịp tim trung bình từng giờ")
    }
}

// MARK: Một linh thú

struct StatView: View {
    let entry: HelioEntry
    @Environment(\.widgetFamily) private var family

    private var score: Double? { entry.beast.score(in: entry.snapshot) }

    var body: some View {
        switch family {
        case .accessoryInline: Text(entry.beast.spoken(entry.snapshot))
        case .accessoryCircular: circle
        default: small
        }
    }

    private var circle: some View {
        ZStack {
            AccessoryWidgetBackground().clipShape(.circle)
            Circle().inset(by: 2.5).stroke(.white.opacity(0.25), lineWidth: 5)
            Circle().inset(by: 2.5).trim(from: 0, to: (score ?? 0) / 100).stroke(.white, lineWidth: 5).rotationEffect(.degrees(-90))
            VStack(spacing: 0) {
                Critter(beast: entry.beast, entry: entry, pixel: 1.7)
                Text(score.map { "\(Int($0.rounded()))" } ?? "–").font(.system(size: 16, weight: .semibold).monospacedDigit())
            }
            .offset(y: -2)
        }
        .accessibilityElement()
        .accessibilityLabel(entry.beast.spoken(entry.snapshot))
    }

    private var small: some View {
        Sky(entry: entry, beasts: [entry.beast], pixel: 4.2, ground: 16)
            .overlay(alignment: .top) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 0) {
                        Score(value: score, size: 30).frame(height: 33)
                        Text(entry.beast.stat).font(.caption2).foregroundStyle(quiet)
                    }
                    .accessibilityElement()
                    .accessibilityLabel(entry.beast.spoken(entry.snapshot))
                    Spacer(minLength: 2)
                    if let snapshot = entry.snapshot {
                        if snapshot.isSample {
                            SampleTag()
                        } else {
                            Text(Format.clock(snapshot.updated)).font(.caption2.monospacedDigit()).foregroundStyle(quiet)
                        }
                    }
                }
                .padding(.horizontal, 15).padding(.top, 12).padding(.bottom, 14)
                .background(WidgetScrim(edge: .top))
            }
            .modifier(SceneLight(date: entry.date))
    }
}
