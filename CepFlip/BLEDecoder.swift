import Foundation
import CoreBluetooth

/// Bir BLE yayın paketinden "bu ne?" sorusunun cevabı
struct BLEInfo {
    enum Kind { case phone, headphones, watch, tracker, computer, tv, speaker, beacon, input, health, sensor, light, module, unknown }

    var kind: Kind
    var title: String
    var detail: String? = nil
    var isTracker = false

    static let unknown = BLEInfo(kind: .unknown, title: "Bilinmeyen cihaz")

    var icon: String {
        switch kind {
        case .phone: return "iphone"
        case .headphones: return "airpodspro"
        case .watch: return "applewatch"
        case .tracker: return "tag.fill"
        case .computer: return "laptopcomputer"
        case .tv: return "tv"
        case .speaker: return "hifispeaker.fill"
        case .beacon: return "dot.radiowaves.left.and.right"
        case .input: return "keyboard"
        case .health: return "heart.fill"
        case .sensor: return "thermometer.medium"
        case .light: return "lightbulb.fill"
        case .module: return "cpu"
        case .unknown: return "questionmark.circle"
        }
    }
}

enum BLEDecoder {
    static func decode(name: String?, mfg: Data?, services: [CBUUID], serviceData: [CBUUID: Data]) -> BLEInfo {
        let svc = Set(services.map(\.uuidString) + serviceData.keys.map(\.uuidString))

        // 1) Takip cihazları
        if svc.contains("FD5A") || svc.contains("FD59") {
            return BLEInfo(kind: .tracker, title: "Samsung SmartTag", detail: "Takip cihazı", isTracker: true)
        }
        if svc.contains("FEED") || svc.contains("FEEC") {
            return BLEInfo(kind: .tracker, title: "Tile", detail: "Takip cihazı", isTracker: true)
        }
        if svc.contains("FE33") {
            return BLEInfo(kind: .tracker, title: "Chipolo", detail: "Takip cihazı", isTracker: true)
        }

        // 2) Üretici verisi
        if let m = mfg, m.count >= 2 {
            let b = [UInt8](m)
            let company = UInt16(b[0]) | UInt16(b[1]) << 8
            switch company {
            case 0x004C:
                return apple(Array(b.dropFirst(2)), name: name)
            case 0x0006:
                return BLEInfo(kind: .computer, title: name ?? "Windows / Microsoft cihazı",
                               detail: name == nil ? nil : "Microsoft")
            case 0x0075:
                return guess(name) ?? BLEInfo(kind: .phone, title: "Samsung cihazı")
            case 0x00E0:
                return guess(name) ?? BLEInfo(kind: .phone, title: "Google cihazı")
            default:
                break
            }
        }

        // 3) Bilinen servisler
        if svc.contains("FE2C") {
            return guess(name) ?? BLEInfo(kind: .headphones, title: "Fast Pair cihazı", detail: "Kulaklık / hoparlör")
        }
        if svc.contains("FEAA") { return BLEInfo(kind: .beacon, title: "Eddystone beacon") }
        if svc.contains("180D") { return BLEInfo(kind: .health, title: name ?? "Nabız bandı", detail: "Nabız ölçer") }
        if svc.contains("1812") { return BLEInfo(kind: .input, title: name ?? "Klavye / fare / kumanda") }
        if svc.contains("1826") || svc.contains("1816") || svc.contains("1818") {
            return BLEInfo(kind: .health, title: name ?? "Fitness cihazı")
        }
        if svc.contains("181A") || svc.contains("1809") {
            return BLEInfo(kind: .sensor, title: name ?? "Sensör", detail: "Sıcaklık / ortam")
        }
        if svc.contains("6E400001-B5A3-F393-E0A9-E50E24DCCA9E") {
            return BLEInfo(kind: .module, title: name ?? "UART modülü", detail: "ESP32 / Arduino")
        }
        if svc.contains("FFE0") || svc.contains("FFF0") {
            return guess(name) ?? BLEInfo(kind: .module, title: name ?? "BLE modül", detail: "LED kontrolcü / HM-10")
        }

        // 4) İsimden tahmin
        if let g = guess(name) { return g }

        if let m = mfg, m.count >= 2 {
            let b = [UInt8](m)
            let company = UInt16(b[0]) | UInt16(b[1]) << 8
            return BLEInfo(kind: .unknown, title: name ?? (companies[company] ?? String(format: "Üretici 0x%04X", company)),
                           detail: name == nil ? nil : companies[company])
        }
        if let name { return BLEInfo(kind: .unknown, title: name) }
        return .unknown
    }

    // MARK: - Apple "Continuity" paketleri

    private static func apple(_ p: [UInt8], name: String?) -> BLEInfo {
        var tlv: [UInt8: [UInt8]] = [:]
        var i = 0
        while i + 1 < p.count {
            let type = p[i]
            let len = Int(p[i + 1])
            let start = i + 2
            let end = min(start + len, p.count)
            tlv[type] = Array(p[start..<end])
            i = start + len
        }

        if let x = tlv[0x07], x.count >= 7 { return airpods(x) }

        if let x = tlv[0x12] {
            let status = x.first ?? 0
            let kinds = ["Apple cihazı", "AirTag", "Find My aksesuarı", "AirPods"]
            let what = kinds[Int((status >> 4) & 0x03)]
            let separated = x.count >= 20
            return BLEInfo(kind: .tracker,
                           title: "Find My · \(what)",
                           detail: separated ? "⚠️ Sahibinden UZAKTA yayın yapıyor" : "Sahibinin yanında",
                           isTracker: separated)
        }

        if let x = tlv[0x02], x.count >= 21 {
            let major = Int(x[16]) << 8 | Int(x[17])
            let minor = Int(x[18]) << 8 | Int(x[19])
            let uuid = Data(x[0..<16]).hexCompact
            return BLEInfo(kind: .beacon, title: "iBeacon", detail: "major \(major) · minor \(minor) · \(uuid.prefix(8))…")
        }

        if tlv[0x09] != nil {
            return BLEInfo(kind: .tv, title: name ?? "AirPlay cihazı", detail: "Apple TV / HomePod / AirPlay")
        }
        if tlv[0x10] != nil || tlv[0x0C] != nil || tlv[0x05] != nil || tlv[0x0F] != nil {
            return BLEInfo(kind: .phone, title: name ?? "Apple cihazı", detail: "iPhone · iPad · Mac · Watch")
        }
        return BLEInfo(kind: .phone, title: name ?? "Apple cihazı")
    }

    /// AirPods / Beats "yakınlık eşleştirme" paketi: model + pil durumu
    private static func airpods(_ x: [UInt8]) -> BLEInfo {
        let model = UInt16(x[1]) << 8 | UInt16(x[2])
        let status = x[3]
        let batt = x[4]
        let flags = x[5] >> 4
        let caseNib = x[5] & 0x0F
        let flipped = ((status >> 4) & 0x02) == 0
        let left = flipped ? batt >> 4 : batt & 0x0F
        let right = flipped ? batt & 0x0F : batt >> 4
        let chL = flags & (flipped ? 0b10 : 0b01) != 0
        let chR = flags & (flipped ? 0b01 : 0b10) != 0
        let chC = flags & 0b100 != 0

        func pct(_ n: UInt8, _ charging: Bool) -> String {
            guard n <= 10 else { return "—" }
            return "%\(Int(n) * 10)" + (charging ? "⚡" : "")
        }
        let title = airpodsModels[model] ?? "Apple / Beats kulaklık"
        let detail = "Sol \(pct(left, chL)) · Sağ \(pct(right, chR)) · Kutu \(pct(caseNib, chC))"
        return BLEInfo(kind: .headphones, title: title, detail: detail)
    }

    private static let airpodsModels: [UInt16: String] = [
        0x0220: "AirPods", 0x0F20: "AirPods 2", 0x1320: "AirPods 3",
        0x0E20: "AirPods Pro", 0x1420: "AirPods Pro 2", 0x2420: "AirPods Pro 2 (USB-C)",
        0x0A20: "AirPods Max", 0x0320: "Powerbeats3", 0x0B20: "Powerbeats Pro",
        0x0C20: "Beats Solo Pro", 0x1120: "Beats Studio Buds", 0x1620: "Beats Studio Buds+",
        0x1020: "Beats Flex", 0x0520: "BeatsX", 0x0620: "Beats Solo3",
        0x0920: "Beats Studio3", 0x1720: "Beats Studio Pro", 0x1220: "Beats Fit Pro",
    ]

    // MARK: - İsimden tahmin

    private static func guess(_ name: String?) -> BLEInfo? {
        guard let name, !name.isEmpty else { return nil }
        let n = name.lowercased()
        func has(_ words: [String]) -> Bool { words.contains { n.contains($0) } }
        if has(["buds", "airpods", "headphone", "earbud", "wh-", "wf-", "jbl tune", "freebuds", "qc", "headset"]) {
            return BLEInfo(kind: .headphones, title: name)
        }
        if has(["watch", "band", "fitbit", "amazfit", "garmin"]) { return BLEInfo(kind: .watch, title: name) }
        if has(["[tv]", " tv", "tv ", "bravia", "android tv", "fire tv", "roku"]) { return BLEInfo(kind: .tv, title: name) }
        if has(["jbl", "bose", "speaker", "soundlink", "boom", "sonos", "marshall", "anker"]) {
            return BLEInfo(kind: .speaker, title: name)
        }
        if has(["led", "elk-", "triones", "qhm", "lamp", "bulb", "light", "govee"]) { return BLEInfo(kind: .light, title: name) }
        if has(["keyboard", "mouse", "mx ", "controller", "gamepad", "xbox", "dualsense", "dualshock"]) {
            return BLEInfo(kind: .input, title: name)
        }
        if has(["esp32", "arduino", "hm-10", "hm10", "nrf"]) { return BLEInfo(kind: .module, title: name) }
        if has(["iphone", "ipad", "galaxy", "pixel", "redmi", "xiaomi", "huawei", "oppo"]) {
            return BLEInfo(kind: .phone, title: name)
        }
        if has(["macbook", "laptop", "desktop", "-pc", "thinkpad"]) { return BLEInfo(kind: .computer, title: name) }
        return nil
    }

    static let companies: [UInt16: String] = [
        0x004C: "Apple", 0x0006: "Microsoft", 0x0075: "Samsung", 0x00E0: "Google",
        0x0087: "Garmin", 0x038F: "Xiaomi", 0x0059: "Nordic Semiconductor",
    ]
}

extension Data {
    var hexSpaced: String { map { String(format: "%02X", $0) }.joined(separator: " ") }
    var hexCompact: String { map { String(format: "%02X", $0) }.joined() }
}
