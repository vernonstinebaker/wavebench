# AGENTS.md — Wavebench

Guidance for AI coding agents working on `Wavebench` (`git@orangepi:vds/wavebench.git`).

A native macOS app built with Swift 6, SwiftUI, AppKit, Metal, `Accelerate`/`vDSP`, and `AVAudioEngine` for real-time 2D FDTD wave-equation acoustic simulation, live convolution reverb auditioning, and stereo `.wav` Impulse Response export. Inherits shared workspace rules from `../AGENTS.md`.

## Repository Layout

- `Package.swift` — Local SwiftPM package exposing `WavebenchCore` and Swift Testing target `WavebenchCoreTests` (zero third-party dependencies).
- `Sources/WavebenchCore/` — Platform-clean physics, DSP, and export core:
  - `AcousticMaterial.swift` — Physical materials (`concrete`, `glass`, `timber`, `foam`, `velvet`) with Sabine-inspired absorption & reflection gains.
  - `ChamberGeometry.swift` — `320 × 200` Cartesian grid, line/rect/ellipse/brush rasterizers, stereo mic pair geometry, and `Codable` `ChamberDocument`.
  - `ChamberPresets.swift` — 6 architectural presets (`Whispering Gallery`, `Baffled Studio`, `Double-Slit`, `Cathedral Transept`, `Helmholtz Cavity`, `Anechoic Room`).
  - `WaveFieldSolver.swift` — CFL-stable 2D FDTD solver with 1st-order Mur ABC, cubic velocity-damped sponge (`σ`), high-pass wake filter, and Catmull-Rom IR baking.
  - `AcousticAnalytics.swift` — `vDSP` Schroeder EDC, RT60 (T30/T20/T10), EDT, C80, D50, DRR, IACC, and Nyquist-safe 1/3-octave FFT spectrum.
  - `DryStimuli.swift` — 5 synthesized dry audio stimuli (`rimshot`, `handclap`, `pluckedString`, `glassChime`, `diracClick`).
  - `ConvolutionEngine.swift` — `vDSP` direct/FFT stereo convolution with equal-power wet/dry mix.
  - `WAVExporter.swift` — Pure-Swift RIFF/WAVE encoder (`24-bit PCM` and `32-bit IEEE Float`).
  - `ReportExporter.swift` — Markdown and JSON acoustic measurement reports.
- `Sources/WavebenchMac/` — macOS app target (`Wavebench.app`):
  - `WaveField.metal` / `MetalWaveCanvasView.swift` — GPU FDTD compute shader + 4 optical render modes (`Schlieren`, `Interference`, `Energy SPL`, `Blueprint`) with 4-tap wall edge anti-aliasing and offscreen snapshot readback.
  - `AudioAuditionEngine.swift` — `AVAudioEngine` live playback + custom audio file loader.
  - `WavebenchStore.swift` — `@MainActor @Observable` state, Undo/Redo, background IR baking, import/export.
  - `WavebenchTheme.swift` — Adaptive Anechoic Slate / Drafting Vellum tokens & custom `AcousticSegmentedPicker`.
  - `WavebenchSidebarView.swift`, `AcousticTelemetryDockView.swift`, `WavebenchInspectorView.swift`, `WavebenchWindowView.swift`, `WavebenchApp.swift`.
- `Tests/WavebenchCoreTests/` — 22 Swift Testing unit & physics regression tests across 4 suites.
- `Wavebench.xcodeproj/project.xcproj` — Xcode 27 JSON project referencing `.` as a local SwiftPM package.

## Key Conventions

- **Xcode project format**: `project.xcproj` JSON only; canonicalize with `"$(xcrun --find xcprojformatter)" --update Wavebench.xcodeproj`.
- **Signing**: `Config/Signing.xcconfig` contains only `#include? "Local.xcconfig"`; `Config/Local.xcconfig` is a gitignored symlink to `/Users/vds/Config/Local.xcconfig`. Never commit `DEVELOPMENT_TEAM`.
- **Versioning**: Conditional `Inject Git Version` build phase writes `CFBundleShortVersionString` (`YYYY.M.D`), `CFBundleVersion` (`YYYYMMDDNN`), and `GitCommit` only when changed so the CodeSign seal stays valid.
- **Source of truth**: Gitea (`git@orangepi:vds/wavebench.git`) is the source of truth; GitHub (`vernonstinebaker/wavebench`) is a push mirror (`sync_on_commit`).

## Common Commands

```bash
# Run core tests (Release mode is ~10x faster for FDTD tests)
swift test -c release

# Clean Release build
xcodebuild -project Wavebench.xcodeproj -scheme WavebenchMac -configuration Release -derivedDataPath build/DerivedData clean build

# Verify CodeSign seal
codesign --verify --deep --strict build/DerivedData/Build/Products/Release/Wavebench.app

# Capture verification screenshots + sample WAV
build/DerivedData/Build/Products/Release/Wavebench.app/Contents/MacOS/Wavebench --capture-suite /tmp/wavebench-shots
```
