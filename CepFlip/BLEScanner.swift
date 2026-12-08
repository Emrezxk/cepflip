import Foundation
import CoreBluetooth

final class BLEScanner: NSObject, ObservableObject, CBCentralManagerDelegate {
    struct Device: Identifiable {
        let id: UUID
        var name: String
        var rssi: Int
        var lastSeen: Date
        var connectable: Bool
        var maker: String?

        /// Kaba mesafe tahmini (metre). 1 m'de -59 dBm varsayımı.
        var distance: Double { pow(10, Double(-59 - rssi) / 20.0) }
    }

    @Published private(set) var devices: [UUID: Device] = [:]
    @Published private(set) var state = "Hazırlanıyor…"
    @Published private(set) var scanning = false

    private var central: CBCentralManager!
    private var cleaner: Timer?

    override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: .main)
    }

    var sorted: [Device] { devices.values.sorted { $0.rssi > $1.rssi } }

    func start() {
        guard central.state == .poweredOn else { return }
        central.scanForPeripherals(withServices: nil,
                                   options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
        scanning = true
        cleaner?.invalidate()
        cleaner = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            guard let self else { return }
            let limit = Date().addingTimeInterval(-15)
            self.devices = self.devices.filter { $0.value.lastSeen > limit }
        }
    }

    func stop() {
        central.stopScan()
        scanning = false
        cleaner?.invalidate()
    }

    func clear() { devices.removeAll() }

    func centralManagerDidUpdateState(_ c: CBCentralManager) {
        switch c.state {
        case .poweredOn: state = "Hazır"; start()
        case .poweredOff: state = "Bluetooth kapalı"; scanning = false
        case .unauthorized: state = "Bluetooth izni verilmedi (Ayarlar > CepFlip)"
        case .unsupported: state = "Bu cihaz desteklemiyor"
        default: state = "Bekleniyor…"
        }
    }

    func centralManager(_ c: CBCentralManager, didDiscover p: CBPeripheral,
                        advertisementData ad: [String: Any], rssi RSSI: NSNumber) {
        let rssi = RSSI.intValue
        guard rssi != 127, rssi < 0 else { return }
        let name = (ad[CBAdvertisementDataLocalNameKey] as? String) ?? p.name ?? "İsimsiz cihaz"
        let connectable = (ad[CBAdvertisementDataIsConnectable] as? NSNumber)?.boolValue ?? false
        var maker: String?
        if let d = ad[CBAdvertisementDataManufacturerDataKey] as? Data, d.count >= 2 {
            let cid = UInt16(d[d.startIndex]) | UInt16(d[d.startIndex + 1]) << 8
            maker = Self.companies[cid] ?? String(format: "Üretici 0x%04X", cid)
        }
        // RSSI'yi yumuşat, sayı zıplamasın
        let old = devices[p.identifier]?.rssi ?? rssi
        let smooth = Int((Double(old) * 0.6 + Double(rssi) * 0.4).rounded())
        devices[p.identifier] = Device(id: p.identifier, name: name, rssi: smooth,
                                       lastSeen: Date(), connectable: connectable, maker: maker)
    }

    static let companies: [UInt16: String] = [
        0x004C: "Apple", 0x0006: "Microsoft", 0x0075: "Samsung",
        0x00E0: "Google", 0x0087: "Garmin", 0x038F: "Xiaomi",
    ]
}
