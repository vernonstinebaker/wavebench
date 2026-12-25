# PROGRESS.md — Wavebench

Last updated: 2026-12-25 (Asia/Shanghai)

## Preflight Results (Verified)

| Check | Result |
|---|---|
| OS / Hardware | macOS 27.4 (Build `26D5036l`), Apple M4 Pro, 64 GiB RAM |
| Xcode / Swift | Xcode 27.3 (Build `27C47`), Apple Swift 6.4.4 (`arm64-apple-macosx27.4.0`) |
| Xcode Project Tools | `xcprojformatter` and `xcodeproj` at `/Applications/Xcode.app/Contents/Developer/usr/bin/`; `swiftpm2xcproj` at `~/.local/bin/swiftpm2xcproj` |
| Disk Space | 457 GiB available on `/System/Volumes/Data` |
| Gitea CLI (`gt`) | `gt` v2.1.0, logged in to `http://orangepi:3000` as `vds` |
| GitHub CLI (`gh`) | `gh` v2.108.0, logged in as `vernonstinebaker` (SSH protocol, `repo` scope) |
| Signing Config | `/Users/vds/Config/Local.xcconfig` present (`-rw-------`); symlinked at `Config/Local.xcconfig` (gitignored) |
| Screen / Script Tools | `screencapture`, `osascript`, `python3`, `sips` all present |
| Sibling Conventions | Read `~/Programming/Swift/AGENTS.md`, `Marrow/AGENTS.md`, `Marrow/Marrow.xcodeproj/project.xcproj`, `~/Programming/Websites/portfolio/AGENTS.md`, `PLAN.md`, `index.html`, `projects/marrow.html` |
| Ecosystem Inventory | Surveyed `~/Programming/Swift` (70+ dirs) and all sibling `~/Programming/*` dirs (`AI`, `Android`, `Deno`, `Java`, `Python`, `Rust`, `Tools`, `TypeScript`, `Websites`, `Workspaces`, `Zig`, `claw`, `go`, `mcp`) |

## Milestones

- [x] Preflight checks & ecosystem inventory
- [x] Phase 1: Ideation & uniqueness research (`UNIQUENESS.md`)
- [x] Phase 0: Repository bootstrap, `Config/Signing.xcconfig`, `LICENSE.md`, `.gitignore`, `DECISIONS.md`, `PLAN.md`
- [ ] Phase 2: Design brief (`DESIGN.md`), 3 visual direction mockups, custom app icon (`.appiconset` + `docs/assets/AppIcon-1024.png`)
- [ ] Phase 3A: `WavebenchCore` — Acoustic materials, chamber geometry & 6 architectural presets (TDD + mutation check)
- [ ] Phase 3B: `WavebenchCore` — 2D FDTD wave-equation solver & stereo IR baking (TDD + mutation check)
- [ ] Phase 3C: `WavebenchCore` — `vDSP` Schroeder RT60, EDT, C80, D50, IACC, 1/3-octave spectrum (TDD + mutation check)
- [ ] Phase 3D: `WavebenchCore` — Dry stimuli, FFT convolution, 24-bit/32-bit WAV & report exporters (TDD + mutation check)
- [ ] Phase 3E: `WavebenchMac` — Metal compute/fragment shaders, SwiftUI/AppKit UI, CoreAudio audition, Xcode 27 `project.xcproj`
- [ ] Phase 4: 5 full test, capture, visual review & polish rounds (`ISSUES.md`)
- [ ] Phase 5: Push to Gitea (`vds/wavebench`), GitHub mirror (`vernonstinebaker/wavebench`), update & push portfolio

## Known Issues

None yet.
