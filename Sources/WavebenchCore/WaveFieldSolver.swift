import Foundation

public struct StereoImpulseResponse: Equatable, Sendable {
    public let sampleRate: Int
    public let left: [Float]
    public let right: [Float]
    public let energyWidth: Int
    public let energyHeight: Int
    public let energyMap: [Float]
    public let directDelayMs: Double

    public init(
        sampleRate: Int,
        left: [Float],
        right: [Float],
        energyWidth: Int,
        energyHeight: Int,
        energyMap: [Float],
        directDelayMs: Double
    ) {
        self.sampleRate = sampleRate
        self.left = left
        self.right = right
        self.energyWidth = energyWidth
        self.energyHeight = energyHeight
        self.energyMap = energyMap
        self.directDelayMs = directDelayMs
    }

    public var durationSeconds: Double {
        guard sampleRate > 0 else { return 0 }
        return Double(left.count) / Double(sampleRate)
    }

    public var peakAmplitude: Float {
        let pL = left.reduce(Float(0)) { max($0, abs($1)) }
        let pR = right.reduce(Float(0)) { max($0, abs($1)) }
        return max(pL, pR)
    }
}

/// CPU reference 2D FDTD scalar acoustic wave-equation solver.
/// Uses the same CFL constants, PML sponge thickness, and material impedance gains as `WaveField.metal`.
public struct WaveFieldSolver: Sendable {
    public static let courantSquared: Float = 0.42
    public static let pmlWidth: Int = 20
    public static let pmlMaxSigma: Float = 0.42

    public let geometry: ChamberGeometry
    public private(set) var current: [Float]
    public private(set) var previous: [Float]
    public private(set) var next: [Float]
    public private(set) var energyMap: [Float]
    private let damping: [Float]
    private let cells: [UInt8]
    public private(set) var stepCount: Int = 0

    /// Physical duration represented by one FDTD timestep (seconds).
    public var timeStepSeconds: Double {
        let courant = sqrt(Double(Self.courantSquared))
        return courant * geometry.cellSizeMeters / ChamberGeometry.speedOfSoundMetersPerSec
    }

    /// Internal native sample rate of the grid (Hz).
    public var nativeSampleRateHz: Double {
        1.0 / timeStepSeconds
    }

    public init(geometry: ChamberGeometry) {
        self.geometry = geometry
        let count = geometry.width * geometry.height
        self.current = Array(repeating: 0, count: count)
        self.previous = Array(repeating: 0, count: count)
        self.next = Array(repeating: 0, count: count)
        self.energyMap = Array(repeating: 0, count: count)
        self.cells = geometry.cells
        self.damping = Self.buildDampingField(geometry: geometry)
    }

    /// Builds a combined per-cell velocity-damping coefficient map `σ` (`0.0` = lossless air, higher = stronger absorption)
    /// incorporating the outer cubic sponge layer and porous interior materials (`foam`, `velvet`).
    public static func buildDampingField(geometry: ChamberGeometry) -> [Float] {
        let w = geometry.width
        let h = geometry.height
        var map = [Float](repeating: 0.0, count: w * h)
        let pml = Float(pmlWidth)
        for y in 0..<h {
            let dyEdge = min(Float(y), Float(h - 1 - y))
            let sy = dyEdge < pml ? (pml - dyEdge) / pml : 0
            for x in 0..<w {
                let dxEdge = min(Float(x), Float(w - 1 - x))
                let sx = dxEdge < pml ? (pml - dxEdge) / pml : 0
                let s = max(sx, sy)
                // Smooth cubic velocity-damping ramp suppresses oblique reflections without impedance shock
                let pmlSigma = s * s * s * pmlMaxSigma
                let idx = y * w + x
                let mat = AcousticMaterial(rawValue: geometry.cells[idx]) ?? .air
                let matSigma: Float
                switch mat {
                case .foam: matSigma = 0.55
                case .velvet: matSigma = 1.15
                default: matSigma = 0.0
                }
                map[idx] = max(pmlSigma, matSigma)
            }
        }
        return map
    }

    /// Injects a smooth band-limited Gaussian pulse at a fractional grid position.
    public mutating func injectRickerPulse(at point: Vec2, amplitude: Float = 1.0, sigmaCells: Float = 1.6) {
        let w = geometry.width
        let h = geometry.height
        let radius = Int(ceil(sigmaCells * 3.0))
        let cx = Int(point.x.rounded())
        let cy = Int(point.y.rounded())
        let invTwoSigma2 = 1.0 / (2.0 * sigmaCells * sigmaCells)

        for y in max(1, cy - radius)...min(h - 2, cy + radius) {
            let dy = Float(Double(y) - point.y)
            for x in max(1, cx - radius)...min(w - 2, cx + radius) {
                let dx = Float(Double(x) - point.x)
                let idx = y * w + x
                let mat = AcousticMaterial(rawValue: cells[idx]) ?? .air
                if mat.isReflectiveWall { continue }
                let g = exp(-(dx * dx + dy * dy) * invTwoSigma2)
                current[idx] += amplitude * g
            }
        }
    }

    /// Advances the 2D FDTD wave field by one CFL-stable timestep.
    public mutating func step() {
        let w = geometry.width
        let h = geometry.height
        let c2 = Self.courantSquared

        current.withUnsafeBufferPointer { cur in
            previous.withUnsafeBufferPointer { prev in
                cells.withUnsafeBufferPointer { matBuf in
                    damping.withUnsafeBufferPointer { dampBuf in
                        next.withUnsafeMutableBufferPointer { nxt in
                            energyMap.withUnsafeMutableBufferPointer { eBuf in
                                for y in 1..<(h - 1) {
                                    let row = y * w
                                    for x in 1..<(w - 1) {
                                        let idx = row + x
                                        let mat = AcousticMaterial(rawValue: matBuf[idx]) ?? .air
                                        if mat.isReflectiveWall {
                                            nxt[idx] = 0
                                            continue
                                        }

                                        let pC = cur[idx]
                                        // Neumann-like impedance boundary: if a neighbor is a reflective wall,
                                        // substitute the damped center pressure so sound reflects cleanly with material loss.
                                        func neighborPressure(_ nIdx: Int) -> Float {
                                            let nMat = AcousticMaterial(rawValue: matBuf[nIdx]) ?? .air
                                            if nMat.isReflectiveWall {
                                                return pC * nMat.boundaryReflectionGain
                                            }
                                            return cur[nIdx]
                                        }

                                        let laplacian =
                                            neighborPressure(idx - 1) +
                                            neighborPressure(idx + 1) +
                                            neighborPressure(idx - w) +
                                            neighborPressure(idx + w) -
                                            4.0 * pC

                                        // Velocity-proportional damping σ (damps ∂p/∂t cleanly with minimal impedance reflection)
                                        let sigma = dampBuf[idx]
                                        var pNext = ((2.0 * pC - prev[idx] * (1.0 - sigma) + c2 * laplacian) / (1.0 + sigma)) * 0.9996

                                        // Additional damping when touching reflective wall faces
                                        var edgeGain: Float = 1.0
                                        if let lm = AcousticMaterial(rawValue: matBuf[idx - 1]), lm.isReflectiveWall { edgeGain *= lm.boundaryReflectionGain }
                                        if let rm = AcousticMaterial(rawValue: matBuf[idx + 1]), rm.isReflectiveWall { edgeGain *= rm.boundaryReflectionGain }
                                        if let um = AcousticMaterial(rawValue: matBuf[idx - w]), um.isReflectiveWall { edgeGain *= um.boundaryReflectionGain }
                                        if let dm = AcousticMaterial(rawValue: matBuf[idx + w]), dm.isReflectiveWall { edgeGain *= dm.boundaryReflectionGain }
                                        if edgeGain < 1.0 {
                                            pNext *= sqrt(edgeGain)
                                        }

                                        // Guard against rare numerical spikes from malformed edits
                                        if !pNext.isFinite {
                                            pNext = 0
                                        } else if pNext > 8.0 {
                                            pNext = 8.0
                                        } else if pNext < -8.0 {
                                            pNext = -8.0
                                        }

                                        nxt[idx] = pNext
                                        eBuf[idx] += pNext * pNext
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        swap(&previous, &current)
        swap(&current, &next)
        applyMurABC()
        stepCount += 1
    }

    /// 1st-order Mur Absorbing Boundary Condition on all 4 outer grid edges.
    /// Lets outgoing waves exit the open chamber cleanly with minimal reflection.
    private mutating func applyMurABC() {
        let w = geometry.width
        let h = geometry.height
        let courant = sqrt(Self.courantSquared)
        let coeff = (courant - 1.0) / (courant + 1.0)
        // `current` holds n+1, `previous` holds n
        for x in 1..<(w - 1) {
            current[x] = previous[w + x] + coeff * (current[w + x] - previous[x])
            let b = (h - 1) * w + x
            let bi = (h - 2) * w + x
            current[b] = previous[bi] + coeff * (current[bi] - previous[b])
        }
        for y in 1..<(h - 1) {
            let l = y * w
            current[l] = previous[l + 1] + coeff * (current[l + 1] - previous[l])
            let r = y * w + (w - 1)
            current[r] = previous[r - 1] + coeff * (current[r - 1] - previous[r])
        }
        current[0] = 0.5 * (current[1] + current[w])
        current[w - 1] = 0.5 * (current[w - 2] + current[2 * w - 1])
        current[(h - 1) * w] = 0.5 * (current[(h - 2) * w] + current[(h - 1) * w + 1])
        current[h * w - 1] = 0.5 * (current[h * w - 2] + current[(h - 1) * w - 1])
    }

    /// Bilinear pressure read at a fractional grid coordinate.
    public func samplePressure(at point: Vec2) -> Float {
        let x0 = max(0, min(geometry.width - 2, Int(floor(point.x))))
        let y0 = max(0, min(geometry.height - 2, Int(floor(point.y))))
        let fx = Float(point.x - Double(x0))
        let fy = Float(point.y - Double(y0))

        let row0 = y0 * geometry.width
        let row1 = (y0 + 1) * geometry.width
        let v00 = current[row0 + x0]
        let v10 = current[row0 + x0 + 1]
        let v01 = current[row1 + x0]
        let v11 = current[row1 + x0 + 1]

        let top = v00 + (v10 - v00) * fx
        let bot = v01 + (v11 - v01) * fx
        return top + (bot - top) * fy
    }

    /// Runs the 2D FDTD grid cleanly to bake a stereo impulse response resampled to `sampleRate`.
    public static func bakeImpulseResponse(
        geometry: ChamberGeometry,
        durationSeconds: Double = 1.2,
        sampleRate: Int = 44100
    ) -> StereoImpulseResponse {
        var solver = WaveFieldSolver(geometry: geometry)
        let dt = solver.timeStepSeconds
        let totalSteps = max(64, Int(ceil(durationSeconds / dt)))
        let src = geometry.source
        let micL = geometry.leftMicPosition
        let micR = geometry.rightMicPosition

        var rawL = [Float]()
        var rawR = [Float]()
        rawL.reserveCapacity(totalSteps)
        rawR.reserveCapacity(totalSteps)

        // Smooth Ricker-wavelet temporal excitation avoids DC drift and high-frequency grid dispersion
        let excitationSteps = 18
        for n in 0..<totalSteps {
            if n < excitationSteps {
                let t = Float(n - 8) / 2.6
                let ricker = (1.0 - 2.0 * t * t) * exp(-t * t)
                solver.injectRickerPulse(at: src, amplitude: ricker * 0.92, sigmaCells: 1.25)
            }
            solver.step()
            rawL.append(solver.samplePressure(at: micL))
            rawR.append(solver.samplePressure(at: micR))
        }

        // Remove DC offset and 2D scalar Green's function sub-audible tail wake
        removeDC(&rawL)
        removeDC(&rawR)
        applyFirstOrderHighPass(&rawL, alpha: 0.96)
        applyFirstOrderHighPass(&rawR, alpha: 0.96)

        // Resample to target audio sample rate using cubic Hermite / linear interpolation
        let targetCount = max(64, Int((durationSeconds * Double(sampleRate)).rounded()))
        var outL = resample(rawL, fromRate: 1.0 / dt, toRate: Double(sampleRate), count: targetCount)
        var outR = resample(rawR, fromRate: 1.0 / dt, toRate: Double(sampleRate), count: targetCount)

        // Softly fade final 40 ms to zero to eliminate export clicks
        let fadeSamples = min(outL.count / 4, Int(0.04 * Double(sampleRate)))
        if fadeSamples > 1 {
            let start = outL.count - fadeSamples
            for i in 0..<fadeSamples {
                let w = 0.5 * (1.0 + cos(Float(i) / Float(fadeSamples - 1) * .pi))
                outL[start + i] *= w
                outR[start + i] *= w
            }
        }

        // Peak normalize safely if audible
        let peakL = outL.reduce(Float(0)) { max($0, abs($1)) }
        let peakR = outR.reduce(Float(0)) { max($0, abs($1)) }
        let peak = max(peakL, peakR)
        if peak > 1e-6 {
            let scale = min(200.0, 0.92 / peak)
            for i in 0..<outL.count {
                outL[i] *= scale
                outR[i] *= scale
            }
        }

        // Normalize energy map (log-compressed 0...1 for visualization)
        var normEnergy = solver.energyMap
        let maxE = normEnergy.reduce(Float(0)) { max($0, $1) }
        if maxE > 1e-12 {
            let invMax = 1.0 / log1p(maxE * 8.0)
            for i in 0..<normEnergy.count {
                normEnergy[i] = log1p(max(0, normEnergy[i]) * 8.0) * invMax
            }
        }

        return StereoImpulseResponse(
            sampleRate: sampleRate,
            left: outL,
            right: outR,
            energyWidth: geometry.width,
            energyHeight: geometry.height,
            energyMap: normEnergy,
            directDelayMs: geometry.directDelayMilliseconds
        )
    }

    private static func removeDC(_ samples: inout [Float]) {
        guard !samples.isEmpty else { return }
        var sum: Double = 0
        for s in samples { sum += Double(s) }
        let mean = Float(sum / Double(samples.count))
        for i in 0..<samples.count { samples[i] -= mean }
    }

    private static func applyFirstOrderHighPass(_ samples: inout [Float], alpha: Float) {
        guard samples.count > 1 else { return }
        var prevX: Float = samples[0]
        var prevY: Float = 0
        for i in 0..<samples.count {
            let x = samples[i]
            let y = alpha * (prevY + x - prevX)
            samples[i] = y
            prevX = x
            prevY = y
        }
    }

    private static func resample(_ input: [Float], fromRate: Double, toRate: Double, count: Int) -> [Float] {
        guard input.count > 1 else { return Array(repeating: 0, count: count) }
        let ratio = fromRate / toRate
        var output = [Float](repeating: 0, count: count)
        let last = input.count - 1
        for i in 0..<count {
            let pos = Double(i) * ratio
            let idx = Int(floor(pos))
            if idx >= last {
                output[i] = input[last]
            } else if idx < 0 {
                output[i] = input[0]
            } else {
                let frac = Float(pos - Double(idx))
                let s0 = input[max(0, idx - 1)]
                let s1 = input[idx]
                let s2 = input[idx + 1]
                let s3 = input[min(last, idx + 2)]
                // Catmull-Rom cubic interpolation for smooth waveform reconstruction
                let a0 = -0.5 * s0 + 1.5 * s1 - 1.5 * s2 + 0.5 * s3
                let a1 = s0 - 2.5 * s1 + 2.0 * s2 - 0.5 * s3
                let a2 = -0.5 * s0 + 0.5 * s2
                let a3 = s1
                let val = ((a0 * frac + a1) * frac + a2) * frac + a3
                output[i] = val.isFinite ? val : 0
            }
        }
        return output
    }
}
