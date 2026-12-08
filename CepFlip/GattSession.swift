import Foundation
import CoreBluetooth

/// Bir cihaza bağlanıp içindeki servis ve karakteristikleri gezer.
final class GattSession: NSObject, ObservableObject, CBPeripheralDelegate {
    @Published private(set) var status = "Bağlanıyor…"
    @Published private(set) var services: [CBService] = []
    @Published private(set) var values: [ObjectIdentifier: Data] = [:]
    @Published private(set) var notifying: Set<ObjectIdentifier> = []

    let peripheral: CBPeripheral?
    private var isConnected = false

    init(id: UUID) {
        peripheral = BLEScanner.shared.peripheral(id)
        super.init()
        guard let p = peripheral else { status = "Cihaz artık görünmüyor"; return }
        p.delegate = self
        BLEScanner.shared.connect(p, session: self)
        DispatchQueue.main.asyncAfter(deadline: .now() + 12) { [weak self] in
            guard let self, !self.isConnected else { return }
            self.status = "Bağlanamadı. Cihaz bağlantı kabul etmiyor olabilir."
            self.close()
        }
    }

    func close() {
        if let p = peripheral { BLEScanner.shared.disconnect(p) }
    }

    // BLEScanner'dan gelen olaylar
    func connected() {
        isConnected = true
        status = "Bağlandı · servisler aranıyor…"
        peripheral?.discoverServices(nil)
    }

    func failed(_ e: Error?) { status = "Bağlantı hatası: \(e?.localizedDescription ?? "bilinmiyor")" }
    func disconnected() { isConnected = false; status = "Bağlantı kapandı" }

    func read(_ c: CBCharacteristic) { peripheral?.readValue(for: c) }

    func toggleNotify(_ c: CBCharacteristic) {
        peripheral?.setNotifyValue(!notifying.contains(ObjectIdentifier(c)), for: c)
    }

    // MARK: - CBPeripheralDelegate

    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        services = p.services ?? []
        status = services.isEmpty ? "Açık servis bulunamadı" : "Bağlı · \(services.count) servis"
        for s in services { p.discoverCharacteristics(nil, for: s) }
    }

    func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor s: CBService, error: Error?) {
        for c in s.characteristics ?? [] where c.properties.contains(.read) { p.readValue(for: c) }
        objectWillChange.send()
    }

    func peripheral(_ p: CBPeripheral, didUpdateValueFor c: CBCharacteristic, error: Error?) {
        if let v = c.value { values[ObjectIdentifier(c)] = v }
    }

    func peripheral(_ p: CBPeripheral, didUpdateNotificationStateFor c: CBCharacteristic, error: Error?) {
        if c.isNotifying { notifying.insert(ObjectIdentifier(c)) } else { notifying.remove(ObjectIdentifier(c)) }
    }
}

/// Bilinen Bluetooth UUID'lerinin Türkçe adları ve değer çözümleme
enum GattNames {
    static func service(_ u: CBUUID) -> String {
        let names: [String: String] = [
            "1800": "Genel Erişim", "1801": "Genel Öznitelik", "180A": "Cihaz Bilgisi",
            "180F": "Pil", "180D": "Nabız", "1812": "HID (klavye/fare)", "1805": "Saat",
            "181A": "Ortam Sensörü", "1809": "Termometre", "1816": "Bisiklet Hız/Kadans",
            "1818": "Bisiklet Güç", "1826": "Fitness Cihazı", "FE59": "Nordic DFU (güncelleme)",
            "6E400001-B5A3-F393-E0A9-E50E24DCCA9E": "Nordic UART (seri port)",
            "FFE0": "Seri Modül (HM-10)",
        ]
        return (names[u.uuidString] ?? "Servis") + " · " + u.uuidString
    }

    static func characteristic(_ u: CBUUID) -> String {
        let names: [String: String] = [
            "2A00": "Cihaz adı", "2A01": "Görünüm", "2A19": "Pil seviyesi", "2A29": "Üretici",
            "2A24": "Model no", "2A25": "Seri no", "2A26": "Firmware sürümü", "2A27": "Donanım sürümü",
            "2A28": "Yazılım sürümü", "2A37": "Nabız ölçümü", "2A6E": "Sıcaklık", "2A6F": "Nem",
            "2A05": "Servis değişti", "2A04": "Bağlantı parametreleri",
        ]
        return names[u.uuidString] ?? u.uuidString
    }

    static func props(_ p: CBCharacteristicProperties) -> String {
        var s: [String] = []
        if p.contains(.read) { s.append("OKU") }
        if p.contains(.write) || p.contains(.writeWithoutResponse) { s.append("YAZ") }
        if p.contains(.notify) || p.contains(.indicate) { s.append("CANLI") }
        return s.isEmpty ? "—" : s.joined(separator: "·")
    }

    static func decode(_ u: CBUUID, _ d: Data) -> String {
        let b = [UInt8](d)
        if u.uuidString == "2A19", let x = b.first { return "🔋 %\(x)" }
        if u.uuidString == "2A37", b.count >= 2 {
            let bpm = (b[0] & 1) == 1 && b.count >= 3 ? Int(b[1]) | Int(b[2]) << 8 : Int(b[1])
            return "❤️ \(bpm) bpm"
        }
        if d.isEmpty { return "(boş)" }
        if let s = String(data: d, encoding: .utf8),
           s.unicodeScalars.allSatisfy({ $0.value >= 32 || $0 == "\n" }) {
            return "\"\(s)\"   \(d.hexSpaced)"
        }
        return d.hexSpaced
    }
}
