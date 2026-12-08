import SwiftUI

struct BLEView: View {
    @StateObject private var ble = BLEScanner()

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        Circle().fill(ble.scanning ? Color.green : Color.gray).frame(width: 10, height: 10)
                        Text(ble.scanning ? "Taranıyor…" : ble.state)
                        Spacer()
                        Text("\(ble.devices.count) cihaz").foregroundStyle(.secondary)
                    }
                }
                Section("En yakından uzağa") {
                    ForEach(ble.sorted) { d in
                        NavigationLink(value: d.id) { DeviceRow(device: d) }
                    }
                }
            }
            .navigationTitle("Bluetooth")
            .navigationDestination(for: UUID.self) { id in RadarView(ble: ble, id: id) }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(ble.scanning ? "Durdur" : "Tara") {
                        ble.scanning ? ble.stop() : ble.start()
                    }
                }
                ToolbarItem(placement: .topBarLeading) {
                    Button("Temizle") { ble.clear() }
                }
            }
        }
    }
}

struct DeviceRow: View {
    let device: BLEScanner.Device
    var body: some View {
        HStack(spacing: 12) {
            SignalBars(rssi: device.rssi)
            VStack(alignment: .leading, spacing: 2) {
                Text(device.name).font(.headline).lineLimit(1)
                Text([device.maker, device.connectable ? "bağlanabilir" : nil]
                        .compactMap { $0 }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing) {
                Text("\(device.rssi) dBm").font(.system(.subheadline, design: .monospaced))
                Text(String(format: "~%.1f m", device.distance)).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

struct SignalBars: View {
    let rssi: Int
    var level: Int { rssi > -55 ? 4 : rssi > -67 ? 3 : rssi > -80 ? 2 : 1 }
    var body: some View {
        HStack(alignment: .bottom, spacing: 2) {
            ForEach(1...4, id: \.self) { i in
                RoundedRectangle(cornerRadius: 1)
                    .fill(i <= level ? flipTuruncu : Color.gray.opacity(0.3))
                    .frame(width: 4, height: CGFloat(4 + i * 4))
            }
        }
        .frame(width: 24, height: 20, alignment: .bottom)
    }
}

/// Bir cihazı seçip "sıcak/soğuk" oyunu gibi bulmaya yarar (kayıp kulaklık bulma vb.)
struct RadarView: View {
    @ObservedObject var ble: BLEScanner
    let id: UUID

    var body: some View {
        let d = ble.devices[id]
        let rssi = d?.rssi ?? -100
        let heat = min(max(Double(rssi + 100) / 60.0, 0), 1)   // -100 → 0, -40 → 1
        VStack(spacing: 24) {
            Text(d?.name ?? "Cihaz kayboldu").font(.title2.bold())
            ZStack {
                Circle().stroke(Color.gray.opacity(0.3), lineWidth: 18)
                Circle().trim(from: 0, to: heat)
                    .stroke(Color(hue: 0.33 * (1 - heat), saturation: 1, brightness: 1),
                            style: StrokeStyle(lineWidth: 18, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.easeOut(duration: 0.4), value: heat)
                VStack {
                    Text("\(rssi)").font(.system(size: 56, weight: .bold, design: .monospaced))
                    Text("dBm").foregroundStyle(.secondary)
                }
            }
            .frame(width: 240, height: 240)
            Text(heat > 0.75 ? "🔥 Çok yakın" : heat > 0.5 ? "Yaklaşıyorsun" : heat > 0.25 ? "Ilık" : "❄️ Uzak")
                .font(.title3)
            if let d {
                Text(String(format: "Tahmini mesafe ~%.1f m", d.distance)).foregroundStyle(.secondary)
                Text(d.id.uuidString).font(.caption2.monospaced()).foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(.top, 32)
        .navigationTitle("Radar")
        .navigationBarTitleDisplayMode(.inline)
    }
}
