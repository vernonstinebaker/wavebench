import Foundation
import Testing
@testable import WavebenchCore

@Suite("Acoustic Analytics (vDSP)")
struct AcousticAnalyticsTests {
    @Test("Synthetic exponential decay matches theoretical RT60 within 5%")
    func syntheticRT60Accuracy() {
        let sampleRate = 44100
        let tau = 0.22 // seconds -> theoretical RT60 = ln(1e6) / 2 * tau = 6.907755 * tau ≈ 1.5197 s
        let theoreticalRT60 = 6.907755 * tau
        let count = sampleRate * 2

        var samples = [Float](repeating: 0, count: count)
        var state: UInt64 = 0x1234_5678_9ABC_DEF0
        for i in 0..<count {
            let t = Double(i) / Double(sampleRate)
            // Deterministic LCG white noise carrier so backward Schroeder energy decays cleanly
            state = state &* 6364136223846793005 &+ 1442695040888963407
            let noise = Double(Int64(bitPattern: state >> 1)) / Double(Int64.max) * 2.0 - 1.0
            samples[i] = Float(noise * exp(-t / tau))
        }
        let ir = StereoImpulseResponse(
            sampleRate: sampleRate,
            left: samples,
            right: samples,
            energyWidth: 16,
            energyHeight: 16,
            energyMap: Array(repeating: 0, count: 256),
            directDelayMs: 0.0
        )
        let metrics = AcousticAnalytics.analyze(ir)
        #expect(metrics.rt60Seconds.isFinite)
        #expect(abs(metrics.rt60Seconds - theoreticalRT60) / theoreticalRT60 < 0.05)
    }

    @Test("Pure early impulse has high D50 and positive C80")
    func pureEarlyImpulseClarity() {
        let sampleRate = 44100
        var samples = [Float](repeating: 0, count: sampleRate)
        samples[100] = 1.0
        samples[240] = -0.35
        let ir = StereoImpulseResponse(
            sampleRate: sampleRate,
            left: samples,
            right: samples,
            energyWidth: 4,
            energyHeight: 4,
            energyMap: Array(repeating: 0, count: 16),
            directDelayMs: 2.3
        )
        let metrics = AcousticAnalytics.analyze(ir)
        #expect(metrics.definitionD50Percent > 95.0)
        #expect(metrics.clarityC80DB > 20.0)
        #expect(metrics.stereoIACC > 0.99)
    }

    @Test("1/3-octave frequency response covers 63 Hz to 16 kHz with finite dB values")
    func spectrumBandsValid() {
        let sampleRate = 44100
        var samples = [Float](repeating: 0, count: sampleRate / 2)
        samples[0] = 1.0
        let ir = StereoImpulseResponse(
            sampleRate: sampleRate,
            left: samples,
            right: samples,
            energyWidth: 4,
            energyHeight: 4,
            energyMap: Array(repeating: 0, count: 16),
            directDelayMs: 0.0
        )
        let metrics = AcousticAnalytics.analyze(ir)
        #expect(metrics.frequencyBands.count >= 20)
        #expect(metrics.frequencyBands.first?.frequencyHz == 63)
        #expect(metrics.frequencyBands.last?.frequencyHz == 16000)
        #expect(metrics.frequencyBands.allSatisfy { $0.magnitudeDB.isFinite })
    }

    @Test("All-zero IR produces graceful finite metrics without NaN")
    func zeroIRIsGraceful() {
        let ir = StereoImpulseResponse(
            sampleRate: 44100,
            left: Array(repeating: 0, count: 4096),
            right: Array(repeating: 0, count: 4096),
            energyWidth: 4,
            energyHeight: 4,
            energyMap: Array(repeating: 0, count: 16),
            directDelayMs: 0.0
        )
        let metrics = AcousticAnalytics.analyze(ir)
        #expect(metrics.rt60Seconds.isFinite)
        #expect(metrics.clarityC80DB.isFinite)
        #expect(metrics.definitionD50Percent.isFinite)
        #expect(metrics.stereoIACC.isFinite)
        #expect(metrics.edcDB.allSatisfy { $0.isFinite })
    }
}
