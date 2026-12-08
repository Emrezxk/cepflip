import SwiftUI
import CoreBluetooth

// MARK: - Tarayıcı listesi

struct ScannerView: View {
    @ObservedObject private var ble = BLEScanner.shared
    @State private var filter = 0
    private let filters = ["TÜMÜ", "KULAKLIK", "APPLE", "TAKİP", "BİLİNMEYEN"]

    private var list: [BLEScanner.Device] {
        ble.sorted.filter { d in
            switch filter {
            case 1: return d.info.kind == .headphones
            case 2: return d.company == 0x004C
            case 3: return d.info.kind == .tracker
            case 4: return d.info.kind == .unknown
            default: return true
            }
        }
    }

    var body: some View {
        List {
            Section {
                HStack {
                    Circle().fill(ble.scanning ? Color.black : Color.clear)
                        .overlay(Circle().stroke(Color.black, lineWidth: 2))
                        .frame(width: 10, height: 10)
                    Text(ble.scanning ? "TARANIYOR…" : ble.state.uppercased()).font(Flip.font(13))
                    Spacer()
                    Text("\(list.count)/\(ble.devices.count)").font(Flip.font(13))
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(filters.indices, id: \.self) { i in
                            Button { Flip.click(); filter = i } label: {
                                Text(filters[i]).font(Flip.font(12))
                                    .padding(.horizontal, 10).padding(.vertical, 6)
                                    .background(filter == i ? Color.black : Color.clear)
                                    .foregroundStyle(filter == i ? Flip.lcd : Color.black)
                                    .clipShape(RoundedRectangle(cornerRadius: 4))
                                    .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.black, lineWidth: 2))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(2)
                }
            }
            .listRowBackground(Flip.row)

            Section {
                if list.isEmpty {
                    Text("Bu filtrede cihaz yok").font(Flip.font(12))
                }
                ForEach(list) { d in
                    NavigationLink(value: Route.device(d.id)) { DeviceRow(device: d) }
                }
            }
            .listRowBackground(Flip.row)
        }
        .flipScreen("BLUETOOTH")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    Flip.click()
                    if ble.scanning { ble.stop() } else { ble.start() }
                } label: {
                    Image(systemName: ble.scanning ? "pause.fill" : "play.fill")
                }
            }
        }
    }
}

struct DeviceRow: View {
    let device: BLEScanner.Device

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: device.info.icon)
                .font(.system(size: 22, weight: .bold))
                .frame(width: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(device.info.title).font(Flip.font(14)).lineLimit(1)
                if let d = device.info.detail {
                    Text(d).font(Flip.font(11, .regular)).foregroundStyle(Flip.dim).lineLimit(1)
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                SignalBars(rssi: device.rssi)
                Text("\(device.rssi)").font(Flip.font(11, .regular))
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
                Rectangle()
                    .fill(i <= level ? Color.black : Color.black.opacity(0.2))
                    .frame(width: 4, height: CGFloat(4 + i * 4))
            }
        }
        .frame(width: 24, height: 20, alignment: .bottom)
    }
}

/// Son 60 saniyenin sinyal gücü çizgisi
struct SignalGraph: View {
    let values: [Int]

    var body: some View {
        GeometryReader { g in
            let pts = Array(values.suffix(60))
            ZStack {
                ForEach(1..<4, id: \.self) { i in
                    Path { p in
                        let y = g.size.height * CGFloat(i) / 4
                        p.move(to: CGPoint(x: 0, y: y))
                        p.addLine(to: CGPoint(x: g.size.width, y: y))
                    }
                    .stroke(Color.black.opacity(0.15), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                }
                Path { p in
                    guard pts.count > 1 else { return }
                    for (i, v) in pts.enumerated() {
                        let x = g.size.width * CGFloat(i) / CGFloat(pts.count - 1)
                        let norm = CGFloat(min(max(v + 100, 0), 70)) / 70
                        let pt = CGPoint(x: x, y: g.size.height * (1 - norm))
                        if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
                    }
                }
                .stroke(Color.black, style: StrokeStyle(lineWidth: 2.5, lineJoin: .round))
            }
        }
        .overlay(alignment: .topTrailing) { Text("-30").font(Flip.font(9, .regular)) }
        .overlay(alignment: .bottomTrailing) { Text("-100").font(Flip.font(9, .regular)) }
    }
}

// MARK: - Cihaz detayı

struct DeviceView: View {
    @ObservedObject private var ble = BLEScanner.shared
    let id: UUID

    var body: some View {
        let d = ble.devices[id]
        List {
            Section {
                VStack(spacing: 8) {
                    Image(systemName: d?.info.icon ?? "questionmark.circle")
                        .font(.system(size: 46, weight: .bold))
                    Text(d?.info.title ?? "Cihaz uzaklaştı")
                        .font(Flip.font(18, .black)).multilineTextAlignment(.center)
                    if let det = d?.info.detail {
                        Text(det).font(Flip.font(13)).multilineTextAlignment(.center)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
            }
            .listRowBackground(Flip.row)

            Section {
                HStack(alignment: .firstTextBaseline) {
                    Text("\(d?.rssi ?? 0)").font(Flip.font(40, .black))
                    Text("dBm").font(Flip.font(14))
                    Spacer()
                    VStack(alignment: .trailing, spacing: 4) {
                        Text(heat(d?.rssi ?? -100)).font(Flip.font(13))
                        Text(String(format: "~%.1f m", d?.distance ?? 0)).font(Flip.font(12, .regular))
                    }
                }
                SignalGraph(values: d?.history ?? []).frame(height: 100)
            } header: { hdr("SİNYAL · CANLI") }
            .listRowBackground(Flip.row)

            Section {
                info("Yayın adı", d?.name ?? "—")
                info("Bağlanabilir", d?.connectable == true ? "Evet" : "Hayır")
                info("Yayın gücü", d?.txPower.map { "\($0) dBm" } ?? "—")
                info("Üretici", d?.company.map { BLEDecoder.companies[$0] ?? String(format: "0x%04X", $0) } ?? "—")
                info("Ne zamandır", d.map { since($0.firstSeen) } ?? "—")
                info("Kimlik", String(id.uuidString.prefix(8)))
            } header: { hdr("BİLGİ") }
            .listRowBackground(Flip.row)

            Section {
                Text(d.map(BLEScanner.raw) ?? "—")
                    .font(Flip.font(11, .regular))
                    .textSelection(.enabled)
            } header: { hdr("HAM VERİ") }
            .listRowBackground(Flip.row)

            if d?.connectable == true {
                Section {
                    NavigationLink(value: Route.gatt(id)) {
                        Label("İÇİNE BAK (BAĞLAN)", systemImage: "cpu").font(Flip.font(14))
                    }
                } footer: {
                    Text("Cihaza bağlanıp pil, model, yazılım sürümü gibi gizli bilgilerini okur.")
                        .font(Flip.font(10, .regular))
                }
                .listRowBackground(Flip.row)
            }
        }
        .flipScreen("CİHAZ")
    }

    private func hdr(_ t: String) -> some View { Text(t).font(Flip.font(12, .black)).foregroundStyle(.black) }

    private func info(_ k: String, _ v: String) -> some View {
        HStack {
            Text(k).font(Flip.font(12, .regular))
            Spacer()
            Text(v).font(Flip.font(12)).multilineTextAlignment(.trailing)
        }
    }

    private func heat(_ r: Int) -> String {
        r > -50 ? "🔥 ÇOK YAKIN" : r > -65 ? "YAKIN" : r > -80 ? "ORTA" : "❄️ UZAK"
    }

    private func since(_ d: Date) -> String {
        let s = Int(Date().timeIntervalSince(d))
        return s < 60 ? "\(s) sn" : "\(s / 60) dk"
    }
}

// MARK: - Cihazın içine bakma (GATT)

struct GattView: View {
    @StateObject private var gatt: GattSession

    init(id: UUID) { _gatt = StateObject(wrappedValue: GattSession(id: id)) }

    var body: some View {
        List {
            Section {
                HStack {
                    if gatt.status.hasPrefix("Bağlanıyor") || gatt.status.contains("aranıyor") { ProgressView() }
                    Text(gatt.status).font(Flip.font(13))
                }
            }
            .listRowBackground(Flip.row)

            ForEach(gatt.services, id: \.self) { s in
                Section {
                    ForEach(s.characteristics ?? [], id: \.self) { c in CharRow(gatt: gatt, c: c) }
                } header: {
                    Text(GattNames.service(s.uuid)).font(Flip.font(11, .black)).foregroundStyle(.black)
                }
                .listRowBackground(Flip.row)
            }
        }
        .flipScreen("İÇ YAPI")
        .onDisappear { gatt.close() }
    }
}

struct CharRow: View {
    @ObservedObject var gatt: GattSession
    let c: CBCharacteristic

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(GattNames.characteristic(c.uuid)).font(Flip.font(13))
                Spacer()
                Text(GattNames.props(c.properties)).font(Flip.font(9))
                    .padding(.horizontal, 4).padding(.vertical, 2)
                    .overlay(RoundedRectangle(cornerRadius: 3).stroke(Color.black, lineWidth: 1))
            }
            if let v = gatt.values[ObjectIdentifier(c)] {
                Text(GattNames.decode(c.uuid, v)).font(Flip.font(12, .regular)).textSelection(.enabled)
            }
            HStack(spacing: 16) {
                if c.properties.contains(.read) {
                    Button("↻ OKU") { Flip.click(); gatt.read(c) }
                }
                if c.properties.contains(.notify) || c.properties.contains(.indicate) {
                    Button(gatt.notifying.contains(ObjectIdentifier(c)) ? "■ DURDUR" : "● CANLI DİNLE") {
                        Flip.click(); gatt.toggleNotify(c)
                    }
                }
            }
            .font(Flip.font(11, .black))
            .buttonStyle(.borderless)
        }
        .padding(.vertical, 2)
    }
}
