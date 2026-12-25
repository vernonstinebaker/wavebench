# ISSUES.md — Wavebench

Tracking every visual, UX, physics, and functional issue across all 5 Phase 4 polish rounds.

## Round 1 — Initial Release Build & Capture Inspection

| ID | Severity | Area | Issue | Status |
|---|---|---|---|---|
| WB-01 | P0 | Physics (`WaveFieldSolver`) | `Anechoic Room` reported `RT60 = 1.74 s` instead of near-zero due to weak sponge damping and 2D Green's function tail wake. | **Fixed (Round 4)** — 1st-order Mur ABC + cubic velocity-damped sponge (`σ` 0→0.42 over 20 cells) + high-pass wake cleanup brought `Anechoic Room` to **`0.11 s`**, `D50 = 100%`, `C80 = +42.5 dB`. |
| WB-02 | P0 | UI / Identity | System blue macOS accent on segmented pickers and toggles clashed with the Braun-Bauhaus slate/vellum/amber identity. | **Fixed (Round 2)** — Replaced with custom `AcousticSegmentedPicker` and root `.tint(WavebenchTheme.amber)`. |
| WB-03 | P1 | Shader (`WaveField.metal`) | `Blueprint` mode used amber/cobalt waves instead of unmistakable architectural cyanotype. | **Fixed (Round 2)** — Chalk-white (+) / ice-cyan (-) contours with white hatched limestone walls on deep cyanotype navy. |
| WB-04 | P1 | Shader (`WaveField.metal`) | Curved and angled walls showed blocky nearest-neighbor texel steps at cell boundaries. | **Fixed (Round 2)** — Added 4-tap bilinear coverage smoothing and crisp air-facing bevel highlights. |
| WB-05 | P1 | Typography (`Sidebar`) | `SectionLabel("Material (α Absorption)")` uppercased Greek `α` to `A`. | **Fixed (Round 2)** — Preserved lowercase `(α absorption)` alongside uppercase `MATERIAL`. |
| WB-06 | P1 | Layout (`TelemetryDock`) | Compact `960×640` window wrapped `C80` (`+4.2\ndB`) onto two lines. | **Fixed (Round 2)** — Added `.lineLimit(1).fixedSize(horizontal: true, vertical: false)`. |
| WB-07 | P1 | Layout (`Sidebar`) | At `1280×800`, 4 of 5 Audition Stimuli and `Load Custom Audio…` scrolled below the fold. | **Fixed (Round 2)** — Compact 2-column stimulus grid keeps every preset, tool, material, and stimulus above the fold. |
| WB-08 | P1 | Layout (`Inspector`) | `Solid Cells` clipped at the bottom of the inspector at `1280×800`. | **Fixed (Round 2)** — Tightened vertical spacing; all sections fit cleanly above the fold. |
| WB-09 | P1 | Shader (`WaveField.metal`) | `Energy SPL` heatmap was under-exposed in `Baffled Studio`. | **Fixed (Round 2)** — Richer logarithmic dynamic curve exposes standing-wave hot/cold zones clearly. |
| WB-10 | P1 | UX (`Header` & `Overlay`) | Header subtitle repeated preset title; scale bar used hardcoded `.position(...)`. | **Fixed (Round 2)** — Clean deduplicated subtitle and layout-safe bottom-left scale bar padding. |

## Round 2 — Demanding Apple Designer Review
All 10 items above resolved, rebuilt cleanly (zero warnings), and verified visually in `/tmp/wavebench-shots-r2`.

## Round 3 — First-Time User & Edge-Case Torture Test
| ID | Severity | Area | Issue | Status |
|---|---|---|---|---|
| WB-11 | P0 | Crash (`AcousticAnalytics`) | `computeSpectrumBands` crashed with `Range requires lowerBound <= upperBound` when analyzing a `22050 Hz` IR (1/3-octave band center above Nyquist). | **Fixed (Round 3)** — Guarded `fLow >= sampleRate * 0.5` and clamped `bLow`; verified with 22-test Release suite. |
| WB-12 | P2 | Layout (`Inspector`) | Fleet version string (`2026.12.25 (2026122505, 076f74f)`) truncated by 4 characters. | **Fixed (Round 3)** — Tuned font size & `minimumScaleFactor(0.65)`; full string renders cleanly in Round 5 captures. |
| WB-13 | P2 | Shader (`WaveField.metal`) | Double-Slit diffraction fringes on the right of the barrier were fainter than the source-side reflection. | **Fixed (Round 3)** — Boosted `Interference` mid-amplitude sensitivity and teal destructive-node ring contrast. |

## Round 4 — Physics & Motion Verification
- Verified `seq_01_t40.png` → `seq_02_t120.png` → `seq_03_t240.png` → `seq_04_t360.png` show smooth elliptical wave propagation and focal convergence onto the `(L/R)` stereo mic pair.
- Upgraded outer absorbing boundary to **1st-order Mur ABC + cubic velocity-damped sponge (`σ`)** in both `WaveFieldSolver.swift` and `WaveField.metal`.
- Verified `afinfo` confirms valid 24-bit PCM stereo `44100 Hz` `WAVE` export (`238,140` audio bytes, `0.900 s`).

## Round 5 — Clean Verification Pass
- `swift test -c release`: **22/22 passed in 1.514 s** (0 failures).
- Clean Release `xcodebuild`: **BUILD SUCCEEDED, 0 compiler warnings**.
- `codesign --verify --deep --strict`: **CODESIGN OK**.
- Live GUI launch & quit test: launched cleanly (~109 MB RSS) and quit cleanly via AppleScript.
- Final visual inspection of all 7 screenshots in `/tmp/wavebench-shots-final`: **0 functional bugs, 0 visual flaws.**
