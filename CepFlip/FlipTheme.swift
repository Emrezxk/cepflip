import SwiftUI
import Combine
import AudioToolbox

// MARK: - Renkler, yazı tipi, tıklama

enum Flip {
    static let orange = Color(red: 1.0, green: 0.51, blue: 0.0)
    static let lcd = Color(red: 1.0, green: 0.62, blue: 0.22)
    static let ink = Color.black
    static let dim = Color.black.opacity(0.6)
    static let row = Color.black.opacity(0.08)

    static func font(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }

    /// Klavye tıklaması + hafif titreşim
    static func click() {
        AudioServicesPlaySystemSound(1104)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
}

let flipTuruncu = Flip.orange

extension View {
    /// Alt ekranlara turuncu LCD görünümü verir
    func flipScreen(_ title: String) -> some View {
        self
            .environment(\.colorScheme, .light)
            .scrollContentBackground(.hidden)
            .background(Flip.lcd.ignoresSafeArea())
            .foregroundStyle(Flip.ink)
            .tint(Flip.ink)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Flip.orange, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.light, for: .navigationBar)
    }
}

/// Basılınca renkleri ters dönen menü satırı
struct FlipRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(configuration.isPressed ? Flip.lcd : Color.black)
            .background(configuration.isPressed ? Color.black : Flip.lcd)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8)
                .stroke(Flip.orange, lineWidth: configuration.isPressed ? 3 : 0))
    }
}

// MARK: - Piksel çizim

struct PixelArt: View {
    let rows: [String]
    var pixel: CGFloat = 4
    var color: Color = .black

    var body: some View {
        let width = rows.map(\.count).max() ?? 0
        Canvas { ctx, _ in
            for (y, row) in rows.enumerated() {
                for (x, ch) in row.enumerated() where ch == "X" {
                    let r = CGRect(x: CGFloat(x) * pixel, y: CGFloat(y) * pixel, width: pixel, height: pixel)
                    ctx.fill(Path(r), with: .color(color))
                }
            }
        }
        .frame(width: CGFloat(width) * pixel, height: CGFloat(rows.count) * pixel)
    }
}

// MARK: - Maskot: Pıtı (antenli küçük robot)

struct Mascot: View {
    enum Mood { case idle, happy, sleep, alert }

    var mood: Mood
    var pixel: CGFloat = 5

    @State private var blink = false
    @State private var bob = false
    private let ticker = Timer.publish(every: 3.2, on: .main, in: .common).autoconnect()

    var body: some View {
        PixelArt(rows: frame, pixel: pixel)
            .offset(y: bob ? -pixel : 0)
            .overlay(alignment: .topTrailing) {
                if mood == .sleep {
                    Text("z Z").font(Flip.font(pixel * 2.6, .black)).offset(x: pixel * 3, y: -pixel)
                } else if mood == .alert {
                    Text("!").font(Flip.font(pixel * 4, .black)).offset(x: pixel * 2, y: -pixel)
                }
            }
            .onAppear {
                withAnimation(.easeInOut(duration: mood == .sleep ? 1.6 : 0.7).repeatForever()) { bob = true }
            }
            .onReceive(ticker) { _ in
                blink = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { blink = false }
            }
    }

    private var frame: [String] {
        let top = [
            "      XXXX      ",
            "     XX  XX     ",
            "      XXXX      ",
            "       XX       ",
            "  XXXXXXXXXXXX  ",
            " X            X ",
        ]
        let open = [" X  XX    XX  X ", " X  XX    XX  X "]
        let closed = [" X            X ", " X  XX    XX  X "]
        let eyes: [String]
        let mouth: [String]
        switch mood {
        case .happy:
            eyes = [" X  X      X  X ", " X X X    X X X "]
            mouth = [" X   X    X   X ", " X    XXXX    X "]
        case .sleep:
            eyes = closed
            mouth = [" X            X ", " X     XX     X "]
        case .alert:
            eyes = [" X XXX    XXX X ", " X XXX    XXX X "]
            mouth = [" X            X ", " X     XX     X "]
        case .idle:
            eyes = blink ? closed : open
            mouth = [" X            X ", " X    XXXX    X "]
        }
        let bottom = [
            " X            X ",
            "  XXXXXXXXXXXX  ",
            "   XX      XX   ",
            "  XXX      XXX  ",
        ]
        return top + eyes + mouth + bottom
    }
}
