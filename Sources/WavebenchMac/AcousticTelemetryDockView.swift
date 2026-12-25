import SwiftUI
import WavebenchCore

struct AcousticTelemetryDockView: View {
    @Bindable var store: WavebenchStore

    var body: some View {
        VStack(spacing: 0) {
            // Top metric strip + plot switcher + audition controls
            HStack(spacing: 12) {
                MetricReadout(
                    label: "RT60",
                    value: store.metrics.isSilent ? "—" : String(format: "%.2f s", store.metrics.rt60Seconds),
                    accent: WavebenchTheme.amber,
                    emphasized: true
                )
                Divider().frame(height: 22).opacity(0.5)
                MetricReadout(
                    label: "EDT",
                    value: store.metrics.isSilent ? "—" : String(format: "%.2f s", store.metrics.edtSeconds)
                )
                MetricReadout(
                    label: "C80",
                    value: store.metrics.isSilent ? "—" : String(format: "%+.1f dB", store.metrics.clarityC80DB)
                )
                MetricReadout(
                    label: "D50",
                    value: store.metrics.isSilent ? "—" : String(format: "%.0f%%", store.metrics.definitionD50Percent)
                )
                MetricReadout(
                    label: "IACC",
                    value: store.metrics.isSilent ? "—" : String(format: "%.2f", store.metrics.stereoIACC),
                    accent: WavebenchTheme.cobalt
                )
                MetricReadout(
                    label: "DIRECT",
                    value: String(format: "%.1f ms", store.geometry.directDelayMilliseconds)
                )

                Spacer(minLength: 6)

                // Custom Braun-Bauhaus plot selector
                AcousticSegmentedPicker(
                    options: TelemetryTab.allCases,
                    selection: $store.telemetryTab,
                    title: { $0.displayName },
                    accent: WavebenchTheme.amber
                )
                .frame(width: 282)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(WavebenchTheme.panelSurface)

            Divider().overlay(WavebenchTheme.hairline)

            // Main chart area + audition transport column
            HStack(spacing: 0) {
                ZStack {
                    switch store.telemetryTab {
                    case .waveform:
                        ImpulseWaveformChart(metrics: store.metrics)
                    case .schroeder:
                        SchroederDecayChart(metrics: store.metrics, durationSeconds: store.irDurationSeconds)
                    case .spectrum:
                        OctaveSpectrumChart(bands: store.metrics.frequencyBands)
                    }

                    if store.isBaking {
                        HStack(spacing: 6) {
                            ProgressView()
                                .controlSize(.small)
                            Text("Baking IR…")
                                .font(.system(size: 11, weight: .medium, design: .monospaced))
                                .foregroundStyle(WavebenchTheme.textSecondary)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(WavebenchTheme.elevatedSurface.opacity(0.92), in: Capsule())
                        .overlay(Capsule().stroke(WavebenchTheme.hairline, lineWidth: 1))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)

                Divider().overlay(WavebenchTheme.hairline)

                // Right audition / export transport box
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("AUDITION MIX")
                            .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(WavebenchTheme.textSecondary)
                        Spacer()
                        Text(String(format: "%.0f%% WET", store.wetMix * 100))
                            .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(WavebenchTheme.amber)
                    }

                    Slider(value: $store.wetMix, in: 0...1)
                        .tint(WavebenchTheme.amber)
                        .controlSize(.small)
                        .accessibilityLabel("Wet dry reverb mix")

                    HStack(spacing: 8) {
                        Button {
                            store.triggerSourcePulseAndAudition()
                        } label: {
                            Label("Play Room", systemImage: store.audio.isPlaying ? "waveform" : "play.fill")
                                .font(.system(size: 12, weight: .semibold))
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(WavebenchTheme.amber)
                        .controlSize(.regular)
                        .accessibilityLabel("Emit pulse and play convolved audio")

                        Button {
                            store.exportWAV()
                        } label: {
                            Label("WAV", systemImage: "square.and.arrow.up")
                                .font(.system(size: 12, weight: .medium))
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.regular)
                        .accessibilityLabel("Export stereo impulse response WAV file")
                    }

                    Text(store.customDryName.map { "Stimulus: \($0)" } ?? "Stimulus: \(store.selectedStimulus.displayName)")
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(WavebenchTheme.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .frame(width: 230)
                .background(WavebenchTheme.panelSurface)
            }
            .frame(height: 126)
        }
        .background(WavebenchTheme.windowBackground)
        .overlay(alignment: .top) {
            Rectangle().fill(WavebenchTheme.hairline).frame(height: 1)
        }
    }
}

private struct MetricReadout: View {
    let label: String
    let value: String
    var accent: Color = WavebenchTheme.textPrimary
    var emphasized: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label)
                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                .foregroundStyle(WavebenchTheme.textSecondary)
                .tracking(0.6)
            Text(value)
                .font(.system(size: emphasized ? 14.5 : 12, weight: emphasized ? .semibold : .medium, design: .monospaced))
                .monospacedDigit()
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .foregroundStyle(accent)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct ImpulseWaveformChart: View {
    let metrics: AcousticMetrics

    var body: some View {
        Canvas { ctx, size in
            let midY = size.height * 0.5
            // Center axis & subtle dB guide lines
            var axis = Path()
            axis.move(to: CGPoint(x: 0, y: midY))
            axis.addLine(to: CGPoint(x: size.width, y: midY))
            ctx.stroke(axis, with: .color(WavebenchTheme.hairline), lineWidth: 1)

            for frac in [0.2, 0.8] {
                var guide = Path()
                guide.move(to: CGPoint(x: 0, y: size.height * frac))
                guide.addLine(to: CGPoint(x: size.width, y: size.height * frac))
                ctx.stroke(guide, with: .color(WavebenchTheme.hairline.opacity(0.45)), style: StrokeStyle(lineWidth: 0.75, dash: [3, 4]))
            }

            let env = metrics.waveformEnvelope
            guard !env.isEmpty else { return }
            let barStep = size.width / CGFloat(env.count)
            let maxHalf = size.height * 0.44

            for (i, amp) in env.enumerated() {
                let x = CGFloat(i) * barStep + barStep * 0.5
                let h = max(1.0, CGFloat(min(1.0, amp)) * maxHalf)
                let rect = CGRect(x: x - max(1.0, barStep * 0.34), y: midY - h, width: max(1.8, barStep * 0.68), height: h * 2.0)
                let t = Double(i) / Double(max(1, env.count - 1))
                let col = t < 0.14 ? WavebenchTheme.amber : WavebenchTheme.cobalt.opacity(0.88 - t * 0.35)
                ctx.fill(Path(roundedRect: rect, cornerRadius: 1), with: .color(col))
            }
        }
        .accessibilityLabel("Stereo impulse response waveform")
    }
}

private struct SchroederDecayChart: View {
    let metrics: AcousticMetrics
    let durationSeconds: Double

    var body: some View {
        Canvas { ctx, size in
            let padLeft: CGFloat = 34
            let padBottom: CGFloat = 16
            let plotW = max(10, size.width - padLeft - 8)
            let plotH = max(10, size.height - padBottom - 4)

            // dB horizontal gridlines
            for db in [0, -15, -30, -45, -60] {
                let y = CGFloat(-db) / 60.0 * plotH + 2
                var line = Path()
                line.move(to: CGPoint(x: padLeft, y: y))
                line.addLine(to: CGPoint(x: padLeft + plotW, y: y))
                ctx.stroke(line, with: .color(WavebenchTheme.hairline.opacity(db == -30 ? 0.9 : 0.45)), lineWidth: 0.75)

                let text = Text("\(db)").font(.system(size: 8.5, design: .monospaced)).foregroundColor(WavebenchTheme.textSecondary)
                ctx.draw(text, at: CGPoint(x: padLeft - 14, y: y), anchor: .center)
            }

            let pts = metrics.edcDB
            guard pts.count > 1 else { return }

            var curve = Path()
            var fill = Path()
            for (i, db) in pts.enumerated() {
                let x = padLeft + CGFloat(i) / CGFloat(pts.count - 1) * plotW
                let clamped = max(-60.0, min(0.0, db))
                let y = CGFloat(-clamped) / 60.0 * plotH + 2
                if i == 0 {
                    curve.move(to: CGPoint(x: x, y: y))
                    fill.move(to: CGPoint(x: x, y: plotH + 2))
                    fill.addLine(to: CGPoint(x: x, y: y))
                } else {
                    curve.addLine(to: CGPoint(x: x, y: y))
                    fill.addLine(to: CGPoint(x: x, y: y))
                }
            }
            fill.addLine(to: CGPoint(x: padLeft + plotW, y: plotH + 2))
            fill.closeSubpath()

            ctx.fill(fill, with: .color(WavebenchTheme.amber.opacity(0.14)))
            ctx.stroke(curve, with: .color(WavebenchTheme.amber), lineWidth: 2.0)

            let endLabel = Text(String(format: "%.1f s", durationSeconds)).font(.system(size: 8.5, design: .monospaced)).foregroundColor(WavebenchTheme.textSecondary)
            ctx.draw(endLabel, at: CGPoint(x: padLeft + plotW - 14, y: size.height - 6))
            let zeroLabel = Text("0.0 s").font(.system(size: 8.5, design: .monospaced)).foregroundColor(WavebenchTheme.textSecondary)
            ctx.draw(zeroLabel, at: CGPoint(x: padLeft + 14, y: size.height - 6))
        }
        .accessibilityLabel("Schroeder backward integrated energy decay curve")
    }
}

private struct OctaveSpectrumChart: View {
    let bands: [FrequencyBand]

    var body: some View {
        Canvas { ctx, size in
            let padLeft: CGFloat = 28
            let padBottom: CGFloat = 16
            let plotW = max(10, size.width - padLeft - 6)
            let plotH = max(10, size.height - padBottom - 4)

            for db in [0, -16, -32, -48] {
                let y = CGFloat(-db) / 48.0 * plotH + 2
                var line = Path()
                line.move(to: CGPoint(x: padLeft, y: y))
                line.addLine(to: CGPoint(x: padLeft + plotW, y: y))
                ctx.stroke(line, with: .color(WavebenchTheme.hairline.opacity(0.55)), lineWidth: 0.75)
                let label = Text("\(db)").font(.system(size: 8, design: .monospaced)).foregroundColor(WavebenchTheme.textSecondary)
                ctx.draw(label, at: CGPoint(x: padLeft - 12, y: y), anchor: .center)
            }

            guard !bands.isEmpty else { return }
            let slotW = plotW / CGFloat(bands.count)
            let barW = max(3, slotW * 0.66)

            for (i, band) in bands.enumerated() {
                let norm = max(0.02, CGFloat((band.magnitudeDB + 48.0) / 48.0))
                let bh = norm * plotH
                let x = padLeft + CGFloat(i) * slotW + (slotW - barW) * 0.5
                let y = plotH + 2 - bh
                let rect = CGRect(x: x, y: y, width: barW, height: bh)
                let col = band.magnitudeDB > -10 ? WavebenchTheme.amber : WavebenchTheme.cobalt.opacity(0.86)
                ctx.fill(Path(roundedRect: rect, cornerRadius: 1.5), with: .color(col))

                if i % 3 == 0 || i == bands.count - 1 {
                    let lbl = Text(band.label).font(.system(size: 8, design: .monospaced)).foregroundColor(WavebenchTheme.textSecondary)
                    ctx.draw(lbl, at: CGPoint(x: x + barW * 0.5, y: size.height - 6))
                }
            }
        }
        .accessibilityLabel("One-third octave frequency response spectrum")
    }
}
