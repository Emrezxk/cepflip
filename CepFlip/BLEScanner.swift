import Foundation
import CoreBluetooth

/// Uygulama boyunca tek bir Bluetooth tarayıcı: cihazlar, kayıt, takip cihazları, bağlantı.
final class BLEScanner: NSObject, ObservableObject, CBCentralManagerDelegate {
    struct Device: Identifiable {
        let id: UUID
        var name: String?
        var rssi: Int
        var history: [Int] = []
        let firstSeen: Date
        var lastSeen: Date
        var connectable: Bool
        var mfg: Data?
        var services: [CBUUID]
        var serviceData: [CBUUID: Data]
        var txPower: Int?
        var info: BLEInfo

        /// Kaba mesafe tahmini (metre), 1 m'de -59 dBm varsayımı
        var distance: Double { pow(10, Double(-59 - rssi) / 20.0) }
        var shortID: String { String(id.uuidString.prefix(4)) }
        var company: UInt16? {
            guard let m = mfg, m.count >= 2 else { return nil }
            let b = [UInt8](m.prefix(2))
            return UInt16(b[0]) | UInt16(b[1]) << 8
        }
    }

    struct LogLine: Identifiable {
        let id = UUID()
        let time: Date
        let short: String
        let rssi: Int
        let title: String
        let raw: String
    }

    struct TrackerRecord: Identifiable {
        let id: UUID
        var title: String
        let first: Date
        var last: Date
        var rssi: Int

        var minutes: Int { Int(last.timeIntervalSince(first) / 60) }
        /// 10 dakikadan uzun süredir seninle ve hâlâ yakında
        var suspicious: Bool { last.timeIntervalSince(first) > 600 && Date().timeIntervalSince(last) < 180 }
    }

    static let shared = BLEScanner()

    @Published private(set) var devices: [UUID: Device] = [:]
    @Published private(set) var state = "Hazırlanıyor…"
    @Published private(set) var scanning = false
    @Published private(set) var log: [LogLine] = []
    @Published var logPaused = false
    @Published private(set) var trackers: [UUID: TrackerRecord] = [:]
    @Published private(set) var lastNewDevice = Date.distantPast

    // Sık gelen olaylar önce buraya yazılır, ekrana saniyede 2 kez aktarılır
    private var live: [UUID: Device] = [:]
    private var liveLog: [LogLine] = []
    private var liveTrackers: [UUID: TrackerRecord] = [:]
    private var lastLogged: [UUID: Date] = [:]
    private var peripherals: [UUID: CBPeripheral] = [:]
    private var central: CBCentralManager!
    private var timer: Timer?
    private var tick = 0
    private var wantScan = true
    private weak var session: GattSession?

    private override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: .main)
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in self?.flush() }
    }

    // MARK: - Hesaplananlar

    var sorted: [Device] { devices.values.sorted { $0.rssi > $1.rssi } }
    var headphoneCount: Int { devices.values.filter { $0.info.kind == .headphones }.count }
    var activeTrackerCount: Int { trackers.values.filter { Date().timeIntervalSince($0.last) < 120 }.count }
    var suspiciousCount: Int { trackers.values.filter(\.suspicious).count }

    // MARK: - Kontrol

    func start() {
        wantScan = true
        guard central.state == .poweredOn else { return }
        central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
        scanning = true
    }

    func stop() {
        wantScan = false
        central.stopScan()
        scanning = false
    }

    func clearLog() { liveLog.removeAll(); log.removeAll() }

    func exportLog() -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return "zaman;kimlik;rssi;cihaz;ham\n" + log.map {
            "\(f.string(from: $0.time));\($0.short);\($0.rssi);\($0.title);\($0.raw)"
        }.joined(separator: "\n")
    }

    static func raw(_ d: Device) -> String {
        var parts: [String] = []
        if let m = d.mfg { parts.append("MFG " + m.hexSpaced) }
        if !d.services.isEmpty { parts.append("SVC " + d.services.map(\.uuidString).joined(separator: ",")) }
        for (k, v) in d.serviceData { parts.append("SD \(k.uuidString)=" + v.hexSpaced) }
        if let t = d.txPower { parts.append("TX \(t)") }
        return parts.isEmpty ? "(veri yok)" : parts.joined(separator: " | ")
    }

    // MARK: - Bağlantı (GATT gezgini için)

    func peripheral(_ id: UUID) -> CBPeripheral? { peripherals[id] }

    func connect(_ p: CBPeripheral, session s: GattSession) {
        session = s
        central.connect(p)
    }

    func disconnect(_ p: CBPeripheral) { central.cancelPeripheralConnection(p) }

    // MARK: - Ekrana aktarım

    private func flush() {
        tick += 1
        let now = Date()
        live = live.filter { now.timeIntervalSince($0.value.lastSeen) < 20 }
        if tick % 2 == 0 {   // saniyede bir sinyal geçmişine nokta ekle
            for id in Array(live.keys) {
                guard var d = live[id] else { continue }
                d.history.append(d.rssi)
                if d.history.count > 90 { d.history.removeFirst() }
                live[id] = d
            }
        }
        liveTrackers = liveTrackers.filter { now.timeIntervalSince($0.value.last) < 7200 }
        if liveLog.count > 1500 { liveLog.removeFirst(liveLog.count - 1500) }
        devices = live
        trackers = liveTrackers
        if log.count != liveLog.count || log.last?.id != liveLog.last?.id { log = liveLog }
    }

    // MARK: - CBCentralManagerDelegate

    func centralManagerDidUpdateState(_ c: CBCentralManager) {
        switch c.state {
        case .poweredOn: state = "Hazır"; if wantScan { start() }
        case .poweredOff: state = "Bluetooth kapalı"; scanning = false
        case .unauthorized: state = "Bluetooth izni yok (Ayarlar > CepFlip)"; scanning = false
        case .unsupported: state = "Desteklenmiyor"
        default: state = "Bekleniyor…"
        }
    }

    func centralManager(_ c: CBCentralManager, didDiscover p: CBPeripheral,
                        advertisementData ad: [String: Any], rssi RSSI: NSNumber) {
        let r = RSSI.intValue
        guard r < 0 else { return }
        peripherals[p.identifier] = p

        let name = (ad[CBAdvertisementDataLocalNameKey] as? String) ?? p.name
        let mfg = ad[CBAdvertisementDataManufacturerDataKey] as? Data
        let svcs = ((ad[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID]) ?? [])
            + ((ad[CBAdvertisementDataOverflowServiceUUIDsKey] as? [CBUUID]) ?? [])
        let sdata = (ad[CBAdvertisementDataServiceDataKey] as? [CBUUID: Data]) ?? [:]
        let tx = (ad[CBAdvertisementDataTxPowerLevelKey] as? NSNumber)?.intValue
        let conn = (ad[CBAdvertisementDataIsConnectable] as? NSNumber)?.boolValue ?? false
        let now = Date()

        var d: Device
        if var old = live[p.identifier] {
            old.rssi = Int((Double(old.rssi) * 0.6 + Double(r) * 0.4).rounded())
            old.lastSeen = now
            old.connectable = conn
            if let name { old.name = name }
            if let mfg { old.mfg = mfg }
            if !svcs.isEmpty { old.services = svcs }
            if !sdata.isEmpty { old.serviceData = sdata }
            if let tx { old.txPower = tx }
            d = old
        } else {
            d = Device(id: p.identifier, name: name, rssi: r, firstSeen: now, lastSeen: now,
                       connectable: conn, mfg: mfg, services: svcs, serviceData: sdata, txPower: tx,
                       info: .unknown)
            lastNewDevice = now
        }
        d.info = BLEDecoder.decode(name: d.name, mfg: d.mfg, services: d.services, serviceData: d.serviceData)
        live[p.identifier] = d

        if d.info.isTracker {
            if var t = liveTrackers[p.identifier] {
                t.last = now; t.rssi = d.rssi; t.title = d.info.title
                liveTrackers[p.identifier] = t
            } else {
                liveTrackers[p.identifier] = TrackerRecord(id: p.identifier, title: d.info.title,
                                                           first: now, last: now, rssi: d.rssi)
            }
        }

        if !logPaused, now.timeIntervalSince(lastLogged[p.identifier] ?? .distantPast) > 1 {
            lastLogged[p.identifier] = now
            liveLog.append(LogLine(time: now, short: d.shortID, rssi: r, title: d.info.title, raw: Self.raw(d)))
        }
    }

    func centralManager(_ c: CBCentralManager, didConnect p: CBPeripheral) {
        if session?.target?.identifier == p.identifier { session?.connected() }
    }

    func centralManager(_ c: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?) {
        if session?.target?.identifier == p.identifier { session?.failed(error) }
    }

    func centralManager(_ c: CBCentralManager, didDisconnectPeripheral p: CBPeripheral, error: Error?) {
        if session?.target?.identifier == p.identifier { session?.disconnected() }
    }
}
