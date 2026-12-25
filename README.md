# Wavebench

**A real-time Metal 2D wave-equation acoustic chamber where you draw architectural rooms and physical materials, watch pressure waves reflect, diffract, and interfere at 60 fps, audition live CoreAudio convolution reverb on dry audio, and export studio-grade stereo `.wav` Impulse Responses.**

<p align="center">
  <img src="docs/assets/AppIcon-1024.png" width="128" alt="Wavebench app icon" />
</p>

## Highlights

- **Real-Time Metal 2D FDTD Wave Field**: Solves the 2D scalar acoustic wave equation directly on Apple Silicon GPUs with a CFL-stable stencil, 1st-order Mur absorbing boundaries, and a cubic velocity-damped sponge layer — zero network, zero third-party dependencies, zero TCC permission prompts.
- **4 Optical Visualization Modes (`⌘1`–`⌘4`)**: **Schlieren** (warm amber compression / cool cobalt rarefaction), **Interference** (copper/gold harmonic contours with teal nodal fringes), **Energy SPL** (time-integrated Inferno room energy heatmap), and **Blueprint** (cyanotype drafting view with hatched limestone walls).
- **6 Architectural Chamber Presets (`1`–`6`)**: **Whispering Gallery** (ellipse with source & stereo mic at the exact geometric foci), **Baffled Studio**, **Double-Slit Diffraction**, **Cathedral Transept**, **Helmholtz Cavity**, and **Anechoic Reference**.
- **Physical Material Painting**: Draw straight walls or freehand baffles using **Concrete** (`α 0.02`), **Glass** (`α 0.05`), **Timber** (`α 0.14`), **Acoustic Foam** (`α 0.68`), and **Velvet Drape** (`α 0.88`). Drag the Source (`S`) or Stereo Mic (`L/R`) anywhere to inspect live path distance, delay (`ms`), and ITD.
- **Live Acoustic Telemetry (`Accelerate` / `vDSP`)**: Real-time **RT60** (T30/T20 regression), **EDT**, **C80**, **D50**, **DRR**, **IACC**, **Impulse (L/R)** waveform, **Schroeder EDC (dB)** decay curve, and **1/3-octave FFT spectrum**.
- **Built-In CoreAudio Convolution Audition (`Space`)**: Synthesizes 5 dry stimuli (*Rimshot*, *Handclap*, *Plucked String*, *Glass Chime*, *Dirac Click*) — or load your own `.wav`/`.aiff`/`.m4a` — and convolves them via `vDSP` FFT overlap-add straight into `AVAudioEngine`.
- **Studio Export (`⌘E` / `⇧⌘E`)**: Export **24-bit PCM** or **32-bit IEEE Float** stereo `.wav` Impulse Responses (`44.1 kHz` / `48 kHz`), plus **Markdown** or **JSON** acoustic measurement reports and `.wavebench` chamber documents.

## Screenshots

| Whispering Gallery — Dark (Anechoic Slate) | Whispering Gallery — Light (Drafting Vellum) |
|---|---|
| ![Whispering Gallery Dark](docs/screenshots/01_whispering_gallery_dark.png) | ![Whispering Gallery Light](docs/screenshots/02_whispering_gallery_light.png) |

| Double-Slit Diffraction (Interference) | Baffled Studio (Energy SPL & Inspector) |
|---|---|
| ![Double-Slit Diffraction](docs/screenshots/03_double_slit_diffraction.png) | ![Baffled Studio Energy SPL](docs/screenshots/04_baffled_studio_spl.png) |

| Cathedral Transept (Blueprint Cyanotype) | Helmholtz Cavity (1/3-Octave Spectrum) |
|---|---|
| ![Cathedral Transept Blueprint](docs/screenshots/05_cathedral_blueprint.png) | ![Helmholtz Cavity](docs/screenshots/06_helmholtz_cavity_dark.png) |

| Anechoic Reference (Compact 960×640, Light) |
|---|
| ![Anechoic Reference Compact](docs/screenshots/07_anechoic_compact.png) |

## Keyboard Shortcuts

| Shortcut | Action |
|---|---|
| `Space` | Emit pulse at Source & audition convolved audio |
| `1` – `6` | Load architectural chamber presets |
| `⌘1` – `⌘4` | Switch visualizer (*Schlieren*, *Interference*, *Energy SPL*, *Blueprint*) |
| `⌘R` | Reset wave field |
| `⌥⌘I` | Toggle Physics, Mic & Export Inspector |
| `⌘Z` / `⇧⌘Z` | Undo / Redo geometry edits |
| `⌘O` / `⌘S` | Open / Save `.wavebench` chamber JSON |
| `⌘E` | Export stereo `.wav` Impulse Response |
| `⇧⌘E` | Export acoustic report (Markdown) |

## How to Use

1. Launch **Wavebench** — it opens immediately on the live **Whispering Gallery** with zero setup or API keys.
2. Click anywhere inside the chamber with the **Pulse** tool to drop a pressure wave, or press **`Space`** to hear the room convolved with the selected dry stimulus.
3. Select **Wall** or **Brush**, pick a material (*Concrete*, *Glass*, *Timber*, *Acoustic Foam*, *Velvet Drape*), and sculpt the room. The telemetry dock automatically re-bakes the stereo Impulse Response and Schroeder decay curve.
4. Drag **`S`** or **`L/R`** directly in any tool mode to inspect direct-path arrival delay, stereo imaging (`IACC`), and reflections.
5. Open the Inspector (`⌥⌘I`) to tune room scale (`m`), mic spacing/angle, IR length, sample rate (`44.1 / 48 kHz`), and bit depth (`24-bit PCM / 32-bit Float`), then click **WAV** (`⌘E`) to drop your bespoke space into any DAW.

## How to Build & Test

Requires **macOS 15+** and **Xcode 27+**. Zero third-party dependencies.

```bash
# Run the Swift Testing core suite (22 tests)
swift test -c release

# Copy signing config template (never commit a real team ID)
cp Config/Local.xcconfig.example Config/Local.xcconfig

# Clean Release build
xcodebuild -project Wavebench.xcodeproj -scheme WavebenchMac -configuration Release -derivedDataPath build/DerivedData clean build

# Verify CodeSign seal
codesign --verify --deep --strict build/DerivedData/Build/Products/Release/Wavebench.app

# Generate deterministic verification screenshots & IR sample
build/DerivedData/Build/Products/Release/Wavebench.app/Contents/MacOS/Wavebench --capture-suite /tmp/wavebench-shots
```

## Honest Strengths & Weaknesses

**Strengths**
- Instant "wow" moment within 10 seconds with real GPU 2D FDTD physics, live CoreAudio convolution, and zero permission prompts.
- Authentic architectural drafting-table visual identity across both Dark (*Anechoic Slate*) and Light (*Drafting Vellum*) modes.
- Verified acoustic math: Mur ABC + cubic velocity-damped sponge keeps the Anechoic Room at `0.11 s` RT60 (`D50 = 100%`) while the Cathedral Transept rings out at `1.63 s` (`D50 = 24%`).
- Zero third-party dependencies, 22/22 Swift Testing tests passing, zero compiler warnings.

**Weaknesses / Scope Limits**
- **2D planar acoustics only**: captures floorplan reflections, focusing, and diffraction accurately, but does not model ceiling height or 3D vertical flutter modes.
- **Band-limited grid resolution**: at `320 × 200` and default `12 m` room width, clean dispersion-free bandwidth extends up to `~2.3–4 kHz` rather than full `20 kHz`. For lush treble air in music production, pair exported IRs with gentle high-shelf EQ or convolution damping.
- **Offline CPU IR baking**: editing walls debounces a background CPU bake (~0.3–1.5 s on Apple Silicon) while the GPU wave canvas runs continuously at 60 fps.

## License

MIT License — Copyright (c) 2026 Vernon Stinebaker. See [LICENSE.md](LICENSE.md).
