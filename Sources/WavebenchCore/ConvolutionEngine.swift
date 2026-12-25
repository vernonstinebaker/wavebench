import Accelerate
import Foundation

public struct StereoAudioBuffer: Equatable, Sendable {
    public let sampleRate: Int
    public let left: [Float]
    public let right: [Float]

    public init(sampleRate: Int, left: [Float], right: [Float]) {
        self.sampleRate = sampleRate
        self.left = left
        self.right = right
    }

    public var frameCount: Int { min(left.count, right.count) }
}

public enum ConvolutionEngine {
    /// Linearly convolves a mono dry signal with a stereo Impulse Response via `Accelerate`/`vDSP`.
    public static func convolve(
        dry: [Float],
        ir: StereoImpulseResponse,
        wetMix: Float = 0.65,
        normalizePeak: Bool = true
    ) -> StereoAudioBuffer {
        guard !dry.isEmpty, !ir.left.isEmpty, !ir.right.isEmpty else {
            return StereoAudioBuffer(sampleRate: ir.sampleRate, left: dry, right: dry)
        }

        let wetL = convolve1D(signal: dry, kernel: ir.left)
        let wetR = convolve1D(signal: dry, kernel: ir.right)
        let outCount = max(wetL.count, wetR.count)

        let mix = max(0.0, min(1.0, wetMix))
        let dryGain = cos(mix * .pi * 0.5)
        let wetGain = sin(mix * .pi * 0.5)

        // When normalizing for audition playback, match wet peak to dry peak before mixing
        // so room reverb tails are clearly audible alongside short transients.
        var wetScale: Float = 1.0
        if normalizePeak {
            let dryPeak = dry.reduce(Float(0)) { max($0, abs($1)) }
            let wetPeakL = wetL.reduce(Float(0)) { max($0, abs($1)) }
            let wetPeakR = wetR.reduce(Float(0)) { max($0, abs($1)) }
            let wetPeak = max(wetPeakL, wetPeakR)
            if wetPeak > 1e-6 && dryPeak > 1e-6 {
                wetScale = dryPeak / wetPeak
            }
        }

        var outL = [Float](repeating: 0, count: outCount)
        var outR = [Float](repeating: 0, count: outCount)

        for i in 0..<outCount {
            let d = i < dry.count ? dry[i] : 0
            let wl = (i < wetL.count ? wetL[i] : 0) * wetScale
            let wr = (i < wetR.count ? wetR[i] : 0) * wetScale
            outL[i] = d * dryGain + wl * wetGain
            outR[i] = d * dryGain + wr * wetGain
        }

        if normalizePeak {
            let peakL = outL.reduce(Float(0)) { max($0, abs($1)) }
            let peakR = outR.reduce(Float(0)) { max($0, abs($1)) }
            let peak = max(peakL, peakR)
            if peak > 1e-6 {
                let norm = 1.0 / peak
                let drive: Float = 1.35
                let invTanhDrive = 0.94 / tanh(drive)
                for i in 0..<outCount {
                    outL[i] = tanh(outL[i] * norm * drive) * invTanhDrive
                    outR[i] = tanh(outR[i] * norm * drive) * invTanhDrive
                }
            }
        }

        return StereoAudioBuffer(sampleRate: ir.sampleRate, left: outL, right: outR)
    }

    private static func convolve1D(signal: [Float], kernel: [Float]) -> [Float] {
        let outLen = signal.count + kernel.count - 1
        guard outLen > 0 else { return [] }

        // Direct vDSP convolution for short inputs; power-of-two FFT convolution for longer studio IRs
        if signal.count * kernel.count <= 262_144 {
            var padded = [Float](repeating: 0, count: signal.count + 2 * (kernel.count - 1))
            let offset = kernel.count - 1
            for i in 0..<signal.count { padded[offset + i] = signal[i] }
            let revKernel = Array(kernel.reversed())
            var result = [Float](repeating: 0, count: outLen)
            vDSP_conv(padded, 1, revKernel, 1, &result, 1, vDSP_Length(outLen), vDSP_Length(kernel.count))
            return result
        }

        var fftLen = 1
        var log2n: vDSP_Length = 0
        while fftLen < outLen {
            fftLen <<= 1
            log2n += 1
        }
        guard let fft = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2)) else {
            return []
        }
        defer { vDSP_destroy_fftsetup(fft) }

        let half = fftLen / 2
        var sR = [Float](repeating: 0, count: half)
        var sI = [Float](repeating: 0, count: half)
        var kR = [Float](repeating: 0, count: half)
        var kI = [Float](repeating: 0, count: half)
        var oR = [Float](repeating: 0, count: half)
        var oI = [Float](repeating: 0, count: half)

        var sigPad = [Float](repeating: 0, count: fftLen)
        var kerPad = [Float](repeating: 0, count: fftLen)
        sigPad.replaceSubrange(0..<signal.count, with: signal)
        kerPad.replaceSubrange(0..<kernel.count, with: kernel)

        sR.withUnsafeMutableBufferPointer { sRp in
            sI.withUnsafeMutableBufferPointer { sIp in
                var sSplit = DSPSplitComplex(realp: sRp.baseAddress!, imagp: sIp.baseAddress!)
                sigPad.withUnsafeBytes {
                    vDSP_ctoz($0.bindMemory(to: DSPComplex.self).baseAddress!, 2, &sSplit, 1, vDSP_Length(half))
                }
                vDSP_fft_zrip(fft, &sSplit, 1, log2n, FFTDirection(FFT_FORWARD))

                kR.withUnsafeMutableBufferPointer { kRp in
                    kI.withUnsafeMutableBufferPointer { kIp in
                        var kSplit = DSPSplitComplex(realp: kRp.baseAddress!, imagp: kIp.baseAddress!)
                        kerPad.withUnsafeBytes {
                            vDSP_ctoz($0.bindMemory(to: DSPComplex.self).baseAddress!, 2, &kSplit, 1, vDSP_Length(half))
                        }
                        vDSP_fft_zrip(fft, &kSplit, 1, log2n, FFTDirection(FFT_FORWARD))

                        oR.withUnsafeMutableBufferPointer { oRp in
                            oI.withUnsafeMutableBufferPointer { oIp in
                                var oSplit = DSPSplitComplex(realp: oRp.baseAddress!, imagp: oIp.baseAddress!)
                                vDSP_zvmul(&sSplit, 1, &kSplit, 1, &oSplit, 1, vDSP_Length(half), 1)
                                // Handle packed real DC (index 0 real) and Nyquist (index 0 imag) separately
                                oRp[0] = sRp[0] * kRp[0]
                                oIp[0] = sIp[0] * kIp[0]
                                vDSP_fft_zrip(fft, &oSplit, 1, log2n, FFTDirection(FFT_INVERSE))
                            }
                        }
                    }
                }
            }
        }

        var unpacked = [Float](repeating: 0, count: fftLen)
        oR.withUnsafeMutableBufferPointer { oRp in
            oI.withUnsafeMutableBufferPointer { oIp in
                var oSplit = DSPSplitComplex(realp: oRp.baseAddress!, imagp: oIp.baseAddress!)
                unpacked.withUnsafeMutableBytes {
                    vDSP_ztoc(&oSplit, 1, $0.bindMemory(to: DSPComplex.self).baseAddress!, 2, vDSP_Length(half))
                }
            }
        }

        // Apple vDSP forward+inverse real FFT scale factor is 2 * N
        var scale = 1.0 / Float(2 * fftLen)
        vDSP_vsmul(unpacked, 1, &scale, &unpacked, 1, vDSP_Length(outLen))
        return Array(unpacked.prefix(outLen))
    }
}
