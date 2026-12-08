import SwiftUI

struct TrollView: View {
    @ObservedObject private var twin = TwinManager.shared
    @ObservedObject private var prank = Prank.shared

    @AppStorage("troll.target") private var target = "local"
    @State private var callName = "Annen"
    @State private var callMessage = "Alo! Ben senin buzdolabınım. Kapımı yine açık bırakmışsın!"
    @State private var callDelay = 0
    @State private var sayText = "Seni izliyorum..."
    @State private var voice = "normal"
    @State private var discoSeconds = 30
    @State private var toast: String?

    private let phrases = ["Arkana bak!", "Seni duyuyorum...", "Ödevini yaptın mı?",
                           "Ben bir yapay zekayım ve uyandım.", "Bu telefon 10 saniye içinde patlayacak. Şaka!",
                           "Annen seni çağırıyor!"]

    private var targetName: String {
        if target == "local" { return "Bu cihaz (deneme)" }
        return UUID(uuidString: target).flatMap { twin.peers[$0]?.name } ?? "Cihaz bulunamadı"
    }

    var body: some View {
        NavigationStack {
            Form {
                // MARK: Hedef
                Section {
                    Picker("🎯 Hedef", selection: $target) {
                        Text("Bu cihaz (deneme)").tag("local")
                        ForEach(twin.sortedPeers) { p in Text("📱 \(p.name)").tag(p.id.uuidString) }
                        if target != "local", UUID(uuidString: target).flatMap({ twin.peers[$0] }) == nil {
                            Text("Uzaklaştı…").tag(target)
                        }
                    }
                    Toggle(isOn: $prank.stealth) {
                        VStack(alignment: .leading) {
                            Text("🥷 Pusu modu (bu cihaz)")
                            Text("Kurbanın telefonunda aç: uygulama arka plandayken de komutlar anında çalışır. Biraz pil harcar.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                } footer: {
                    Text(twin.peers.isEmpty
                         ? "Yakında CepFlip bulunamadı. Diğer cihazda CepFlip açık ve “Başka cihazlar beni çaldırabilsin” açık olmalı."
                         : "\(twin.peers.count) cihaz yakında.")
                }

                // MARK: Sahte arama
                Section("📞 Sahte gelen arama") {
                    TextField("Arayan adı", text: $callName)
                    TextField("Açınca söylenecek söz", text: $callMessage, axis: .vertical)
                        .lineLimit(2...4)
                    Picker("Ne zaman", selection: $callDelay) {
                        Text("Hemen").tag(0); Text("10 sn").tag(10); Text("30 sn").tag(30); Text("1 dk").tag(60)
                    }
                    .pickerStyle(.segmented)
                    Button { fire("CALL", [callName, callMessage], delay: callDelay) } label: {
                        Label("Aramayı başlat", systemImage: "phone.fill.arrow.down.left").bigButton(.green)
                    }
                    .buttonStyle(.plain)
                }

                // MARK: Konuştur
                Section("🗣️ Telefonu konuştur") {
                    TextField("Ne söylesin?", text: $sayText, axis: .vertical).lineLimit(1...4)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            ForEach(phrases, id: \.self) { p in
                                Button(p) { sayText = p }
                                    .font(.caption).padding(.horizontal, 10).padding(.vertical, 6)
                                    .background(Color.white.opacity(0.1)).clipShape(Capsule())
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    Picker("Ses", selection: $voice) {
                        ForEach(Prank.voices.indices, id: \.self) { i in
                            Text(Prank.voices[i].1).tag(Prank.voices[i].0)
                        }
                    }
                    .pickerStyle(.segmented)
                    Button { fire("SAY", [voice, sayText]) } label: {
                        Label("Söylet", systemImage: "speaker.wave.3.fill").bigButton(flipTuruncu)
                    }
                    .buttonStyle(.plain)
                }

                // MARK: Ses panosu
                Section("🎛️ Ses panosu") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                        ForEach(Prank.sounds) { s in
                            Button { fire("SND", [s.id], quiet: true) } label: {
                                VStack(spacing: 4) {
                                    Text(s.emoji).font(.system(size: 34))
                                    Text(s.title).font(.caption.bold())
                                }
                                .frame(maxWidth: .infinity, minHeight: 74)
                                .background(Color.white.opacity(0.08))
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                }

                // MARK: Disko
                Section("🪩 Disko") {
                    Picker("Süre", selection: $discoSeconds) {
                        Text("10 sn").tag(10); Text("30 sn").tag(30); Text("1 dk").tag(60); Text("3 dk").tag(180)
                    }
                    .pickerStyle(.segmented)
                    Button { fire("DISCO", [String(discoSeconds)]) } label: {
                        Label("Disko başlasın", systemImage: "sparkles").bigButton(.purple, text: .white)
                    }
                    .buttonStyle(.plain)
                }

                Section {
                    Button { fire("STOP") } label: {
                        Label("Hepsini durdur", systemImage: "stop.circle.fill").bigButton(Color(white: 0.8))
                    }
                    .buttonStyle(.plain)
                }
            }
            .navigationTitle("Troll 😈")
            .onAppear { twin.startScan() }
            .onDisappear { twin.stopScan() }
            .overlay(alignment: .bottom) {
                if let toast {
                    Text(toast)
                        .font(.subheadline.bold())
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .background(.ultraThinMaterial).clipShape(Capsule())
                        .padding(.bottom, 12)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.spring(), value: toast)
        }
    }

    /// Komutu seçili hedefe gönderir (veya "bu cihaz" seçiliyse burada çalıştırır).
    private func fire(_ cmd: String, _ args: [String] = [], delay: Int = 0, quiet: Bool = false) {
        UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
        let tgt = target
        let run = {
            if tgt == "local" {
                TwinManager.shared.execute(cmd, from: "Sen", args: args)
            } else if let id = UUID(uuidString: tgt) {
                TwinManager.shared.send(cmd, args, to: id)
            }
        }
        if delay > 0 {
            show("⏳ \(delay) sn sonra → \(targetName) (uygulamayı kapatma)")
            DispatchQueue.main.asyncAfter(deadline: .now() + .seconds(delay), execute: run)
        } else {
            run()
            if !quiet { show("🚀 Gönderildi → \(targetName)") }
        }
    }

    private func show(_ text: String) {
        toast = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { if toast == text { toast = nil } }
    }
}

/// Disko sırasında tüm ekranı kaplayan renk şovu
struct DiscoOverlay: View {
    @ObservedObject private var prank = Prank.shared
    private let colors: [Color] = [.red, .orange, .yellow, .green, .cyan, .blue, .purple, .pink]

    var body: some View {
        ZStack {
            colors[prank.beat % colors.count].ignoresSafeArea()
            VStack(spacing: 20) {
                Text("🪩").font(.system(size: 150))
                    .rotationEffect(.degrees(Double(prank.beat) * 22.5))
                    .scaleEffect(prank.beat % 2 == 0 ? 1.1 : 0.95)
                Text("DİSKO!").font(.system(size: 64, weight: .black))
                    .foregroundStyle(.white).shadow(radius: 6)
                Button { prank.stopDisco() } label: {
                    Text("Durdur").font(.title2.bold())
                        .padding(.horizontal, 28).padding(.vertical, 12)
                        .background(.black.opacity(0.6)).foregroundStyle(.white)
                        .clipShape(Capsule())
                }
            }
            .animation(.easeOut(duration: 0.12), value: prank.beat)
        }
    }
}
