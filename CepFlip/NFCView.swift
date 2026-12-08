import SwiftUI

struct NFCView: View {
    @StateObject private var nfc = NFCManager()
    @State private var writeText = ""
    @State private var isURL = true

    var body: some View {
        List {
            Section {
                Button { Flip.click(); nfc.scan() } label: {
                    Label("KART / ETİKET OKU", systemImage: "wave.3.right").font(Flip.font(15, .black))
                }
                if !nfc.available {
                    Text("Bu yüklemede NFC kapalı görünüyor (ücretsiz Apple hesabı NFC izni vermiyor olabilir).")
                        .font(Flip.font(11, .regular))
                }
            }
            .listRowBackground(Flip.row)

            Section {
                Picker("Tür", selection: $isURL) {
                    Text("Link").tag(true)
                    Text("Yazı").tag(false)
                }
                .pickerStyle(.segmented)
                TextField(isURL ? "https://..." : "Mesaj", text: $writeText)
                    .font(Flip.font(13, .regular))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button("YAZ") { Flip.click(); nfc.write(writeText, isURL: isURL) }
                    .font(Flip.font(14, .black))
                    .disabled(writeText.isEmpty)
            } header: {
                Text("ETİKETE YAZ (NTAG VB.)").font(Flip.font(12, .black)).foregroundStyle(.black)
            }
            .listRowBackground(Flip.row)

            Section {
                if nfc.history.isEmpty {
                    Text("Henüz bir şey okunmadı").font(Flip.font(12))
                }
                ForEach(nfc.history) { r in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(r.type).font(Flip.font(14, .black))
                        Text("UID: \(r.uid)").font(Flip.font(11, .regular)).textSelection(.enabled)
                        Text("\(r.writable) · \(r.capacity)").font(Flip.font(11, .regular))
                        ForEach(r.records, id: \.self) { Text($0).font(Flip.font(12)) }
                    }
                    .padding(.vertical, 4)
                }
            } header: {
                Text("OKUNANLAR").font(Flip.font(12, .black)).foregroundStyle(.black)
            }
            .listRowBackground(Flip.row)
        }
        .flipScreen("NFC")
        .alert("NFC", isPresented: Binding(get: { nfc.message != nil },
                                           set: { if !$0 { nfc.message = nil } })) {
            Button("Tamam", role: .cancel) {}
        } message: {
            Text(nfc.message ?? "")
        }
    }
}
