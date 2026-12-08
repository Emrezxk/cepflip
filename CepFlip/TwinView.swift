import SwiftUI

struct TwinView: View {
    @ObservedObject private var twin = TwinManager.shared

    var body: some View {
            List {
                Section {
                    HStack {
                        Text("Adı")
                        TextField("Cihaz adı", text: $twin.nickname)
                            .multilineTextAlignment(.trailing)
                            .autocorrectionDisabled()
                    }
                    Toggle("Başka cihazlar beni çaldırabilsin", isOn: $twin.discoverable)
                    HStack {
                        Circle().fill(twin.visibility == "Görünür" ? Color.green : Color.gray)
                            .frame(width: 10, height: 10)
                        Text(twin.visibility).font(.caption).foregroundStyle(.secondary)
                    }
                } header: {
                    Text("BU CİHAZ").font(Flip.font(12, .black)).foregroundStyle(.black)
                }
                .listRowBackground(Flip.row)

                Section {
                    if twin.peers.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack { ProgressView(); Text("Yakındaki CepFlip cihazları aranıyor…") }
                            Text("Diğer iPhone/iPad'de de CepFlip açık olmalı ve Bluetooth açık olmalı.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 4)
                    }
                    ForEach(twin.sortedPeers) { p in
                        NavigationLink(value: Route.twinPeer(p.id)) {
                            HStack(spacing: 12) {
                                SignalBars(rssi: p.rssi)
                                VStack(alignment: .leading) {
                                    Text(p.name).font(.headline)
                                    Text(p.connected ? "Bağlı" : "Yakında")
                                        .font(.caption).foregroundStyle(p.connected ? .green : .secondary)
                                }
                                Spacer()
                                Text("\(p.rssi) dBm").font(.system(.subheadline, design: .monospaced))
                            }
                        }
                    }
                } header: {
                    Text("YAKINDAKİ CEPFLIP CİHAZLARI").font(Flip.font(12, .black)).foregroundStyle(.black)
                }
                .listRowBackground(Flip.row)
            }
            .flipScreen("UZAKTAN ZİL")
            .onAppear { twin.startScan() }
            .onDisappear { twin.stopScan() }
            .alert("Uzaktan zil", isPresented: Binding(get: { twin.info != nil },
                                                       set: { if !$0 { twin.info = nil } })) {
                Button("Tamam", role: .cancel) {}
            } message: { Text(twin.info ?? "") }
    }
}

struct TwinDetail: View {
    @ObservedObject private var twin = TwinManager.shared
    let id: UUID

    var body: some View {
        let p = twin.peers[id]
        VStack(spacing: 18) {
            Text(p?.name ?? "Cihaz uzaklaştı").font(Flip.font(24, .black))
            SignalBars(rssi: p?.rssi ?? -100).scaleEffect(2.2).frame(height: 50)
            Text("\(p?.rssi ?? 0) dBm  ·  " + (p?.ping.map { "ping \($0) ms" } ?? "ping —"))
                .font(Flip.font(14))

            Button { Flip.click(); twin.send("RING", to: id) } label: {
                Label("ZİL ÇAL", systemImage: "bell.and.waves.left.and.right.fill").bigButton(.black, text: Flip.lcd)
            }
            Button { Flip.click(); twin.send("STOP", to: id) } label: {
                Label("ZİLİ DURDUR", systemImage: "bell.slash.fill").bigButton(Flip.row)
            }
            Button { Flip.click(); twin.send("PING", to: id) } label: {
                Label("PING ÖLÇ", systemImage: "timer").bigButton(Flip.row)
            }

            if p?.busy == true { ProgressView("Gönderiliyor…") }

            Text("Diğer cihazda CepFlip açıksa sessizde bile yüksek sesle çalar, fener yanıp söner. Arka plandaysa bildirim gelir.")
                .font(Flip.font(11, .regular)).multilineTextAlignment(.center)
            Spacer()
        }
        .padding()
        .flipScreen("ZİL")
    }
}

/// Bu cihaz çalarken tüm ekranı kaplayan uyarı
struct RingOverlay: View {
    @ObservedObject private var ringer = Ringer.shared
    @State private var flash = false

    var body: some View {
        ZStack {
            (flash ? Color.red : flipTuruncu).ignoresSafeArea()
            VStack(spacing: 24) {
                Text("🔔").font(.system(size: 110))
                    .rotationEffect(.degrees(flash ? 18 : -18))
                Text("Bu cihaz aranıyor!").font(.largeTitle.bold())
                Text("\(ringer.from) çaldırıyor").font(.title3)
                Button { ringer.stop() } label: { Text("DURDUR").bigButton(.black, text: .white) }
                    .padding(.horizontal, 32)
            }
            .foregroundStyle(.black)
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 0.3).repeatForever()) { flash = true }
        }
    }
}

extension View {
    func bigButton(_ bg: Color, text: Color = .black) -> some View {
        self.font(.title3.bold())
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(bg)
            .foregroundStyle(text)
            .clipShape(RoundedRectangle(cornerRadius: 14))
    }
}
