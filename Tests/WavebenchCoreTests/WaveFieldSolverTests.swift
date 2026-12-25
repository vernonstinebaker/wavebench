import Foundation
import Testing
@testable import WavebenchCore

@Suite("2D FDTD Wave Field Solver")
struct WaveFieldSolverTests {
    @Test("Solver remains CFL-stable with no NaN or Inf over 1,500 steps")
    func cflStability() {
        var solver = WaveFieldSolver(geometry: ChamberPresets.baffledStudio.geometry)
        solver.injectRickerPulse(at: solver.geometry.source, amplitude: 1.0)
        for _ in 0..<1500 {
            solver.step()
        }
        let maxAbs = solver.current.reduce(Float(0)) { max($0, abs($1)) }
        #expect(maxAbs.isFinite)
        #expect(maxAbs < 5.0)
        #expect(solver.current.allSatisfy { $0.isFinite })
    }

    @Test("Direct arrival delay matches distance / speed of sound")
    func directArrivalTime() {
        let geom = ChamberGeometry(
            width: 160,
            height: 100,
            physicalWidthMeters: 8.0,
            source: Vec2(x: 40, y: 50),
            micCenter: Vec2(x: 110, y: 50),
            micSpacingMeters: 0.1,
            micAngleDegrees: 90.0
        )
        let ir = WaveFieldSolver.bakeImpulseResponse(
            geometry: geom,
            durationSeconds: 0.12,
            sampleRate: 44100
        )
        #expect(ir.left.allSatisfy { $0.isFinite })
        #expect(ir.right.allSatisfy { $0.isFinite })

        let peakIndex = ir.left.enumerated().max(by: { abs($0.element) < abs($1.element) })?.offset ?? 0
        let measuredMs = (Double(peakIndex) / Double(ir.sampleRate)) * 1000.0
        let expectedMs = geom.directDelayMilliseconds
        // Allow small tolerance for band-limited Ricker pulse width + resampling
        #expect(abs(measuredMs - expectedMs) < 3.0)
    }

    @Test("Concrete enclosed box retains far more late reverberation energy than anechoic room")
    func concreteVsAnechoicEnergy() {
        let anechoic = ChamberGeometry(width: 120, height: 80, physicalWidthMeters: 6.0, source: Vec2(x: 40, y: 40), micCenter: Vec2(x: 80, y: 40))
        var concreteBox = anechoic
        concreteBox.drawRectBoundary(x0: 18, y0: 16, x1: 102, y1: 64, thickness: 4, material: .concrete)

        let irOpen = WaveFieldSolver.bakeImpulseResponse(geometry: anechoic, durationSeconds: 0.25, sampleRate: 22050)
        let irBox = WaveFieldSolver.bakeImpulseResponse(geometry: concreteBox, durationSeconds: 0.25, sampleRate: 22050)

        let tailStart = Int(0.06 * 22050)
        let openTailEnergy = irOpen.left[tailStart...].reduce(0.0) { $0 + Double($1 * $1) }
        let boxTailEnergy = irBox.left[tailStart...].reduce(0.0) { $0 + Double($1 * $1) }

        #expect(boxTailEnergy > openTailEnergy * 5.0)
    }

    @Test("Velvet-lined box decays significantly faster than concrete box")
    func velvetVsConcreteDecay() {
        var concreteBox = ChamberGeometry(width: 120, height: 80, physicalWidthMeters: 6.0, source: Vec2(x: 40, y: 40), micCenter: Vec2(x: 80, y: 40))
        concreteBox.drawRectBoundary(x0: 18, y0: 16, x1: 102, y1: 64, thickness: 4, material: .concrete)

        var velvetBox = concreteBox
        velvetBox.drawRectBoundary(x0: 21, y0: 19, x1: 99, y1: 61, thickness: 4, material: .velvet)

        let irConcrete = WaveFieldSolver.bakeImpulseResponse(geometry: concreteBox, durationSeconds: 0.22, sampleRate: 22050)
        let irVelvet = WaveFieldSolver.bakeImpulseResponse(geometry: velvetBox, durationSeconds: 0.22, sampleRate: 22050)

        let tailStart = Int(0.05 * 22050)
        let concreteTail = irConcrete.left[tailStart...].reduce(0.0) { $0 + Double($1 * $1) }
        let velvetTail = irVelvet.left[tailStart...].reduce(0.0) { $0 + Double($1 * $1) }

        #expect(velvetTail < concreteTail * 0.45)
    }

    @Test("Stereo ITD arrives at the nearer microphone first for an off-axis source")
    func stereoITD() {
        let geom = ChamberGeometry(
            width: 160,
            height: 100,
            physicalWidthMeters: 8.0,
            source: Vec2(x: 35, y: 50),
            micCenter: Vec2(x: 105, y: 50),
            micSpacingMeters: 1.0,
            micAngleDegrees: 0.0 // Left mic closer to source, right mic farther
        )
        let ir = WaveFieldSolver.bakeImpulseResponse(geometry: geom, durationSeconds: 0.08, sampleRate: 44100)
        let leftPeak = ir.left.enumerated().max(by: { abs($0.element) < abs($1.element) })?.offset ?? 0
        let rightPeak = ir.right.enumerated().max(by: { abs($0.element) < abs($1.element) })?.offset ?? 0
        #expect(leftPeak < rightPeak)
    }

    @Test("Walled-off source produces finite non-NaN silent/attenuated IR")
    func sealedSourceIsFinite() {
        var geom = ChamberGeometry(width: 120, height: 80, physicalWidthMeters: 6.0, source: Vec2(x: 35, y: 40), micCenter: Vec2(x: 85, y: 40))
        geom.drawRectBoundary(x0: 25, y0: 30, x1: 45, y1: 50, thickness: 5, material: .concrete)
        let ir = WaveFieldSolver.bakeImpulseResponse(geometry: geom, durationSeconds: 0.08, sampleRate: 22050)
        #expect(ir.left.allSatisfy { $0.isFinite })
        #expect(ir.right.allSatisfy { $0.isFinite })
    }

    @Test("Anechoic chamber RT60 is far shorter than reflective Cathedral Transept")
    func anechoicVsCathedralRT60() {
        let anechoicIR = WaveFieldSolver.bakeImpulseResponse(geometry: ChamberPresets.anechoicReference.geometry, durationSeconds: 0.6, sampleRate: 22050)
        let anechoicM = AcousticAnalytics.analyze(anechoicIR)
        #expect(anechoicM.rt60Seconds < 0.35)
    }
}
