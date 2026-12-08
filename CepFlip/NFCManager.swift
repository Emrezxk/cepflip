import Foundation
import CoreNFC

final class NFCManager: NSObject, ObservableObject, NFCTagReaderSessionDelegate {
    struct ScanResult: Identifiable {
        let id = UUID()
        let date = Date()
        var type: String
        var uid: String
        var records: [String]
        var capacity: String
        var writable: String
    }

    @Published var history: [ScanResult] = []
    @Published var message: String?

    var available: Bool { NFCTagReaderSession.readingAvailable }

    private var session: NFCTagReaderSession?
    private var pendingWrite: NFCNDEFMessage?

    // MARK: - Dışarıya açık işlemler

    func scan() {
        pendingWrite = nil
        begin("Kartı iPhone'un arka üst kısmına yaklaştır")
    }

    func write(_ text: String, isURL: Bool) {
        let payload = isURL
            ? NFCNDEFPayload.wellKnownTypeURIPayload(string: text)
            : NFCNDEFPayload.wellKnownTypeTextPayload(string: text, locale: Locale(identifier: "tr"))
        guard let payload else { message = "Geçersiz içerik"; return }
        pendingWrite = NFCNDEFMessage(records: [payload])
        begin("Yazılacak etiketi yaklaştır")
    }

    private func begin(_ alert: String) {
        guard available else {
            message = "NFC kullanılamıyor. Ücretsiz Apple hesabıyla yüklendiyse NFC izni verilmemiş olabilir."
            return
        }
        session = NFCTagReaderSession(pollingOption: [.iso14443, .iso15693], delegate: self, queue: nil)
        session?.alertMessage = alert
        session?.begin()
    }

    // MARK: - Delegate

    func tagReaderSessionDidBecomeActive(_ session: NFCTagReaderSession) {}

    func tagReaderSession(_ session: NFCTagReaderSession, didInvalidateWithError error: Error) {
        if let e = error as? NFCReaderError,
           e.code == .readerSessionInvalidationErrorUserCanceled ||
           e.code == .readerSessionInvalidationErrorFirstNDEFTagRead { return }
        DispatchQueue.main.async { self.message = error.localizedDescription }
    }

    func tagReaderSession(_ s: NFCTagReaderSession, didDetect tags: [NFCTag]) {
        guard let tag = tags.first else { return }
        if tags.count > 1 { s.alertMessage = "Birden fazla kart var, sadece birini yaklaştır" }

        s.connect(to: tag) { err in
            if let err { s.invalidate(errorMessage: "Bağlanamadı: \(err.localizedDescription)"); return }
            let (type, uid, ndefTag) = Self.describe(tag)

            guard let ndef = ndefTag else {
                self.finish(s, ScanResult(type: type, uid: uid, records: [], capacity: "-", writable: "NDEF değil"))
                return
            }

            ndef.queryNDEFStatus { status, capacity, err in
                if let msg = self.pendingWrite {
                    self.pendingWrite = nil
                    guard status == .readWrite else { s.invalidate(errorMessage: "Bu etiket yazılabilir değil"); return }
                    guard msg.length <= capacity else { s.invalidate(errorMessage: "Etiket kapasitesi yetmiyor (\(capacity) bayt)"); return }
                    ndef.writeNDEF(msg) { err in
                        if let err {
                            s.invalidate(errorMessage: "Yazılamadı: \(err.localizedDescription)")
                        } else {
                            s.alertMessage = "Yazıldı ✓"
                            s.invalidate()
                            DispatchQueue.main.async { self.message = "Etikete yazıldı ✓" }
                        }
                    }
                    return
                }

                let w: String
                switch status {
                case .readWrite: w = "Yazılabilir"
                case .readOnly: w = "Salt okunur"
                default: w = "NDEF desteklemiyor"
                }
                if status == .notSupported {
                    self.finish(s, ScanResult(type: type, uid: uid, records: [], capacity: "-", writable: w))
                    return
                }
                ndef.readNDEF { msg, _ in
                    let recs = msg?.records.map(Self.recordText) ?? []
                    self.finish(s, ScanResult(type: type, uid: uid,
                                              records: recs.isEmpty ? ["(boş)"] : recs,
                                              capacity: "\(capacity) bayt", writable: w))
                }
            }
        }
    }

    private func finish(_ s: NFCTagReaderSession, _ r: ScanResult) {
        s.alertMessage = "Okundu ✓"
        s.invalidate()
        DispatchQueue.main.async { self.history.insert(r, at: 0) }
    }

    // MARK: - Yardımcılar

    static func describe(_ tag: NFCTag) -> (String, String, NFCNDEFTag?) {
        switch tag {
        case .miFare(let t):
            let fam: String
            switch t.mifareFamily {
            case .ultralight: fam = "MIFARE Ultralight / NTAG"
            case .plus: fam = "MIFARE Plus"
            case .desfire: fam = "MIFARE DESFire"
            default: fam = "MIFARE / ISO 14443-A"
            }
            return (fam, t.identifier.hex, t)
        case .iso15693(let t):
            return ("ISO 15693 (NFC-V)", t.identifier.hex, t)
        case .iso7816(let t):
            return ("ISO 7816 akıllı kart", t.identifier.hex, t)
        case .feliCa(let t):
            return ("FeliCa", t.currentIDm.hex, t)
        @unknown default:
            return ("Bilinmeyen", "-", nil)
        }
    }

    static func recordText(_ r: NFCNDEFPayload) -> String {
        if let url = r.wellKnownTypeURIPayload() { return "🔗 " + url.absoluteString }
        if let text = r.wellKnownTypeTextPayload().0 { return "📝 " + text }
        let type = String(data: r.type, encoding: .utf8) ?? "?"
        return "📦 \(type) (\(r.payload.count) bayt)"
    }
}

extension Data {
    var hex: String { map { String(format: "%02X", $0) }.joined(separator: ":") }
}
