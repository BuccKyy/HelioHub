import SwiftUI

/// 5 hình thái thực vật vẽ tay của trái cherry đỏ (từ hoa anh đào đến chùm cherry hoàng kim).
enum CherryForm: String, CaseIterable, Identifiable, Sendable {
    case blossom
    case single
    case twin
    case cluster
    case golden

    var id: String { rawValue }

    var title: String {
        switch self {
        case .blossom: String(localized: "Hoa anh đào")
        case .single: String(localized: "Cherry đơn")
        case .twin: String(localized: "Cherry sinh đôi")
        case .cluster: String(localized: "Chùm 3 cherry")
        case .golden: String(localized: "Cherry hoàng kim")
        }
    }

    var caption: String {
        switch self {
        case .blossom: String(localized: "Chớm nở nhẹ nhàng")
        case .single: String(localized: "Chín mọng đầu ngày")
        case .twin: String(localized: "Nhịp đôi cân bằng")
        case .cluster: String(localized: "Ba trái một cuống")
        case .golden: String(localized: "Hiếm và óng ánh")
        }
    }
}

/// Những ngày đã hái, lưu ở khóa `cherryDays.v1` dạng "2026-12-28,2026-12-29".
enum CherryDays {
    static func total(_ raw: String) -> Int { raw.split(separator: ",").count }
    /// Số ngày đã hái trong 3 tuần gần nhất. Bỏ một ngày không làm mất những trái còn lại.
    static func recent(_ raw: String, now: Date = Date(), calendar: Calendar = .current) -> Int {
        let days = Set(raw.split(separator: ",").map(String.init))
        return (0..<CherryTree.mostFruits).filter { days.contains(DayKey.text(calendar.date(byAdding: .day, value: -$0, to: now)!, calendar)) }.count
    }
    static func hasToday(_ raw: String) -> Bool { raw.split(separator: ",").contains(Substring(DayKey.text(Date(), .current))) }
    /// Giữ tối đa 180 ngày gần nhất để UserDefaults luôn gọn.
    static func markingToday(_ raw: String) -> String {
        Set(raw.split(separator: ",").map(String.init) + [DayKey.text(Date(), .current)]).sorted().suffix(180).joined(separator: ",")
    }
}

/// Minh họa 5 hình thái trái cherry đỏ vẽ tay nét mực + sắc đỏ ruby, tự thích nghi nền sáng/tối.
struct CherryArt: View {
    let form: CherryForm
    var size: CGFloat = 48
    var outlineOnly = false

    var body: some View {
        Canvas { ctx, canvasSize in
            let s = min(canvasSize.width, canvasSize.height) / 80.0
            ctx.scaleBy(x: s, y: s)
            switch form {
            case .blossom: drawBlossom(&ctx)
            case .single: drawSingle(&ctx)
            case .twin: drawTwin(&ctx)
            case .cluster: drawCluster(&ctx)
            case .golden: drawGolden(&ctx)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private var ruby: Color { Color(light: 0xC92A3E, dark: 0xEE4C62) }
    private var brightRuby: Color { Color(light: 0xDC354A, dark: 0xF75C72) }
    private var deepRuby: Color { Color(light: 0x8F1827, dark: 0xB8253A) }
    private var leaf: Color { Color(light: 0x4E6D35, dark: 0x88B262) }
    private var blush: Color { Color(light: 0xFAD4DE, dark: 0xF5B5C8) }
    private var gold: Color { Color(light: 0xC48418, dark: 0xF5C451) }
    private func stroke(_ w: CGFloat = 1.65) -> StrokeStyle { StrokeStyle(lineWidth: w, lineCap: .round, lineJoin: .round) }

    private func drawBerry(_ ctx: inout GraphicsContext, rect: CGRect, color: Color) {
        let path = Path(ellipseIn: rect)
        if !outlineOnly {
            ctx.fill(path, with: .color(color))
            var shade = Path()
            shade.addArc(center: CGPoint(x: rect.midX, y: rect.midY), radius: rect.width * 0.44, startAngle: .degrees(12), endAngle: .degrees(108), clockwise: false)
            ctx.stroke(shade, with: .color(deepRuby.opacity(0.65)), style: stroke(2.8))
        }
        ctx.stroke(path, with: .color(outlineOnly ? Theme.muted.opacity(0.75) : Theme.ink), style: stroke(1.65))
        if !outlineOnly {
            let sx = rect.minX + rect.width * 0.25
            let sy = rect.minY + rect.height * 0.22
            ctx.fill(Path(ellipseIn: CGRect(x: sx, y: sy, width: rect.width * 0.2, height: rect.height * 0.13)), with: .color(.white.opacity(0.85)))
            ctx.fill(Path(ellipseIn: CGRect(x: sx + rect.width * 0.23, y: sy + rect.height * 0.08, width: 2.3, height: 2.3)), with: .color(.white.opacity(0.75)))
        }
    }

    private func drawLeaf(_ ctx: inout GraphicsContext, from: CGPoint, to: CGPoint, bend: CGPoint, fillColor: Color? = nil) {
        var p = Path()
        p.move(to: from)
        p.addQuadCurve(to: to, control: bend)
        let mirror = CGPoint(x: from.x + to.x - bend.x, y: from.y + to.y - bend.y + 8)
        p.addQuadCurve(to: from, control: mirror)
        if !outlineOnly { ctx.fill(p, with: .color((fillColor ?? leaf).opacity(0.88))) }
        ctx.stroke(p, with: .color(outlineOnly ? Theme.muted : Theme.ink), style: stroke(1.3))
    }

    private func drawShadow(_ ctx: inout GraphicsContext, y: CGFloat = 69, halfW: CGFloat = 22) {
        var p = Path()
        p.move(to: CGPoint(x: 40 - halfW, y: y))
        p.addLine(to: CGPoint(x: 40 + halfW, y: y))
        p.move(to: CGPoint(x: 40 - halfW * 0.7, y: y + 2.6))
        p.addLine(to: CGPoint(x: 40 + halfW * 0.7, y: y + 2.6))
        ctx.stroke(p, with: .color(Theme.ink.opacity(0.24)), style: stroke(0.9))
    }

    private func drawBlossom(_ ctx: inout GraphicsContext) {
        drawShadow(&ctx, y: 67, halfW: 18)
        let center = CGPoint(x: 40, y: 39)
        for i in 0..<5 {
            let a = Double(i) * (2 * .pi / 5) - .pi / 2
            let px = center.x + cos(a) * 16
            let py = center.y + sin(a) * 16
            let petal = Path(ellipseIn: CGRect(x: px - 10, y: py - 10, width: 20, height: 20))
            if !outlineOnly { ctx.fill(petal, with: .color(blush)) }
            ctx.stroke(petal, with: .color(outlineOnly ? Theme.muted : Theme.ink), style: stroke(1.45))
        }
        let core = Path(ellipseIn: CGRect(x: center.x - 7, y: center.y - 7, width: 14, height: 14))
        if !outlineOnly { ctx.fill(core, with: .color(ruby)) }
        ctx.stroke(core, with: .color(Theme.ink), style: stroke(1.3))
        if !outlineOnly {
            for i in 0..<5 {
                let a = Double(i) * (2 * .pi / 5) + 0.3
                let tip = CGPoint(x: center.x + cos(a) * 10, y: center.y + sin(a) * 10)
                ctx.fill(Path(ellipseIn: CGRect(x: tip.x - 1.8, y: tip.y - 1.8, width: 3.6, height: 3.6)), with: .color(gold))
            }
        }
    }

    private func drawSingle(_ ctx: inout GraphicsContext) {
        drawShadow(&ctx, y: 69, halfW: 18)
        var stem = Path()
        stem.move(to: CGPoint(x: 46, y: 12))
        stem.addCurve(to: CGPoint(x: 37, y: 37), control1: CGPoint(x: 38, y: 20), control2: CGPoint(x: 36, y: 28))
        ctx.stroke(stem, with: .color(outlineOnly ? Theme.muted : leaf), style: stroke(2.4))
        ctx.stroke(stem, with: .color(Theme.ink.opacity(0.65)), style: stroke(1.0))
        drawLeaf(&ctx, from: CGPoint(x: 45, y: 14), to: CGPoint(x: 65, y: 21), bend: CGPoint(x: 57, y: 9))
        drawBerry(&ctx, rect: CGRect(x: 21, y: 34, width: 35, height: 34), color: brightRuby)
    }

    private func drawTwin(_ ctx: inout GraphicsContext) {
        drawShadow(&ctx, y: 69, halfW: 25)
        var s1 = Path()
        s1.move(to: CGPoint(x: 41, y: 12))
        s1.addCurve(to: CGPoint(x: 26, y: 40), control1: CGPoint(x: 33, y: 20), control2: CGPoint(x: 27, y: 30))
        var s2 = Path()
        s2.move(to: CGPoint(x: 41, y: 12))
        s2.addCurve(to: CGPoint(x: 54, y: 42), control1: CGPoint(x: 49, y: 22), control2: CGPoint(x: 54, y: 31))
        for s in [s1, s2] {
            ctx.stroke(s, with: .color(outlineOnly ? Theme.muted : leaf), style: stroke(2.1))
            ctx.stroke(s, with: .color(Theme.ink.opacity(0.6)), style: stroke(1.0))
        }
        drawLeaf(&ctx, from: CGPoint(x: 41, y: 13), to: CGPoint(x: 64, y: 17), bend: CGPoint(x: 54, y: 7))
        drawBerry(&ctx, rect: CGRect(x: 39, y: 40, width: 28, height: 27), color: ruby)
        drawBerry(&ctx, rect: CGRect(x: 13, y: 38, width: 29, height: 28), color: brightRuby)
    }

    private func drawCluster(_ ctx: inout GraphicsContext) {
        drawShadow(&ctx, y: 71, halfW: 28)
        let stems: [(CGPoint, CGPoint)] = [
            (CGPoint(x: 40, y: 11), CGPoint(x: 22, y: 40)),
            (CGPoint(x: 40, y: 11), CGPoint(x: 41, y: 45)),
            (CGPoint(x: 40, y: 11), CGPoint(x: 58, y: 39)),
        ]
        for (a, b) in stems {
            var p = Path()
            p.move(to: a)
            p.addQuadCurve(to: b, control: CGPoint(x: (a.x + b.x) / 2, y: a.y + 12))
            ctx.stroke(p, with: .color(outlineOnly ? Theme.muted : leaf), style: stroke(2.0))
            ctx.stroke(p, with: .color(Theme.ink.opacity(0.55)), style: stroke(0.95))
        }
        drawLeaf(&ctx, from: CGPoint(x: 40, y: 12), to: CGPoint(x: 18, y: 17), bend: CGPoint(x: 28, y: 6))
        drawLeaf(&ctx, from: CGPoint(x: 40, y: 12), to: CGPoint(x: 63, y: 16), bend: CGPoint(x: 52, y: 6))
        drawBerry(&ctx, rect: CGRect(x: 44, y: 37, width: 25, height: 24), color: deepRuby)
        drawBerry(&ctx, rect: CGRect(x: 11, y: 38, width: 25, height: 24), color: ruby)
        drawBerry(&ctx, rect: CGRect(x: 27, y: 44, width: 27, height: 26), color: brightRuby)
    }

    private func drawGolden(_ ctx: inout GraphicsContext) {
        drawShadow(&ctx, y: 71, halfW: 28)
        // Hào quang chấm vàng hoàng kim quanh chùm cherry
        if !outlineOnly {
            for pt in [CGPoint(x: 14, y: 24), CGPoint(x: 66, y: 26), CGPoint(x: 40, y: 6)] {
                var star = Path()
                star.move(to: CGPoint(x: pt.x - 4, y: pt.y)); star.addLine(to: CGPoint(x: pt.x + 4, y: pt.y))
                star.move(to: CGPoint(x: pt.x, y: pt.y - 4)); star.addLine(to: CGPoint(x: pt.x, y: pt.y + 4))
                ctx.stroke(star, with: .color(gold), style: stroke(1.5))
            }
        }
        let stems: [(CGPoint, CGPoint)] = [
            (CGPoint(x: 40, y: 14), CGPoint(x: 24, y: 41)),
            (CGPoint(x: 40, y: 14), CGPoint(x: 56, y: 41)),
            (CGPoint(x: 40, y: 14), CGPoint(x: 40, y: 46)),
        ]
        for (a, b) in stems {
            var p = Path()
            p.move(to: a)
            p.addQuadCurve(to: b, control: CGPoint(x: (a.x + b.x) / 2, y: a.y + 11))
            ctx.stroke(p, with: .color(outlineOnly ? Theme.muted : gold), style: stroke(2.1))
            ctx.stroke(p, with: .color(Theme.ink.opacity(0.6)), style: stroke(0.95))
        }
        drawLeaf(&ctx, from: CGPoint(x: 40, y: 15), to: CGPoint(x: 63, y: 17), bend: CGPoint(x: 52, y: 8), fillColor: gold)
        drawBerry(&ctx, rect: CGRect(x: 44, y: 38, width: 24, height: 24), color: ruby)
        drawBerry(&ctx, rect: CGRect(x: 12, y: 38, width: 24, height: 24), color: ruby)
        drawBerry(&ctx, rect: CGRect(x: 27, y: 44, width: 27, height: 26), color: brightRuby)
    }
}

/// Bộ sưu tập 5 hình thái trái cherry đỏ: chạm vào từng hình thái để ngắm, nảy và bung tia sáng.
struct CherryCollectionGrid: View {
    @AppStorage("cherryDays.v1") private var rawDays = ""
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var popped: CherryForm?
    @State private var popTick = 0
    @State private var served = CherryForm.single
    @State private var story: String?
    @Environment(\.showsBeasts) private var showsBeasts

    private var totalPicked: Int { rawDays.split(separator: ",").count }

    var body: some View {
        Block(title: String(localized: "Vườn Cherry Đỏ"), note: String(localized: "Chạm vào từng hình thái trái cherry để tương tác. Đã hái tổng cộng \(totalPicked) ngày.")) {
            if showsBeasts {
                CherryMeadow(form: served, serves: popTick) { story = $0 }
                Text(story ?? String(localized: "Chọn một loại bên dưới để đãi tứ linh."))
                    .font(.caption).foregroundStyle(Theme.muted)
            }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(CherryForm.allCases) { form in
                    let isPopping = popped == form
                    Button {
                        served = form
                        popTick += 1
                        guard !reduceMotion else { return }
                        withAnimation(.spring(duration: 0.25, bounce: 0.55)) { popped = form }
                        Task {
                            try? await Task.sleep(for: .milliseconds(300))
                            withAnimation(.spring(duration: 0.35, bounce: 0.35)) {
                                if popped == form { popped = nil }
                            }
                        }
                    } label: {
                        VStack(spacing: 6) {
                            CherryArt(form: form, size: 54)
                                .scaleEffect(isPopping ? 1.22 : 1.0)
                                .rotationEffect(.degrees(isPopping ? -10 : 0))
                            Text(form.title)
                                .font(.system(.subheadline, weight: .bold))
                                .foregroundStyle(Theme.ink)
                            Text(form.caption)
                                .font(.caption2)
                                .foregroundStyle(Theme.muted)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, minHeight: 112)
                        .overlay { Rectangle().strokeBorder(isPopping ? Color(light: 0xC92A3E, dark: 0xEE4C62) : Theme.line, lineWidth: isPopping ? 1.4 : 1) }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            }
            .sensoryFeedback(.impact(weight: .light), trigger: popTick)
        }
    }
}
