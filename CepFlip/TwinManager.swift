import Foundation
import CoreBluetooth
import UIKit

/// İki CepFlip cihazının Bluetooth üzerinden birbirini bulup komut göndermesi.
/// Her cihaz aynı anda hem "yayıncı" (peripheral) hem "arayıcı" (central) olur.
enum Twin {
    static let service = CBUUID(string: "6E1A0001-7C3F-4B8E-9A51-CEF11F0B0001")
    static let command = CBUUID(string: "6E1A0002-7C3F-4B8E-9A51-CEF11F0B0001")
    static let name    = CBUUID(string: "6E1A0003-7C3F-4B8E-9A51-CEF11F0B0001")
}

final class TwinManager: NSObject, ObservableObject {
    struct Peer: Identifiable {
        let id: UUID
        var name: String
        var rssi: Int
        var lastSeen: Date
        var connected = false
        var busy = false
        var ping: Int?
    }

    static let shared = TwinManager()

    @Published private(set) var peers: [UUID: Peer] = [:]
    @Published var info: String?
    @Published private(set) var visibility = "Hazırlanıyor…"
    @Published var nickname: String {
        didSet { UserDefaults.standard.set(nickname, forKey: "twin.nick"); restartAdvertising() }
    }
    @Published var discoverable: Bool {
        didSet { UserDefaults.standard.set(discoverable, forKey: "twin.disc"); restartAdvertising() }
    }

    private var central: CBCentralManager!
    private var pm: CBPeripheralManager!
    private var known: [UUID: CBPeripheral] = [:]
    private var commandChar: [UUID: CBCharacteristic] = [:]
    private var pending: [UUID: String] = [:]
    private var pingStart: [UUID: Date] = [:]
    private var serviceAdded = false
    private var wantScan = false
    private var cleaner: Timer?

    private override init() {
        nickname = UserDefaults.standard.string(forKey: "twin.nick") ?? UIDevice.current.model
        discoverable = UserDefaults.standard.object(forKey: "twin.disc") as? Bool ?? true
        super.init()
        central = CBCentralManager(delegate: self, queue: .main)
        pm = CBPeripheralManager(delegate: self, queue: .main)
    }

    var sortedPeers: [Peer] { peers.values.sorted { $0.rssi > $1.rssi } }

    // MARK: - Tarama

    private var scanUsers = 0

    /// Birden fazla sekme aynı anda tarama isteyebilir; sayaçla yönetilir.
    func startScan() {
        scanUsers += 1
        wantScan = true
        beginScan()
    }

    func stopScan() {
        scanUsers = max(0, scanUsers - 1)
        guard scanUsers == 0 else { return }
        wantScan = false
        central.stopScan()
        cleaner?.invalidate()
    }

    private func beginScan() {
        guard central.state == .poweredOn else { return }
        central.scanForPeripherals(withServices: [Twin.service],
                                   options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
        cleaner?.invalidate()
        cleaner = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
            guard let self else { return }
            let limit = Date().addingTimeInterval(-15)
            self.peers = self.peers.filter { $0.value.connected || $0.value.lastSeen > limit }
        }
    }

    // MARK: - Komut gönderme

    /// Paket biçimi: KOMUT|gönderen|arg1|arg2   (son argüman "|" içerebilir)
    func send(_ cmd: String, _ args: [String] = [], to id: UUID) {
        guard let p = known[id] else { return }
        let me = nickname.replacingOccurrences(of: "|", with: " ")
        let payload = String(([cmd, me] + args).joined(separator: "|").prefix(500))
        if let ch = commandChar[id], p.state == .connected {
            write(payload, p, ch)
            return
        }
        pending[id] = payload
        peers[id]?.busy = true
        central.connect(p)
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) { [weak self] in
            guard let self, self.pending[id] != nil else { return }
            self.pending[id] = nil
            self.central.cancelPeripheralConnection(p)
            self.peers[id]?.busy = false
            self.info = "Bağlanılamadı. Diğer cihazda CepFlip açık ve Bluetooth açık mı?"
        }
    }

    private func write(_ payload: String, _ p: CBPeripheral, _ ch: CBCharacteristic) {
        if payload.hasPrefix("PING") { pingStart[p.identifier] = Date() }
        peers[p.identifier]?.busy = true
        p.writeValue(Data(payload.utf8), for: ch, type: .withResponse)
    }

    // MARK: - Yayın

    func restartAdvertising() {
        guard let pm, pm.state == .poweredOn, serviceAdded else { return }
        pm.stopAdvertising()
        if discoverable {
            // 128-bit UUID ile birlikte reklam paketinde isme ~8 karakter yer kalıyor
            pm.startAdvertising([CBAdvertisementDataServiceUUIDsKey: [Twin.service],
                                 CBAdvertisementDataLocalNameKey: String(nickname.prefix(8))])
        } else {
            visibility = "Gizli (kimse bu cihazı çaldıramaz)"
        }
    }

    private func handle(_ s: String) {
        let parts = s.split(separator: "|", maxSplits: 3, omittingEmptySubsequences: false).map(String.init)
        let cmd = parts.first ?? ""
        let from = parts.count > 1 ? parts[1] : "Bir cihaz"
        execute(cmd, from: from, args: Array(parts.dropFirst(2)))
    }

    /// Bir komutu bu cihazda çalıştırır (Bluetooth'tan gelen ya da "bu cihazda dene").
    func execute(_ cmd: String, from: String, args: [String]) {
        func arg(_ i: Int) -> String { i < args.count ? args[i] : "" }
        switch cmd {
        case "RING": Ringer.shared.start(from: from)
        case "STOP": Ringer.shared.stop(); Prank.shared.stopAll()
        case "SAY": Prank.shared.say(arg(1), voice: arg(0))
        case "SND": Prank.shared.play(arg(0))
        case "DISCO": Prank.shared.disco(seconds: Int(arg(0)) ?? 30)
        case "CALL": FakeCall.shared.incoming(name: arg(0), message: arg(1))
        default: break   // PING: sadece cevap vermek yeterli
        }
    }
}

// MARK: - Arayıcı (central) tarafı

extension TwinManager: CBCentralManagerDelegate, CBPeripheralDelegate {
    func centralManagerDidUpdateState(_ c: CBCentralManager) {
        if c.state == .poweredOn, wantScan { beginScan() }
    }

    func centralManager(_ c: CBCentralManager, didDiscover p: CBPeripheral,
                        advertisementData ad: [String: Any], rssi: NSNumber) {
        let r = rssi.intValue
        guard r < 0 else { return }
        known[p.identifier] = p
        var peer = peers[p.identifier] ?? Peer(id: p.identifier, name: "CepFlip cihazı", rssi: r, lastSeen: Date())
        if let n = ad[CBAdvertisementDataLocalNameKey] as? String, peer.name == "CepFlip cihazı" { peer.name = n }
        peer.rssi = Int((Double(peer.rssi) * 0.6 + Double(r) * 0.4).rounded())
        peer.lastSeen = Date()
        peers[p.identifier] = peer
    }

    func centralManager(_ c: CBCentralManager, didConnect p: CBPeripheral) {
        p.delegate = self
        peers[p.identifier]?.connected = true
        p.discoverServices([Twin.service])
    }

    func centralManager(_ c: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?) {
        pending[p.identifier] = nil
        peers[p.identifier]?.busy = false
        info = "Bağlantı hatası: \(error?.localizedDescription ?? "bilinmiyor")"
    }

    func centralManager(_ c: CBCentralManager, didDisconnectPeripheral p: CBPeripheral, error: Error?) {
        commandChar[p.identifier] = nil
        peers[p.identifier]?.connected = false
        peers[p.identifier]?.busy = false
    }

    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        guard let s = p.services?.first(where: { $0.uuid == Twin.service }) else {
            info = "Bu cihazda CepFlip servisi bulunamadı"
            return
        }
        p.discoverCharacteristics([Twin.command, Twin.name], for: s)
    }

    func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor s: CBService, error: Error?) {
        guard let ch = s.characteristics?.first(where: { $0.uuid == Twin.command }) else { return }
        commandChar[p.identifier] = ch
        if let nameCh = s.characteristics?.first(where: { $0.uuid == Twin.name }) { p.readValue(for: nameCh) }
        if let payload = pending.removeValue(forKey: p.identifier) { write(payload, p, ch) }
    }

    func peripheral(_ p: CBPeripheral, didUpdateValueFor ch: CBCharacteristic, error: Error?) {
        if ch.uuid == Twin.name, let d = ch.value, let n = String(data: d, encoding: .utf8), !n.isEmpty {
            peers[p.identifier]?.name = n
        }
    }

    func peripheral(_ p: CBPeripheral, didWriteValueFor ch: CBCharacteristic, error: Error?) {
        peers[p.identifier]?.busy = false
        if let error { info = "Gönderilemedi: \(error.localizedDescription)"; return }
        if let t = pingStart.removeValue(forKey: p.identifier) {
            peers[p.identifier]?.ping = Int(Date().timeIntervalSince(t) * 1000)
        }
    }
}

// MARK: - Yayıncı (peripheral) tarafı

extension TwinManager: CBPeripheralManagerDelegate {
    func peripheralManagerDidUpdateState(_ m: CBPeripheralManager) {
        guard m.state == .poweredOn else {
            visibility = m.state == .unauthorized ? "Bluetooth izni yok" : "Bluetooth kapalı"
            return
        }
        if serviceAdded { restartAdvertising(); return }
        let cmd = CBMutableCharacteristic(type: Twin.command, properties: [.write],
                                          value: nil, permissions: [.writeable])
        let name = CBMutableCharacteristic(type: Twin.name, properties: [.read],
                                           value: nil, permissions: [.readable])
        let s = CBMutableService(type: Twin.service, primary: true)
        s.characteristics = [cmd, name]
        m.add(s)
    }

    func peripheralManager(_ m: CBPeripheralManager, didAdd s: CBService, error: Error?) {
        if let error { visibility = "Servis hatası: \(error.localizedDescription)"; return }
        serviceAdded = true
        restartAdvertising()
    }

    func peripheralManagerDidStartAdvertising(_ m: CBPeripheralManager, error: Error?) {
        visibility = error.map { "Yayın hatası: \($0.localizedDescription)" } ?? "Görünür"
    }

    func peripheralManager(_ m: CBPeripheralManager, didReceiveRead r: CBATTRequest) {
        let d = Data(nickname.utf8)
        guard r.offset <= d.count else { m.respond(to: r, withResult: .invalidOffset); return }
        r.value = d.subdata(in: r.offset..<d.count)
        m.respond(to: r, withResult: .success)
    }

    func peripheralManager(_ m: CBPeripheralManager, didReceiveWrite reqs: [CBATTRequest]) {
        // Uzun mesajlar birkaç parça halinde gelebilir: sıraya koyup birleştir
        var data = Data()
        for r in reqs.sorted(by: { $0.offset < $1.offset }) { data.append(r.value ?? Data()) }
        if let s = String(data: data, encoding: .utf8) { handle(s) }
        if let first = reqs.first { m.respond(to: first, withResult: .success) }
    }
}
