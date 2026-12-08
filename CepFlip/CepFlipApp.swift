import SwiftUI

let flipTuruncu = Color(red: 1.0, green: 0.51, blue: 0.0)

@main
struct CepFlipApp: App {
    @ObservedObject private var ringer = Ringer.shared
    @ObservedObject private var prank = Prank.shared

    init() {
        _ = TwinManager.shared            // açılır açılmaz diğer cihazlara görünür ol
        _ = FakeCall.shared               // arama sağlayıcısı hazır olsun
        Ringer.requestNotificationPermission()
    }

    var body: some Scene {
        WindowGroup {
            TabView {
                BLEView()
                    .tabItem { Label("Bluetooth", systemImage: "antenna.radiowaves.left.and.right") }
                TwinView()
                    .tabItem { Label("İkiz", systemImage: "bell.and.waves.left.and.right") }
                TrollView()
                    .tabItem { Label("Troll", systemImage: "theatermasks.fill") }
                NFCView()
                    .tabItem { Label("NFC", systemImage: "wave.3.right.circle") }
            }
            .tint(flipTuruncu)
            .preferredColorScheme(.dark)
            .overlay { if prank.discoActive { DiscoOverlay() } }
            .fullScreenCover(isPresented: Binding(get: { ringer.ringing },
                                                  set: { if !$0 { ringer.stop() } })) {
                RingOverlay()
            }
        }
    }
}
