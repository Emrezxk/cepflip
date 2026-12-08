import Foundation
import AVFoundation
import CallKit

/// iPhone'un kendi arama ekranıyla sahte gelen arama.
/// Kilit ekranında ve uygulama arka plandayken de çalışır.
/// Açılınca söylenecek söz ahizeden (kulaktan) okunur, sonra arama kendiliğinden kapanır.
final class FakeCall: NSObject, CXProviderDelegate, AVSpeechSynthesizerDelegate {
    static let shared = FakeCall()

    private let provider: CXProvider
    private let synth = AVSpeechSynthesizer()
    private var callID: UUID?
    private var answered = false
    private var message = ""

    private override init() {
        let cfg = CXProviderConfiguration()
        cfg.supportsVideo = false
        cfg.maximumCallGroups = 1
        cfg.maximumCallsPerCallGroup = 1
        cfg.supportedHandleTypes = [.generic, .phoneNumber]
        cfg.includesCallsInRecents = false   // arama geçmişinde iz bırakmaz
        provider = CXProvider(configuration: cfg)
        super.init()
        provider.setDelegate(self, queue: .main)
        synth.delegate = self
    }

    func incoming(name: String, message: String) {
        end()
        self.message = message.isEmpty ? "Şaka şaka! Seni trolledim! Ha ha ha!" : message
        let id = UUID()
        callID = id
        answered = false

        let u = CXCallUpdate()
        u.remoteHandle = CXHandle(type: .generic, value: name)
        u.localizedCallerName = name
        u.hasVideo = false
        u.supportsHolding = false
        u.supportsDTMF = false
        u.supportsGrouping = false
        u.supportsUngrouping = false
        provider.reportNewIncomingCall(with: id, update: u) { [weak self] err in
            if err != nil { self?.callID = nil }
        }

        // 30 sn açılmazsa "cevapsız" olarak kapan
        DispatchQueue.main.asyncAfter(deadline: .now() + 30) { [weak self] in
            guard let self, self.callID == id, !self.answered else { return }
            self.provider.reportCall(with: id, endedAt: nil, reason: .unanswered)
            self.callID = nil
        }
    }

    func end() {
        guard let id = callID else { return }
        synth.stopSpeaking(at: .immediate)
        provider.reportCall(with: id, endedAt: nil, reason: .remoteEnded)
        callID = nil
        answered = false
    }

    // MARK: - CXProviderDelegate

    func providerDidReset(_ provider: CXProvider) {
        synth.stopSpeaking(at: .immediate)
        callID = nil
    }

    func provider(_ provider: CXProvider, perform action: CXAnswerCallAction) {
        answered = true
        try? AVAudioSession.sharedInstance().setCategory(.playAndRecord, mode: .voiceChat, options: [])
        action.fulfill()
    }

    func provider(_ provider: CXProvider, perform action: CXEndCallAction) {
        synth.stopSpeaking(at: .immediate)
        action.fulfill()
        callID = nil
        answered = false
    }

    func provider(_ provider: CXProvider, didActivate audioSession: AVAudioSession) {
        let u = AVSpeechUtterance(string: message)
        u.voice = AVSpeechSynthesisVoice(language: "tr-TR")
        u.preUtteranceDelay = 1.2
        synth.speak(u)
    }

    func provider(_ provider: CXProvider, didDeactivate audioSession: AVAudioSession) {
        Prank.shared.resumeStealthIfNeeded()
    }

    // MARK: - Konuşma bitince kapat

    func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in self?.end() }
    }
}
