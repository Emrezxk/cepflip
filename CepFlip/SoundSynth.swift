import Foundation

/// Tüm sesler kodla üretilir: dosya yok, telif derdi yok.
enum SoundSynth {
    static let rate = 44_100.0

    enum Wave { case sine, saw, square }

    static func buffer(_ seconds: Double) -> [Float] {
        [Float](repeating: 0, count: Int(seconds * rate))
    }

    // MARK: - WAV

    static func wav(_ s: [Float]) -> Data {
        var d = Data()
        func str(_ v: String) { d.append(contentsOf: Array(v.utf8)) }
        func u32(_ v: UInt32) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        func u16(_ v: UInt16) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        let r = UInt32(rate)
        let dataSize = UInt32(s.count * 2)
        str("RIFF"); u32(36 + dataSize); str("WAVE")
        str("fmt "); u32(16); u16(1); u16(1); u32(r); u32(r * 2); u16(2); u16(16)
        str("data"); u32(dataSize)
        let ints = s.map { Int16(max(-1, min(1, $0)) * 32_000) }
        ints.withUnsafeBytes { d.append(contentsOf: $0) }
        return d
    }

    // MARK: - Yapı taşları

    /// f0'dan f1'e kayan bir ton ekler. decay > 0 ise üstel sönümlenir.
    static func tone(_ b: inout [Float], at: Double, dur: Double, f0: Double, f1: Double? = nil,
                     amp: Float, decay: Double = 0, wave: Wave = .sine) {
        let start = Int(at * rate)
        let len = Int(dur * rate)
        let end = f1 ?? f0
        var phase = 0.0
        for i in 0..<len {
            let idx = start + i
            guard idx < b.count else { break }
            let t = Double(i) / rate
            let f = f0 * pow(end / f0, t / dur)
            phase += 2 * .pi * f / rate
            let v: Double
            switch wave {
            case .sine: v = sin(phase)
            case .saw: v = (phase.truncatingRemainder(dividingBy: 2 * .pi)) / .pi - 1
            case .square: v = sin(phase) >= 0 ? 1 : -1
            }
            var env = min(1, t * 300)                                  // 3 ms atak
            env *= decay > 0 ? exp(-t * decay) : min(1, (dur - t) * 50) // sönüm / bırakış
            b[idx] += Float(v * env) * amp
        }
    }

    static func noise(_ b: inout [Float], at: Double, dur: Double, amp: Float,
                      decay: Double, highpass: Bool = true) {
        let start = Int(at * rate)
        let len = Int(dur * rate)
        var lp: Float = 0
        for i in 0..<len {
            let idx = start + i
            guard idx < b.count else { break }
            let t = Double(i) / rate
            let x = Float.random(in: -1...1)
            lp += 0.15 * (x - lp)
            let v = highpass ? x - lp : lp
            b[idx] += v * amp * Float(exp(-t * decay) * min(1, t * 500))
        }
    }

    // MARK: - Ses panosu

    static func generate(_ id: String) -> [Float] {
        switch id {
        case "fart": return fart()
        case "horn":
            var b = buffer(1.4)
            for (at, d) in [(0.0, 0.22), (0.3, 0.22), (0.6, 0.75)] {
                for f in [466.16, 554.37, 698.46] { tone(&b, at: at, dur: d, f0: f, amp: 0.2, wave: .saw) }
            }
            return b
        case "drum":
            var b = buffer(1.9)
            tone(&b, at: 0.0, dur: 0.35, f0: 230, f1: 110, amp: 0.9, decay: 11)
            tone(&b, at: 0.28, dur: 0.35, f0: 170, f1: 85, amp: 0.9, decay: 11)
            noise(&b, at: 0.6, dur: 1.3, amp: 0.55, decay: 3)
            tone(&b, at: 0.6, dur: 0.3, f0: 120, f1: 50, amp: 0.7, decay: 14)
            return b
        case "laser":
            var b = buffer(0.8)
            for at in [0.0, 0.25, 0.5] { tone(&b, at: at, dur: 0.22, f0: 1900, f1: 220, amp: 0.35, wave: .square) }
            return b
        case "boing":
            var b = buffer(1.0)
            var phase = 0.0
            for i in 0..<b.count {
                let t = Double(i) / rate
                let f = 260 + 140 * sin(2 * .pi * 11 * t) * exp(-2.5 * t)
                phase += 2 * .pi * f / rate
                b[i] = Float(sin(phase) * exp(-3 * t) * min(1, t * 300)) * 0.8
            }
            return b
        case "siren":
            var b = buffer(2.6)
            var phase = 0.0
            for i in 0..<b.count {
                let t = Double(i) / rate
                let f = 900 + 320 * sin(2 * .pi * 0.9 * t)
                phase += 2 * .pi * f / rate
                b[i] = Float((sin(phase) >= 0 ? 1.0 : -1.0) * min(1, t * 50) * min(1, (2.6 - t) * 20)) * 0.25
            }
            return b
        case "clap":
            var b = buffer(2.6)
            for _ in 0..<70 {
                noise(&b, at: Double.random(in: 0...2.3), dur: 0.08,
                      amp: Float.random(in: 0.15...0.4), decay: 45)
            }
            return b
        default:
            return buffer(0.1)
        }
    }

    private static func fart() -> [Float] {
        let dur = 1.2
        var b = buffer(dur)
        var phase = 0.0
        var lp: Float = 0
        for i in 0..<b.count {
            let t = Double(i) / rate
            let f = 62 + 22 * sin(2 * .pi * 6.5 * t) + 35 * (1 - t / dur) + Double.random(in: -6...6)
            phase += 2 * .pi * f / rate
            let saw = Float(phase.truncatingRemainder(dividingBy: 2 * .pi) / .pi - 1)
            let n = Float.random(in: -1...1)
            lp += 0.09 * ((saw * 0.8 + n * 0.45) - lp)
            let flutter = 0.65 + 0.35 * sin(2 * .pi * 17 * t)
            let env = min(1, t * 25) * max(0, 1 - pow(t / dur, 3)) * flutter
            b[i] = lp * Float(env) * 2.6
        }
        return b
    }

    // MARK: - Disko ritmi (124 BPM, 4 vuruş, kusursuz döngü)

    static func discoLoop() -> [Float] {
        let beat = 60.0 / 124.0
        var b = buffer(beat * 4)
        let bass = [110.0, 110.0, 87.31, 98.0]
        let arp = [440.0, 523.25, 659.25, 880.0]
        for k in 0..<4 {
            let t = Double(k) * beat
            tone(&b, at: t, dur: 0.3, f0: 150, f1: 45, amp: 0.95, decay: 16)          // kick
            noise(&b, at: t + beat / 2, dur: 0.06, amp: 0.25, decay: 60)               // hi-hat
            tone(&b, at: t + beat / 2, dur: beat * 0.45, f0: bass[k], amp: 0.28, wave: .saw) // bas
            if k % 2 == 1 { noise(&b, at: t, dur: 0.18, amp: 0.3, decay: 20) }        // clap
            for s in 0..<4 {
                tone(&b, at: t + Double(s) * beat / 4, dur: beat / 4 * 0.8,
                     f0: arp[(k + s) % 4], amp: 0.06, decay: 9, wave: .square)
            }
        }
        return b
    }

    static func silence(_ seconds: Double) -> [Float] { buffer(seconds) }
}
