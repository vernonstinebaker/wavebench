# DECISIONS.md — Wavebench

## 2026-12-25 — Product Name: `Wavebench`
Checked potential names (`Echoform`, `Sabine`, `Plenum`) and all collided with existing audio/macOS software. `Wavebench` is crisp, architectural, self-explanatory, and free of collisions.

## 2026-12-25 — Architecture: Local SwiftPM Core + Metal 2D FDTD + Xcode 27 JSON `.xcodeproj`
- `WavebenchCore` holds all deterministic physics, geometry, presets, `vDSP` acoustic analytics, FFT convolution, dry audio synthesis, and RIFF/WAVE export so every invariant is unit-testable with Swift Testing (`swift test`).
- `WavebenchMac` uses Metal compute (`wave_step_kernel`) and fragment (`wave_render_fragment`) shaders for zero-copy 60 fps wave simulation and Schlieren rendering on Apple Silicon, paired with `AVAudioEngine` for live convolution audition.
- Zero third-party dependencies to maximize reliability, portability, and build speed.
- Signing uses fleet `Config/Signing.xcconfig` (`#include? "Local.xcconfig"`) and gitignored symlink to `/Users/vds/Config/Local.xcconfig`; versioning uses the conditional `Inject Git Version` phase.

## 2026-12-25 — Acoustic Grid & Physics Tuning
- Default grid: `320 × 200` (16:10 architectural proportion), default physical width `12.0 m` (`dx = 0.0375 m`, height `7.5 m`).
- Speed of sound: `343.0 m/s`. With CFL factor `c² = 0.42` (`courant = sqrt(0.42) ≈ 0.648`, safely below the 2D stability ceiling `1/√2 ≈ 0.7071`), each simulation step represents `dt = courant * dx / c ≈ 70.85 µs` (`~14,114 Hz` internal grid sample rate).
- This gives crisp physical resolution up to `~2.3 kHz` free of heavy numerical dispersion, ideal for architectural early reflections, room modes, whispering-gallery focusing, and double-slit diffraction, while keeping a 1.5 s IR bake fast on CPU (~hundreds of ms) and real-time playback effortless on GPU at 60 fps.
- Outer 12-cell sponge absorbing layer (quadratic damping ramp) simulates open-air radiation cleanly so waves do not falsely bounce off the window border.
- Baked IRs are linearly resampled to `44100 Hz` (with subtle high-frequency air absorption filtering) and normalized with DC offset removal for studio-safe `.wav` export.

## 2026-12-25 — Visual Identity: Anechoic Slate & Drafting Vellum
Rejected CRT phosphor green (fatiguing, gimmicky in light mode) and ultra-minimal gallery white (weak material differentiation) in favor of an architectural acoustics drafting table aesthetic inspired by Braun instruments and optical Schlieren photography: matte slate dark (`#111316`) / warm archival vellum light (`#F6F3EC`), cobalt & amber pressure fronts, brass instrument callouts, hairline gridlines, and tabular SF Mono readouts.

## 2026-12-25 — Zero-Permission Design & Live Audition Safety
No microphone, camera, screen-recording, or file-access TCC dialogs are required on launch. Dry audition stimuli (`rimshot`, `handclap`, `pluckedString`, `glassChime`, `diracClick`) are synthesized purely in Swift. Users can also drop or import their own `.wav`/`.aiff`/`.m4a` via `NSOpenPanel`. If no audio output device exists, `AudioAuditionEngine` reports a calm non-blocking status instead of crashing.
