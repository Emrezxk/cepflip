import SwiftUI

struct TrackerView: View {
    @ObservedObject private var ble = BLEScanner.shared

    private var list: [BLEScanner.TrackerRecord] {
        ble.trackers.values.sorted { $0.last.timeIntervalSince($0.first) > $1.last.timeIntervalSince($1.first) }
    }
    private var suspicious: Int { list.filter(\.suspicious).count }

    var body: some View {
        List {
            Section {
                VStack(spacing: 12) {
                    Mascot(mood: suspicious > 0 ? .alert : .happy, pixel: 5)
                    Text(suspicious > 0 ? "⚠️ \(suspicious) ŞÜPHELİ CİHAZ" : "✅ TAKİPÇİ YOK")
                        .font(Flip.font(18, .black))
                    Text("Uygulama açıkken sürekli tarar. 10 dakikadan uzun süre seninle birlikte görülen takip cihazları şüpheli sayılır.")
                        .font(Flip.font(11, .regular))
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            }
            .listRowBackground(Flip.row)

            Section {
                if list.isEmpty {
                    Text("Henüz takip cihazı görülmedi").font(Flip.font(12))
                }
                ForEach(list) { t in
                    NavigationLink(value: Route.device(t.id)) {
                        HStack(spacing: 12) {
                            Image(systemName: t.suspicious ? "exclamationmark.triangle.fill" : "tag.fill")
                                .font(.system(size: 20, weight: .bold))
                                .frame(width: 30)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(t.title).font(Flip.font(13))
                                Text("\(t.minutes) dk boyunca · son: \(ago(t.last))")
                                    .font(Flip.font(11, .regular))
                            }
                            Spacer()
                            Text("\(t.rssi)").font(Flip.font(12))
                        }
                    }
                }
            } header: {
                Text("GÖRÜLEN TAKİP CİHAZLARI").font(Flip.font(12, .black)).foregroundStyle(.black)
            }
            .listRowBackground(Flip.row)

            Section {
                Text("• Neyi arar: AirTag ve sahibinden uzaktaki Find My cihazları, Samsung SmartTag, Tile, Chipolo.\n• Şüpheli bir cihaza dokun, sinyal gücüne bakarak yaklaş (sayı -40'a yaklaştıkça yakınsın).\n• Kendi AirTag'in ya da SmartTag'in de bu listede görünebilir.")
                    .font(Flip.font(11, .regular))
            } header: {
                Text("NASIL KULLANILIR").font(Flip.font(12, .black)).foregroundStyle(.black)
            }
            .listRowBackground(Flip.row)
        }
        .flipScreen("TAKİP DEDEKTÖRÜ")
    }

    private func ago(_ d: Date) -> String {
        let s = Int(Date().timeIntervalSince(d))
        return s < 60 ? "\(s) sn önce" : "\(s / 60) dk önce"
    }
}
