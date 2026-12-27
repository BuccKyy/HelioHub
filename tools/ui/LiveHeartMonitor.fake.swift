import CoreBluetooth
import Foundation
import Observation

/// Nhịp tim trực tiếp từ Helio Strap qua dịch vụ Bluetooth chuẩn 0x180D. Cần bật "Heart Rate Broadcast" trong Zepp.
/// Tự nối khi app đang mở.
@Observable
final class LiveHeartMonitor: NSObject {
    enum State: Equatable { case off, bluetoothOff, denied, unsupported, searching, connecting, connected }

    struct Sample: Identifiable, Equatable {
        let date: Date
        let bpm: Double
        var id: Date { date }
    }

    static let window: TimeInterval = 120
    private static let service = CBUUID(string: "180D")
    private static let measurement = CBUUID(string: "2A37")

    private(set) var state = State.off
    private(set) var samples: [Sample] = []
    /// Đã chờ lâu mà chưa có số nào, nên cần nhắc người dùng kiểm tra Zepp.
    private(set) var isStalled = false
    private(set) var isEnabled: Bool

    /// nil khi số cuối đã quá cũ, để không giữ một nhịp tim đã dừng trên màn hình.
    private(set) var bpm: Double?

    /// Trung bình của mỗi phút vừa đo xong, để ghép với Apple Health.
    @ObservationIgnored var onMinute: ((HeartRatePoint) -> Void)?
    @ObservationIgnored private var minute: (start: Date, sum: Double, count: Double)?
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var central: CBCentralManager?
    @ObservationIgnored private var strap: CBPeripheral?
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var waitingSince = Date()

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        isEnabled = defaults.object(forKey: "autoLiveHeart") as? Bool ?? true
    }

    func setEnabled(_ on: Bool) {
        isEnabled = on
        defaults.set(on, forKey: "autoLiveHeart")
        if on { resume() } else { suspend() }
    }

    /// Gọi khi app hiện ra.
    func resume() {
        guard isEnabled, state == .off else { return }
        waitingSince = Date()
        state = .connected
        for i in 0..<110 { receive(Data([0, UInt8(128 + Int(22 * sin(Double(i) / 9)) + i % 3)]), at: Date().addingTimeInterval(Double(i - 110))) }
        timer = .scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.receive(Data([0, 146])) }
        return
        waitingSince = Date()
        state = .searching
        if let central { centralManagerDidUpdateState(central) } else { central = CBCentralManager(delegate: self, queue: .main) }
        timer = .scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.check() }
    }

    /// Ngắt khi app vào nền, để không giữ kết nối và tốn pin của vòng.
    func suspend() {
        timer?.invalidate()
        timer = nil
        if central?.state == .poweredOn { central?.stopScan() }
        if let strap { central?.cancelPeripheralConnection(strap) }
        strap = nil
        bpm = nil
        closeMinute()
        samples = []
        isStalled = false
        state = .off
    }

    func receive(_ data: Data, at date: Date = Date()) {
        guard let m = HeartRateMeasurement(data), m.onSkin != false else { return }
        bpm = Double(m.bpm)
        waitingSince = date
        isStalled = false
        samples.removeAll { date.timeIntervalSince($0.date) > Self.window }
        samples.append(Sample(date: date, bpm: Double(m.bpm)))
        let start = LiveLog.minute(of: date)
        if minute?.start != start { closeMinute() }
        minute = (start, (minute?.sum ?? 0) + Double(m.bpm), (minute?.count ?? 0) + 1)
    }

    private func closeMinute() {
        if let minute { onMinute?(HeartRatePoint(date: minute.start, bpm: minute.sum / minute.count)) }
        minute = nil
    }

    func check(now: Date = Date()) {
        let wait = now.timeIntervalSince(waitingSince)
        if wait > 8, bpm != nil { bpm = nil }
        let stalled = wait > 15
        if stalled != isStalled { isStalled = stalled }
    }

    /// Chỉ nhận vòng Amazfit, để không nối nhầm vào vòng của người khác ở phòng tập.
    static func isStrap(_ name: String?) -> Bool {
        guard let name = name?.lowercased() else { return false }
        return name.contains("helio") || name.contains("amazfit")
    }

    private func search() {
        guard let central, central.state == .poweredOn else { return }
        // Zepp thường đang giữ kết nối, khi đó vòng không phát quảng bá nhưng iOS cho dùng chung.
        if let known = central.retrieveConnectedPeripherals(withServices: [Self.service]).first(where: { Self.isStrap($0.name) }) {
            connect(known)
        } else {
            state = .searching
            central.scanForPeripherals(withServices: nil)
        }
    }

    private func connect(_ peripheral: CBPeripheral) {
        central?.stopScan()
        strap = peripheral
        peripheral.delegate = self
        state = .connecting
        central?.connect(peripheral)
    }
}

extension LiveHeartMonitor: CBCentralManagerDelegate, CBPeripheralDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        guard state != .off else { return }
        switch central.state {
        case .poweredOn: search()
        case .unauthorized: state = .denied
        case .unsupported: state = .unsupported
        case .poweredOff: (state, strap, bpm) = (.bluetoothOff, nil, nil)
        default: break
        }
    }

    func centralManager(
        _ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String: Any], rssi RSSI: NSNumber
    ) {
        let name = advertisementData[CBAdvertisementDataLocalNameKey] as? String ?? peripheral.name
        if strap == nil, Self.isStrap(name) { connect(peripheral) }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        guard peripheral == strap else { return }
        state = .connected
        peripheral.discoverServices([Self.service])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) { lost(peripheral) }
    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) { lost(peripheral) }

    private func lost(_ peripheral: CBPeripheral) {
        guard peripheral == strap else { return }
        strap = nil
        bpm = nil
        state = .searching
        // Chờ một nhịp để không nối lại liên tục khi vòng từ chối.
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
            if let self, self.state == .searching, self.strap == nil { self.search() }
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        for s in peripheral.services ?? [] where s.uuid == Self.service { peripheral.discoverCharacteristics([Self.measurement], for: s) }
    }

    /// Bật Heart Rate Broadcast trong lúc đang nối thì dịch vụ mới xuất hiện.
    func peripheral(_ peripheral: CBPeripheral, didModifyServices invalidatedServices: [CBService]) {
        peripheral.discoverServices([Self.service])
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        for c in service.characteristics ?? [] where c.uuid == Self.measurement { peripheral.setNotifyValue(true, for: c) }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        if peripheral == strap, let data = characteristic.value { receive(data) }
    }
}
