import SwiftUI

/// Etraftaki tüm BLE yayınlarının ham kaydı
struct SnifferView: View {
    @ObservedObject private var ble = BLEScanner.shared
    @State private var query = ""

    private static let fmt: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f
    }()

    private var lines: [BLEScanner.LogLine] {
        let all = ble.log.reversed()
        guard !query.isEmpty else { return Array(all.prefix(400)) }
        return Array(all.filter {
            $0.title.localizedCaseInsensitiveContains(query)
                || $0.raw.localizedCaseInsensitiveContains(query)
                || $0.short.localizedCaseInsensitiveContains(query)
        }.prefix(400))
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Image(systemName: "magnifyingglass")
                TextField("Filtre: AirPods, 4C 00, FEED…", text: $query)
                    .font(Flip.font(13))
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
            }
            .padding(10)
            .background(Flip.row)

            HStack {
                Text(ble.logPaused ? "■ DURAKLADI" : "● KAYITTA").font(Flip.font(12, .black))
                Spacer()
                Text("\(ble.log.count) paket").font(Flip.font(12))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    ForEach(lines) { l in
                        VStack(alignment: .leading, spacing: 1) {
                            Text("\(Self.fmt.string(from: l.time))  \(l.short)  \(l.rssi)dBm  \(l.title)")
                                .font(Flip.font(11))
                            Text(l.raw)
                                .font(Flip.font(10, .regular))
                                .foregroundStyle(Flip.dim)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(10)
                .textSelection(.enabled)
            }
        }
        .flipScreen("SİNYAL KAYDEDİCİ")
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button { Flip.click(); ble.logPaused.toggle() } label: {
                    Image(systemName: ble.logPaused ? "record.circle" : "pause.fill")
                }
                Button { Flip.click(); ble.clearLog() } label: { Image(systemName: "trash") }
                ShareLink(item: ble.exportLog()) { Image(systemName: "square.and.arrow.up") }
            }
        }
    }
}
