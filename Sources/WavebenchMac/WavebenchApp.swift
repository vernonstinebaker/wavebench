import AppKit
import ImageIO
import SwiftUI
import UniformTypeIdentifiers
import WavebenchCore

@main
struct WavebenchApp: App {
    @State private var store = WavebenchStore()

    init() {
        let args = CommandLine.arguments
        if let idx = args.firstIndex(of: "--capture-suite"), idx + 1 < args.count {
            let outputDir = args[idx + 1]
            let exitCode = CaptureSuiteRunner.run(outputDir: outputDir)
            exit(exitCode)
        }
    }

    var body: some Scene {
        WindowGroup("Wavebench") {
            WavebenchWindowView(store: store)
                .frame(minWidth: 940, minHeight: 620)
        }
        .defaultSize(width: 1280, height: 800)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Open Chamber…") { store.openChamberDocument() }
                    .keyboardShortcut("o", modifiers: .command)
                Button("Save Chamber…") { store.saveChamberDocument() }
                    .keyboardShortcut("s", modifiers: .command)
                Divider()
                Button("Export Stereo IR (.wav)…") { store.exportWAV() }
                    .keyboardShortcut("e", modifiers: .command)
                Button("Export Report (Markdown)…") { store.exportReport(asJSON: false) }
                    .keyboardShortcut("e", modifiers: [.command, .shift])
                Button("Export Report (JSON)…") { store.exportReport(asJSON: true) }
            }

            CommandGroup(replacing: .undoRedo) {
                Button("Undo") { store.undo() }
                    .keyboardShortcut("z", modifiers: .command)
                    .disabled(!store.canUndo)
                Button("Redo") { store.redo() }
                    .keyboardShortcut("z", modifiers: [.command, .shift])
                    .disabled(!store.canRedo)
            }

            CommandMenu("Chamber") {
                Button("Pulse & Audition") { store.triggerSourcePulseAndAudition() }
                    .keyboardShortcut(.space, modifiers: [])
                Button("Reset Wave Field") { store.clearWaves() }
                    .keyboardShortcut("r", modifiers: .command)
                Button("Clear All Walls") { store.clearChamber() }
                Divider()
                ForEach(ChamberPresets.all) { preset in
                    Button(preset.name) { store.selectPreset(preset) }
                        .keyboardShortcut(KeyEquivalent(preset.shortcutKey), modifiers: [])
                }
            }

            CommandMenu("View") {
                ForEach(VisualMode.allCases) { mode in
                    Button(mode.displayName) { store.visualMode = mode }
                        .keyboardShortcut(KeyEquivalent(mode.shortcutKey), modifiers: .command)
                }
                Divider()
                Button(store.showInspector ? "Hide Inspector" : "Show Inspector") {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
                        store.showInspector.toggle()
                    }
                }
                .keyboardShortcut("i", modifiers: [.command, .option])
                Button(store.showMetricsOverlay ? "Hide Path Ruler" : "Show Path Ruler") {
                    store.showMetricsOverlay.toggle()
                }
            }
        }
    }
}

/// Deterministic offscreen verification harness capturing real Metal-rendered frames inside the real SwiftUI layout.
@MainActor
enum CaptureSuiteRunner {
    static func run(outputDir: String) -> Int32 {
        let _ = NSApplication.shared
        let fm = FileManager.default
        do {
            try fm.createDirectory(atPath: outputDir, withIntermediateDirectories: true)
        } catch {
            fputs("Failed to create capture directory: \(error)\n", stderr)
            return 1
        }

        let store = WavebenchStore()
        store.autoPulse = false

        guard let renderer = WaveMetalRenderer(store: store) else {
            fputs("Failed to initialize Metal renderer\n", stderr)
            return 1
        }

        struct Shot {
            let filename: String
            let preset: ChamberPreset
            let mode: VisualMode
            let tab: TelemetryTab
            let light: Bool
            let inspector: Bool
            let steps: Int
            let width: CGFloat
            let height: CGFloat
        }

        let shots: [Shot] = [
            Shot(filename: "01_whispering_gallery_dark.png", preset: ChamberPresets.whisperingGallery, mode: .schlieren, tab: .waveform, light: false, inspector: false, steps: 210, width: 1280, height: 800),
            Shot(filename: "02_whispering_gallery_light.png", preset: ChamberPresets.whisperingGallery, mode: .schlieren, tab: .waveform, light: true, inspector: false, steps: 210, width: 1280, height: 800),
            Shot(filename: "03_double_slit_diffraction.png", preset: ChamberPresets.doubleSlit, mode: .interference, tab: .spectrum, light: false, inspector: false, steps: 260, width: 1280, height: 800),
            Shot(filename: "04_baffled_studio_spl.png", preset: ChamberPresets.baffledStudio, mode: .energySPL, tab: .schroeder, light: false, inspector: true, steps: 380, width: 1280, height: 800),
            Shot(filename: "05_cathedral_blueprint.png", preset: ChamberPresets.cathedralTransept, mode: .blueprint, tab: .waveform, light: false, inspector: false, steps: 240, width: 1280, height: 800),
            Shot(filename: "06_helmholtz_cavity_dark.png", preset: ChamberPresets.helmholtzResonator, mode: .schlieren, tab: .spectrum, light: false, inspector: true, steps: 290, width: 1280, height: 800),
            Shot(filename: "07_anechoic_compact.png", preset: ChamberPresets.anechoicReference, mode: .schlieren, tab: .schroeder, light: true, inspector: false, steps: 120, width: 960, height: 640),
            // Motion sequence frames verifying smooth physical propagation and elliptical focal convergence
            Shot(filename: "seq_01_t40.png", preset: ChamberPresets.whisperingGallery, mode: .schlieren, tab: .waveform, light: false, inspector: false, steps: 40, width: 1280, height: 800),
            Shot(filename: "seq_02_t120.png", preset: ChamberPresets.whisperingGallery, mode: .schlieren, tab: .waveform, light: false, inspector: false, steps: 120, width: 1280, height: 800),
            Shot(filename: "seq_03_t240.png", preset: ChamberPresets.whisperingGallery, mode: .schlieren, tab: .waveform, light: false, inspector: false, steps: 240, width: 1280, height: 800),
            Shot(filename: "seq_04_t360.png", preset: ChamberPresets.whisperingGallery, mode: .schlieren, tab: .waveform, light: false, inspector: false, steps: 360, width: 1280, height: 800)
        ]

        // Cache baked IR/metrics by preset ID so suite runs swiftly
        var cache: [String: (StereoImpulseResponse, AcousticMetrics)] = [:]

        for shot in shots {
            store.activePresetID = shot.preset.id
            store.chamberName = shot.preset.name
            store.geometry = shot.preset.geometry
            store.geometryRevision += 1
            store.visualMode = shot.mode
            store.telemetryTab = shot.tab
            store.showInspector = shot.inspector
            store.statusMessage = "\(shot.preset.name) — \(shot.preset.subtitle)"

            if let cached = cache[shot.preset.id] {
                store.currentIR = cached.0
                store.metrics = cached.1
                store.isBaking = false
            } else {
                store.bakeSynchronouslyForCapture()
                if let ir = store.currentIR {
                    cache[shot.preset.id] = (ir, store.metrics)
                }
            }

            let canvasW = max(320, Int((shot.width - 248 - (shot.inspector ? 268 : 0)) * 2))
            let canvasH = max(200, Int((shot.height - 230) * 2))
            guard let metalImage = renderer.renderOffscreen(width: canvasW, height: canvasH, steps: shot.steps, isLight: shot.light) else {
                fputs("Failed to render Metal frame for \(shot.filename)\n", stderr)
                return 1
            }

            let appearance = NSAppearance(named: shot.light ? .aqua : .darkAqua)!
            NSApp.appearance = appearance

            let view = WavebenchWindowView(store: store, snapshotImage: metalImage)
                .frame(width: shot.width, height: shot.height)
                .environment(\.colorScheme, shot.light ? .light : .dark)

            let hosting = NSHostingView(rootView: view)
            hosting.appearance = appearance
            hosting.frame = NSRect(x: 0, y: 0, width: shot.width, height: shot.height)
            hosting.layoutSubtreeIfNeeded()

            guard let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) else {
                fputs("Failed to create bitmap rep for \(shot.filename)\n", stderr)
                return 1
            }
            hosting.cacheDisplay(in: hosting.bounds, to: rep)

            guard let png = rep.representation(using: .png, properties: [:]) else {
                fputs("Failed to encode PNG for \(shot.filename)\n", stderr)
                return 1
            }
            let outURL = URL(fileURLWithPath: outputDir).appendingPathComponent(shot.filename)
            do {
                try png.write(to: outURL)
                print("Captured \(shot.filename) (\(rep.pixelsWide)x\(rep.pixelsHigh))")
            } catch {
                fputs("Failed to write \(shot.filename): \(error)\n", stderr)
                return 1
            }
        }

        // Also verify real WAV export round-trip during capture suite
        if let ir = cache[ChamberPresets.whisperingGallery.id]?.0 {
            do {
                let wav = try WAVExporter.encode(ir: ir, bitDepth: .pcm24)
                let _ = try WAVExporter.parseHeader(wav)
                try wav.write(to: URL(fileURLWithPath: outputDir).appendingPathComponent("whispering-gallery-ir.wav"))
                print("Verified WAV export: \(wav.count) bytes")
            } catch {
                fputs("WAV export check failed: \(error)\n", stderr)
                return 1
            }
        }
        return 0
    }
}
