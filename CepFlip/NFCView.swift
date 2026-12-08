import SwiftUI

struct NFCView: View {
    @StateObject private var nfc = NFCManager()
    @State private var writeText = ""
    @State private var isURL = true

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button { nfc.scan() } label: {
                        Label("Kart / etiket oku", systemImage: "wave.3.right")
                            .font(.headline)
                    }
                    if !nfc.available {
                        Text("Bu yüklemede NFC kapalı görünüyor.")
                            .font(.caption).foregroundStyle(.orange)
                    }
                }

                Section("Etikete yaz (NTAG vb.)") {
                    Picker("Tür", selection: $isURL) {
                        Text("Link").tag(true)
                        Text("Yazı").tag(false)
                    }
                    .pickerStyle(.segmented)
                    TextField(isURL ? "https://..." : "Mesaj", text: $writeText)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button("Yaz") { nfc.write(writeText, isURL: isURL) }
                        .disabled(writeText.isEmpty)
                }

                Section("Okunanlar") {
                    if nfc.history.isEmpty {
                        Text("Henüz bir şey okunmadı").foregroundStyle(.secondary)
                    }
                    ForEach(nfc.history) { r in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(r.type).font(.headline)
                            Text("UID: \(r.uid)").font(.caption.monospaced())
                                .textSelection(.enabled)
                            Text("\(r.writable) · \(r.capacity)")
                                .font(.caption).foregroundStyle(.secondary)
                            ForEach(r.records, id: \.self) { Text($0).font(.subheadline) }
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
            .navigationTitle("NFC")
            .alert("NFC", isPresented: Binding(get: { nfc.message != nil },
                                               set: { if !$0 { nfc.message = nil } })) {
                Button("Tamam", role: .cancel) {}
            } message: {
                Text(nfc.message ?? "")
            }
        }
    }
}
