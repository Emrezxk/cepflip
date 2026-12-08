import Foundation
import AVFoundation
import AudioToolbox
import UIKit
import UserNotifications

/// Bu cihaz "aranınca" çalan alarm: yüksek ses + fener + titreşim + tam ekran uyarı.
final class Ringer: ObservableObject {
    static let shared = Ringer()

    @Published private(set) var ringing = false
    @Published private(set) var from = ""

    private var player: AVAudioPlayer?
    private var timer: Timer?
    private var autoStop: DispatchWorkItem?

    func start(from: String) {
        self.from = from
        guard !ringing else { return }
        ringing = true

        // .playback: sessiz anahtarı açık olsa bile çalar
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default, options: [])
        try? session.setActive(true)
        player = try? AVAudioPlayer(data: Self.alarmWAV())
        player?.numberOfLoops = -1
        player?.volume = 1
        player?.play()

        var tick = 0
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { _ in
            tick += 1
            Self.torch(tick % 2 == 0)
            if tick % 4 == 0 { AudioServicesPlaySystemSound(kSystemSoundID_Vibrate) }
        }

        if UIApplication.shared.applicationState != .active { Self.notify(from) }

        let work = DispatchWorkItem { [weak self] in self?.stop() }
        autoStop = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 90, execute: work)
    }

    func stop() {
        guard ringing else { return }
        ringing = false
        autoStop?.cancel()
        timer?.invalidate()
        player?.stop()
        player = nil
        Self.torch(false)
        if Prank.shared.stealth {
            Prank.shared.resumeStealthIfNeeded()
        } else {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }

    static func requestNotificationPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    private static func notify(_ from: String) {
        let c = UNMutableNotificationContent()
        c.title = "🔔 CepFlip"
        c.body = "\(from) bu cihazı arıyor! Durdurmak için dokun."
        c.sound = .default
        UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: UUID().uuidString, content: c, trigger: nil))
    }

    static func torch(_ on: Bool) {
        guard let d = AVCaptureDevice.default(for: .video), d.hasTorch else { return }
        guard (try? d.lockForConfiguration()) != nil else { return }
        d.torchMode = on ? .on : .off
        d.unlockForConfiguration()
    }

    /// 1 saniyelik iki tonlu "bip-bip" alarm sesini bellekte WAV olarak üretir.
    static func alarmWAV() -> Data {
        let rate = 44_100
        let count = rate
        var samples = [Int16](repeating: 0, count: count)
        for i in 0..<count {
            let t = Double(i) / Double(rate)
            let slot = Int(t / 0.125)
            guard slot % 2 == 0 else { continue }          // bip / sessizlik / bip ...
            let f = (slot / 2) % 2 == 0 ? 1046.5 : 1568.0   // C6 ve G6
            let env = min(1, (t - Double(slot) * 0.125) * 200) // tık sesini önle
            samples[i] = Int16(sin(2 * .pi * f * t) * 28_000 * env)
        }

        var d = Data()
        func str(_ s: String) { d.append(contentsOf: Array(s.utf8)) }
        func u32(_ v: UInt32) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        func u16(_ v: UInt16) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        let dataSize = UInt32(count * 2)
        str("RIFF"); u32(36 + dataSize); str("WAVE")
        str("fmt "); u32(16); u16(1); u16(1); u32(UInt32(rate)); u32(UInt32(rate * 2)); u16(2); u16(16)
        str("data"); u32(dataSize)
        samples.withUnsafeBytes { d.append(contentsOf: $0) }
        return d
    }
}
