import Foundation

/// Built-in synthesized acoustic dry stimuli so live audition works instantly with zero external assets.
public enum DryStimulus: String, CaseIterable, Identifiable, Codable, Sendable {
    case rimshot
    case handclap
    case pluckedString
    case glassChime
    case diracClick

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .rimshot: return "Rimshot"
        case .handclap: return "Handclap"
        case .pluckedString: return "Plucked String"
        case .glassChime: return "Glass Chime"
        case .diracClick: return "Dirac Click"
        }
    }

    public var symbolName: String {
        switch self {
        case .rimshot: return "circle.circle"
        case .handclap: return "hands.clap"
        case .pluckedString: return "guitars"
        case .glassChime: return "bell"
        case .diracClick: return "bolt.horizontal"
        }
    }

    public func synthesize(sampleRate: Int = 44100) -> [Float] {
        let sr = Double(sampleRate)
        let samples: [Float]
        switch self {
        case .rimshot:
            let n = Int(0.22 * sr)
            var out = [Float](repeating: 0, count: n)
            var rng: UInt64 = 0xA1B2_C3D4_E5F6_0718
            for i in 0..<n {
                let t = Double(i) / sr
                let bodyFreq = 190.0 + 180.0 * exp(-t * 48.0)
                let body = sin(2.0 * .pi * bodyFreq * t) * exp(-t * 28.0) * 0.72
                let rim = (sin(2.0 * .pi * 1680.0 * t) + 0.55 * sin(2.0 * .pi * 2410.0 * t)) * exp(-t * 95.0) * 0.58
                let noise = nextNoise(&rng) * exp(-t * 80.0) * 0.45
                out[i] = Float(body + rim + noise)
            }
            samples = out

        case .handclap:
            let n = Int(0.32 * sr)
            var out = [Float](repeating: 0, count: n)
            var rng: UInt64 = 0x9988_7766_5544_3322
            let bursts = [0.0, 0.009, 0.019, 0.031]
            var lp: Double = 0
            var hp: Double = 0
            for i in 0..<n {
                let t = Double(i) / sr
                var env = 0.0
                for (k, start) in bursts.enumerated() {
                    if t >= start {
                        let dt = t - start
                        let decay = k == bursts.count - 1 ? 24.0 : 190.0
                        let amp = k == bursts.count - 1 ? 1.0 : 0.65
                        env += amp * exp(-dt * decay)
                    }
                }
                let raw = nextNoise(&rng)
                // Bandpass shaping around ~1.3 kHz for realistic palm slap
                lp += 0.24 * (raw - lp)
                hp += 0.04 * (lp - hp)
                out[i] = Float((lp - hp) * env * 2.2)
            }
            samples = out

        case .pluckedString:
            // Karplus-Strong plucked acoustic guitar note (A3 = 220 Hz)
            let n = Int(0.85 * sr)
            let period = max(16, Int((sr / 220.0).rounded()))
            var ring = [Float](repeating: 0, count: period)
            var rng: UInt64 = 0xCAFE_BABE_1234_5678
            for i in 0..<period {
                ring[i] = Float(nextNoise(&rng))
            }
            var out = [Float](repeating: 0, count: n)
            var idx = 0
            for i in 0..<n {
                let a = ring[idx]
                let b = ring[(idx + 1) % period]
                let filtered = 0.498 * (a + b)
                ring[idx] = filtered
                idx = (idx + 1) % period
                let fade = i > n - 2000 ? Float(n - i) / 2000.0 : 1.0
                out[i] = a * fade
            }
            samples = out

        case .glassChime:
            let n = Int(0.95 * sr)
            var out = [Float](repeating: 0, count: n)
            let partials: [(Double, Double, Double)] = [
                (880.0, 1.0, 4.2),
                (2124.0, 0.42, 6.8),
                (3420.0, 0.26, 9.5),
                (4785.0, 0.14, 14.0)
            ]
            for i in 0..<n {
                let t = Double(i) / sr
                let attack = min(1.0, t / 0.0025)
                var sum = 0.0
                for (freq, amp, decay) in partials {
                    sum += sin(2.0 * .pi * freq * t) * amp * exp(-t * decay)
                }
                out[i] = Float(sum * attack)
            }
            samples = out

        case .diracClick:
            let n = Int(0.10 * sr)
            var out = [Float](repeating: 0, count: n)
            out[0] = 0.92
            out[1] = 0.35
            out[2] = -0.18
            samples = out
        }

        return normalizePeak(samples, target: 0.88)
    }

    private func nextNoise(_ state: inout UInt64) -> Double {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return Double(Int64(bitPattern: state >> 1)) / Double(Int64.max) * 2.0 - 1.0
    }

    private func normalizePeak(_ samples: [Float], target: Float) -> [Float] {
        let peak = samples.reduce(Float(0)) { max($0, abs($1)) }
        guard peak > 1e-6 else { return samples }
        let scale = target / peak
        return samples.map { $0 * scale }
    }
}
