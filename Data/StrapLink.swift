import CoreBluetooth
import Foundation

/// Đường Bluetooth tới vòng cho `StrapSession`. Mỗi lần đồng bộ dùng một `StrapLink` mới.
@MainActor
final class StrapLink: NSObject, StrapTransport {
    private static let services = [CBUUID(string: "FEE0"), CBUUID(string: "180D")]
    private static func uuid(_ port: StrapPort) -> CBUUID { CBUUID(string: "0000\(port.rawValue)-0000-3512-2118-0009AF100700") }

    var onReceive: (Bytes, StrapPort) -> Void = { _, _ in }
    var onLost: () -> Void = {}

    private var central: CBCentralManager?
    private var strap: CBPeripheral?
    private var ports: [StrapPort: CBCharacteristic] = [:]
    private var pendingServices = 0
    /// Việc đang chờ: mở kết nối hoặc bật thông báo của một đường. Mỗi lúc chỉ có một.
    private var pending: CheckedContinuation<Void, any Error>?
    private var isOpen = false

    func open() async throws {
        try await wait(seconds: 25, onTimeout: .notFound) {
            self.central = CBCentralManager(delegate: self, queue: .main)
        }
        isOpen = true
    }

    func close() {
        if central?.state == .poweredOn {
            central?.stopScan()
            if let strap { central?.cancelPeripheralConnection(strap) }
        }
        strap = nil
        central = nil
        finish(CancellationError())
    }

    func subscribe(_ port: StrapPort) async throws {
        guard let strap, let characteristic = ports[port] else { throw StrapError.broken(String(localized: "thiếu đường \(port.rawValue)")) }
        try await wait(seconds: 10, onTimeout: .noReply(String(localized: "bật thông báo \(port.rawValue)"))) {
            strap.setNotifyValue(true, for: characteristic)
        }
    }

    func write(_ data: Bytes, to port: StrapPort) {
        guard let strap, let characteristic = ports[port] else { return }
        strap.writeValue(
            Data(data), for: characteristic,
            type: port != .sensorControl && characteristic.properties.contains(.writeWithoutResponse) ? .withoutResponse : .withResponse)
    }

    private func wait(seconds: Double, onTimeout: StrapError, start: @escaping () -> Void) async throws {
        let alarm = Task {
            try await Task.sleep(for: .seconds(seconds))
            // Đã thấy vòng mà không nối xong thì khác với không tìm thấy.
            finish(onTimeout == .notFound && strap != nil ? StrapError.noReply(String(localized: "kết nối")) : onTimeout)
        }
        defer { alarm.cancel() }
        try await withCheckedThrowingContinuation {
            pending = $0
            start()
        }
    }

    /// nil là xong việc.
    private func finish(_ error: (any Error)?) {
        if let error { pending?.resume(throwing: error) } else { pending?.resume() }
        pending = nil
    }

    private func connect(_ peripheral: CBPeripheral) {
        central?.stopScan()
        strap = peripheral
        peripheral.delegate = self
        central?.connect(peripheral)
    }
}

extension StrapLink: @preconcurrency CBCentralManagerDelegate, @preconcurrency CBPeripheralDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            // Zepp thường đang giữ kết nối, khi đó vòng không phát quảng bá.
            if let known = central.retrieveConnectedPeripherals(withServices: Self.services).first(where: { LiveHeartMonitor.isStrap($0.name) }) {
                connect(known)
            } else {
                central.scanForPeripherals(withServices: nil)
            }
        case .poweredOff: lost(.bluetoothOff)
        case .unauthorized: lost(.denied)
        case .unsupported: lost(.unsupported)
        default: break
        }
    }

    func centralManager(
        _ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String: Any], rssi RSSI: NSNumber
    ) {
        let name = advertisementData[CBAdvertisementDataLocalNameKey] as? String ?? peripheral.name
        if strap == nil, LiveHeartMonitor.isStrap(name) { connect(peripheral) }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) { peripheral.discoverServices(nil) }
    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) { lost(.disconnected) }
    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) { lost(.disconnected) }

    private func lost(_ error: StrapError) {
        finish(error)
        if isOpen { onLost() }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        let found = peripheral.services ?? []
        guard !found.isEmpty else { return lost(.broken(String(localized: "vòng không có dịch vụ nào"))) }
        pendingServices = found.count
        for s in found { peripheral.discoverCharacteristics(StrapPort.allCases.map(Self.uuid), for: s) }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        for c in service.characteristics ?? [] {
            if let port = StrapPort.allCases.first(where: { Self.uuid($0) == c.uuid }) { ports[port] = c }
        }
        pendingServices -= 1
        guard pendingServices == 0 else { return }
        let found = StrapPort.required.intersection(ports.keys).count
        if found == StrapPort.required.count {
            finish(nil)
        } else {
            finish(StrapError.broken(String(localized: "chỉ thấy \(found)/3 đường dữ liệu")))
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        if let error {
            finish(StrapError.broken(String(localized: "không bật được thông báo, mã \((error as NSError).code)")))
        } else {
            finish(nil)
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard error == nil, let data = characteristic.value,
            let port = ports.first(where: { $0.value.uuid == characteristic.uuid })?.key
        else { return }
        onReceive(Bytes(data), port)
    }
}
