import SwiftUI

extension RecordKind {
    var beast: Beast {
        switch self {
        case .restingHR, .hrv, .recovery: .phoenix
        case .deep, .sleepScore: .turtle
        case .strain, .heartDrop: .dragon
        case .steps: .qilin
        }
    }
    func text(_ value: Double) -> String {
        switch self {
        case .restingHR, .heartDrop: "\(Format.number(value) ?? "") bpm"
        case .hrv: "\(Format.number(value) ?? "") ms"
        case .deep: Format.duration(value)
        case .recovery, .sleepScore, .strain, .steps: Format.number(value) ?? ""
        }
    }
}

struct RecordsView: View {
    @Environment(DashboardViewModel.self) private var model
    @Environment(\.looks) private var looks
    @Environment(\.showsBeasts) private var showsBeasts

    var body: some View {
        let known = RecordKind.allCases.filter { model.records[$0] != nil }
        let stamps = ScienceStamp.earned(reports: model.reports, history: model.history, today: model.today, maxHR: model.maxHR, calendar: .current)
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Statement(head: known.isEmpty ? String(localized: "Chưa có kỷ lục.") : String(localized: "\(known.count) kỷ lục của bạn."), rest: String(localized: "Phá được cái nào thì tứ linh nhảy mừng trên sân."))
                VStack(spacing: 0) { ForEach(RecordKind.allCases) { row($0) } }
                stampBook(stamps)
                EmptyHint(text: String(localized: "Kỷ lục chỉ tính từ những ngày app đã đọc được. Cần ít nhất \(Records.minDays) ngày có số thì app mới báo phá kỷ lục. HRV phải có từ 3 mẫu trong đêm. Strain cao nhất là ngày nặng nhất, không phải mục tiêu để vượt."))
            }
            .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
        .background { Theme.background }
        .navigationTitle("Kỷ lục")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
    }

    private func stampBook(_ earned: Set<ScienceStamp>) -> some View {
        let stamps = Array(ScienceStamp.allCases.enumerated())
        return Block(title: String(localized: "Sổ tem khoa học"), note: String(localized: "Đạt \(earned.count)/\(ScienceStamp.allCases.count) dấu mộc từ số đo thật trên máy.")) {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(stamps, id: \.element.id) { index, stamp in
                    let ok = earned.contains(stamp)
                    let tilt = index.isMultiple(of: 2) ? -2.4 : 2.1
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(alignment: .center) {
                            Text(stamp.code)
                                .font(.system(.caption, design: .monospaced, weight: .bold))
                                .foregroundStyle(ok ? Theme.strain : Theme.muted)
                            Spacer()
                            if ok {
                                Text("ĐẠT")
                                    .font(.system(size: 9, weight: .black, design: .monospaced))
                                    .foregroundStyle(Theme.strain)
                                    .padding(.horizontal, 5).padding(.vertical, 2)
                                    .overlay { Rectangle().strokeBorder(Theme.strain, lineWidth: 1) }
                                    .rotationEffect(.degrees(tilt))
                            } else {
                                Image(systemName: "seal")
                                    .font(.caption)
                                    .foregroundStyle(Theme.line)
                            }
                        }
                        Text(stamp.title).font(.system(.subheadline, design: .serif, weight: .bold)).foregroundStyle(ok ? Theme.ink : Theme.muted)
                        Text(stamp.rule).font(.caption2).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, minHeight: 86, alignment: .topLeading)
                    .background(ok ? Theme.paper : .clear)
                    .overlay { Rectangle().strokeBorder(ok ? Theme.ink : Theme.line, lineWidth: ok ? 1.4 : 1) }
                    .overlay { if ok { Rectangle().inset(by: 3).strokeBorder(Theme.ink, lineWidth: 0.75) } }
                    .opacity(ok ? 1 : 0.62)
                }
            }
        }
    }

    private func row(_ kind: RecordKind) -> some View {
        let record = model.records[kind], isToday = record?.day == model.today
        let now = model.reports.last.flatMap(kind.value)
        return HStack(spacing: 12) {
            if showsBeasts {
                Canvas { context, size in
                    kind.beast.draw(in: context, look: looks[kind.beast] ?? Look(), feet: CGPoint(x: size.width / 2, y: size.height), pixel: 2.4, stride: 0.1, tint: record == nil ? Theme.line : nil)
                }
                .frame(width: 44, height: 36)
                .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(kind.name).font(.subheadline.weight(.semibold))
                Text(record.map { "\(date($0.day))\(isToday ? "" : now.map { String(localized: ", hôm nay \(kind.text($0))") } ?? "")" } ?? "Chưa có số đo")
                    .font(.footnote).foregroundStyle(Theme.muted)
            }
            Spacer(minLength: 4)
            if let record { Text(kind.text(record.value)).font(.system(.headline, design: .monospaced)).foregroundStyle(isToday ? Theme.amber : Theme.ink) }
        }
        .monospacedDigit()
        .padding(.vertical, 12)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 1) }
        .accessibilityElement(children: .combine)
    }

    private func date(_ day: Date) -> String {
        day == model.today ? String(localized: "Hôm nay") : day.formatted(.dateTime.day().month(.wide).locale(Language.locale))
    }
}

/// Báo kỷ lục vừa phá, cùng lúc với tứ linh nhảy trên sân.
struct RecordToast: View {
    @Environment(DashboardViewModel.self) private var model
    @Environment(\.looks) private var looks

    var body: some View {
        ZStack {
            if model.newWorkout == nil, let kind = model.newRecords.first, let record = model.records[kind] {
                HStack(spacing: 14) {
                    Canvas { context, size in
                        kind.beast.draw(in: context, look: looks[kind.beast] ?? Look(), feet: CGPoint(x: size.width / 2, y: size.height), pixel: 2.6, stride: 0.1)
                    }
                    .frame(width: 46, height: 38)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Kỷ lục mới").font(.footnote).foregroundStyle(Theme.amber)
                        Text(kind.name).fontWeight(.semibold)
                    }
                    Text(kind.text(record.value)).font(.system(.title3, design: .monospaced, weight: .heavy)).foregroundStyle(Theme.amber)
                }
                .lineLimit(1).minimumScaleFactor(0.8)
                .padding(.horizontal, 18).padding(.vertical, 12)
                .foregroundStyle(Theme.ink)
                .background(Theme.slab)
                .doubleFrame()
                .padding(.horizontal, 16)
                .environment(\.colorScheme, .dark)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .accessibilityElement(children: .combine)
                .task(id: kind) {
                    try? await Task.sleep(for: .seconds(4.5))
                    if !Task.isCancelled { model.dismissRecord() }
                }
            }
        }
        .animation(Motion.surge, value: model.newRecords)
        .sensoryFeedback(.success, trigger: model.newRecords.first) { _, new in new != nil }
    }
}
