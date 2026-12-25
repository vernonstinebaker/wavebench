# DESIGN.md — Wavebench

## 1. The Feeling
An **architectural acoustics drafting table** built by Braun and Dieter Rams for modern Apple Silicon. Quiet, calibrated, tactile, and zero hype — no purple-blue gradients, no glowing orbs, no generic glass cards, no sparkle icons. Every pixel looks like a precision physical instrument where sound becomes visible architecture.

## 2. The Signature Moment
On first launch, **Wavebench** opens directly onto the **Whispering Gallery** — an elliptical limestone-and-brass chamber with the Sound Source (`S`) at one geometric focus and the Stereo Microphone Pair (`L/R`) at the other. Before the user reads a single word, a band-limited acoustic impulse blossoms outward in warm **amber** (compression) and cool **cobalt** (rarefaction), hugs the curved walls, converges onto the opposite focus, and builds the live **stereo Impulse Response**, **Schroeder RT60 decay curve**, and **1/3-octave frequency response** in the telemetry dock below. Clicking anywhere in the chamber or pressing `Space` fires a new pulse *and* auditions a real CoreAudio convolution reverb on a synthesized rimshot, handclap, plucked string, or glass chime.

## 3. Three Visual Directions Explored

Rendered mockups live in `docs/design/`:

| Direction | File | Summary | Verdict |
|---|---|---|---|
| **A — Anechoic Slate & Drafting Vellum** | `docs/design/01_anechoic_slate_vellum.png` | Matte charcoal slate (`#111316`) dark mode / warm archival drafting vellum (`#F6F3EC`) light mode. Schlieren amber/cobalt bipolar wavefronts. Brushed brass acoustic accents. | **SELECTED.** Bipolar polarity is readable instantly, walls read with architectural materiality, and light/dark both feel like authentic studio instruments. |
| **B — Oscilloscope Phosphor Lab** | `docs/design/02_oscilloscope_phosphor.png` | CRT green phosphor on obsidian grid. | **Rejected.** Single hue obscures positive/negative pressure phase and creates severe fatigue in light mode. |
| **C — Architectural Gallery White** | `docs/design/03_gallery_monochrome.png` | Stark alabaster with graphite ink. | **Rejected.** Prints beautifully, but acoustic materials (concrete, glass, timber, foam, velvet) lose quick peripheral distinction during live drawing. |

## 4. Layout & Main Interaction
- **Left Sidebar (`248 pt`)**:
  - **Chambers** (6 architectural presets with `1`–`6` shortcuts): *Whispering Gallery*, *Baffled Studio*, *Double-Slit Diffraction*, *Cathedral Transept*, *Helmholtz Cavity*, *Anechoic Reference*.
  - **Tools**: *Pulse* (click to emit live wave), *Wall* (straight architectural segment), *Brush* (freehand wall/damping), *Move* (drag `S` source or `L/R` stereo mic), *Erase*.
  - **Materials** (physical absorption α shown in tabular mono): *Concrete* (`0.02`), *Glass* (`0.05`), *Timber* (`0.14`), *Acoustic Foam* (`0.68`), *Velvet Drape* (`0.88`).
  - **Audition Stimulus**: *Rimshot*, *Handclap*, *Plucked String*, *Glass Chime*, *Dirac Click*, or drop/open custom audio.
- **Primary Stage (Metal `MTKView`, fills remaining width)**:
  - Architectural millimeter/meter grid with scale bar (`1 m`) and subtle hairline border.
  - 4 real-time Metal visualizers (`⌘1`–`⌘4`): **Schlieren** (amber/cobalt pressure), **Interference** (warm copper/gold harmonic magnitude), **Energy SPL** (time-integrated room energy heatmap), **Blueprint** (clean cyanotype drafting mode).
  - Crisp diegetic `S` (amber) and `L/R` (cobalt) markers with direct-path dashed measurement line and live distance (`m`) / delay (`ms`) readout.
- **Telemetry Dock (`184 pt`, bottom)**:
  - Headline acoustic metrics in tabular SF Mono: **RT60**, **EDT**, **C80**, **D50**, **DRR**, **IACC**, **Direct Delay**.
  - Tabbed real-time plots: **Impulse (L/R)**, **Schroeder EDC (dB)**, **1/3-Octave Spectrum (Hz)**.
  - Live **Wet/Dry** audition slider and **Play Convolved** / **Export `.wav`** actions.
- **Optional Inspector (`⌥⌘I`, `276 pt`, right)**:
  - Room physical scale (`width m`, `speed of sound`), IR bake duration, sample rate (`44.1 kHz` / `48 kHz`), WAV bit depth (`24-bit PCM` / `32-bit Float`), mic spacing & angle, and Markdown/JSON acoustic report export.

## 5. Typography, Color, Motion & Accessibility
- **Typography**: SF Pro for UI labels and hierarchy; **SF Mono (`.monospacedDigit()`)** for all acoustic units (`s`, `ms`, `dB`, `m`, `α`, `Hz`) so live updates never jitter horizontally.
- **Color**: Semantic adaptive tokens in `WavebenchTheme.swift` supporting both **Anechoic Slate (Dark)** and **Drafting Vellum (Light)** with strong WCAG contrast on text, hairlines, and telemetry charts.
- **Motion**: Physics-driven 60 fps Metal FDTD wave simulation; UI transitions use short, damped springs (`response: 0.28, dampingFraction: 0.86`); honors `accessibilityReduceMotion` by reducing auto-pulse motion and offering clean step/static wave inspection.
- **Sound**: Real synthesized stimuli convolved via `Accelerate`/`vDSP` FFT overlap-add with the live baked stereo IR; zero clipping via safe peak normalization.
- **Accessibility**: Full VoiceOver labels on every control, preset, material swatch, and metric; complete keyboard shortcuts (`Space`, `1`–`6`, `⌘1`–`⌘4`, `⌘B`, `⌘E`, `⇧⌘E`, `⌥⌘I`, `⌘Z`/`⇧⌘Z`, `⌘O`/`⌘S`, `⌘R`).

## 6. App Icon
`docs/assets/AppIcon-1024.png` + compiled macOS `.appiconset` (`16` to `1024 px` 1x/2x): matte slate rounded square with a subtle drafting grid, brushed-brass elliptical whispering-gallery ring with vertical aperture slit, Schlieren amber & cobalt wavefronts radiating from the source focus and converging on the microphone focus.
