# PLAN.md — Wavebench

## Vision
**Wavebench** is a native macOS acoustic chamber studio where you draw architectural rooms and physical materials, watch 2D pressure waves reflect, diffract, and interfere in real time on Metal, audition live CoreAudio convolution reverb on dry audio, and export studio-grade stereo `.wav` Impulse Responses.

## Phases

1. **Phase 0–1 (Complete)**: Preflight, ecosystem audit, ideation (35 concepts), uniqueness verification (`UNIQUENESS.md`), repo bootstrap with fleet signing/versioning conventions.
2. **Phase 2**: Design brief (`DESIGN.md`), 3 rendered visual-direction mockups (`docs/design/`), custom architectural app icon (`docs/assets/AppIcon-1024.png` + `Assets.xcassets/AppIcon.appiconset`).
3. **Phase 3 (TDD + Mutation Checks)**:
   - `3A`: Materials, chamber geometry, drawing primitives, stereo mic pair, 6 architectural presets.
   - `3B`: CFL-stable 2D FDTD solver, PML sponge boundary, stereo IR baker, energy intensity map.
   - `3C`: `Accelerate`/`vDSP` Schroeder EDC, RT60 (T20/T30), EDT, C80, D50, DRR, IACC, 1/3-octave FFT spectrum.
   - `3D`: Synthesized dry stimuli, `vDSP` FFT overlap-add convolution, 24-bit PCM / 32-bit Float RIFF/WAVE exporter, Markdown/JSON report exporter.
   - `3E`: Metal compute & fragment shaders, interactive `MTKView` canvas, `AVAudioEngine` auditioning, SwiftUI/AppKit chrome, Xcode 27 JSON `.xcodeproj`, fleet versioning build phase.
4. **Phase 4**: 5 full rounds of testing, `--capture-suite` visual captures, live app launch/quit checks, wave-sequence motion verification, edge-case torture tests, Apple Designer & first-time-user reviews, fixes logged in `ISSUES.md`, final `README.md` and `AGENTS.md`.
5. **Phase 5**: Create `vds/wavebench` on Gitea, mirror to public `vernonstinebaker/wavebench` on GitHub, verify HEAD sync & empty `last_error`, update & push portfolio (`~/Programming/Websites/portfolio`).
