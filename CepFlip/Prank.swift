import Foundation
import AVFoundation
import AudioToolbox

/// Troll komutlarını bu cihazda çalıştırır: konuşma, ses panosu, disko, pusu modu.
final class Prank: NSObject, ObservableObject {
    static let shared = Prank()

    struct Sound: Identifiable { let id: String; let emoji: String; let title: String }

    static let sounds: [Sound] = [
        Sound(id: "fart", emoji: "💨", title: "Osuruk"),
        Sound(id: "horn", emoji: "📯", title: "Korna"),
        Sound(id: "drum", emoji: "🥁", title: "Ba-dum-tss"),
        Sound(id: "laser", emoji: "🔫", title: "Lazer"),
        Sound(id: "boing", emoji: "🤸", title: "Boing"),
        Sound(id: "siren", emoji: "🚨", title: "Siren"),
        Sound(id: "clap", emoji: "👏", title: "Alkış"),
        Sound(id: "bruh", emoji: "😐", title: "Bruh"),
        Sound(id: "laugh", emoji: "🤣", title: "Kahkaha"),
        Sound(id: "scream", emoji: "😱", title: "Çığlık"),
        Sound(id: "boo", emoji: "👻", title: "Hayalet"),
        Sound(id: "cat", emoji: "🐱", title: "Miyav"),
    ]

    static let voices = [("normal", "Normal"), ("chipmunk", "Sincap"), ("deep", "Dev"), ("slow", "Yavaş")]

    @Published private(set) var discoActive = false
    @Published private(set) var beat = 0
    @Published var stealth: Bool {
        didSet {
            UserDefaults.standard.set(stealth, forKey: "prank.stealth")
            stealth ? startStealth() : stopStealth()
        }
    }

    private let synth = AVSpeechSynthesizer()
    private var players: [AVAudioPlayer] = []
    private var cache: [String: Data] = [:]
    private var silent: AVAudioPlayer?
    private var discoPlayer: AVAudioPlayer?
    private var discoTimer: Timer?
    private var discoToken = UUID()

    private override init() {
        stealth = UserDefaults.standard.bool(forKey: "prank.stealth")
        super.init()
        if stealth { startStealth() }
        NotificationCenter.default.addObserver(self, selector: #selector(interrupted(_:)),
                                               name: AVAudioSession.interruptionNotification, object: nil)
    }

    // MARK: - Ses oturumu

    private func activate() {
        let s = AVAudioSession.sharedInstance()
        try? s.setCategory(.playback, mode: .default, options: [.duckOthers])
        try? s.setActive(true)
    }

    /// Pusu modu: sessiz bir döngü çalarak uygulamayı arka planda uyanık tutar,
    /// böylece telefon cebindeyken bile komutlar anında çalışır.
    private func startStealth() {
        let s = AVAudioSession.sharedInstance()
        try? s.setCategory(.playback, mode: .default, options: [.mixWithOthers])
        try? s.setActive(true)
        silent = try? AVAudioPlayer(data: SoundSynth.wav(SoundSynth.silence(1)))
        silent?.numberOfLoops = -1
        silent?.play()
    }

    private func stopStealth() {
        silent?.stop()
        silent = nil
    }

    @objc private func interrupted(_ n: Notification) {
        guard let raw = n.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
              AVAudioSession.InterruptionType(rawValue: raw) == .ended, stealth else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in self?.startStealth() }
    }

    /// Zil durduktan sonra pusu modunu geri getir
    func resumeStealthIfNeeded() { if stealth { startStealth() } }

    // MARK: - Konuştur

    func say(_ text: String, voice: String, language: String = "tr-TR") {
        activate()
        let u = AVSpeechUtterance(string: text)
        u.voice = AVSpeechSynthesisVoice(language: language)
        u.volume = 1
        switch voice {
        case "chipmunk": u.pitchMultiplier = 2.0; u.rate = 0.55
        case "deep": u.pitchMultiplier = 0.5; u.rate = 0.38
        case "slow": u.pitchMultiplier = 0.8; u.rate = 0.25
        default: break
        }
        synth.speak(u)
    }

    // MARK: - Ses panosu

    func play(_ id: String) {
        switch id {
        case "bruh": say("bruh", voice: "deep", language: "en-US"); return
        case "laugh": say("ha ha ha ha ha ha ha ha", voice: "chipmunk"); return
        case "scream": say("aaaaaaaaaaaaaaaaaa", voice: "chipmunk"); return
        case "boo": say("Buuuuu. Ben buradayım.", voice: "slow"); return
        case "cat": say("miyav, miyav, miyaaaaav", voice: "chipmunk"); return
        default: break
        }
        activate()
        let data: Data
        if let c = cache[id] { data = c } else { data = SoundSynth.wav(SoundSynth.generate(id)); cache[id] = data }
        guard let p = try? AVAudioPlayer(data: data) else { return }
        p.volume = 1
        p.play()
        players.removeAll { !$0.isPlaying }
        players.append(p)
    }

    // MARK: - Disko

    func disco(seconds: Int) {
        stopDisco()
        activate()
        discoActive = true
        discoPlayer = try? AVAudioPlayer(data: SoundSynth.wav(SoundSynth.discoLoop()))
        discoPlayer?.numberOfLoops = -1
        discoPlayer?.play()
        let half = 60.0 / 124.0 / 2
        discoTimer = Timer.scheduledTimer(withTimeInterval: half, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.beat += 1
            Ringer.torch(self.beat % 2 == 0)
        }
        let token = UUID()
        discoToken = token
        DispatchQueue.main.asyncAfter(deadline: .now() + .seconds(seconds)) { [weak self] in
            if self?.discoToken == token { self?.stopDisco() }
        }
    }

    func stopDisco() {
        guard discoActive else { return }
        discoActive = false
        discoTimer?.invalidate()
        discoPlayer?.stop()
        discoPlayer = nil
        Ringer.torch(false)
    }

    // MARK: - Hepsini durdur

    func stopAll() {
        synth.stopSpeaking(at: .immediate)
        players.forEach { $0.stop() }
        players.removeAll()
        stopDisco()
        FakeCall.shared.end()
    }
}
