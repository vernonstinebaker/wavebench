import AppKit
import Foundation
import SwiftUI
import UniformTypeIdentifiers
import WavebenchCore

@MainActor
@Observable
final class WavebenchStore {
    var activePresetID: String = ChamberPresets.whisperingGallery.id
    var chamberName: String = ChamberPresets.whisperingGallery.name
    var geometry: ChamberGeometry = ChamberPresets.whisperingGallery.geometry
    var selectedTool: WaveTool = .pulse
    var selectedMaterial: AcousticMaterial = .concrete
    var brushRadius: Int = 3
    var visualMode: VisualMode = .schlieren
    var telemetryTab: TelemetryTab = .waveform
    var selectedStimulus: DryStimulus = .rimshot
    var customDryName: String?
    var customDrySamples: [Float]?
    var wetMix: Double = 0.68
    var exposure: Float = 2.4
    var showInspector: Bool = false
    var showMetricsOverlay: Bool = true
    var isSimulating: Bool = true
    var autoPulse: Bool = true
    var irDurationSeconds: Double = 1.1
    var exportSampleRate: Int = 44100
    var exportBitDepth: WAVBitDepth = .pcm24

    // Live simulation and baked acoustic analysis
    var currentIR: StereoImpulseResponse?
    var metrics: AcousticMetrics = .zero
    var isBaking: Bool = false
    var statusMessage: String = "Click the chamber or press Space to emit an acoustic pulse."
    var toastMessage: String?
    var errorMessage: String?

    // Geometry revision counter tells Metal to re-upload material & damping textures
    var geometryRevision: Int = 0
    // Monotonically incremented whenever a pulse should be injected on the GPU
    var pendingPulse: PendingPulse?
    var resetWaveCounter: Int = 0

    // Undo / Redo stack
    private var undoStack: [ChamberGeometry] = []
    private var redoStack: [ChamberGeometry] = []
    private var bakeTask: Task<Void, Never>?
    private var toastTask: Task<Void, Never>?

    let audio = AudioAuditionEngine()

    struct PendingPulse: Equatable, Sendable {
        let id: UUID
        let point: Vec2
        let amplitude: Float
        let rickerSeries: Bool
    }

    init() {
        scheduleBake(immediate: true)
        queuePulse(at: geometry.source, rickerSeries: true)
    }

    var canUndo: Bool { !undoStack.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }

    var activePresetDescription: String {
        ChamberPresets.preset(withID: activePresetID)?.description ?? "Custom acoustic chamber geometry."
    }

    var activeVersionString: String {
        let info = Bundle.main.infoDictionary ?? [:]
        let short = info["CFBundleShortVersionString"] as? String ?? "dev"
        let build = info["CFBundleVersion"] as? String ?? "0"
        let commit = info["GitCommit"] as? String ?? "local"
        return "\(short) (\(build), \(commit))"
    }

    func selectPreset(_ preset: ChamberPreset, triggerPulse: Bool = true) {
        pushUndoSnapshot()
        activePresetID = preset.id
        chamberName = preset.name
        geometry = preset.geometry
        geometryRevision += 1
        resetWaveCounter += 1
        statusMessage = preset.subtitle
        if triggerPulse {
            queuePulse(at: geometry.source, rickerSeries: true)
        }
        scheduleBake()
    }

    func clearChamber() {
        pushUndoSnapshot()
        activePresetID = "custom"
        chamberName = "Custom Chamber"
        geometry.clear()
        geometryRevision += 1
        resetWaveCounter += 1
        statusMessage = "Chamber cleared to open free-field."
        queuePulse(at: geometry.source, rickerSeries: true)
        scheduleBake()
    }

    func beginGeometryEdit() {
        pushUndoSnapshot()
        activePresetID = "custom"
    }

    func commitGeometryMutation(_ mutate: (inout ChamberGeometry) -> Void, rebake: Bool = true) {
        mutate(&geometry)
        geometryRevision += 1
        if rebake {
            scheduleBake()
        }
    }

    func finishGeometryEdit() {
        scheduleBake()
    }

    func undo() {
        guard let prev = undoStack.popLast() else { return }
        redoStack.append(geometry)
        geometry = prev
        activePresetID = "custom"
        geometryRevision += 1
        statusMessage = "Undid last edit."
        scheduleBake()
    }

    func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(geometry)
        geometry = next
        activePresetID = "custom"
        geometryRevision += 1
        statusMessage = "Redid edit."
        scheduleBake()
    }

    func queuePulse(at point: Vec2, amplitude: Float = 1.0, rickerSeries: Bool = true) {
        let clamped = geometry.clampPoint(point)
        pendingPulse = PendingPulse(id: UUID(), point: clamped, amplitude: amplitude, rickerSeries: rickerSeries)
    }

    func triggerSourcePulseAndAudition() {
        queuePulse(at: geometry.source, amplitude: 1.0, rickerSeries: true)
        auditionCurrentRoom()
    }

    func clearWaves() {
        resetWaveCounter += 1
        statusMessage = "Wave field reset."
    }

    func auditionCurrentRoom() {
        guard let ir = currentIR else {
            showToast("Baking impulse response…")
            return
        }
        let dry: [Float]
        if let custom = customDrySamples, !custom.isEmpty {
            dry = custom
        } else {
            dry = selectedStimulus.synthesize(sampleRate: ir.sampleRate)
        }
        let convolved = ConvolutionEngine.convolve(dry: dry, ir: ir, wetMix: Float(wetMix), normalizePeak: true)
        if let err = audio.play(buffer: convolved) {
            showToast(err)
            statusMessage = err
        } else {
            statusMessage = "Auditioned \(customDryName ?? selectedStimulus.displayName) in \(chamberName)."
        }
    }

    func scheduleBake(immediate: Bool = false) {
        bakeTask?.cancel()
        let geomCopy = geometry
        let duration = irDurationSeconds
        let sr = exportSampleRate
        isBaking = true

        bakeTask = Task.detached(priority: .userInitiated) { [weak self] in
            if !immediate {
                try? await Task.sleep(for: .milliseconds(160))
            }
            if Task.isCancelled { return }
            let ir = WaveFieldSolver.bakeImpulseResponse(geometry: geomCopy, durationSeconds: duration, sampleRate: sr)
            if Task.isCancelled { return }
            let metrics = AcousticAnalytics.analyze(ir)
            if Task.isCancelled { return }
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.currentIR = ir
                self.metrics = metrics
                self.isBaking = false
            }
        }
    }

    func bakeSynchronouslyForCapture() {
        bakeTask?.cancel()
        let ir = WaveFieldSolver.bakeImpulseResponse(geometry: geometry, durationSeconds: min(irDurationSeconds, 0.9), sampleRate: exportSampleRate)
        self.currentIR = ir
        self.metrics = AcousticAnalytics.analyze(ir)
        self.isBaking = false
    }

    private func pushUndoSnapshot() {
        undoStack.append(geometry)
        if undoStack.count > 40 {
            undoStack.removeFirst()
        }
        redoStack.removeAll()
    }

    // MARK: - File Import & Export

    func importCustomDryAudio() {
        let panel = NSOpenPanel()
        panel.title = "Choose Dry Audio Stimulus"
        panel.allowedContentTypes = [.wav, .aiff, .mp3, .mpeg4Audio]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let loaded = try AudioAuditionEngine.loadAudioFile(at: url)
            customDryName = loaded.name
            customDrySamples = loaded.samples
            showToast("Loaded dry audio: \(loaded.name)")
            auditionCurrentRoom()
        } catch {
            errorMessage = "Could not load audio file: \(error.localizedDescription)"
        }
    }

    func clearCustomDryAudio() {
        customDryName = nil
        customDrySamples = nil
    }

    func exportWAV() {
        guard let ir = currentIR else {
            showToast("Still baking IR — try again in a moment.")
            return
        }
        let panel = NSSavePanel()
        panel.title = "Export Stereo Impulse Response (.wav)"
        panel.allowedContentTypes = [.wav]
        let slug = chamberName.lowercased().replacingOccurrences(of: " ", with: "-")
        panel.nameFieldStringValue = "\(slug)-ir-\(exportSampleRate / 1000)k-\(exportBitDepth.rawValue).wav"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let data = try WAVExporter.encode(ir: ir, bitDepth: exportBitDepth)
            try data.write(to: url, options: .atomic)
            showToast("Exported \(exportBitDepth.displayName) WAV (\(ByteCountFormatter.string(fromByteCount: Int64(data.count), countStyle: .file)))")
        } catch {
            errorMessage = "WAV export failed: \(error.localizedDescription)"
        }
    }

    func exportReport(asJSON: Bool) {
        let panel = NSSavePanel()
        panel.title = asJSON ? "Export Acoustic Report (JSON)" : "Export Acoustic Report (Markdown)"
        panel.allowedContentTypes = asJSON ? [.json] : [.plainText]
        let slug = chamberName.lowercased().replacingOccurrences(of: " ", with: "-")
        panel.nameFieldStringValue = "\(slug)-acoustics.\(asJSON ? "json" : "md")"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            if asJSON {
                let data = try ReportExporter.json(chamberName: chamberName, geometry: geometry, metrics: metrics)
                try data.write(to: url, options: .atomic)
            } else {
                let md = ReportExporter.markdown(chamberName: chamberName, geometry: geometry, metrics: metrics)
                try Data(md.utf8).write(to: url, options: .atomic)
            }
            showToast("Saved acoustic report.")
        } catch {
            errorMessage = "Report export failed: \(error.localizedDescription)"
        }
    }

    func saveChamberDocument() {
        let panel = NSSavePanel()
        panel.title = "Save Wavebench Chamber"
        panel.allowedContentTypes = [.json]
        let slug = chamberName.lowercased().replacingOccurrences(of: " ", with: "-")
        panel.nameFieldStringValue = "\(slug).wavebench"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let doc = ChamberDocument(name: chamberName, geometry: geometry, notes: activePresetDescription)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted]
            let data = try encoder.encode(doc)
            try data.write(to: url, options: .atomic)
            showToast("Saved chamber document.")
        } catch {
            errorMessage = "Could not save chamber: \(error.localizedDescription)"
        }
    }

    func openChamberDocument() {
        let panel = NSOpenPanel()
        panel.title = "Open Wavebench Chamber"
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        loadChamberDocument(from: url)
    }

    func loadChamberDocument(from url: URL) {
        do {
            let data = try Data(contentsOf: url)
            let doc = try JSONDecoder().decode(ChamberDocument.self, from: data)
            guard doc.geometry.cells.count == doc.geometry.width * doc.geometry.height else {
                throw NSError(domain: "Wavebench", code: 2, userInfo: [NSLocalizedDescriptionKey: "Corrupt chamber cell dimensions."])
            }
            pushUndoSnapshot()
            activePresetID = "custom"
            chamberName = doc.name
            geometry = doc.geometry
            geometryRevision += 1
            resetWaveCounter += 1
            queuePulse(at: geometry.source, rickerSeries: true)
            scheduleBake()
            showToast("Opened \(doc.name)")
        } catch {
            errorMessage = "Could not open chamber file: \(error.localizedDescription)"
        }
    }

    func showToast(_ message: String) {
        toastMessage = message
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.8))
            if !Task.isCancelled {
                self?.toastMessage = nil
            }
        }
    }
}
