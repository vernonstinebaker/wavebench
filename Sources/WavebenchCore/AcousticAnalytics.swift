import Accelerate
import Foundation

public struct FrequencyBand: Equatable, Codable, Sendable, Identifiable {
    public var id: Int { frequencyHz }
    public let frequencyHz: Int
    public let label: String
    public let magnitudeDB: Float

    public init(frequencyHz: Int, label: String, magnitudeDB: Float) {
        self.frequencyHz = frequencyHz
        self.label = label
        self.magnitudeDB = magnitudeDB
    }
}

public struct AcousticMetrics: Equatable, Codable, Sendable {
    public let rt60Seconds: Double
    public let edtSeconds: Double
    public let clarityC80DB: Double
    public let definitionD50Percent: Double
    public let directToReverbDB: Double
    public let stereoIACC: Double
    public let directDelayMs: Double
    public let peakAmplitude: Float
    public let edcDB: [Float]
    public let frequencyBands: [FrequencyBand]
    public let waveformEnvelope: [Float]
    public let isSilent: Bool

    public static let zero = AcousticMetrics(
        rt60Seconds: 0,
        edtSeconds: 0,
        clarityC80DB: 0,
        definitionD50Percent: 0,
        directToReverbDB: 0,
        stereoIACC: 1.0,
        directDelayMs: 0,
        peakAmplitude: 0,
        edcDB: Array(repeating: -60, count: 120),
        frequencyBands: AcousticAnalytics.standardOneThirdOctaveCenters.map {
            FrequencyBand(frequencyHz: $0.0, label: $0.1, magnitudeDB: -60)
        },
        waveformEnvelope: Array(repeating: 0, count: 160),
        isSilent: true
    )
}

public enum AcousticAnalytics {
    public static let standardOneThirdOctaveCenters: [(Int, String)] = [
        (63, "63"), (80, "80"), (100, "100"), (125, "125"), (160, "160"),
        (200, "200"), (250, "250"), (315, "315"), (400, "400"), (500, "500"),
        (630, "630"), (800, "800"), (1000, "1k"), (1250, "1.25k"), (1600, "1.6k"),
        (2000, "2k"), (2500, "2.5k"), (3150, "3.15k"), (4000, "4k"), (5000, "5k"),
        (6300, "6.3k"), (8000, "8k"), (10000, "10k"), (12500, "12.5k"), (16000, "16k")
    ]

    public static func analyze(_ ir: StereoImpulseResponse) -> AcousticMetrics {
        let count = min(ir.left.count, ir.right.count)
        guard count > 8, ir.sampleRate > 0 else { return .zero }

        // Sum stereo energy for mono decay metrics
        var monoEnergy = [Float](repeating: 0, count: count)
        var leftSq = [Float](repeating: 0, count: count)
        var rightSq = [Float](repeating: 0, count: count)
        vDSP_vsq(ir.left, 1, &leftSq, 1, vDSP_Length(count))
        vDSP_vsq(ir.right, 1, &rightSq, 1, vDSP_Length(count))
        vDSP_vadd(leftSq, 1, rightSq, 1, &monoEnergy, 1, vDSP_Length(count))

        var totalEnergy: Float = 0
        vDSP_sve(monoEnergy, 1, &totalEnergy, vDSP_Length(count))
        if !totalEnergy.isFinite || totalEnergy <= 1e-12 {
            return .zero
        }

        // Direct arrival detection (first sample reaching >= 15% of peak)
        let peak = ir.peakAmplitude
        var directIdx = 0
        if peak > 1e-6 {
            let threshold = peak * 0.15
            for i in 0..<count {
                if max(abs(ir.left[i]), abs(ir.right[i])) >= threshold {
                    directIdx = i
                    break
                }
            }
        }

        // Trim negligible numerical floor below -52 dB relative to peak energy when computing Schroeder EDC
        // so open-field anechoic chambers do not report artificially long RT60 tails.
        let peakSq = monoEnergy.reduce(Float(0)) { max($0, $1) }
        let noiseFloor = peakSq * 1e-5
        var trimmedEnergy = monoEnergy
        for i in 0..<count where trimmedEnergy[i] < noiseFloor {
            trimmedEnergy[i] = 0
        }

        // Schroeder backward-integrated energy decay curve
        var cumulative = [Double](repeating: 0, count: count)
        var running: Double = 0
        for i in stride(from: count - 1, through: 0, by: -1) {
            running += Double(trimmedEnergy[i])
            cumulative[i] = running
        }
        let maxCum = max(cumulative[0], 1e-20)
        var edcFullDB = [Float](repeating: -60, count: count)
        for i in 0..<count {
            let ratio = max(1e-6, cumulative[i] / maxCum)
            edcFullDB[i] = max(-60.0, Float(10.0 * log10(ratio)))
        }

        // Linear regression RT60 (T30: -5 dB to -35 dB, fallback T20: -5 dB to -25 dB, fallback T10)
        let rt60 = estimateDecayTime(edc: edcFullDB, sampleRate: ir.sampleRate, startDB: -5.0, endDB: -35.0, multiplier: 2.0)
            ?? estimateDecayTime(edc: edcFullDB, sampleRate: ir.sampleRate, startDB: -5.0, endDB: -25.0, multiplier: 3.0)
            ?? estimateDecayTime(edc: edcFullDB, sampleRate: ir.sampleRate, startDB: -5.0, endDB: -15.0, multiplier: 6.0)
            ?? 0.05

        let edt = estimateDecayTime(edc: edcFullDB, sampleRate: ir.sampleRate, startDB: 0.0, endDB: -10.0, multiplier: 6.0) ?? rt60

        // Clarity C80, Definition D50, Direct-to-Reverb DRR (relative to direct onset)
        let sr = Double(ir.sampleRate)
        let idx50 = min(count, directIdx + Int(0.050 * sr))
        let idx80 = min(count, directIdx + Int(0.080 * sr))
        let idxDirectEnd = min(count, directIdx + max(16, Int(0.004 * sr)))

        let e50 = sumRange(monoEnergy, start: directIdx, end: idx50)
        let e80Early = sumRange(monoEnergy, start: directIdx, end: idx80)
        let e80Late = max(1e-12, sumRange(monoEnergy, start: idx80, end: count))
        let eDirect = max(1e-12, sumRange(monoEnergy, start: max(0, directIdx - 16), end: idxDirectEnd))
        let eReverb = max(1e-12, sumRange(monoEnergy, start: idxDirectEnd, end: count))
        let eFromDirect = max(1e-12, sumRange(monoEnergy, start: directIdx, end: count))

        let c80 = clampFinite(10.0 * log10(max(1e-12, e80Early) / e80Late), min: -30, max: 45)
        let d50 = clampFinite((e50 / eFromDirect) * 100.0, min: 0, max: 100)
        let drr = clampFinite(10.0 * log10(eDirect / eReverb), min: -30, max: 45)

        // Interaural Cross-Correlation (early 80 ms zero-lag & short +/- 1 ms lag search)
        let iacc = computeIACC(left: ir.left, right: ir.right, start: directIdx, length: max(32, idx80 - directIdx), sampleRate: ir.sampleRate)

        // Downsampled Schroeder curve (160 points) for crisp plotting
        let edcPoints = downsampleCurve(edcFullDB, targetCount: 160)

        // Waveform envelope (200 signed min/max alternating or abs peaks for dock plot)
        let envPoints = downsamplePeakEnvelope(left: ir.left, right: ir.right, targetCount: 200)

        // 1/3-octave magnitude spectrum via Accelerate vDSP FFT
        let bands = computeSpectrumBands(left: ir.left, right: ir.right, sampleRate: ir.sampleRate)

        return AcousticMetrics(
            rt60Seconds: clampFinite(rt60, min: 0.01, max: 15.0),
            edtSeconds: clampFinite(edt, min: 0.01, max: 15.0),
            clarityC80DB: c80,
            definitionD50Percent: d50,
            directToReverbDB: drr,
            stereoIACC: clampFinite(iacc, min: 0.0, max: 1.0),
            directDelayMs: ir.directDelayMs,
            peakAmplitude: peak,
            edcDB: edcPoints,
            frequencyBands: bands,
            waveformEnvelope: envPoints,
            isSilent: false
        )
    }

    private static func estimateDecayTime(
        edc: [Float],
        sampleRate: Int,
        startDB: Float,
        endDB: Float,
        multiplier: Double
    ) -> Double? {
        guard let iStart = edc.firstIndex(where: { $0 <= startDB }),
              let iEnd = edc.firstIndex(where: { $0 <= endDB }),
              iEnd > iStart + 8 else {
            return nil
        }

        // Least-squares slope over [iStart, iEnd]
        let step = max(1, (iEnd - iStart) / 512)
        var n: Double = 0
        var sumT: Double = 0
        var sumY: Double = 0
        var sumTT: Double = 0
        var sumTY: Double = 0
        let invSR = 1.0 / Double(sampleRate)

        var i = iStart
        while i <= iEnd {
            let t = Double(i) * invSR
            let y = Double(edc[i])
            sumT += t
            sumY += y
            sumTT += t * t
            sumTY += t * y
            n += 1
            i += step
        }

        let denom = n * sumTT - sumT * sumT
        guard abs(denom) > 1e-12 else { return nil }
        let slope = (n * sumTY - sumT * sumY) / denom // dB per second
        guard slope < -0.5 else { return nil }
        let span = Double(startDB - endDB)
        return (span / -slope) * multiplier
    }

    private static func computeIACC(left: [Float], right: [Float], start: Int, length: Int, sampleRate: Int) -> Double {
        let count = min(left.count, right.count)
        let end = min(count, start + length)
        guard end > start + 4 else { return 1.0 }
        let maxLag = max(1, Int(0.001 * Double(sampleRate)))

        var normL: Double = 0
        var normR: Double = 0
        for i in start..<end {
            normL += Double(left[i] * left[i])
            normR += Double(right[i] * right[i])
        }
        let denom = sqrt(normL * normR)
        guard denom > 1e-12 else { return 1.0 }

        var maxCorr: Double = 0
        for lag in -maxLag...maxLag {
            var sum: Double = 0
            for i in start..<end {
                let j = i + lag
                if j >= 0 && j < count {
                    sum += Double(left[i] * right[j])
                }
            }
            maxCorr = max(maxCorr, abs(sum) / denom)
        }
        return min(1.0, maxCorr)
    }

    private static func computeSpectrumBands(left: [Float], right: [Float], sampleRate: Int) -> [FrequencyBand] {
        let fftLength = 8192
        let log2n = vDSP_Length(13) // 2^13 = 8192
        guard let fft = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2)) else {
            return standardOneThirdOctaveCenters.map { FrequencyBand(frequencyHz: $0.0, label: $0.1, magnitudeDB: -60) }
        }
        defer { vDSP_destroy_fftsetup(fft) }

        var mono = [Float](repeating: 0, count: fftLength)
        let copyCount = min(fftLength, min(left.count, right.count))
        for i in 0..<copyCount {
            mono[i] = 0.5 * (left[i] + right[i])
        }

        // Hann window over valid region reduces spectral leakage
        if copyCount > 16 {
            var window = [Float](repeating: 0, count: copyCount)
            vDSP_hann_window(&window, vDSP_Length(copyCount), Int32(vDSP_HANN_NORM))
            vDSP_vmul(mono, 1, window, 1, &mono, 1, vDSP_Length(copyCount))
        }

        var real = [Float](repeating: 0, count: fftLength / 2)
        var imag = [Float](repeating: 0, count: fftLength / 2)
        real.withUnsafeMutableBufferPointer { rPtr in
            imag.withUnsafeMutableBufferPointer { iPtr in
                var split = DSPSplitComplex(realp: rPtr.baseAddress!, imagp: iPtr.baseAddress!)
                mono.withUnsafeBytes { rawBytes in
                    let complexPtr = rawBytes.bindMemory(to: DSPComplex.self)
                    vDSP_ctoz(complexPtr.baseAddress!, 2, &split, 1, vDSP_Length(fftLength / 2))
                }
                vDSP_fft_zrip(fft, &split, 1, log2n, FFTDirection(FFT_FORWARD))
            }
        }

        var mags = [Float](repeating: 0, count: fftLength / 2)
        real.withUnsafeMutableBufferPointer { rPtr in
            imag.withUnsafeMutableBufferPointer { iPtr in
                var split = DSPSplitComplex(realp: rPtr.baseAddress!, imagp: iPtr.baseAddress!)
                vDSP_zvmags(&split, 1, &mags, 1, vDSP_Length(fftLength / 2))
            }
        }

        let binHz = Double(sampleRate) / Double(fftLength)
        let halfFactor = pow(2.0, 1.0 / 6.0)
        var rawBandDB = [Float]()
        var maxDB: Float = -120

        for (center, _) in standardOneThirdOctaveCenters {
            let fLow = Double(center) / halfFactor
            let fHigh = Double(center) * halfFactor
            // Guard against bands above Nyquist (e.g. 22.05 kHz IRs)
            if fLow >= Double(sampleRate) * 0.5 {
                rawBandDB.append(-120)
                continue
            }
            let bLow = max(1, min(mags.count - 1, Int(floor(fLow / binHz))))
            let bHigh = min(mags.count - 1, max(bLow, Int(ceil(fHigh / binHz))))
            var sum: Double = 0
            for b in bLow...bHigh { sum += Double(mags[b]) }
            let avg = sum / Double(bHigh - bLow + 1)
            let db = Float(10.0 * log10(max(1e-12, avg)))
            rawBandDB.append(db)
            if db > maxDB { maxDB = db }
        }

        // Normalize so peak band reads 0 dB (range -48 dB .. 0 dB)
        return zip(standardOneThirdOctaveCenters, rawBandDB).map { entry, db in
            let normalized = max(-48.0, min(0.0, db - maxDB))
            return FrequencyBand(frequencyHz: entry.0, label: entry.1, magnitudeDB: normalized.isFinite ? normalized : -48)
        }
    }

    private static func sumRange(_ values: [Float], start: Int, end: Int) -> Double {
        let s = max(0, start)
        let e = min(values.count, end)
        guard e > s else { return 0 }
        var sum: Double = 0
        for i in s..<e { sum += Double(values[i]) }
        return sum
    }

    private static func downsampleCurve(_ values: [Float], targetCount: Int) -> [Float] {
        guard !values.isEmpty else { return Array(repeating: -60, count: targetCount) }
        var out = [Float](repeating: -60, count: targetCount)
        let last = values.count - 1
        for i in 0..<targetCount {
            let idx = min(last, Int((Double(i) / Double(max(1, targetCount - 1)) * Double(last)).rounded()))
            out[i] = values[idx].isFinite ? values[idx] : -60
        }
        return out
    }

    private static func downsamplePeakEnvelope(left: [Float], right: [Float], targetCount: Int) -> [Float] {
        let count = min(left.count, right.count)
        guard count > 0 else { return Array(repeating: 0, count: targetCount) }
        var out = [Float](repeating: 0, count: targetCount)
        let bucket = max(1, count / targetCount)
        for i in 0..<targetCount {
            let start = min(count - 1, i * bucket)
            let end = min(count, start + bucket)
            var peak: Float = 0
            for j in start..<end {
                let v = max(abs(left[j]), abs(right[j]))
                if v > peak { peak = v }
            }
            out[i] = peak.isFinite ? peak : 0
        }
        return out
    }

    private static func clampFinite(_ v: Double, min lo: Double, max hi: Double) -> Double {
        guard v.isFinite else { return lo }
        return Swift.max(lo, Swift.min(hi, v))
    }
}
