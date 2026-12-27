import Foundation

/// Buổi trong ngày, để cảnh trên widget đổi theo giờ thật.
enum Daylight: Hashable, CaseIterable {
    case dawn, morning, noon, afternoon, dusk, night

    init(_ date: Date, calendar: Calendar = .current) {
        switch calendar.component(.hour, from: date) {
        case 5..<7: self = .dawn
        case 7..<11: self = .morning
        case 11..<14: self = .noon
        case 14..<17: self = .afternoon
        case 17..<19: self = .dusk
        default: self = .night
        }
    }

    /// Mặt trời hoặc mặt trăng đã đi được bao nhiêu đường, 0 là mới mọc, 1 là sắp lặn.
    static func progress(_ date: Date, calendar: Calendar = .current) -> Double {
        let hour = Double(calendar.component(.hour, from: date)) + Double(calendar.component(.minute, from: date)) / 60
        return hour >= 5 && hour < 19 ? (hour - 5) / 14 : (hour < 5 ? hour + 5 : hour - 19) / 10
    }
}
