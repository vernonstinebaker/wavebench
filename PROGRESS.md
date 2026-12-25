# PROGRESS.md — Wavebench

Last updated: 2026-12-25 (Asia/Shanghai)

## Preflight Results (Verified)

| Check | Result |
|---|---|
| OS / Hardware | macOS 27.4 (Build `26D5036l`), Apple M4 Pro, 64 GiB RAM |
| Xcode / Swift | Xcode 27.3 (Build `27C47`), Apple Swift 6.4.4 (`arm64-apple-macosx27.4.0`) |
| Xcode Project Tools | `xcprojformatter` and `xcodeproj` under Xcode.app; `swiftpm2xcproj` at `~/.local/bin/swiftpm2xcproj` |
| Disk Space | 457 GiB available |
| Gitea / GitHub CLIs | `gt` v2.1.0 (`orangepi` logged in as `vds`), `gh` v2.108.0 (`vernonstinebaker`) |
| Signing Config | `/Users/vds/Config/Local.xcconfig` symlinked at `Config/Local.xcconfig` (gitignored) |
| Ecosystem Inventory | Surveyed `~/Programming/Swift` (70+ dirs) and all sibling `~/Programming/*` dirs |

## Milestones

- [x] Preflight checks & ecosystem inventory
- [x] Phase 1: Ideation & uniqueness research (`UNIQUENESS.md`)
- [x] Phase 0: Repository bootstrap, `Config/Signing.xcconfig`, `LICENSE.md`, `.gitignore`, `DECISIONS.md`, `PLAN.md`
- [x] Phase 2: Design brief (`DESIGN.md`), 3 visual direction mockups, custom app icon (`.appiconset` + `docs/assets/AppIcon-1024.png`)
- [x] Phase 3A–3D: `WavebenchCore` — Materials, geometry, 6 presets, 2D FDTD solver (Mur ABC + velocity-damped sponge), `vDSP` analytics, dry stimuli, FFT convolution, 24/32-bit WAV & report exporters (22/22 Swift Testing + mutation checks)
- [x] Phase 3E: `WavebenchMac` — Metal compute/fragment shaders, SwiftUI/AppKit UI, CoreAudio audition, Xcode 27 `project.xcproj`, conditional `Inject Git Version`, verified CodeSign seal
- [x] Phase 4: 5 full test, capture, visual review & polish rounds (`ISSUES.md`), `docs/screenshots/`, `README.md`, `AGENTS.md`
- [x] Phase 5: Push to Gitea (`vds/wavebench`), GitHub mirror (`vernonstinebaker/wavebench`), update & push portfolio (`9d013ff`)

## Known Issues

None open — see `ISSUES.md` for all 13 resolved items across Rounds 1–5.

## Published Links

- Gitea (source of truth, private): `git@orangepi:vds/wavebench.git`
- GitHub push mirror (public): `https://github.com/vernonstinebaker/wavebench` (`sync_on_commit: true`, verified matching HEAD, empty `last_error`)
- Portfolio page: `https://vernonstinebaker.github.io/projects/wavebench.html` (commit `9d013ff`)
