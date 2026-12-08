import SwiftUI

enum Route: Hashable {
    case scanner, trackers, sniffer, twin, nfc
    case device(UUID), gatt(UUID), twinPeer(UUID)
}

struct HomeView: View {
    @ObservedObject private var ble = BLEScanner.shared
    @State private var path: [Route] = []

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(spacing: 14) {
                    header
                    VStack(spacing: 10) {
                        menu("BLUETOOTH", "antenna.radiowaves.left.and.right",
                             "\(ble.devices.count) cihaz görünüyor", .scanner)
                        menu("TAKİP DEDEKTÖRÜ", "exclamationmark.shield.fill", trackerText, .trackers,
                             alert: ble.suspiciousCount > 0)
                        menu("SİNYAL KAYDEDİCİ", "waveform.path.ecg",
                             "\(ble.log.count) paket kaydedildi", .sniffer)
                        menu("UZAKTAN ZİL", "bell.and.waves.left.and.right",
                             "Diğer iPhone/iPad'ini çaldır", .twin)
                        menu("NFC", "wave.3.right.circle.fill", "Kart ve etiket oku / yaz", .nfc)
                    }
                    Text("CEPFLIP v2.0 · açık kaynak")
                        .font(Flip.font(11, .regular))
                        .foregroundStyle(Flip.orange.opacity(0.6))
                        .padding(.top, 6)
                }
                .padding(16)
            }
            .background(Color.black.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Route.self) { destination($0) }
        }
    }

    @ViewBuilder
    private func destination(_ r: Route) -> some View {
        switch r {
        case .scanner: ScannerView()
        case .trackers: TrackerView()
        case .sniffer: SnifferView()
        case .twin: TwinView()
        case .nfc: NFCView()
        case .device(let id): DeviceView(id: id)
        case .gatt(let id): GattView(id: id)
        case .twinPeer(let id): TwinDetail(id: id)
        }
    }

    // MARK: - Üst panel: Pıtı

    private var header: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            HStack(spacing: 16) {
                Mascot(mood: mood, pixel: 6)
                VStack(alignment: .leading, spacing: 6) {
                    Text("PITI").font(Flip.font(22, .black))
                    Text(moodText).font(Flip.font(12)).fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 12) {
                        stat("antenna.radiowaves.left.and.right", ble.devices.count)
                        stat("headphones", ble.headphoneCount)
                        stat("tag.fill", ble.activeTrackerCount)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(14)
            .frame(maxWidth: .infinity)
            .background(Flip.lcd)
            .foregroundStyle(.black)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Flip.orange, lineWidth: 3))
        }
    }

    private var mood: Mascot.Mood {
        if ble.suspiciousCount > 0 { return .alert }
        if !ble.scanning { return .sleep }
        if Date().timeIntervalSince(ble.lastNewDevice) < 4 { return .happy }
        return .idle
    }

    private var moodText: String {
        switch mood {
        case .alert: return "Dikkat! Seni takip eden bir cihaz olabilir."
        case .sleep: return "Zzz… tarama kapalı."
        case .happy: return "Yeni bir cihaz yakaladım!"
        case .idle: return "Etrafı dinliyorum…"
        }
    }

    private var trackerText: String {
        if ble.suspiciousCount > 0 { return "⚠️ \(ble.suspiciousCount) şüpheli cihaz!" }
        return ble.activeTrackerCount == 0 ? "Takip cihazı yok" : "\(ble.activeTrackerCount) takip cihazı yakında"
    }

    private func stat(_ icon: String, _ n: Int) -> some View {
        HStack(spacing: 3) { Image(systemName: icon); Text("\(n)") }.font(Flip.font(12))
    }

    private func menu(_ title: String, _ icon: String, _ sub: String, _ r: Route,
                      alert: Bool = false) -> some View {
        Button { Flip.click(); path.append(r) } label: {
            HStack(spacing: 14) {
                Image(systemName: icon).font(.system(size: 22, weight: .bold)).frame(width: 32)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(Flip.font(15, .black))
                    Text(sub).font(Flip.font(11, .regular)).opacity(0.75)
                }
                Spacer()
                if alert { Image(systemName: "exclamationmark.triangle.fill") }
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .black))
            }
            .padding(14)
            .contentShape(Rectangle())
        }
        .buttonStyle(FlipRowStyle())
    }
}
