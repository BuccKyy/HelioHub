import Foundation

/// Các chỉ số đo rải rác trong đêm, giữ nguyên từng mẫu để vẽ được đường thật.
enum Vital: String, CaseIterable, Sendable { case hrv, rmssd, spo2, breathing, temperature }

struct VitalPoint: Equatable, Sendable {
    let date: Date
    let value: Double
}

extension HealthSnapshot {
    /// Các đoạn ngủ thuộc giấc chính của đêm rạng sáng `day`: bắt đầu từ 18:00 hôm trước tới 12:00 (không gồm ngủ trưa).
    func mainSleep(of day: Date) -> [SleepSegment] {
        let night = day.addingTimeInterval(-6 * 3600)..<day.addingTimeInterval(12 * 3600)
        return Scoring.mainSleep(sleep.filter { night.contains($0.start) })
    }

    /// Lúc ngủ thật; đêm không có dữ liệu giấc ngủ thì lấy 22:00–08:00.
    func nightWindow(of day: Date) -> ClosedRange<Date> {
        let main = mainSleep(of: day)
        guard let start = main.map(\.start).min(), let end = main.map(\.end).max() else {
            return day.addingTimeInterval(-2 * 3600)...day.addingTimeInterval(8 * 3600)
        }
        return start...end
    }

    /// Trung bình cắt ngoại lai theo MAD (Iglewicz–Hoaglin, ngưỡng 3,5 × σ) khi có từ 4 mẫu trở lên.
    /// Dưới 4 mẫu thì giữ trung bình cộng để không làm lệch tập nhỏ.
    static func robustMean(_ values: [Double], floor: Double) -> Double? {
        guard !values.isEmpty else { return nil }
        guard values.count >= 4, let usual = Stats.usual(values, floor: floor) else {
            return values.reduce(0, +) / Double(values.count)
        }
        let clean = values.filter { abs($0 - usual.center) <= 3.5 * usual.spread }
        let used = clean.isEmpty ? values : clean
        return used.reduce(0, +) / Double(used.count)
    }

    /// Trung bình trong lúc ngủ, tính cho ngày thức dậy. Gộp theo ngày lịch thì mẫu trước nửa đêm rơi vào hôm trước,
    /// còn mẫu ban ngày làm điểm Recovery trôi dần từ sáng tới tối.
    func withNightlyMeans() -> HealthSnapshot {
        guard !vitals.isEmpty else { return self }
        var out = self
        var temperatures: [Double?] = []
        // Vòng và nguồn khác đo ở hai chỗ trên người, nên mức nền chỉ dùng một trong hai.
        let fromStrap = dailies.contains { $0.skinTempC != nil }
        for i in out.dailies.indices {
            let window = nightWindow(of: out.dailies[i].day)
            func mean(_ vital: Vital, floor: Double) -> Double? {
                let values = (vitals[vital] ?? []).filter { window.contains($0.date) }.map(\.value)
                return Self.robustMean(values, floor: floor)
            }
            if hrvIsRMSSD {
                out.dailies[i].hrvAvgMs = out.dailies[i].rmssdMs
                out.dailies[i].sources["hrv"] = out.dailies[i].sources["rmssd"]
            } else if vitals[.hrv] != nil { out.dailies[i].hrvAvgMs = mean(.hrv, floor: 3.0) }
            if vitals[.spo2] != nil { out.dailies[i].spo2Avg = mean(.spo2, floor: 1.0) }
            if vitals[.breathing] != nil { out.dailies[i].respiratoryRate = mean(.breathing, floor: 0.5) }
            if fromStrap || vitals[.temperature] != nil {
                // Nguồn ghi nhiệt độ tuyệt đối; độ lệch so với trung vị tối đa 28 đêm gần nhất để tránh trôi theo mùa.
                let now = fromStrap ? out.dailies[i].skinTempC : mean(.temperature, floor: 0.15)
                out.dailies[i].skinTempDelta = now.flatMap { t in Scoring.baseline(Array(temperatures.suffix(28))).map { t - $0 } }
                temperatures.append(now)
            }
        }
        return out
    }
}
