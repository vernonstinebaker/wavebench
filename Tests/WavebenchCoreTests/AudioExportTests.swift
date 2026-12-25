import Foundation
import Testing
@testable import WavebenchCore

@Suite("Convolution, Dry Stimuli & WAV Export")
struct AudioExportTests {
    @Test("All 5 synthesized dry stimuli are non-silent, finite, and peak-safe")
    func dryStimuliValid() {
        #expect(DryStimulus.allCases.count == 5)
        for stimulus in DryStimulus.allCases {
            let buffer = stimulus.synthesize(sampleRate: 44100)
            #expect(buffer.count > 2000)
            #expect(buffer.allSatisfy { $0.isFinite })
            let peak = buffer.reduce(Float(0)) { max($0, abs($1)) }
            #expect(peak > 0.25 && peak <= 1.001)
        }
    }

    @Test("Convolving a Dirac impulse reproduces the stereo IR accurately")
    func diracConvolutionIdentity() {
        let dirac: [Float] = [1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
        let leftIR: [Float] = [0.0, 0.8, -0.4, 0.2, -0.1]
        let rightIR: [Float] = [0.0, 0.5, 0.6, -0.25, 0.12]
        let ir = StereoImpulseResponse(
            sampleRate: 44100,
            left: leftIR,
            right: rightIR,
            energyWidth: 2,
            energyHeight: 2,
            energyMap: [0, 0, 0, 0],
            directDelayMs: 0.02
        )
        let wet = ConvolutionEngine.convolve(dry: dirac, ir: ir, wetMix: 1.0, normalizePeak: false)
        #expect(wet.left.count >= leftIR.count)
        for i in 0..<leftIR.count {
            #expect(abs(wet.left[i] - leftIR[i]) < 1e-4)
            #expect(abs(wet.right[i] - rightIR[i]) < 1e-4)
        }
    }

    @Test("24-bit PCM WAV export writes valid RIFF/WAVE header and exact byte length")
    func wavExport24Bit() throws {
        let ir = StereoImpulseResponse(
            sampleRate: 44100,
            left: [0.0, 0.5, -0.5, 0.25],
            right: [0.0, -0.25, 0.75, -0.1],
            energyWidth: 2,
            energyHeight: 2,
            energyMap: [0, 0, 0, 0],
            directDelayMs: 0.0
        )
        let data = try WAVExporter.encode(ir: ir, bitDepth: .pcm24)
        let header = try WAVExporter.parseHeader(data)
        #expect(header.sampleRate == 44100)
        #expect(header.channels == 2)
        #expect(header.bitsPerSample == 24)
        #expect(header.audioFormat == 1) // PCM
        #expect(header.dataByteCount == 4 * 2 * 3)
        #expect(data.count == 44 + header.dataByteCount)
    }

    @Test("32-bit IEEE Float WAV export round-trips sample values cleanly")
    func wavExport32BitFloat() throws {
        let left: [Float] = [0.0, 0.42, -0.73, 0.125, -0.95]
        let right: [Float] = [0.1, -0.33, 0.88, -0.05, 0.25]
        let ir = StereoImpulseResponse(
            sampleRate: 48000,
            left: left,
            right: right,
            energyWidth: 2,
            energyHeight: 2,
            energyMap: [0, 0, 0, 0],
            directDelayMs: 0.0
        )
        let data = try WAVExporter.encode(ir: ir, bitDepth: .float32)
        let header = try WAVExporter.parseHeader(data)
        #expect(header.sampleRate == 48000)
        #expect(header.channels == 2)
        #expect(header.bitsPerSample == 32)
        #expect(header.audioFormat == 3) // IEEE Float
        let decoded = try WAVExporter.decodeFloat32Stereo(data)
        #expect(decoded.left.count == left.count)
        for i in 0..<left.count {
            #expect(abs(decoded.left[i] - left[i]) < 1e-6)
            #expect(abs(decoded.right[i] - right[i]) < 1e-6)
        }
    }

    @Test("Markdown & JSON report exporters emit complete chamber data")
    func reportExport() throws {
        let ir = StereoImpulseResponse(
            sampleRate: 44100,
            left: [0, 1, -0.4, 0.2, -0.05],
            right: [0, 0.9, -0.3, 0.15, -0.04],
            energyWidth: 2,
            energyHeight: 2,
            energyMap: [0, 0, 0, 0],
            directDelayMs: 12.5
        )
        let metrics = AcousticAnalytics.analyze(ir)
        let md = ReportExporter.markdown(chamberName: "Whispering Gallery", geometry: ChamberPresets.whisperingGallery.geometry, metrics: metrics)
        #expect(md.contains("Whispering Gallery"))
        #expect(md.contains("RT60"))
        #expect(md.contains("C80"))

        let jsonData = try ReportExporter.json(chamberName: "Whispering Gallery", geometry: ChamberPresets.whisperingGallery.geometry, metrics: metrics)
        let jsonString = String(decoding: jsonData, as: UTF8.self)
        #expect(jsonString.contains("Whispering Gallery"))
        #expect(jsonString.contains("rt60Seconds"))
    }
}
