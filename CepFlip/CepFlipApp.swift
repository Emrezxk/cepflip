import SwiftUI

let flipTuruncu = Color(red: 1.0, green: 0.51, blue: 0.0)

@main
struct CepFlipApp: App {
    var body: some Scene {
        WindowGroup {
            TabView {
                BLEView()
                    .tabItem { Label("Bluetooth", systemImage: "antenna.radiowaves.left.and.right") }
                NFCView()
                    .tabItem { Label("NFC", systemImage: "wave.3.right.circle") }
            }
            .tint(flipTuruncu)
            .preferredColorScheme(.dark)
        }
    }
}
