# UNIQUENESS.md — Wavebench

Date: 2026-12-25 (Asia/Shanghai)

## 1. Ecosystem Inventory (`~/Programming`)

Before brainstorming, every directory under `~/Programming/Swift` and sibling directories under `~/Programming` was surveyed to avoid duplicating any existing project:

- **AI / Local LLM infra**: `Marrow` (zero-copy Metal X-ray for `.gguf`/`.safetensors`/MLX weights, memory floorplan, quant diff), `llmserverplus`, `LLMChat`, `PiChat`, `LLMServerControl`, `NullClawUI`, `ZeroControl`, `osaurus`, `vmlx-swift-lm`, `tensorfold-iphone`, `hanzi`.
- **MCP / Memory / Data**: `HealthData`, `PotdMCP`, `OMStats`, `mempalace`, `webdav-mcp`, `vikunja-mcp`, `web-mcp`, `apple-notes-mcp`, `playwright-mcp`, `webclaw`, `webdav-mcp`.
- **Networking / Fleet / Ops**: `UnifiedScanner`, `BonjourScanner`, `PingScanner`, `ARPListing`, `BeaconDetector`, `NetworkIdentifier`, `DDNSUpdater`, `WebhookMux`, `TelemetryDashboard`, `RemoteExecute`, `TailscaleSpeedTest`, `VPNSpeedTest`, `SparkESP32`.
- **Productivity / Apps**: `Reflect`, `Features`, `FDD.Tools`, `HabitPlus`, `KnowYour`, `PAR`, `SwiftTouch`, `iamhere` family, `Polyglot`, `EcoSpaceOptimizer`.
- **Web / Tools / Experiments**: `Deno/*`, `Rust/*`, `Zig/*` (`TensorFold`, `mlx-serve`, `mote`, `nemotron-decision`, `nullhub`), `Python/*` (`mlx-knife`, `qwen-benchmark`), `AI/*` (`whisper.cpp`, `llama.cpp`, `splitspeaker`).

**Gap identified**: Nothing in the ecosystem touches **real-time GPU physics simulation**, **architectural acoustics**, **Metal compute shaders for wave PDEs**, or **CoreAudio impulse-response synthesis & convolution**.

## 2. Raw Ideation (35 Ideas)

Starting from hidden Mac capabilities, neglected senses, physical objects, and unusual uses of Apple Silicon:

*First 10 (obvious — pushed past these):*
1. Menu bar CPU/thermal sparkline (excluded: system stat monitor).
2. Local LLM markdown editor (excluded: AI writing tool).
3. Floating clipboard history stack (excluded: clipboard manager).
4. Window tiling visualizer (excluded: window manager).
5. Developer command palette (excluded: launcher).
6. Keyboard typing rhythm metronome.
7. Screen color contrast picker with AI naming.
8. JSON tree diff viewer.
9. Regex railroad diagram studio.
10. Markdown slide deck presenter.

*Next 25 (pushing into physical senses, hidden OS facts, Metal compute, and culture):*
11. **Wavebench** — Real-time Metal 2D wave-equation acoustic chamber: draw architectural rooms and physical materials, watch pressure waves reflect, diffract, and interfere at 60 fps, audition live CoreAudio convolution reverb on dry audio, and export stereo `.wav` Impulse Responses.
12. **APFS CoW Extent Microscope** — Inspect physical disk block extents (`F_LOG2PHYS_EXT`) to visualize shared Copy-on-Write clones and snapshot-pinned blocks.
13. **SQLite B-Tree Microscope** — Map SQLite files down to physical 4 KiB pages and animate which pages a query actually touches.
14. **BPE Tokenizer Merge-Tree Lab** — Animate step-by-step byte-pair merges and expose glitch tokens across tokenizers.
15. **IEEE-754 Precision Telescope** — Infinite-zoom number line comparing FP32, FP16, BF16, FP8 (E4M3/E5M2) rounding gaps.
16. **Mach-O & Struct Cache-Line X-Ray** — Combine Mach-O segment treemaps with C/Swift struct padding and 64-byte cache-line boundary analysis.
17. **Metal Chladni Plate Studio** — Simulate vibrating metallic plates and nodal sand patterns with live synthesized bowing audio.
18. **Optical Bench (Snell & Diffraction)** — Real-time 2D Maxwell/ray-optics workbench with lenses, prisms, and thin-film interference.
19. **Thermal Diffusion Floorplan** — Draw house walls, insulation, and heaters to watch 2D heat-equation equilibrium.
20. **Magnetic Field Workbench** — Place dipoles, coils, and mu-metal shields to sculpt real-time field lines and Lorentz force paths.
21. **Trackpad Surface Pressure Sculptor** — Use Force Touch pressure contours as a heightmap brush for physical clay/relief stamps.
22. **Haptic Morse & Tactile Rhythm Composer** — Compose Taptic Engine waveforms with millisecond precision and preview patterns.
23. **Clock-Drift Seismograph** — Measure sub-millisecond drift between `mach_continuous_time`, `CLOCK_REALTIME`, and NTP peers.
24. **Unicode Confusable & Grapheme Dissector** — Visual microscope for zero-width joiners, bidi overrides, and homoglyph attacks.
25. **TLS Handshake Packet Stage** — Interactive timeline stepping through real local TLS 1.3 record framing and key schedules.
26. **Color Gamut Slicer (Display P3 vs sRGB)** — Slice 3D OKLCH/Lab solids live in Metal to inspect out-of-gamut colors on wide-gamut Macs.
27. **Font Hinting & Bezier Tension Lab** — Inspect raw OpenType glyph outlines, quadratic/cubic extrema, and subpixel rasterization.
28. **Audio Aliasing & Nyquist Mirror** — Interactive oscilloscope where raising sample frequency folds harmonics visibly across Nyquist.
29. **DNS Resolution Cascade Theater** — Animate iterative DNS resolution from root hints to authoritative records.
30. **Git DAG Strata** — Visualize repository history as geological sediment layers colored by module churn.
31. **PNG/JPEG Quantization Darkroom** — Scrub DCT/chroma subsampling blocks live and inspect residual difference planes.
32. **Bezier Easing Physics Bench** — Spring/damper ODE lab with real-time tactile preview comparing SwiftUI springs vs cubic curves.
33. **Acoustic Room Mode Standing-Wave Atlas** — Compute 3D rectangular eigenmodes for home studios (subset of Wavebench).
34. **Pendulum & Double-Pendulum Chaos Phase Map** — Map Lyapunov divergence basins in Metal with click-to-launch trajectories.
35. **Speaker Crossover Phase Aligner** — Simulate multi-way driver delays, polar lobes, and comb filtering in a 2D field.

## 3. Shortlist of 6 & Market Uniqueness Searches

Each shortlisted idea was tested against the web, Mac App Store, GitHub, Product Hunt, Hacker News, Reddit, and Setapp using 8+ differently worded queries (describing both behavior and likely names).

### Eliminated Candidates

1. **APFS CoW Extent Microscope** — *Dropped (existing equivalents).*
   - Searches: `"apfs" clone visualizer GUI macOS app`, `"duobolt" OR "daisydisk" APFS copy-on-write physical block extent map`, `macOS app "clonefile" deduplicate APFS GUI`, `apfs-clone-checker`, `apfs-compact`, `INODE_WAS_EVER_CLONED`, `F_LOG2PHYS_EXT visualizer`, `Setapp APFS clone`.
   - Closest products: [Clonemap](https://duobolt.app) (dedicated free macOS clone/snapshot visualizer), [Radix](https://github.com/colinvkim/Radix) (Swift/SwiftUI APFS-aware disk map), [Hyperspace](https://tidbits.com) & `diskDedupe` (Mac App Store), `dyorgio/apfs-clone-checker`, `natbro/apfs-compact`.
   - Verdict: Core space is already well covered.

2. **SQLite B-Tree Microscope** — *Dropped (existing equivalents).*
   - Searches: `"SQLite" physical page B-tree visualizer macOS app heatmap query pages`, `SQLite page inspector Mac App Store`, `dbstat visualizer`, `Synalyze It SQLite grammar`, `SQLite forensic page viewer`.
   - Closest products: SQLite Visualizer by Elusive Data (page layout maps, B-tree trace routes, record inspectors), SQLiteExplorer (Mac App Store — lists table/index/freelist/overflow pages), Synalyze It! with SQLite binary grammar.
   - Verdict: Existing visualizers cover the physical-page inspection core.

3. **BPE Tokenizer Merge-Tree Lab** — *Dropped (crowded web space, close to LLM infra).*
   - Searches: `macOS native app BPE tokenizer merge tree animation`, `"tokenizer" macOS native app SwiftUI BPE`, `macOS app compare LLM tokenizers side by side`, `"bpe-visualizer" OR "tiktokenizer" macOS desktop app`.
   - Closest products: `bpe-visualizer.com`, `tiktokenizer`, LLM Matrix Lab, `TiktokenSwift`, `posttrainllm`.
   - Verdict: Even though native Mac packaging is thinner, web tools dominate and LLM-developer utilities overlap thematically with `Marrow` in our own portfolio.

4. **IEEE-754 Precision Telescope** — *Dropped (strong interactive web tools).*
   - Searches: `macOS app IEEE 754 floating point zoomable number line FP16 BF16 FP8`, `Float Converter sw23`, `Float Exposed`, `half-precision floating-point visualized observable`.
   - Closest products: [Float Converter](https://sw23.github.io/fp-conv/) (FP64/32/16/BF16/TF32/FP8 E4M3/E5M2), Float Exposed, Ricky Reusser's Observable notebooks.
   - Verdict: Great educational concept, but weaker "open it again next week" creative output than an instrument that produces real audio `.wav` assets.

5. **Mach-O & Struct Cache-Line X-Ray** — *Dropped (fragmented but covered by developer staples).*
   - Searches: `macOS native app Mach-O binary size treemap diff struct padding`, `MachOView`, `Google bloaty Mach-O`, `ABDiff`, `struct memory layout visualizer`, `Instruments cache misses`.
   - Closest products: MachOView, Google `bloaty`, `ABDiff`, `bindiff`, EmbedCalc/Doathingy, Clang `-Wpadded`.
   - Verdict: Useful, but visually less surprising than live wave physics + sound.

### Winner: **Wavebench**

**Result: No equivalent found.**

Queries run (covering behavior, technical stack, and names across web, GitHub, Mac App Store, Product Hunt, Hacker News, Reddit, Setapp):
1. `macOS app 2D wave equation acoustic simulation impulse response Metal export wav`
2. `interactive 2D wave simulation draw room impulse response reverb export wav macOS app`
3. `"impulse response" designer draw room acoustics FDTD real-time wave visualizer macOS OR AU OR VST`
4. `"wave equation" acoustics room simulator GPU Metal SwiftUI site:github.com OR site:news.ycombinator.com OR site:reddit.com`
5. `"FDTD" 2D wave equation macOS app Metal export impulse response wav site:github.com OR site:apps.apple.com`
6. `"whispering gallery" OR "acoustic chamber" draw walls wave simulation reverb macOS app site:producthunt.com OR site:news.ycombinator.com OR site:setapp.com`
7. `standalone macOS app synthesize impulse response draw 2D room wave propagation wav`
8. `"Echoform" macOS app OR audio OR acoustics OR reverb` (checked name collision — taken by an Ableton history tool)
9. `"Sabine" macOS app acoustics OR reverb OR wave OR impulse response` (checked name collision — taken by calculators/AI assistant)
10. `"Plenum" macOS app acoustics OR reverb OR wave OR impulse response` (checked name collision — taken by Venomode plugin & organ suite)

**Closest partial existing tools:**
- **Wayverb** (`https://github.com/reuben-thomas/wayverb` / `https://github.io`) — Open-source 3D hybrid ray-tracing/waveguide batch renderer (macOS/OpenCL), requires importing external 3D meshes; not a real-time 2D drawing chamber with live interactive wave field and built-in convolution audition.
- **Lese Eigen** (`https://lese.io`) — Commercial paid DAW plugin (AU/VST3) for 3D parametric rooms and IR rendering; closed-source, DAW-hosted, no freehand 2D material painting or optical Schlieren FDTD visualization.
- **AudioFB RoomDiY** (`https://audiofb.com`) — Commercial paid DAW plugin for acoustic room layout and treatment simulation; not a standalone native Metal FDTD wave tank + IR exporter.
- **REW / Wave Arts IRCapture / Apple Impulse Response Utility** — Measure *physical* rooms with hardware microphones via sine sweeps; do not simulate drawn rooms.
- **k-Wave / pyroomacoustics / BabelViscoFDTD / FDTDMEX** — Research libraries in MATLAB/Python/compute backends with no interactive macOS design studio or CoreAudio audition workflow.

**Why Wavebench wins:**
1. **Explainable in one sentence & obvious in 10 seconds**: On first launch, a real elliptical **Whispering Gallery** pulses with luminous amber-and-cobalt pressure waves focusing onto the stereo microphone pair while playing a real convolved acoustic impulse.
2. **Uniquely Mac**: Combines Metal GPU compute shaders (2D FDTD wave PDE at 60 fps), `Accelerate`/`vDSP` FFT convolution & Schroeder acoustics math, and `AVAudioEngine` live playback with zero third-party dependencies.
3. **Worth opening again next week**: Musicians, game audio designers, podcasters, synth hobbyists, and architects can sculpt bespoke spaces and export real **24-bit PCM / 32-bit IEEE Float stereo `.wav` Impulse Responses** straight into Logic Pro Space Designer, Ableton Convolution Reverb, or any DAW.
4. **100% unattended verifiable**: Zero TCC permissions (no mic/camera/screen recording), zero accounts, zero API keys, zero network requirements.
