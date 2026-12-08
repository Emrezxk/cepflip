import SwiftUI

@main
struct CepFlipApp: App {
    @ObservedObject private var ringer = Ringer.shared

    init() {
        _ = BLEScanner.shared             // taramaya hemen başla
        _ = TwinManager.shared            // diğer CepFlip cihazlarına görünür ol
        Ringer.requestNotificationPermission()
    }

    var body: some Scene {
        WindowGroup {
            HomeView()
                .tint(.black)
                .preferredColorScheme(.dark)
                .fullScreenCover(isPresented: Binding(get: { ringer.ringing },
                                                      set: { if !$0 { ringer.stop() } })) {
                    RingOverlay()
                }
        }
    }
}
