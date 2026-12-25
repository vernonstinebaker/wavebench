import SwiftUI
import WavebenchCore

struct WavebenchInspectorView: View {
    @Bindable var store: WavebenchStore

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    SectionLabel("Chamber Notes")
                    Text(store.chamberName)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(WavebenchTheme.textPrimary)
                    Text(store.activePresetDescription)
                        .font(.system(size: 11))
                        .foregroundStyle(WavebenchTheme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Divider().overlay(WavebenchTheme.hairline)

                // Room Scale & Solver
                VStack(alignment: .leading, spacing: 7) {
                    SectionLabel("Physics & Scale")
                    InspectorRow(
                        label: "Room Width",
                        value: String(format: "%.1f m", store.geometry.physicalWidthMeters)
                    )
                    Slider(
                        value: Binding(
                            get: { store.geometry.physicalWidthMeters },
                            set: { val in store.commitGeometryMutation({ $0.physicalWidthMeters = val }) }
                        ),
                        in: 4.0...40.0,
                        step: 0.5
                    )
                    .tint(WavebenchTheme.brass)
                    .controlSize(.small)

                    InspectorRow(
                        label: "Dimensions",
                        value: String(format: "%.1f × %.1f m", store.geometry.physicalWidthMeters, store.geometry.physicalHeightMeters)
                    )
                    InspectorRow(
                        label: "Wave Exposure",
                        value: String(format: "%.1f×", store.exposure)
                    )
                    Slider(value: $store.exposure, in: 0.6...6.0)
                        .tint(WavebenchTheme.amber)
                        .controlSize(.small)

                    Toggle("Auto-pulse chamber", isOn: $store.autoPulse)
                        .font(.system(size: 11))
                        .tint(WavebenchTheme.amber)
                    Toggle("Path measurement overlay", isOn: $store.showMetricsOverlay)
                        .font(.system(size: 11))
                        .tint(WavebenchTheme.amber)
                }

                Divider().overlay(WavebenchTheme.hairline)

                // Stereo Microphone Pair
                VStack(alignment: .leading, spacing: 7) {
                    SectionLabel("Stereo Mic Pair (L / R)")
                    InspectorRow(label: "Spacing", value: String(format: "%.2f m", store.geometry.micSpacingMeters))
                    Slider(
                        value: Binding(
                            get: { store.geometry.micSpacingMeters },
                            set: { val in store.commitGeometryMutation({ $0.micSpacingMeters = val }) }
                        ),
                        in: 0.10...1.60,
                        step: 0.02
                    )
                    .tint(WavebenchTheme.cobalt)
                    .controlSize(.small)

                    InspectorRow(label: "Angle", value: String(format: "%.0f°", store.geometry.micAngleDegrees))
                    Slider(
                        value: Binding(
                            get: { store.geometry.micAngleDegrees },
                            set: { val in store.commitGeometryMutation({ $0.micAngleDegrees = val }) }
                        ),
                        in: 0...180,
                        step: 5
                    )
                    .tint(WavebenchTheme.cobalt)
                    .controlSize(.small)
                }

                Divider().overlay(WavebenchTheme.hairline)

                // Export Settings
                VStack(alignment: .leading, spacing: 7) {
                    SectionLabel("Impulse Response Export")
                    InspectorRow(label: "IR Length", value: String(format: "%.1f s", store.irDurationSeconds))
                    Slider(
                        value: Binding(
                            get: { store.irDurationSeconds },
                            set: {
                                store.irDurationSeconds = $0
                                store.scheduleBake()
                            }
                        ),
                        in: 0.4...2.5,
                        step: 0.1
                    )
                    .tint(WavebenchTheme.amber)
                    .controlSize(.small)

                    AcousticSegmentedPicker(
                        options: [SampleRateOption.sr44100, SampleRateOption.sr48000],
                        selection: Binding(
                            get: { store.exportSampleRate == 48000 ? .sr48000 : .sr44100 },
                            set: {
                                store.exportSampleRate = $0.rawValue
                                store.scheduleBake()
                            }
                        ),
                        title: { $0.label },
                        accent: WavebenchTheme.cobalt
                    )

                    AcousticSegmentedPicker(
                        options: WAVBitDepth.allCases,
                        selection: $store.exportBitDepth,
                        title: { $0.displayName },
                        accent: WavebenchTheme.cobalt
                    )

                    HStack(spacing: 8) {
                        Button("Markdown") { store.exportReport(asJSON: false) }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .frame(maxWidth: .infinity)
                        Button("JSON") { store.exportReport(asJSON: true) }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .frame(maxWidth: .infinity)
                    }
                }

                Divider().overlay(WavebenchTheme.hairline)

                // Acoustic Measurements Table
                VStack(alignment: .leading, spacing: 4) {
                    SectionLabel("Measurements")
                    InspectorRow(label: "DRR", value: store.metrics.isSilent ? "—" : String(format: "%+.1f dB", store.metrics.directToReverbDB))
                    InspectorRow(label: "Solid Cells", value: "\(store.geometry.solidCellCount)")
                    InspectorRow(label: "Version", value: store.activeVersionString, compact: true)
                }
            }
            .padding(12)
        }
        .frame(width: 268)
        .background(WavebenchTheme.panelSurface)
        .overlay(alignment: .leading) {
            Rectangle().fill(WavebenchTheme.hairline).frame(width: 1)
        }
    }
}

private enum SampleRateOption: Int, Identifiable {
    case sr44100 = 44100
    case sr48000 = 48000
    var id: Int { rawValue }
    var label: String { self == .sr44100 ? "44.1 kHz" : "48 kHz" }
}

private struct InspectorRow: View {
    let label: String
    let value: String
    var compact: Bool = false

    var body: some View {
        HStack(spacing: 6) {
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(WavebenchTheme.textSecondary)
                .fixedSize(horizontal: true, vertical: false)
            Spacer(minLength: 4)
            Text(value)
                .font(.system(size: compact ? 8.8 : 11, weight: .medium, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(WavebenchTheme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
        }
    }
}
