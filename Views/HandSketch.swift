import SwiftUI

/// Động cơ vẽ minh họa phác thảo nét mực + gạch chéo 3/4 kiểu Anarlog (2–3 nét chồng lệch nhẹ + bóng gạch dưới đáy).
/// Tự thích nghi trên cả nền giấy ngà sáng lẫn nền espresso tối mà không có viền hộp.
struct HandSketch: View {
    enum Kind: Int {
        case lockBook = 1
        case strapHeart = 2
        case sleepMoon = 3
        case journalPen = 4
        case bellTag = 5
        case courtBall = 6
        case labChart = 7
        case localPhone = 8
        case cherry = 9
    }

    let kind: Kind
    var size: CGFloat = 64
    var tint: Color = Theme.ink

    var body: some View {
        Canvas { ctx, canvasSize in
            let s = min(canvasSize.width, canvasSize.height) / 80.0
            ctx.scaleBy(x: s, y: s)
            var rng = SketchRNG(seed: UInt64(kind.rawValue) &* 0x9E37_79B9_7F4A_7C15)
            switch kind {
            case .lockBook: drawLockBook(&ctx, &rng)
            case .strapHeart: drawStrapHeart(&ctx, &rng)
            case .sleepMoon: drawSleepMoon(&ctx, &rng)
            case .journalPen: drawJournalPen(&ctx, &rng)
            case .bellTag: drawBellTag(&ctx, &rng)
            case .courtBall: drawCourtBall(&ctx, &rng)
            case .labChart: drawLabChart(&ctx, &rng)
            case .localPhone: drawLocalPhone(&ctx, &rng)
            case .cherry: drawCherry(&ctx, &rng)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    // MARK: - Freehand Ink Primitives

    private func pen(_ width: CGFloat = 1.65) -> StrokeStyle {
        StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round)
    }

    /// Vẽ một đoạn thẳng bằng 2 nét phác tay hơi cong và lệch nhẹ đầu mút (kiểu bút sắt / chì mực).
    private func sketchLine(_ ctx: inout GraphicsContext, _ a: CGPoint, _ b: CGPoint, _ rng: inout SketchRNG, width: CGFloat = 1.65, opacity: Double = 0.95) {
        let dx = b.x - a.x, dy = b.y - a.y
        let len = hypot(dx, dy)
        guard len > 0.5 else { return }
        let nx = -dy / len, ny = dx / len

        for pass in 0..<2 {
            let jitter = pass == 0 ? 0.55 : 0.95
            let bow = rng.signed(min(1.6, len * 0.035)) * (pass == 0 ? 1.0 : -0.8)
            let p1 = CGPoint(x: a.x + rng.signed(jitter), y: a.y + rng.signed(jitter))
            let p2 = CGPoint(x: b.x + rng.signed(jitter), y: b.y + rng.signed(jitter))
            let mid = CGPoint(x: (p1.x + p2.x) * 0.5 + nx * bow, y: (p1.y + p2.y) * 0.5 + ny * bow)
            var path = Path()
            path.move(to: p1)
            path.addQuadCurve(to: p2, control: mid)
            let w = pass == 0 ? width : width * 0.52
            let alpha = pass == 0 ? opacity : opacity * 0.45
            ctx.stroke(path, with: .color(tint.opacity(alpha)), style: pen(w))
        }
    }

    /// Vẽ đa giác khép kín bằng nét phác tay.
    private func sketchPoly(_ ctx: inout GraphicsContext, _ pts: [CGPoint], _ rng: inout SketchRNG, closed: Bool = true, width: CGFloat = 1.65, fillPaper: Bool = false) {
        guard pts.count >= 2 else { return }
        if fillPaper {
            var fill = Path()
            fill.move(to: pts[0])
            for p in pts.dropFirst() { fill.addLine(to: p) }
            if closed { fill.closeSubpath() }
            ctx.fill(fill, with: .color(Theme.paper))
        }
        for i in 0..<(pts.count - 1) {
            sketchLine(&ctx, pts[i], pts[i + 1], &rng, width: width)
        }
        if closed, let first = pts.first, let last = pts.last {
            sketchLine(&ctx, last, first, &rng, width: width)
        }
    }

    /// Vẽ đường cong 2 pass phác tay.
    private func sketchPath(_ ctx: inout GraphicsContext, _ path: Path, _ rng: inout SketchRNG, width: CGFloat = 1.65, fillPaper: Bool = false) {
        if fillPaper { ctx.fill(path, with: .color(Theme.paper)) }
        ctx.stroke(path, with: .color(tint.opacity(0.95)), style: pen(width))
        let offset = CGAffineTransform(translationX: rng.signed(0.8), y: rng.signed(0.8))
        ctx.stroke(path.applying(offset), with: .color(tint.opacity(0.38)), style: pen(width * 0.55))
    }

    /// Gạch chéo bóng 1 chiều hoặc 2 chiều trong vùng hình chữ nhật.
    private func hatch(_ ctx: inout GraphicsContext, rect: CGRect, _ rng: inout SketchRNG, step: CGFloat = 3.8, cross: Bool = false, opacity: Double = 0.42) {
        var path = Path()
        var x = rect.minX - rect.height
        while x < rect.maxX {
            let x1 = max(rect.minX, x)
            let y1 = rect.minY + max(0, rect.minX - x)
            let x2 = min(rect.maxX, x + rect.height)
            let y2 = rect.minY + (x2 - x)
            if x2 > x1 + 1 && y2 > y1 + 1 {
                path.move(to: CGPoint(x: x1 + rng.signed(0.4), y: y1 + rng.signed(0.4)))
                path.addLine(to: CGPoint(x: x2 + rng.signed(0.4), y: y2 + rng.signed(0.4)))
            }
            x += step
        }
        ctx.stroke(path, with: .color(tint.opacity(opacity)), style: pen(0.85))
        if cross {
            var crossPath = Path()
            var cx = rect.minX
            while cx < rect.maxX + rect.height {
                let x1 = min(rect.maxX, cx)
                let y1 = rect.minY + max(0, cx - rect.maxX)
                let x2 = max(rect.minX, cx - rect.height)
                let y2 = rect.minY + (cx - x2)
                if x1 > x2 + 1 && y2 > y1 + 1 {
                    crossPath.move(to: CGPoint(x: x1 + rng.signed(0.4), y: y1 + rng.signed(0.4)))
                    crossPath.addLine(to: CGPoint(x: x2 + rng.signed(0.4), y: y2 + rng.signed(0.4)))
                }
                cx += step * 1.35
            }
            ctx.stroke(crossPath, with: .color(tint.opacity(opacity * 0.65)), style: pen(0.75))
        }
    }

    /// Bóng đổ gạch ngang lỏng tay dưới chân vật thể (đặc trưng của Anarlog).
    private func groundShadow(_ ctx: inout GraphicsContext, cx: CGFloat, y: CGFloat, halfW: CGFloat, _ rng: inout SketchRNG) {
        var path = Path()
        for row in 0..<5 {
            let yy = y + CGFloat(row) * 2.1
            let spread = halfW * (1.0 - CGFloat(row) * 0.14)
            let a = CGPoint(x: cx - spread + rng.signed(2.2), y: yy + rng.signed(0.5))
            let b = CGPoint(x: cx + spread + rng.signed(2.2), y: yy - 0.6 + rng.signed(0.5))
            path.move(to: a)
            path.addLine(to: b)
        }
        ctx.stroke(path, with: .color(tint.opacity(0.32)), style: pen(0.9))
    }

    // MARK: - 8 Editorial Hand-Drawn Illustrations

    private func drawLockBook(_ ctx: inout GraphicsContext, _ rng: inout SketchRNG) {
        groundShadow(&ctx, cx: 40, y: 67, halfW: 25, &rng)
        // Thẻ/sổ nghiêng nhẹ góc 3/4 kèm móc khóa phía trên (gợi nhớ admin.png của Anarlog)
        let card: [CGPoint] = [
            CGPoint(x: 14, y: 18),
            CGPoint(x: 63, y: 24),
            CGPoint(x: 58, y: 64),
            CGPoint(x: 10, y: 58),
        ]
        sketchPoly(&ctx, card, &rng, fillPaper: true)
        // Cạnh dày bìa sổ
        sketchLine(&ctx, CGPoint(x: 63, y: 24), CGPoint(x: 66, y: 27), &rng, width: 1.4)
        sketchLine(&ctx, CGPoint(x: 66, y: 27), CGPoint(x: 61, y: 66), &rng, width: 1.4)
        sketchLine(&ctx, CGPoint(x: 58, y: 64), CGPoint(x: 61, y: 66), &rng, width: 1.4)
        sketchLine(&ctx, CGPoint(x: 10, y: 58), CGPoint(x: 13, y: 61), &rng, width: 1.4)
        sketchLine(&ctx, CGPoint(x: 13, y: 61), CGPoint(x: 61, y: 66), &rng, width: 1.4)
        // Gạch bóng chéo mặt sổ
        hatch(&ctx, rect: CGRect(x: 14, y: 24, width: 45, height: 35), &rng, step: 4.8, opacity: 0.28)
        hatch(&ctx, rect: CGRect(x: 42, y: 40, width: 16, height: 22), &rng, step: 3.4, cross: true, opacity: 0.42)

        // Khoen tròn móc phía trên
        var ring = Path()
        ring.addEllipse(in: CGRect(x: 34, y: 7, width: 13, height: 15))
        sketchPath(&ctx, ring, &rng, width: 1.7)

        // Ổ khóa nằm giữa sổ
        let lockRect: [CGPoint] = [
            CGPoint(x: 28, y: 38),
            CGPoint(x: 45, y: 40),
            CGPoint(x: 43.5, y: 53),
            CGPoint(x: 26.5, y: 51),
        ]
        sketchPoly(&ctx, lockRect, &rng, width: 1.7, fillPaper: true)
        hatch(&ctx, rect: CGRect(x: 37, y: 40, width: 7, height: 12), &rng, step: 2.8, cross: true, opacity: 0.45)

        var shackle = Path()
        shackle.move(to: CGPoint(x: 32, y: 38.5))
        shackle.addCurve(to: CGPoint(x: 41.5, y: 39.5), control1: CGPoint(x: 32.5, y: 29), control2: CGPoint(x: 42, y: 30))
        sketchPath(&ctx, shackle, &rng, width: 1.7)

        ctx.fill(Path(ellipseIn: CGRect(x: 34, y: 43, width: 3.2, height: 3.2)), with: .color(tint))
        sketchLine(&ctx, CGPoint(x: 35.4, y: 46), CGPoint(x: 35.1, y: 49.5), &rng, width: 1.4)
    }

    private func drawStrapHeart(_ ctx: inout GraphicsContext, _ rng: inout SketchRNG) {
        groundShadow(&ctx, cx: 40, y: 68, halfW: 26, &rng)
        // Vòng đeo tay 3/4 bên trái với thân cảm biến nổi
        var outer = Path()
        outer.addRoundedRect(in: CGRect(x: 11, y: 18, width: 25, height: 42), cornerSize: CGSize(width: 11, height: 11))
        sketchPath(&ctx, outer, &rng, width: 1.7, fillPaper: true)
        var inner = Path()
        inner.addRoundedRect(in: CGRect(x: 16, y: 23, width: 15, height: 32), cornerSize: CGSize(width: 6, height: 6))
        sketchPath(&ctx, inner, &rng, width: 1.25)
        // Khối cảm biến
        let pod: [CGPoint] = [
            CGPoint(x: 18, y: 29), CGPoint(x: 30, y: 29),
            CGPoint(x: 30, y: 47), CGPoint(x: 18, y: 47),
        ]
        sketchPoly(&ctx, pod, &rng, width: 1.5, fillPaper: true)
        hatch(&ctx, rect: CGRect(x: 20, y: 31, width: 9, height: 14), &rng, step: 3.0, cross: true, opacity: 0.45)

        // Trái tim vẽ tay bên phải với bóng gạch chéo đậm một bên
        var heart = Path()
        heart.move(to: CGPoint(x: 54, y: 56))
        heart.addCurve(to: CGPoint(x: 38, y: 30), control1: CGPoint(x: 41, y: 47), control2: CGPoint(x: 36, y: 38))
        heart.addCurve(to: CGPoint(x: 54, y: 27), control1: CGPoint(x: 39, y: 20), control2: CGPoint(x: 50, y: 19))
        heart.addCurve(to: CGPoint(x: 69, y: 30), control1: CGPoint(x: 58, y: 19), control2: CGPoint(x: 68, y: 20))
        heart.addCurve(to: CGPoint(x: 54, y: 56), control1: CGPoint(x: 71, y: 38), control2: CGPoint(x: 66, y: 47))
        sketchPath(&ctx, heart, &rng, width: 1.8, fillPaper: true)
        hatch(&ctx, rect: CGRect(x: 54, y: 28, width: 13, height: 20), &rng, step: 3.2, cross: true, opacity: 0.48)

        // Nhịp ECG chạy ngang phía dưới
        let ecg: [CGPoint] = [
            CGPoint(x: 10, y: 63), CGPoint(x: 32, y: 63),
            CGPoint(x: 36, y: 55), CGPoint(x: 40, y: 68),
            CGPoint(x: 44, y: 59), CGPoint(x: 47, y: 63),
            CGPoint(x: 70, y: 63),
        ]
        sketchPoly(&ctx, ecg, &rng, closed: false, width: 1.45)
    }

    private func drawSleepMoon(_ ctx: inout GraphicsContext, _ rng: inout SketchRNG) {
        groundShadow(&ctx, cx: 40, y: 68, halfW: 27, &rng)
        // Trăng lưỡi liềm có bóng gạch bên trong
        var moon = Path()
        moon.move(to: CGPoint(x: 46, y: 9))
        moon.addCurve(to: CGPoint(x: 52, y: 39), control1: CGPoint(x: 24, y: 10), control2: CGPoint(x: 25, y: 41))
        moon.addCurve(to: CGPoint(x: 46, y: 9), control1: CGPoint(x: 36, y: 34), control2: CGPoint(x: 36, y: 16))
        sketchPath(&ctx, moon, &rng, width: 1.8, fillPaper: true)
        hatch(&ctx, rect: CGRect(x: 28, y: 16, width: 9, height: 18), &rng, step: 3.1, cross: true, opacity: 0.45)

        // Chấm sao khắc tay
        for pt in [CGPoint(x: 59, y: 15), CGPoint(x: 66, y: 26), CGPoint(x: 19, y: 21)] {
            sketchLine(&ctx, CGPoint(x: pt.x - 3, y: pt.y), CGPoint(x: pt.x + 3, y: pt.y), &rng, width: 1.2)
            sketchLine(&ctx, CGPoint(x: pt.x, y: pt.y - 3), CGPoint(x: pt.x, y: pt.y + 3), &rng, width: 1.2)
        }

        // Gối vải phồng 3/4 kèm nếp gấp và bóng gạch chéo
        var pillow = Path()
        pillow.move(to: CGPoint(x: 13, y: 47))
        pillow.addQuadCurve(to: CGPoint(x: 66, y: 45), control: CGPoint(x: 40, y: 40))
        pillow.addQuadCurve(to: CGPoint(x: 68, y: 63), control: CGPoint(x: 71, y: 54))
        pillow.addQuadCurve(to: CGPoint(x: 12, y: 63), control: CGPoint(x: 40, y: 67))
        pillow.addQuadCurve(to: CGPoint(x: 13, y: 47), control: CGPoint(x: 9, y: 55))
        sketchPath(&ctx, pillow, &rng, width: 1.75, fillPaper: true)
        hatch(&ctx, rect: CGRect(x: 16, y: 54, width: 48, height: 8), &rng, step: 3.8, cross: true, opacity: 0.44)
        // Nếp nhăn góc gối
        sketchLine(&ctx, CGPoint(x: 15, y: 49), CGPoint(x: 23, y: 53), &rng, width: 1.1)
        sketchLine(&ctx, CGPoint(x: 64, y: 47), CGPoint(x: 56, y: 52), &rng, width: 1.1)
    }

    private func drawJournalPen(_ ctx: inout GraphicsContext, _ rng: inout SketchRNG) {
        groundShadow(&ctx, cx: 40, y: 67, halfW: 28, &rng)
        // Sổ mở 2 trang cong tự nhiên
        var book = Path()
        book.move(to: CGPoint(x: 10, y: 20))
        book.addQuadCurve(to: CGPoint(x: 39, y: 24), control: CGPoint(x: 25, y: 17))
        book.addQuadCurve(to: CGPoint(x: 68, y: 19), control: CGPoint(x: 53, y: 17))
        book.addLine(to: CGPoint(x: 66, y: 59))
        book.addQuadCurve(to: CGPoint(x: 39, y: 63), control: CGPoint(x: 53, y: 58))
        book.addQuadCurve(to: CGPoint(x: 12, y: 59), control: CGPoint(x: 25, y: 58))
        book.closeSubpath()
        sketchPath(&ctx, book, &rng, width: 1.75, fillPaper: true)

        // Gáy giữa + độ dày trang giấy dưới đáy
        sketchLine(&ctx, CGPoint(x: 39, y: 24), CGPoint(x: 39, y: 63), &rng, width: 1.35)
        sketchLine(&ctx, CGPoint(x: 12, y: 62), CGPoint(x: 39, y: 65.5), &rng, width: 1.1)
        sketchLine(&ctx, CGPoint(x: 39, y: 65.5), CGPoint(x: 66, y: 62), &rng, width: 1.1)
        hatch(&ctx, rect: CGRect(x: 34, y: 25, width: 5, height: 35), &rng, step: 3.4, opacity: 0.38)

        // Dòng chữ viết tay phác thảo trên trang trái
        for y in stride(from: 29.0, through: 52.0, by: 6.2) {
            sketchLine(&ctx, CGPoint(x: 16, y: y), CGPoint(x: 33, y: y + 1.2), &rng, width: 1.0, opacity: 0.65)
        }

        // Bút máy đặt chéo ngang trang phải
        let penPts: [CGPoint] = [
            CGPoint(x: 45, y: 54), CGPoint(x: 69, y: 12),
            CGPoint(x: 73.5, y: 14.5), CGPoint(x: 49.5, y: 56.5),
            CGPoint(x: 42.5, y: 60.5),
        ]
        sketchPoly(&ctx, penPts, &rng, width: 1.65, fillPaper: true)
        hatch(&ctx, rect: CGRect(x: 49, y: 31, width: 15, height: 15), &rng, step: 3.3, opacity: 0.42)
    }

    private func drawBellTag(_ ctx: inout GraphicsContext, _ rng: inout SketchRNG) {
        groundShadow(&ctx, cx: 40, y: 67, halfW: 22, &rng)
        // Chuông cổ điển nét phác tay 3/4
        var bell = Path()
        bell.move(to: CGPoint(x: 19, y: 56))
        bell.addCurve(to: CGPoint(x: 26, y: 28), control1: CGPoint(x: 23, y: 47), control2: CGPoint(x: 23, y: 36))
        bell.addCurve(to: CGPoint(x: 54, y: 28), control1: CGPoint(x: 29, y: 14), control2: CGPoint(x: 51, y: 14))
        bell.addCurve(to: CGPoint(x: 61, y: 56), control1: CGPoint(x: 57, y: 36), control2: CGPoint(x: 57, y: 47))
        bell.closeSubpath()
        sketchPath(&ctx, bell, &rng, width: 1.8, fillPaper: true)
        hatch(&ctx, rect: CGRect(x: 42, y: 24, width: 14, height: 30), &rng, step: 3.3, cross: true, opacity: 0.48)

        // Khoen đỉnh và quả lắc
        var top = Path()
        top.addEllipse(in: CGRect(x: 36.5, y: 10, width: 7, height: 7))
        sketchPath(&ctx, top, &rng, width: 1.5)
        var clapper = Path()
        clapper.addArc(center: CGPoint(x: 40, y: 57), radius: 5, startAngle: .degrees(0), endAngle: .degrees(180), clockwise: false)
        sketchPath(&ctx, clapper, &rng, width: 1.6)

        // Sóng rung 2 nét mỗi bên
        for dx in [-1.0, 1.0] {
            let x = 40 + dx * 27
            var w = Path()
            w.move(to: CGPoint(x: x, y: 28))
            w.addQuadCurve(to: CGPoint(x: x, y: 42), control: CGPoint(x: x + dx * 5, y: 35))
            sketchPath(&ctx, w, &rng, width: 1.35)
        }
    }

    private func drawCourtBall(_ ctx: inout GraphicsContext, _ rng: inout SketchRNG) {
        groundShadow(&ctx, cx: 38, y: 67, halfW: 25, &rng)
        // Bóng rổ với bóng gạch chéo đậm góc dưới phải
        var ball = Path()
        ball.addEllipse(in: CGRect(x: 13, y: 15, width: 42, height: 42))
        sketchPath(&ctx, ball, &rng, width: 1.85, fillPaper: true)
        hatch(&ctx, rect: CGRect(x: 34, y: 33, width: 18, height: 20), &rng, step: 3.2, cross: true, opacity: 0.48)

        sketchLine(&ctx, CGPoint(x: 13, y: 36), CGPoint(x: 55, y: 36), &rng, width: 1.35)
        sketchLine(&ctx, CGPoint(x: 34, y: 15), CGPoint(x: 34, y: 57), &rng, width: 1.35)
        var leftSeam = Path()
        leftSeam.move(to: CGPoint(x: 21, y: 19))
        leftSeam.addQuadCurve(to: CGPoint(x: 21, y: 53), control: CGPoint(x: 30, y: 36))
        sketchPath(&ctx, leftSeam, &rng, width: 1.25)
        var rightSeam = Path()
        rightSeam.move(to: CGPoint(x: 47, y: 19))
        rightSeam.addQuadCurve(to: CGPoint(x: 47, y: 53), control: CGPoint(x: 38, y: 36))
        sketchPath(&ctx, rightSeam, &rng, width: 1.25)

        // Dây nhảy cuộn nhẹ cạnh bóng
        var rope = Path()
        rope.addEllipse(in: CGRect(x: 46, y: 48, width: 22, height: 14))
        sketchPath(&ctx, rope, &rng, width: 1.45)
        sketchLine(&ctx, CGPoint(x: 57, y: 48), CGPoint(x: 68, y: 36), &rng, width: 1.5)
    }

    private func drawLabChart(_ ctx: inout GraphicsContext, _ rng: inout SketchRNG) {
        groundShadow(&ctx, cx: 40, y: 68, halfW: 26, &rng)
        // Bảng kẹp giấy phòng đo 3/4
        let board: [CGPoint] = [
            CGPoint(x: 14, y: 14), CGPoint(x: 60, y: 16),
            CGPoint(x: 58, y: 64), CGPoint(x: 12, y: 62),
        ]
        sketchPoly(&ctx, board, &rng, width: 1.75, fillPaper: true)
        // Kẹp giấy trên đầu
        let clip: [CGPoint] = [
            CGPoint(x: 29, y: 10), CGPoint(x: 45, y: 11),
            CGPoint(x: 44.5, y: 18), CGPoint(x: 28.5, y: 17),
        ]
        sketchPoly(&ctx, clip, &rng, width: 1.5, fillPaper: true)
        // Dải nền tham chiếu gạch mờ
        hatch(&ctx, rect: CGRect(x: 17, y: 31, width: 37, height: 14), &rng, step: 4.0, opacity: 0.28)
        // Đường biểu đồ xu hướng
        let wave: [CGPoint] = [
            CGPoint(x: 18, y: 48), CGPoint(x: 25, y: 38),
            CGPoint(x: 32, y: 43), CGPoint(x: 39, y: 30),
            CGPoint(x: 46, y: 35), CGPoint(x: 53, y: 26),
        ]
        sketchPoly(&ctx, wave, &rng, closed: false, width: 1.7)
        // Kính lúp nhỏ góc phải dưới
        var lens = Path()
        lens.addEllipse(in: CGRect(x: 47, y: 43, width: 16, height: 16))
        sketchPath(&ctx, lens, &rng, width: 1.75, fillPaper: true)
        sketchLine(&ctx, CGPoint(x: 60, y: 56), CGPoint(x: 69, y: 65), &rng, width: 2.0)
    }

    private func drawLocalPhone(_ ctx: inout GraphicsContext, _ rng: inout SketchRNG) {
        groundShadow(&ctx, cx: 40, y: 69, halfW: 25, &rng)
        // Khối lưu trữ cục bộ hình mái nhà trên thân máy (cảm hứng self-host.png của Anarlog)
        let box: [CGPoint] = [
            CGPoint(x: 18, y: 32), CGPoint(x: 62, y: 32),
            CGPoint(x: 62, y: 65), CGPoint(x: 18, y: 65),
        ]
        sketchPoly(&ctx, box, &rng, width: 1.75, fillPaper: true)
        // Mặt hông gạch chéo đậm
        sketchLine(&ctx, CGPoint(x: 44, y: 32), CGPoint(x: 44, y: 65), &rng, width: 1.4)
        hatch(&ctx, rect: CGRect(x: 20, y: 34, width: 22, height: 29), &rng, step: 3.4, cross: true, opacity: 0.45)
        // Các ngăn dữ liệu bên phải
        for y in [41.0, 50.0, 58.0] {
            sketchLine(&ctx, CGPoint(x: 47, y: y), CGPoint(x: 59, y: y), &rng, width: 1.2)
        }
        // Mái nhà nhỏ che trên đỉnh ("dữ liệu ở nhà bạn")
        let roof: [CGPoint] = [
            CGPoint(x: 15, y: 32), CGPoint(x: 40, y: 12), CGPoint(x: 65, y: 32),
        ]
        sketchPoly(&ctx, roof, &rng, width: 1.85, fillPaper: true)
        hatch(&ctx, rect: CGRect(x: 42, y: 20, width: 16, height: 11), &rng, step: 3.3, opacity: 0.4)
    }

    /// Trái cherry đỏ chín mọng vẽ tay kiểu minh họa thực vật (nét mực + sắc đỏ ruby + cuống lá xanh olive).
    private func drawCherry(_ ctx: inout GraphicsContext, _ rng: inout SketchRNG) {
        let ruby = Color(light: 0xC92A3E, dark: 0xEE4C62)
        let deepRuby = Color(light: 0x8F1827, dark: 0xB8253A)
        let leafGreen = Color(light: 0x4E6D35, dark: 0x88B262)

        groundShadow(&ctx, cx: 40, y: 69, halfW: 26, &rng)

        // Cuống hai trái cherry uốn cong nối ở đỉnh
        var leftStem = Path()
        leftStem.move(to: CGPoint(x: 41, y: 12))
        leftStem.addCurve(to: CGPoint(x: 26, y: 40), control1: CGPoint(x: 33, y: 20), control2: CGPoint(x: 27, y: 30))
        ctx.stroke(leftStem, with: .color(leafGreen), style: pen(2.0))
        sketchPath(&ctx, leftStem, &rng, width: 1.1)

        var rightStem = Path()
        rightStem.move(to: CGPoint(x: 41, y: 12))
        rightStem.addCurve(to: CGPoint(x: 54, y: 42), control1: CGPoint(x: 49, y: 22), control2: CGPoint(x: 54, y: 31))
        ctx.stroke(rightStem, with: .color(leafGreen), style: pen(2.0))
        sketchPath(&ctx, rightStem, &rng, width: 1.1)

        // Lá nhỏ xanh olive gắn ở cuống
        var leaf = Path()
        leaf.move(to: CGPoint(x: 41, y: 13))
        leaf.addQuadCurve(to: CGPoint(x: 64, y: 16), control: CGPoint(x: 54, y: 7))
        leaf.addQuadCurve(to: CGPoint(x: 41, y: 13), control: CGPoint(x: 53, y: 25))
        ctx.fill(leaf, with: .color(leafGreen.opacity(0.85)))
        sketchPath(&ctx, leaf, &rng, width: 1.35)
        sketchLine(&ctx, CGPoint(x: 43, y: 14), CGPoint(x: 59, y: 16), &rng, width: 0.9, opacity: 0.65)

        // Hai trái cherry đỏ (trái trước, phải sau nhẹ)
        let berries: [(CGRect, CGPoint)] = [
            (CGRect(x: 39, y: 40, width: 28, height: 27), CGPoint(x: 47, y: 47)),
            (CGRect(x: 13, y: 38, width: 29, height: 28), CGPoint(x: 21, y: 45)),
        ]
        for (rect, shine) in berries {
            let berry = Path(ellipseIn: rect)
            ctx.fill(berry, with: .color(ruby))
            // Bóng đỏ sậm góc dưới phải
            var shade = Path()
            shade.addArc(center: CGPoint(x: rect.midX, y: rect.midY), radius: rect.width * 0.45, startAngle: .degrees(10), endAngle: .degrees(110), clockwise: false)
            ctx.stroke(shade, with: .color(deepRuby.opacity(0.65)), style: pen(3.2))
            // Nét mực vẽ tay + gạch chéo bóng
            sketchPath(&ctx, berry, &rng, width: 1.7)
            hatch(&ctx, rect: CGRect(x: rect.midX + 1, y: rect.midY + 1, width: rect.width * 0.4, height: rect.height * 0.4), &rng, step: 3.3, opacity: 0.35)
            // Điểm sáng bóng trên vỏ quả
            var gleam = Path()
            gleam.addEllipse(in: CGRect(x: shine.x, y: shine.y, width: 5.5, height: 3.4))
            ctx.fill(gleam, with: .color(Color.white.opacity(0.85)))
            ctx.fill(Path(ellipseIn: CGRect(x: shine.x + 6.5, y: shine.y + 2.5, width: 2.2, height: 2.2)), with: .color(Color.white.opacity(0.75)))
        }
    }
}

/// Nghi thức chạm trái cherry đỏ mỗi ngày ngay trên màn hình chính: hái cherry giữ chuỗi ngày và bung hạt sáng khi chạm.
struct DailyCherryBar: View {
    @AppStorage("cherryDays.v1") private var rawDays = ""
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var popCount = 0
    @State private var isPopping = false
    @State private var sparklePhase = 0.0

    private static let notes = [
        "Đỏ mọng, giữ nhịp đều cho hôm nay nhé.",
        "Hai trái cherry sinh đôi — ngủ ngon và tập chất.",
        "Một điểm nhấn nhỏ ngọt ngào mỗi lần mở app.",
        "Nhịp tim khỏe, tinh thần tươi như cherry chín.",
    ]

    private var todayKey: String { DayKey.text(Date(), .current) }
    private var pickedDays: Set<String> { Set(rawDays.split(separator: ",").map(String.init)) }
    private var isPickedToday: Bool { pickedDays.contains(todayKey) }

    private var streak: Int {
        let cal = Calendar.current
        let set = pickedDays
        var count = 0
        var cursor = cal.startOfDay(for: Date())
        if !set.contains(DayKey.text(cursor, cal)) {
            cursor = cal.date(byAdding: .day, value: -1, to: cursor) ?? cursor
        }
        while set.contains(DayKey.text(cursor, cal)) {
            count += 1
            guard let prev = cal.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = prev
        }
        return count
    }

    private var last7Keys: [(key: String, label: String)] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        return (0..<7).reversed().map { back in
            let d = cal.date(byAdding: .day, value: -back, to: today)!
            return (DayKey.text(d, cal), d.formatted(.dateTime.weekday(.narrow).locale(Language.locale)))
        }
    }

    var body: some View {
        let activeForm = CherryForm.forStreak(streak)
        return VStack(spacing: 10) {
            Button(action: pickCherry) {
                HStack(spacing: 12) {
                    ZStack {
                        if !reduceMotion && sparklePhase > 0 {
                            CherrySparkles(progress: sparklePhase)
                                .frame(width: 52, height: 52)
                        }
                        CherryArt(form: activeForm, size: 44)
                            .scaleEffect(isPopping ? 1.22 : 1.0)
                            .rotationEffect(.degrees(isPopping ? -10 : 0))
                    }
                    .frame(width: 46, height: 46)

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(isPickedToday ? String(localized: "Đã hái cherry hôm nay") : String(localized: "Hái trái cherry hôm nay"))
                                .font(.system(.subheadline, design: .serif, weight: .bold))
                                .foregroundStyle(Theme.ink)
                            Text(activeForm.title)
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundStyle(Color(light: 0xC92A3E, dark: 0xEE4C62))
                                .padding(.horizontal, 5).padding(.vertical, 1.5)
                                .overlay { Rectangle().strokeBorder(Color(light: 0xC92A3E, dark: 0xEE4C62).opacity(0.6), lineWidth: 0.8) }
                        }
                        Text(isPickedToday ? Self.notes[popCount % Self.notes.count] : String(localized: "Chạm để giữ chuỗi ngày cùng trái cherry đỏ"))
                            .font(.caption)
                            .foregroundStyle(Theme.muted)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 4)

                    VStack(alignment: .trailing, spacing: 1) {
                        Text("\(streak)")
                            .font(.system(.headline, design: .monospaced, weight: .bold))
                            .foregroundStyle(Color(light: 0xC92A3E, dark: 0xEE4C62))
                        Text("ngày")
                            .font(.caption2)
                            .foregroundStyle(Theme.muted)
                    }
                    .monospacedDigit()
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .sensoryFeedback(.impact(weight: .medium), trigger: popCount)
            .accessibilityLabel(isPickedToday ? String(localized: "Đã hái cherry hôm nay, chuỗi \(streak) ngày") : String(localized: "Hái trái cherry hôm nay"))

            // Giỏ cherry 7 ngày gần nhất: ngày đã hái hiện trái cherry đỏ mọng, ngày chưa hái hiện nét phác mờ.
            HStack(spacing: 4) {
                ForEach(last7Keys, id: \.key) { item in
                    let has = pickedDays.contains(item.key)
                    VStack(spacing: 2) {
                        CherryArt(form: has ? (item.key == todayKey ? activeForm : .single) : .single, size: 22, outlineOnly: !has)
                        Text(item.label)
                            .font(.system(size: 9, design: .monospaced))
                            .foregroundStyle(has ? Theme.ink : Theme.muted)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.top, 2)
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .background(isPickedToday ? Color(light: 0xC92A3E, dark: 0xEE4C62).opacity(0.07) : .clear)
        .overlay {
            Rectangle().strokeBorder(
                isPickedToday ? Color(light: 0xC92A3E, dark: 0xEE4C62).opacity(0.65) : Theme.line,
                lineWidth: isPickedToday ? 1.2 : 1
            )
        }
    }

    private func pickCherry() {
        var set = pickedDays
        set.insert(todayKey)
        // Giữ tối đa 180 ngày gần nhất để UserDefaults luôn gọn.
        rawDays = set.sorted().suffix(180).joined(separator: ",")
        popCount += 1
        guard !reduceMotion else { return }
        withAnimation(.spring(duration: 0.25, bounce: 0.55)) { isPopping = true }
        sparklePhase = 0.01
        withAnimation(.easeOut(duration: 0.55)) { sparklePhase = 1.0 }
        Task {
            try? await Task.sleep(for: .milliseconds(240))
            withAnimation(.spring(duration: 0.35, bounce: 0.35)) { isPopping = false }
            try? await Task.sleep(for: .milliseconds(360))
            sparklePhase = 0
        }
    }
}

private struct CherrySparkles: View, Animatable {
    var progress: Double
    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        Canvas { ctx, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let ruby = Color(light: 0xC92A3E, dark: 0xEE4C62)
            for i in 0..<8 {
                let a = Double(i) * .pi / 4.0 + 0.2
                let r = 8.0 + progress * 16.0
                let pt = CGPoint(x: center.x + cos(a) * r, y: center.y + sin(a) * r)
                let s = max(0.5, (1.0 - progress) * 4.0)
                ctx.fill(Path(CGRect(x: pt.x - s / 2, y: pt.y - s / 2, width: s, height: s)), with: .color(ruby.opacity(1.0 - progress)))
            }
        }
        .allowsHitTesting(false)
    }
}

private struct SketchRNG {
    var state: UInt64
    init(seed: UInt64) { self.state = seed == 0 ? 0x1234_5678 : seed }
    mutating func next() -> Double {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return Double((state >> 33) & 0x7FFF_FFFF) / Double(0x7FFF_FFFF)
    }
    mutating func signed(_ magnitude: CGFloat) -> CGFloat {
        (CGFloat(next()) * 2 - 1) * magnitude
    }
}

/// Giấy ghi chú dán băng keo kiểu biên tập (reverseapi.dev), dùng tiết chế cho lời nhắc nổi bật.
struct TapedNote<Content: View>: View {
    enum Tone {
        case butter
        case rose

        var fill: Color {
            switch self {
            case .butter: Color(light: 0xFCEB78, dark: 0xF5E06B)
            case .rose: Color(light: 0xF9C6DE, dark: 0xF4B4D3)
            }
        }
    }

    var tone: Tone = .butter
    var tilt: Double = -0.9
    @ViewBuilder let content: Content

    var body: some View {
        content
            .foregroundStyle(Color(hex: 0x181613))
            .padding(.horizontal, 14)
            .padding(.top, 16)
            .padding(.bottom, 13)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(tone.fill)
            .overlay { Rectangle().strokeBorder(Color(hex: 0x181613).opacity(0.85), lineWidth: 1) }
            .overlay(alignment: .top) {
                Rectangle()
                    .fill(Color(light: 0xDCD4C0, dark: 0xB8AFA0).opacity(0.55))
                    .overlay { Rectangle().strokeBorder(Color(hex: 0x181613).opacity(0.18), lineWidth: 0.5) }
                    .frame(width: 44, height: 11)
                    .offset(y: -5.5)
                    .accessibilityHidden(true)
            }
            .rotationEffect(.degrees(tilt))
            .padding(.vertical, 4)
    }
}
