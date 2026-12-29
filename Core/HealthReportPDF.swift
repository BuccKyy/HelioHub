import Foundation
import UIKit

/// Xuất hồ sơ sức khỏe 28 ngày dạng PDF 2 trang A4 phong cách giấy ngà biên tập (100% cục bộ bằng UIGraphicsPDFRenderer).
enum HealthReportPDF {
    private static let pageRect = CGRect(x: 0, y: 0, width: 595, height: 842) // A4 @ 72pt
    private static let paper = UIColor(red: 245 / 255, green: 240 / 255, blue: 227 / 255, alpha: 1)
    private static let ink = UIColor(red: 24 / 255, green: 22 / 255, blue: 19 / 255, alpha: 1)
    private static let muted = UIColor(red: 94 / 255, green: 86 / 255, blue: 76 / 255, alpha: 1)
    private static let line = UIColor(red: 206 / 255, green: 197 / 255, blue: 178 / 255, alpha: 1)
    private static let recoveryColor = UIColor(red: 78 / 255, green: 109 / 255, blue: 53 / 255, alpha: 1)
    private static let sleepColor = UIColor(red: 91 / 255, green: 86 / 255, blue: 166 / 255, alpha: 1)
    private static let strainColor = UIColor(red: 184 / 255, green: 83 / 255, blue: 47 / 255, alpha: 1)
    private static let amberColor = UIColor(red: 154 / 255, green: 100 / 255, blue: 16 / 255, alpha: 1)

    static func render(
        playerName: String,
        deviceLabel: String,
        reports: [DayReport],
        history: History,
        journal: Journal,
        bodySignals: BodySignals,
        today: Date,
        maxHR: Int,
        calendar: Calendar = .current
    ) -> Data {
        let renderer = UIGraphicsPDFRenderer(bounds: pageRect)
        let locale = Locale(identifier: "vi_VN")
        let startDay = calendar.date(byAdding: .day, value: -27, to: today) ?? today
        let rangeText = "\(startDay.formatted(.dateTime.day().month(.defaultDigits).locale(locale))) – \(today.formatted(.dateTime.day().month(.defaultDigits).year().locale(locale)))"

        let days28 = (0..<28).reversed().map { calendar.date(byAdding: .day, value: -$0, to: today)! }
        let usesRMSSD = reports.contains(where: \.hrv.isRMSSD)
        let hrvPts: [TrendPoint] = days28.compactMap { d in history[d, calendar].flatMap { TrendMetric.hrv.value($0, rmssd: usesRMSSD) }.map { TrendPoint(day: d, value: $0) } }
        let rhrPts: [TrendPoint] = days28.compactMap { d in history[d, calendar]?.restingHR.map { TrendPoint(day: d, value: $0) } }
        let sleepPts: [TrendPoint] = days28.compactMap { d in history[d, calendar]?.asleep.map { TrendPoint(day: d, value: $0) } }
        let strainPts: [TrendPoint] = days28.compactMap { d in history[d, calendar]?.strain.map { TrendPoint(day: d, value: $0) } }
        let spans = days28.map { d -> (bed: Double?, wake: Double?, asleep: Double?) in
            let p = history[d, calendar]
            return (p?.bed, p?.wake, p?.asleep)
        }

        let recScores = reports.compactMap(\.scores.recovery)
        let green = recScores.filter { $0 >= 67 }.count
        let yellow = recScores.filter { $0 >= 34 && $0 < 67 }.count
        let red = recScores.filter { $0 < 34 }.count

        let stamps = ScienceStamp.earned(reports: reports, history: history, today: today, maxHR: maxHR, calendar: calendar)

        return renderer.pdfData { ctx in
            // MARK: Trang 1 — Tổng quan 28 ngày, Bản đồ giờ ngủ & Xu hướng HRV
            ctx.beginPage()
            drawPageChrome(ctx.cgContext, page: 1, range: rangeText, player: playerName, device: deviceLabel)

            var y: CGFloat = 108
            y = drawSectionTitle("1. TỔNG QUAN 28 NGÀY", y: y)

            let kpis: [(String, String, UIColor)] = [
                ("NGỦ TRUNG BÌNH", Stats.mean(sleepPts.map(\.value)).map(Format.hoursMinutes) ?? "Chưa có", sleepColor),
                ("HRV TRUNG BÌNH", Stats.mean(hrvPts.map(\.value)).map { "\(Int($0.rounded())) ms" } ?? "Chưa có", recoveryColor),
                ("NHỊP NGHỈ TB", Stats.mean(rhrPts.map(\.value)).map { "\(Int($0.rounded())) bpm" } ?? "Chưa có", ink),
                ("STRAIN TB", Stats.mean(strainPts.map(\.value)).map { "\(Int($0.rounded()))" } ?? "Chưa có", strainColor),
            ]
            drawKPIRow(ctx.cgContext, items: kpis, y: y)
            y += 72

            let zoneSummary = "Phân bố Hồi phục (14 ngày): \(green) Xanh (≥67) · \(yellow) Vàng (34–66) · \(red) Đỏ (<34) · Sổ tem: \(stamps.count)/\(ScienceStamp.allCases.count) dấu mộc."
            drawBody(zoneSummary, x: 40, y: y, width: 515, color: muted)
            y += 30

            y = drawSectionTitle("2. BẢN ĐỒ GIỜ NGỦ 28 ĐÊM (20:00 → 12:00)", y: y)
            drawSleepHeatmap(ctx.cgContext, spans: spans, rect: CGRect(x: 40, y: y, width: 515, height: 180))
            y += 206

            y = drawSectionTitle("3. XU HƯỚNG HRV 28 NGÀY", y: y)
            drawHRVChart(ctx.cgContext, points: hrvPts, rect: CGRect(x: 40, y: y, width: 515, height: 170))

            // MARK: Trang 2 — Buổi tập, Lệch mức quen & Tác động thói quen
            ctx.beginPage()
            drawPageChrome(ctx.cgContext, page: 2, range: rangeText, player: playerName, device: deviceLabel)

            var y2: CGFloat = 108
            y2 = drawSectionTitle("4. CÁC BUỔI TẬP GẦN ĐÂY", y: y2)
            let workouts = reports.flatMap { r in r.workouts.map { (r, $0) } }.suffix(10).reversed()
            if workouts.isEmpty {
                drawBody("Chưa ghi nhận buổi tập nào trong 14 ngày gần nhất.", x: 40, y: y2, width: 515, color: muted)
                y2 += 26
            } else {
                let rpeDict = (UserDefaults.standard.dictionary(forKey: "workoutRPE.v1") as? [String: Int]) ?? [:]
                for (r, w) in workouts {
                    let dayStr = w.start.formatted(.dateTime.day().month(.defaultDigits).locale(locale))
                    let hrr = r.heartRateRecovery(w)?.one.map { "HRR1: −\(Int($0.rounded()))" } ?? ""
                    let rpe = rpeDict[w.id].map { "RPE \($0)/10" } ?? ""
                    let avg = w.avgHR.map { "TB \(Int($0.rounded()))" } ?? ""
                    let peak = w.maxHR.map { "Đỉnh \(Int($0.rounded()))" } ?? ""
                    let lineText = "\(dayStr)  \(w.kind.label)  ·  \(Format.duration(w.minutes))  ·  \([avg, peak, hrr, rpe].filter { !$0.isEmpty }.joined(separator: " · "))"
                    drawMono(lineText, x: 40, y: y2, width: 515, size: 10, color: ink)
                    y2 += 19
                }
            }

            y2 += 14
            y2 = drawSectionTitle("5. TÍN HIỆU BAN ĐÊM LỆCH KHỎI MỨC QUEN", y: y2)
            for s in bodySignals.signals {
                let (name, unit, digits): (String, String, Int) = switch s.kind {
                case .heart: ("Nhịp tim khi ngủ", "bpm", 0)
                case .temperature: ("Nhiệt độ da", "°C", 1)
                case .breathing: ("Nhịp thở", "lần/phút", 1)
                }
                let val = Format.number(s.value, digits: digits).map { "\($0) \(unit)" } ?? "Chưa có"
                let usual = Format.number(s.usual, digits: digits).map { "mức quen \($0)" } ?? "chưa đủ nền 14 đêm"
                let flag = s.isHigh ? "[CAO HƠN MỨC QUEN]" : "[ỔN ĐỊNH]"
                drawMono("\(name): \(val) (\(usual))  \(flag)", x: 40, y: y2, width: 515, size: 10, color: s.isHigh ? strainColor : ink)
                y2 += 19
            }

            y2 += 14
            y2 = drawSectionTitle("6. TÁC ĐỘNG THÓI QUEN ĐẠT NGƯỠNG THỐNG KÊ (WELCH 3×SE)", y: y2)
            var clearCount = 0
            for h in Habit.allCases {
                for o in Outcome.allCases {
                    let e = journal.effect(of: h, on: o, history: history, today: today, calendar: calendar)
                    if e.isClear, let d = e.difference, clearCount < 8 {
                        let sign = d >= 0 ? "+" : "−"
                        drawMono("\(h.name) → \(o.name): \(sign)\(Int(abs(d).rounded())) \(o.unit) (n=\(e.with.count)/\(e.without.count))", x: 40, y: y2, width: 515, size: 10, color: ink)
                        y2 += 19
                        clearCount += 1
                    }
                }
            }
            if clearCount == 0 {
                drawBody("Chưa có cặp thói quen nào đạt đủ số đêm so sánh và ngưỡng thống kê 3×SE (mỗi bên cần ít nhất \(Effect.minNights) đêm).", x: 40, y: y2, width: 515, color: muted)
                y2 += 32
            }

            // Miễn trừ trách nhiệm y tế ở đáy trang 2
            drawBody(
                "Lưu ý: Báo cáo được tính toán 100% cục bộ trên iPhone từ Apple Health và/hoặc vòng đeo cá nhân. Các chỉ số dùng để theo dõi xu hướng thể lực, không phải chẩn đoán y tế.",
                x: 40, y: 765, width: 515, color: muted, size: 9
            )
        }
    }

    // MARK: - Drawing Helpers

    private static func drawPageChrome(_ cg: CGContext, page: Int, range: String, player: String, device: String) {
        cg.setFillColor(paper.cgColor)
        cg.fill(pageRect)
        cg.setStrokeColor(ink.cgColor)
        cg.setLineWidth(1.2)
        cg.stroke(pageRect.insetBy(dx: 18, dy: 18))
        cg.setLineWidth(0.7)
        cg.stroke(pageRect.insetBy(dx: 22, dy: 22))

        drawMono("HELIO HUB // HỒ SƠ SỨC KHỎE 28 NGÀY", x: 40, y: 38, width: 340, size: 11, color: ink, bold: true)
        drawMono("TRANG \(page)/2 · LOCAL · NO CLOUD", x: 390, y: 38, width: 165, size: 9, color: muted, align: .right)
        drawBody("\(player) · \(device) · \(range)", x: 40, y: 58, width: 515, color: muted, size: 11)

        cg.setStrokeColor(ink.cgColor)
        cg.setLineWidth(1)
        cg.move(to: CGPoint(x: 40, y: 86))
        cg.addLine(to: CGPoint(x: 555, y: 86))
        cg.strokePath()
    }

    private static func drawSectionTitle(_ title: String, y: CGFloat) -> CGFloat {
        drawMono(title, x: 40, y: y, width: 515, size: 10.5, color: ink, bold: true)
        return y + 20
    }

    private static func drawKPIRow(_ cg: CGContext, items: [(String, String, UIColor)], y: CGFloat) {
        let gap: CGFloat = 10
        let w = (515 - gap * CGFloat(items.count - 1)) / CGFloat(items.count)
        for (i, item) in items.enumerated() {
            let x = 40 + CGFloat(i) * (w + gap)
            let box = CGRect(x: x, y: y, width: w, height: 56)
            cg.setStrokeColor(line.cgColor)
            cg.setLineWidth(1)
            cg.stroke(box)
            drawMono(item.0, x: x + 8, y: y + 8, width: w - 16, size: 8, color: muted)
            drawMono(item.1, x: x + 8, y: y + 25, width: w - 16, size: 16, color: item.2, bold: true)
        }
    }

    private static func drawSleepHeatmap(_ cg: CGContext, spans: [(bed: Double?, wake: Double?, asleep: Double?)], rect: CGRect) {
        cg.setStrokeColor(line.cgColor)
        cg.setLineWidth(0.8)
        cg.stroke(rect)
        let start = -240.0, total = 960.0 // 20:00 → 12:00
        let rowH = rect.height / CGFloat(max(spans.count, 1))
        for (i, s) in spans.enumerated() {
            let y = rect.minY + CGFloat(i) * rowH
            guard let bed = s.bed, let wake = s.wake else { continue }
            let x1 = rect.minX + CGFloat(max(0, min(1, (bed - start) / total))) * rect.width
            let x2 = rect.minX + CGFloat(max(0, min(1, (wake - start) / total))) * rect.width
            let alpha = min(1, max(0.35, (s.asleep ?? 360) / 480))
            cg.setFillColor(sleepColor.withAlphaComponent(alpha).cgColor)
            cg.fill(CGRect(x: x1, y: y + 0.5, width: max(2, x2 - x1), height: max(1.5, rowH - 1.2)))
        }
        for (m, label) in [(0.0, "00:00"), (360.0, "06:00")] {
            let x = rect.minX + CGFloat((m - start) / total) * rect.width
            cg.saveGState()
            cg.setStrokeColor(ink.withAlphaComponent(0.35).cgColor)
            cg.setLineDash(phase: 0, lengths: [3, 3])
            cg.move(to: CGPoint(x: x, y: rect.minY))
            cg.addLine(to: CGPoint(x: x, y: rect.maxY))
            cg.strokePath()
            cg.restoreGState()
            drawMono(label, x: x - 18, y: rect.maxY + 4, width: 36, size: 8, color: muted, align: .center)
        }
        drawMono("20:00", x: rect.minX, y: rect.maxY + 4, width: 40, size: 8, color: muted)
        drawMono("12:00", x: rect.maxX - 40, y: rect.maxY + 4, width: 40, size: 8, color: muted, align: .right)
    }

    private static func drawHRVChart(_ cg: CGContext, points: [TrendPoint], rect: CGRect) {
        cg.setStrokeColor(line.cgColor)
        cg.setLineWidth(0.8)
        cg.stroke(rect)
        guard points.count >= 2 else {
            drawBody("Chưa đủ mẫu HRV trong 28 ngày để vẽ biểu đồ.", x: rect.minX + 12, y: rect.midY - 8, width: rect.width - 24, color: muted)
            return
        }
        let vals = points.map(\.value)
        let lo = max(10, (vals.min() ?? 30) - 8)
        let hi = max(lo + 20, (vals.max() ?? 90) + 8)
        if let band = Stats.band(vals) {
            let yTop = rect.maxY - CGFloat((band.upperBound - lo) / (hi - lo)) * rect.height
            let yBot = rect.maxY - CGFloat((band.lowerBound - lo) / (hi - lo)) * rect.height
            cg.setFillColor(recoveryColor.withAlphaComponent(0.14).cgColor)
            cg.fill(CGRect(x: rect.minX, y: yTop, width: rect.width, height: max(2, yBot - yTop)))
        }
        cg.setStrokeColor(recoveryColor.cgColor)
        cg.setLineWidth(1.6)
        for (i, p) in points.enumerated() {
            let x = rect.minX + 12 + CGFloat(i) / CGFloat(max(1, points.count - 1)) * (rect.width - 24)
            let y = rect.maxY - 10 - CGFloat((p.value - lo) / (hi - lo)) * (rect.height - 20)
            if i == 0 { cg.move(to: CGPoint(x: x, y: y)) } else { cg.addLine(to: CGPoint(x: x, y: y)) }
        }
        cg.strokePath()
        for (i, p) in points.enumerated() {
            let x = rect.minX + 12 + CGFloat(i) / CGFloat(max(1, points.count - 1)) * (rect.width - 24)
            let y = rect.maxY - 10 - CGFloat((p.value - lo) / (hi - lo)) * (rect.height - 20)
            cg.setFillColor(recoveryColor.cgColor)
            cg.fill(CGRect(x: x - 2.5, y: y - 2.5, width: 5, height: 5))
        }
        drawMono("\(Int(hi.rounded())) ms", x: rect.minX + 4, y: rect.minY + 4, width: 60, size: 8, color: muted)
        drawMono("\(Int(lo.rounded())) ms", x: rect.minX + 4, y: rect.maxY - 14, width: 60, size: 8, color: muted)
    }

    private static func drawBody(_ text: String, x: CGFloat, y: CGFloat, width: CGFloat, color: UIColor, size: CGFloat = 10.5) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: size),
            .foregroundColor: color,
        ]
        (text as NSString).draw(in: CGRect(x: x, y: y, width: width, height: 60), withAttributes: attrs)
    }

    private static func drawMono(_ text: String, x: CGFloat, y: CGFloat, width: CGFloat, size: CGFloat, color: UIColor, bold: Bool = false, align: NSTextAlignment = .left) {
        let para = NSMutableParagraphStyle()
        para.alignment = align
        let attrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.monospacedDigitSystemFont(ofSize: size, weight: bold ? .bold : .regular),
            .foregroundColor: color,
            .paragraphStyle: para,
        ]
        (text as NSString).draw(in: CGRect(x: x, y: y, width: width, height: 30), withAttributes: attrs)
    }
}
