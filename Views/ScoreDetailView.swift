import SwiftUI

/// Bảng tính của Recovery, Strain hoặc Energy với đúng số của ngày đang xem.
struct ScoreDetailView: View {
    let beast: Beast
    @Environment(DashboardViewModel.self) private var model
    @Environment(StrapSync.self) private var strap
    @State private var pickedDay: Date?
    @State private var isMeasuring = false

    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            if let report = model.report {
                let score = beast.score(in: report)
                Statement(head: score.map { String(localized: "\(beast.stat) \(Int($0.rounded())) trên 100.") } ?? String(localized: "Chưa có \(beast.stat)."), rest: meaning)
                switch beast {
                case .phoenix:
                    recovery(report)
                    if let score = report.daily.readiness { readiness(score) }
                    pulse
                case .dragon: strain(report)
                default: energy(report)
                }
                Block(title: String(localized: "Cơ sở và giới hạn")) { ForEach(basis, id: \.self) { EmptyHint(text: $0) } }
            }
        }
        .detailPage(beast.stat, picked: $pickedDay)
        .fullScreenCover(isPresented: $isMeasuring) { PulseCheckView(isSample: model.source == .mock) }
    }

    private func readiness(_ r: StrapReadiness) -> some View {
        Block(title: String(localized: "Điểm do vòng tự tính"), note: String(localized: "Readiness của vòng, chỉ để so. App không dùng số này trong Hồi phục.")) {
            table([
                Row(name: "HRV", detail: String(localized: "Trong đêm"), result: f(r.hrv, 0)),
                Row(name: String(localized: "Nhịp nghỉ"), detail: String(localized: "Trong đêm"), result: f(r.restingHR, 0)),
                Row(name: String(localized: "Nhiệt độ da"), detail: String(localized: "So với mức thường"), result: f(r.temperature, 0)),
                Row(name: String(localized: "Nhịp thở"), detail: String(localized: "Ít gián đoạn thì điểm cao"), result: f(r.breathing, 0)),
            ], total: "Readiness", value: f(r.score, 0))
            EmptyHint(text: String(localized: "Vòng không tính giấc ngủ, nên sau một đêm ngủ ít điểm này vẫn có thể cao hơn Hồi phục."))
        }
    }

    private var pulse: some View {
        Block(title: String(localized: "Đo HRV ngay bây giờ"), note: String(localized: "Xem sóng mạch trực tiếp trong 60 giây rồi tính RMSSD. Tính năng thử nghiệm.")) {
            if strap.hasKey || model.source == .mock {
                Button { isMeasuring = true } label: { Text("Đo 60 giây").frame(maxWidth: .infinity).boxed(true) }.buttonStyle(.plain)
            } else {
                EmptyHint(text: String(localized: "Cần khóa của vòng. Thêm khóa trong Cài đặt, mục Đọc thẳng từ vòng."))
            }
        }
    }

    private var meaning: String {
        switch beast {
        case .phoenix: String(localized: "Cơ thể đã hồi lại tới đâu so với mức thường của chính bạn. 70 là đúng bằng mức thường.")
        case .dragon: String(localized: "Tim đã làm việc nặng tới đâu từ 0 giờ. Càng lên cao càng khó tăng thêm.")
        default: String(localized: "Ước tính sức còn lại trong ngày.")
        }
    }

    private var basis: [String] {
        switch beast {
        case .phoenix: [
            String(localized: "So HRV và nhịp nghỉ với mức nền của từng người là cách dùng phổ biến trong theo dõi tập luyện (Plews 2013, Sports Medicine). Khi HRV thấp và nhịp nghỉ cao hơn thường lệ, cơ thể thường đang mệt hoặc chưa hồi."),
            String(localized: "Trọng số 50, 30, 20 và độ dốc của điểm là lựa chọn của app, chưa được kiểm chứng lâm sàng. Mỗi app lấy mẫu một kiểu nên đừng so số giữa hai app."),
            String(localized: "HRV có hai cách tính. RMSSD ổn định hơn SDNN ở các lần đo ngắn (Munoz 2015, 3.387 người). Khi vòng đã có RMSSD của đêm này và ít nhất \(DayReport.minRMSSDNights) đêm trước đó thì app dùng RMSSD, còn lại dùng SDNN từ Apple Health hoặc vòng."),
        ]
        case .dragon: [
            String(localized: "Tải tính theo cách của Edwards (1993): số phút trong mỗi vùng nhịp tim nhân với hệ số 1 đến 5. Điểm = 100 × (1 − e^(−tải ÷ 250)); số 250 là lựa chọn của app."),
            String(localized: "Vùng dựa trên nhịp tối đa \(model.maxHR) bpm trong Cài đặt. Công thức 220 − tuổi có thể lệch hơn 10 nhịp ở từng người; mặc định của app theo Tanaka (2001), 208 − 0,7 × tuổi, cũng chỉ là ước tính. Nếu bạn từng đo được nhịp cao hơn khi gắng hết sức thì hãy dùng số đó."),
            String(localized: "Nhịp tim không phản ánh hết bài tập sức mạnh, nên buổi calisthenics có thể nặng hơn con số ở đây."),
        ]
        default: [String(localized: "Năng lượng là mô hình riêng của app, không phải phép đo sinh học. Hãy dùng để so các ngày của bạn với nhau.")]
        }
    }

    // MARK: Bảng

    private struct Row: Identifiable {
        let name: String
        let detail: String
        let result: String
        var id: String { name }
    }

    private func table(_ rows: [Row], total: String, value: String) -> some View {
        VStack(spacing: 0) {
            ForEach(rows) { row in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(row.name).font(.subheadline.weight(.semibold))
                        Text(row.detail).font(.footnote).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 4)
                    Text(row.result).font(.system(.subheadline, weight: .semibold).monospacedDigit())
                }
                .padding(.vertical, 10)
                .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 1) }
                .accessibilityElement(children: .combine)
            }
            HStack {
                Text(total).font(.subheadline.bold())
                Spacer()
                Text(value).font(.heading(.title3, weight: .bold).monospacedDigit())
            }
            .padding(.vertical, 12)
            .accessibilityElement(children: .combine)
        }
        .monospacedDigit()
    }

    private func f(_ value: Double?, _ digits: Int = 1) -> String { Format.number(value, digits: digits) ?? String(localized: "Chưa có") }

    private func recovery(_ report: DayReport) -> some View {
        let parts = report.recoveryParts, weight = parts.reduce(0) { $0 + $1.weight }
        return Block(
            title: String(localized: "Cách tính"), note: parts.isEmpty ? nil : String(localized: "Mỗi dòng: điểm thành phần nhân trọng số. Thiếu thành phần nào thì chia lại trọng số cho phần còn lại."),
            lab: .hrv
        ) {
            if parts.isEmpty {
                EmptyHint(text: String(localized: "Cần ít nhất 3 ngày có HRV hoặc nhịp nghỉ trước ngày này để có mức nền. Đêm nay HRV là \(f(report.hrv.value, 0)), nhịp nghỉ \(f(report.daily.restingHR, 0))."))
            } else {
                table(parts.map { p in
                    let share = p.weight / weight
                    let source = switch p.name {
                    case "HRV": String(localized: "\(report.hrv.isRMSSD ? "RMSSD" : "SDNN") \(f(report.hrv.value)) ms, nền \(f(report.hrv.base)) ms [\(report.sourceBadge(report.hrv.isRMSSD ? "rmssd" : "hrv"))]")
                    case String(localized: "Nhịp nghỉ"): String(localized: "\(f(report.daily.restingHR)) bpm, nền \(f(report.rhrBaseline)) bpm [\(report.sourceBadge("restingHR"))]")
                    default: String(localized: "Điểm giấc ngủ của đêm [\(report.sourceBadge("sleep"))]")
                    }
                    return Row(name: p.name, detail: "\(source). \(f(p.value)) × \(Int((share * 100).rounded()))%", result: f(p.value * share))
                }, total: beast.stat, value: f(report.scores.recovery))
                if let error = report.recoveryError {
                    EmptyHint(text: String(localized: "Sai số khoảng ± \(f(error.points, 0)) điểm, chỉ tính riêng độ dao động của \(error.samples) mẫu HRV trong đêm. Hai ngày chênh nhau ít hơn mức này thì coi như bằng nhau."))
                } else {
                    EmptyHint(text: String(localized: "Đêm này có dưới 3 mẫu HRV nên chưa ước tính được sai số."))
                }
                if let week = model.hrvWeek(report.day) { EmptyHint(text: weekText(week)) }
            }
        }
    }

    private func weekText(_ week: (mean: Double, usual: ClosedRange<Double>)) -> String {
        let place = week.usual.contains(week.mean) ? String(localized: "trong") : week.mean < week.usual.lowerBound ? String(localized: "thấp hơn") : String(localized: "cao hơn")
        return String(localized: "RMSSD trung bình 7 đêm là \(f(week.mean, 0)) ms, \(place) khoảng quen \(f(week.usual.lowerBound, 0)) đến \(f(week.usual.upperBound, 0)) ms của bạn. Xu hướng này đáng tin hơn một đêm lẻ.")
    }

    private func strain(_ report: DayReport) -> some View {
        let minutes = report.heart?.zoneMinutes ?? []
        let load = report.strainLoad
        return Block(title: String(localized: "Cách tính"), note: String(localized: "Số phút trong từng vùng nhân hệ số, cộng lại thành tải."), lab: .heart) {
            if report.scores.strain == nil {
                EmptyHint(text: String(localized: "Chưa có nhịp tim hoặc calo cho ngày này."))
            } else {
                table(
                    minutes.indices.map { i in
                        let zone = Scoring.zones[i]
                        return Row(
                            name: String(localized: "Vùng \(5 - i)"), detail: String(localized: "Từ \(Int((zone.pct * Double(model.maxHR)).rounded(.up))) bpm. \(f(minutes[i])) phút × \(Int(zone.weight))"),
                            result: f(minutes[i] * zone.weight))
                    } + [Row(name: String(localized: "Bù từ calo"), detail: String(localized: "Chỉ khi nhịp tim thiếu nhiều"), result: f(load.calories))],
                    total: String(localized: "Tải \(f(load.zones + load.calories)) → Vận động"), value: f(report.scores.strain))
                if let coverage = report.heartCoverage {
                    EmptyHint(text: String(localized: "Nhịp tim phủ \(Int((coverage * 100).rounded()))% thời gian đã qua [\(report.sourceBadge("heart"))]. Phần thiếu không được đoán, nên phủ càng thấp thì Vận động càng dễ thấp hơn thật."))
                }
            }
        }
    }

    private func energy(_ report: DayReport) -> some View {
        let drain = report.energyDrain
        return Block(title: String(localized: "Cách tính"), note: String(localized: "Mức lúc dậy trừ dần theo thời gian, nhịp tim và buổi tập. Giữ trong khoảng 5–100."), lab: .energy) {
            if report.scores.energyCurrent == nil {
                EmptyHint(text: String(localized: "Chưa có nhịp tim hoặc Hồi phục cho ngày này."))
            } else {
                table([
                    Row(name: String(localized: "Lúc thức dậy"), detail: report.scores.recovery == nil ? String(localized: "Chưa có Hồi phục nên tạm lấy \(Int(Scoring.energyFallback))") : String(localized: "Bằng Hồi phục"), result: f(report.energyStart)),
                    Row(name: String(localized: "Thời gian thức"), detail: String(localized: "1 điểm mỗi giờ"), result: "−" + f(drain.time)),
                    Row(name: String(localized: "Nhịp tim cao hơn lúc nghỉ"), detail: String(localized: "0,07 điểm cho mỗi nhịp, mỗi giờ"), result: "−" + f(drain.heart)),
                    Row(name: String(localized: "Buổi tập"), detail: String(localized: "0,05 điểm mỗi phút"), result: "−" + f(drain.workout)),
                ], total: beast.stat, value: f(report.scores.energyCurrent))
            }
        }
    }
}
