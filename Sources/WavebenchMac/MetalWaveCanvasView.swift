import AppKit
import Metal
import MetalKit
import SwiftUI
import WavebenchCore

struct WaveStepUniforms {
    var width: UInt32
    var height: UInt32
    var courantSquared: Float
    var globalAirDamping: Float
    var pulseX: Float
    var pulseY: Float
    var pulseAmplitude: Float
    var pulseSigma: Float
}

struct WaveRenderUniforms {
    var width: UInt32
    var height: UInt32
    var visualMode: UInt32
    var isLightMode: UInt32
    var exposure: Float
    var gridMetersWidth: Float
    var gridMetersHeight: Float
    var timeSeconds: Float
    var sourceUV: SIMD2<Float>
    var leftMicUV: SIMD2<Float>
    var rightMicUV: SIMD2<Float>
    var micCenterUV: SIMD2<Float>
}

@MainActor
final class WaveMetalRenderer: NSObject, MTKViewDelegate {
    let device: MTLDevice
    let commandQueue: MTLCommandQueue
    private let stepPipeline: MTLComputePipelineState
    private let clearPipeline: MTLComputePipelineState
    private let renderPipeline: MTLRenderPipelineState

    private var pressureTex: [MTLTexture]
    private var materialTex: MTLTexture
    private var dampingTex: MTLTexture
    private var energyTex: MTLTexture
    private var pingIdx: Int = 0

    let gridWidth: Int
    let gridHeight: Int
    private var lastUploadedRevision: Int = -1
    private var lastResetCounter: Int = -1
    private var lastPulseID: UUID?
    private var pulseRemainingSteps: Int = 0
    private var pulsePoint: Vec2 = Vec2(x: 96, y: 100)
    private var pulseAmplitude: Float = 1.0
    private var autoPulseTimer: Int = 0
    private var startTime: CFAbsoluteTime = CFAbsoluteTimeGetCurrent()

    weak var store: WavebenchStore?
    var forceLightMode: Bool?

    init?(store: WavebenchStore) {
        guard let device = MTLCreateSystemDefaultDevice(),
              let queue = device.makeCommandQueue() else {
            return nil
        }
        self.device = device
        self.commandQueue = queue
        self.store = store
        let gw = store.geometry.width
        let gh = store.geometry.height
        self.gridWidth = gw
        self.gridHeight = gh

        guard let library = device.makeDefaultLibrary(),
              let stepFn = library.makeFunction(name: "wave_step_kernel"),
              let clearFn = library.makeFunction(name: "wave_clear_kernel"),
              let vertFn = library.makeFunction(name: "wave_fullscreen_vertex"),
              let fragFn = library.makeFunction(name: "wave_render_fragment") else {
            return nil
        }

        do {
            self.stepPipeline = try device.makeComputePipelineState(function: stepFn)
            self.clearPipeline = try device.makeComputePipelineState(function: clearFn)
            let rpd = MTLRenderPipelineDescriptor()
            rpd.vertexFunction = vertFn
            rpd.fragmentFunction = fragFn
            rpd.colorAttachments[0].pixelFormat = .bgra8Unorm
            self.renderPipeline = try device.makeRenderPipelineState(descriptor: rpd)
        } catch {
            return nil
        }

        func makeFloatTex() -> MTLTexture {
            let desc = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .r32Float,
                width: gw,
                height: gh,
                mipmapped: false
            )
            desc.usage = [.shaderRead, .shaderWrite]
            desc.storageMode = .shared
            return device.makeTexture(descriptor: desc)!
        }

        self.pressureTex = [makeFloatTex(), makeFloatTex(), makeFloatTex()]
        self.dampingTex = makeFloatTex()
        self.energyTex = makeFloatTex()

        let matDesc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .r8Uint,
            width: gw,
            height: gh,
            mipmapped: false
        )
        matDesc.usage = [.shaderRead]
        matDesc.storageMode = .shared
        self.materialTex = device.makeTexture(descriptor: matDesc)!

        super.init()
        uploadGeometry(store.geometry)
        lastUploadedRevision = store.geometryRevision
    }

    func uploadGeometry(_ geometry: ChamberGeometry) {
        let region = MTLRegionMake2D(0, 0, gridWidth, gridHeight)
        geometry.cells.withUnsafeBytes { ptr in
            materialTex.replace(region: region, mipmapLevel: 0, withBytes: ptr.baseAddress!, bytesPerRow: gridWidth)
        }
        let damping = WaveFieldSolver.buildDampingField(geometry: geometry)
        damping.withUnsafeBytes { ptr in
            dampingTex.replace(region: region, mipmapLevel: 0, withBytes: ptr.baseAddress!, bytesPerRow: gridWidth * MemoryLayout<Float>.stride)
        }
    }

    func clearField(commandBuffer: MTLCommandBuffer) {
        guard let enc = commandBuffer.makeComputeCommandEncoder() else { return }
        enc.setComputePipelineState(clearPipeline)
        enc.setTexture(pressureTex[0], index: 0)
        enc.setTexture(pressureTex[1], index: 1)
        enc.setTexture(energyTex, index: 2)
        let tg = MTLSize(width: 16, height: 16, depth: 1)
        let grid = MTLSize(width: gridWidth, height: gridHeight, depth: 1)
        enc.dispatchThreads(grid, threadsPerThreadgroup: tg)
        enc.endEncoding()
        pingIdx = 0
        autoPulseTimer = 0
    }

    func syncAndStep(commandBuffer: MTLCommandBuffer, steps: Int, allowAutoPulse: Bool = true) {
        guard let store else { return }
        if lastUploadedRevision != store.geometryRevision {
            uploadGeometry(store.geometry)
            lastUploadedRevision = store.geometryRevision
        }
        if lastResetCounter != store.resetWaveCounter {
            clearField(commandBuffer: commandBuffer)
            lastResetCounter = store.resetWaveCounter
        }
        if let pending = store.pendingPulse, pending.id != lastPulseID {
            lastPulseID = pending.id
            pulsePoint = pending.point
            pulseAmplitude = pending.amplitude
            pulseRemainingSteps = pending.rickerSeries ? 22 : 1
            autoPulseTimer = 0
        }

        if allowAutoPulse && store.autoPulse && store.isSimulating {
            autoPulseTimer += steps
            if autoPulseTimer >= 420 && pulseRemainingSteps == 0 {
                pulsePoint = store.geometry.source
                pulseAmplitude = 1.0
                pulseRemainingSteps = 22
                autoPulseTimer = 0
            }
        }

        guard steps > 0 else { return }
        let tg = MTLSize(width: 16, height: 16, depth: 1)
        let grid = MTLSize(width: gridWidth, height: gridHeight, depth: 1)

        for _ in 0..<steps {
            var amp: Float = 0.0
            if pulseRemainingSteps > 0 {
                let n = 22 - pulseRemainingSteps
                let t = Float(n - 10) / 3.4
                amp = (1.0 - 2.0 * t * t) * exp(-t * t) * pulseAmplitude * 0.92
                pulseRemainingSteps -= 1
            }

            let prev = pressureTex[pingIdx % 3]
            let curr = pressureTex[(pingIdx + 1) % 3]
            let next = pressureTex[(pingIdx + 2) % 3]

            var u = WaveStepUniforms(
                width: UInt32(gridWidth),
                height: UInt32(gridHeight),
                courantSquared: WaveFieldSolver.courantSquared,
                globalAirDamping: 0.99965,
                pulseX: Float(pulsePoint.x),
                pulseY: Float(pulsePoint.y),
                pulseAmplitude: amp,
                pulseSigma: 1.65
            )

            guard let enc = commandBuffer.makeComputeCommandEncoder() else { return }
            enc.setComputePipelineState(stepPipeline)
            enc.setTexture(prev, index: 0)
            enc.setTexture(curr, index: 1)
            enc.setTexture(next, index: 2)
            enc.setTexture(materialTex, index: 3)
            enc.setTexture(dampingTex, index: 4)
            enc.setTexture(energyTex, index: 5)
            enc.setBytes(&u, length: MemoryLayout<WaveStepUniforms>.stride, index: 0)
            enc.dispatchThreads(grid, threadsPerThreadgroup: tg)
            enc.endEncoding()
            pingIdx = (pingIdx + 1) % 3
        }
    }

    private func makeRenderUniforms(store: WavebenchStore, isLight: Bool) -> WaveRenderUniforms {
        let g = store.geometry
        let w = Float(g.width)
        let h = Float(g.height)
        return WaveRenderUniforms(
            width: UInt32(g.width),
            height: UInt32(g.height),
            visualMode: UInt32(store.visualMode.rawValue),
            isLightMode: isLight ? 1 : 0,
            exposure: store.exposure,
            gridMetersWidth: Float(g.physicalWidthMeters),
            gridMetersHeight: Float(g.physicalHeightMeters),
            timeSeconds: Float(CFAbsoluteTimeGetCurrent() - startTime),
            sourceUV: SIMD2<Float>(Float(g.source.x) / w, Float(g.source.y) / h),
            leftMicUV: SIMD2<Float>(Float(g.leftMicPosition.x) / w, Float(g.leftMicPosition.y) / h),
            rightMicUV: SIMD2<Float>(Float(g.rightMicPosition.x) / w, Float(g.rightMicPosition.y) / h),
            micCenterUV: SIMD2<Float>(Float(g.micCenter.x) / w, Float(g.micCenter.y) / h)
        )
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        guard let store,
              let commandBuffer = commandQueue.makeCommandBuffer(),
              let rpd = view.currentRenderPassDescriptor,
              let drawable = view.currentDrawable else {
            return
        }

        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let steps = (store.isSimulating && !reduceMotion) ? 3 : 0
        syncAndStep(commandBuffer: commandBuffer, steps: steps, allowAutoPulse: !reduceMotion)

        let isLight = forceLightMode ?? (view.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .aqua)
        var ru = makeRenderUniforms(store: store, isLight: isLight)
        let currTex = pressureTex[(pingIdx + 1) % 3]

        if let enc = commandBuffer.makeRenderCommandEncoder(descriptor: rpd) {
            enc.setRenderPipelineState(renderPipeline)
            enc.setFragmentTexture(currTex, index: 0)
            enc.setFragmentTexture(materialTex, index: 1)
            enc.setFragmentTexture(energyTex, index: 2)
            enc.setFragmentBytes(&ru, length: MemoryLayout<WaveRenderUniforms>.stride, index: 0)
            enc.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
            enc.endEncoding()
        }

        commandBuffer.present(drawable)
        commandBuffer.commit()
    }

    /// Renders an offscreen snapshot after advancing exactly `stepCount` timesteps (used by `--capture-suite`).
    func renderOffscreen(width: Int, height: Int, steps: Int, isLight: Bool) -> NSImage? {
        guard let store,
              let commandBuffer = commandQueue.makeCommandBuffer() else {
            return nil
        }
        if lastUploadedRevision != store.geometryRevision {
            uploadGeometry(store.geometry)
            lastUploadedRevision = store.geometryRevision
        }
        clearField(commandBuffer: commandBuffer)
        pulsePoint = store.geometry.source
        pulseAmplitude = 1.0
        pulseRemainingSteps = 22
        lastPulseID = store.pendingPulse?.id
        syncAndStep(commandBuffer: commandBuffer, steps: steps, allowAutoPulse: false)

        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
        desc.usage = [.renderTarget, .shaderRead]
        desc.storageMode = .shared
        guard let target = device.makeTexture(descriptor: desc) else { return nil }

        let rpd = MTLRenderPassDescriptor()
        rpd.colorAttachments[0].texture = target
        rpd.colorAttachments[0].loadAction = .clear
        rpd.colorAttachments[0].storeAction = .store

        var ru = makeRenderUniforms(store: store, isLight: isLight)
        let currTex = pressureTex[(pingIdx + 1) % 3]
        if let enc = commandBuffer.makeRenderCommandEncoder(descriptor: rpd) {
            enc.setRenderPipelineState(renderPipeline)
            enc.setFragmentTexture(currTex, index: 0)
            enc.setFragmentTexture(materialTex, index: 1)
            enc.setFragmentTexture(energyTex, index: 2)
            enc.setFragmentBytes(&ru, length: MemoryLayout<WaveRenderUniforms>.stride, index: 0)
            enc.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
            enc.endEncoding()
        }

        commandBuffer.commit()
        commandBuffer.waitUntilCompleted()

        let bytesPerRow = width * 4
        var pixels = [UInt8](repeating: 0, count: bytesPerRow * height)
        target.getBytes(&pixels, bytesPerRow: bytesPerRow, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)

        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let ctx = CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: cs,
            bitmapInfo: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
        ), let cg = ctx.makeImage() else {
            return nil
        }
        return NSImage(cgImage: cg, size: NSSize(width: width, height: height))
    }
}

/// Interactive Metal-backed acoustic chamber canvas supporting drawing, dragging transducers, and pulsing.
struct MetalWaveCanvasView: NSViewRepresentable {
    var store: WavebenchStore
    var snapshotImage: NSImage? = nil

    func makeNSView(context: Context) -> WaveCanvasHostView {
        let view = WaveCanvasHostView(store: store)
        view.snapshotImage = snapshotImage
        return view
    }

    func updateNSView(_ nsView: WaveCanvasHostView, context: Context) {
        nsView.store = store
        nsView.snapshotImage = snapshotImage
        nsView.needsDisplay = true
    }
}

@MainActor
final class WaveCanvasHostView: NSView {
    var store: WavebenchStore
    var snapshotImage: NSImage? {
        didSet {
            mtkView?.isHidden = (snapshotImage != nil)
            needsDisplay = true
        }
    }
    private var mtkView: MTKView?
    private var renderer: WaveMetalRenderer?

    private var dragStartGrid: GridPoint?
    private var currentDragGrid: GridPoint?
    private enum DragTarget { case none, source, mic }
    private var dragTarget: DragTarget = .none

    init(store: WavebenchStore) {
        self.store = store
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor

        if let mtk = MTLCreateSystemDefaultDevice() {
            let v = MTKView(frame: .zero, device: mtk)
            v.colorPixelFormat = .bgra8Unorm
            v.preferredFramesPerSecond = 60
            v.enableSetNeedsDisplay = false
            v.isPaused = false
            v.translatesAutoresizingMaskIntoConstraints = false
            if let r = WaveMetalRenderer(store: store) {
                self.renderer = r
                v.delegate = r
            }
            addSubview(v)
            NSLayoutConstraint.activate([
                v.leadingAnchor.constraint(equalTo: leadingAnchor),
                v.trailingAnchor.constraint(equalTo: trailingAnchor),
                v.topAnchor.constraint(equalTo: topAnchor),
                v.bottomAnchor.constraint(equalTo: bottomAnchor)
            ])
            self.mtkView = v
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    private func gridPoint(from event: NSEvent) -> Vec2 {
        let loc = convert(event.locationInWindow, from: nil)
        let nx = max(0.0, min(1.0, loc.x / max(1.0, bounds.width)))
        let ny = max(0.0, min(1.0, 1.0 - (loc.y / max(1.0, bounds.height))))
        return Vec2(
            x: Double(nx) * Double(store.geometry.width - 1),
            y: Double(ny) * Double(store.geometry.height - 1)
        )
    }

    override func mouseDown(with event: NSEvent) {
        guard snapshotImage == nil else { return }
        let p = gridPoint(from: event)
        let gp = GridPoint(x: Int(p.x.rounded()), y: Int(p.y.rounded()))

        // Direct hit-test on Source (S) or Stereo Mic (L/R) in any tool for effortless manipulation
        if p.distance(to: store.geometry.source) < 11.0 && store.selectedTool != .erase {
            dragTarget = .source
            store.beginGeometryEdit()
            return
        }
        if p.distance(to: store.geometry.micCenter) < 12.0 && store.selectedTool != .erase {
            dragTarget = .mic
            store.beginGeometryEdit()
            return
        }

        switch store.selectedTool {
        case .pulse:
            store.queuePulse(at: p, amplitude: 1.0, rickerSeries: true)
            store.auditionCurrentRoom()
            store.statusMessage = String(format: "Emitted acoustic pulse at (%.1f m, %.1f m)", p.x * store.geometry.cellSizeMeters, p.y * store.geometry.cellSizeMeters)
        case .move:
            dragTarget = p.distance(to: store.geometry.source) < p.distance(to: store.geometry.micCenter) ? .source : .mic
            store.beginGeometryEdit()
            updateTransducer(to: p)
        case .wall:
            dragStartGrid = gp
            currentDragGrid = gp
            store.beginGeometryEdit()
        case .brush:
            store.beginGeometryEdit()
            store.commitGeometryMutation({ $0.stampBrush(at: gp, radius: store.brushRadius, material: store.selectedMaterial) }, rebake: false)
            dragStartGrid = gp
        case .erase:
            store.beginGeometryEdit()
            store.commitGeometryMutation({ $0.stampBrush(at: gp, radius: max(3, store.brushRadius + 1), material: .air) }, rebake: false)
            dragStartGrid = gp
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard snapshotImage == nil else { return }
        let p = gridPoint(from: event)
        let gp = GridPoint(x: Int(p.x.rounded()), y: Int(p.y.rounded()))

        if dragTarget != .none {
            updateTransducer(to: p)
            return
        }

        switch store.selectedTool {
        case .pulse:
            break
        case .move:
            updateTransducer(to: p)
        case .wall:
            currentDragGrid = gp
            needsDisplay = true
        case .brush:
            let prev = dragStartGrid ?? gp
            store.commitGeometryMutation({ $0.drawWallLine(from: prev, to: gp, thickness: store.brushRadius * 2 + 1, material: store.selectedMaterial) }, rebake: false)
            dragStartGrid = gp
        case .erase:
            let prev = dragStartGrid ?? gp
            store.commitGeometryMutation({ $0.drawWallLine(from: prev, to: gp, thickness: max(7, store.brushRadius * 2 + 3), material: .air) }, rebake: false)
            dragStartGrid = gp
        }
    }

    override func mouseUp(with event: NSEvent) {
        guard snapshotImage == nil else { return }
        let p = gridPoint(from: event)
        let gp = GridPoint(x: Int(p.x.rounded()), y: Int(p.y.rounded()))

        if dragTarget != .none {
            dragTarget = .none
            store.finishGeometryEdit()
            return
        }

        if store.selectedTool == .wall, let start = dragStartGrid {
            store.commitGeometryMutation({ $0.drawWallLine(from: start, to: gp, thickness: max(3, store.brushRadius + 2), material: store.selectedMaterial) }, rebake: true)
            dragStartGrid = nil
            currentDragGrid = nil
            needsDisplay = true
        } else if store.selectedTool == .brush || store.selectedTool == .erase {
            dragStartGrid = nil
            store.finishGeometryEdit()
        }
    }

    private func updateTransducer(to p: Vec2) {
        let clamped = store.geometry.clampPoint(p)
        if dragTarget == .source {
            store.commitGeometryMutation({ $0.source = clamped }, rebake: false)
        } else if dragTarget == .mic {
            store.commitGeometryMutation({ $0.micCenter = clamped }, rebake: false)
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        if let snap = snapshotImage {
            snap.draw(in: bounds, from: .zero, operation: .sourceOver, fraction: 1.0)
        }
    }
}

/// Crisp diegetic overlay displaying Source (S), Stereo Mic (L/R), direct-path ruler, and scale bar.
struct ChamberMarkersOverlay: View {
    let store: WavebenchStore

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let g = store.geometry
            let gw = CGFloat(g.width)
            let gh = CGFloat(g.height)

            let srcPt = CGPoint(x: CGFloat(g.source.x) / gw * w, y: CGFloat(g.source.y) / gh * h)
            let micPt = CGPoint(x: CGFloat(g.micCenter.x) / gw * w, y: CGFloat(g.micCenter.y) / gh * h)
            let leftPt = CGPoint(x: CGFloat(g.leftMicPosition.x) / gw * w, y: CGFloat(g.leftMicPosition.y) / gh * h)
            let rightPt = CGPoint(x: CGFloat(g.rightMicPosition.x) / gw * w, y: CGFloat(g.rightMicPosition.y) / gh * h)

            ZStack {
                // Direct-path dashed measurement line
                Path { path in
                    path.move(to: srcPt)
                    path.addLine(to: micPt)
                }
                .stroke(WavebenchTheme.brass.opacity(0.45), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))

                // Direct distance + delay pill midway along path
                let mid = CGPoint(x: (srcPt.x + micPt.x) * 0.5, y: (srcPt.y + micPt.y) * 0.5 - 14)
                if store.showMetricsOverlay {
                    Text(String(format: "%.2f m · %.1f ms", g.directDistanceMeters, g.directDelayMilliseconds))
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(WavebenchTheme.textPrimary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(WavebenchTheme.panelSurface.opacity(0.84), in: Capsule())
                        .overlay(Capsule().stroke(WavebenchTheme.hairline, lineWidth: 0.75))
                        .position(mid)
                }

                // Stereo mic capsule connector
                Path { path in
                    path.move(to: leftPt)
                    path.addLine(to: rightPt)
                }
                .stroke(WavebenchTheme.cobalt, lineWidth: 1.5)

                // Left & Right mic capsules
                ForEach([("L", leftPt), ("R", rightPt)], id: \.0) { label, pt in
                    ZStack {
                        Circle()
                            .fill(WavebenchTheme.cobalt)
                            .frame(width: 17, height: 17)
                        Circle()
                            .stroke(Color.white.opacity(0.9), lineWidth: 1.25)
                            .frame(width: 17, height: 17)
                        Text(label)
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white)
                    }
                    .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
                    .position(pt)
                }

                // Source (S) acoustic emitter marker
                ZStack {
                    Circle()
                        .stroke(WavebenchTheme.amber.opacity(0.45), lineWidth: 1.5)
                        .frame(width: 30, height: 30)
                    Circle()
                        .fill(WavebenchTheme.amber)
                        .frame(width: 21, height: 21)
                    Circle()
                        .stroke(Color.white.opacity(0.92), lineWidth: 1.4)
                        .frame(width: 21, height: 21)
                    Text("S")
                        .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(Color(red: 0.08, green: 0.07, blue: 0.06))
                }
                .shadow(color: .black.opacity(0.4), radius: 4, y: 1)
                .position(srcPt)

                // 1 m architectural scale bar bottom-left (layout-safe alignment)
                let oneMeterPx = max(28, min(140, w / CGFloat(g.physicalWidthMeters)))
                VStack {
                    Spacer()
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 0) {
                                Rectangle().fill(WavebenchTheme.brass).frame(width: 1.5, height: 6)
                                Rectangle().fill(WavebenchTheme.brass.opacity(0.85)).frame(width: oneMeterPx, height: 1.5)
                                Rectangle().fill(WavebenchTheme.brass).frame(width: 1.5, height: 6)
                            }
                            Text(String(format: "1.0 m  (%.1f × %.1f m)", g.physicalWidthMeters, g.physicalHeightMeters))
                                .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                                .foregroundStyle(WavebenchTheme.textSecondary)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(WavebenchTheme.panelSurface.opacity(0.80), in: RoundedRectangle(cornerRadius: 4))
                        .overlay(RoundedRectangle(cornerRadius: 4).stroke(WavebenchTheme.hairline, lineWidth: 0.6))
                        Spacer()
                    }
                    .padding(10)
                }
            }
            .allowsHitTesting(false)
        }
    }
}
