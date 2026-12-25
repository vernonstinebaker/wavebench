import SwiftUI
import WavebenchCore

struct WavebenchSidebarView: View {
    @Bindable var store: WavebenchStore

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                // Chamber Presets
                VStack(alignment: .leading, spacing: 6) {
                    SectionLabel("Chambers")
                    ForEach(ChamberPresets.all) { preset in
                        let selected = store.activePresetID == preset.id
                        Button {
                            store.selectPreset(preset)
                        } label: {
                            HStack(spacing: 9) {
                                Image(systemName: preset.symbolName)
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(selected ? WavebenchTheme.amber : WavebenchTheme.textSecondary)
                                    .frame(width: 18)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(preset.name)
                                        .font(.system(size: 12.5, weight: selected ? .semibold : .regular))
                                        .foregroundStyle(WavebenchTheme.textPrimary)
                                    Text(preset.subtitle)
                                        .font(.system(size: 10))
                                        .foregroundStyle(WavebenchTheme.textSecondary)
                                        .lineLimit(1)
                                }
                                Spacer(minLength: 4)
                                Text(String(preset.shortcutKey))
                                    .font(.system(size: 9.5, design: .monospaced))
                                    .foregroundStyle(WavebenchTheme.textSecondary.opacity(0.65))
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 6)
                            .background(
                                RoundedRectangle(cornerRadius: 6)
                                    .fill(selected ? WavebenchTheme.amber.opacity(0.14) : Color.clear)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 6)
                                    .stroke(selected ? WavebenchTheme.amber.opacity(0.35) : Color.clear, lineWidth: 0.75)
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Load \(preset.name) chamber preset")
                    }
                }

                Divider().overlay(WavebenchTheme.hairline)

                // Drawing / Interaction Tools
                VStack(alignment: .leading, spacing: 8) {
                    SectionLabel("Tool")
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                        ForEach(WaveTool.allCases) { tool in
                            let selected = store.selectedTool == tool
                            Button {
                                store.selectedTool = tool
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: tool.symbolName)
                                        .font(.system(size: 11))
                                    Text(tool.displayName)
                                        .font(.system(size: 11.5, weight: selected ? .semibold : .medium))
                                    Spacer(minLength: 0)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 6)
                                .foregroundStyle(selected ? WavebenchTheme.amber : WavebenchTheme.textPrimary)
                                .background(
                                    RoundedRectangle(cornerRadius: 5)
                                        .fill(selected ? WavebenchTheme.amber.opacity(0.14) : WavebenchTheme.elevatedSurface.opacity(0.6))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 5)
                                        .stroke(selected ? WavebenchTheme.amber.opacity(0.42) : WavebenchTheme.hairline, lineWidth: 0.75)
                                )
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(tool.displayName) tool")
                        }
                    }

                    if store.selectedTool == .wall || store.selectedTool == .brush || store.selectedTool == .erase {
                        HStack {
                            Text("Thickness")
                                .font(.system(size: 10.5))
                                .foregroundStyle(WavebenchTheme.textSecondary)
                            Spacer()
                            Text("\(store.brushRadius * 2 + 1) px")
                                .font(.system(size: 10, design: .monospaced))
                                .monospacedDigit()
                                .foregroundStyle(WavebenchTheme.textSecondary)
                        }
                        Slider(
                            value: Binding(
                                get: { Double(store.brushRadius) },
                                set: { store.brushRadius = Int($0.rounded()) }
                            ),
                            in: 1...6,
                            step: 1
                        )
                        .tint(WavebenchTheme.brass)
                        .controlSize(.small)
                    }
                }

                Divider().overlay(WavebenchTheme.hairline)

                // Acoustic Materials
                VStack(alignment: .leading, spacing: 6) {
                    SectionLabel("Material (α Absorption)")
                    ForEach(AcousticMaterial.drawable) { mat in
                        let selected = store.selectedMaterial == mat
                        Button {
                            store.selectedMaterial = mat
                            if store.selectedTool == .pulse || store.selectedTool == .move || store.selectedTool == .erase {
                                store.selectedTool = .wall
                            }
                        } label: {
                            HStack(spacing: 9) {
                                RoundedRectangle(cornerRadius: 2.5)
                                    .fill(WavebenchTheme.materialColor(mat))
                                    .frame(width: 13, height: 13)
                                    .overlay(RoundedRectangle(cornerRadius: 2.5).stroke(Color.white.opacity(0.25), lineWidth: 0.5))
                                Text(mat.displayName)
                                    .font(.system(size: 12, weight: selected ? .semibold : .regular))
                                    .foregroundStyle(WavebenchTheme.textPrimary)
                                Spacer()
                                Text(String(format: "α %.2f", mat.absorption))
                                    .font(.system(size: 10, design: .monospaced))
                                    .monospacedDigit()
                                    .foregroundStyle(selected ? WavebenchTheme.amber : WavebenchTheme.textSecondary)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(
                                RoundedRectangle(cornerRadius: 5)
                                    .fill(selected ? WavebenchTheme.elevatedSurface : Color.clear)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 5)
                                    .stroke(selected ? WavebenchTheme.brass.opacity(0.55) : Color.clear, lineWidth: 0.75)
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(mat.displayName), absorption \(String(format: "%.2f", mat.absorption))")
                    }
                }

                Divider().overlay(WavebenchTheme.hairline)

                // Audition Stimulus
                VStack(alignment: .leading, spacing: 6) {
                    SectionLabel("Audition Stimulus")
                    ForEach(DryStimulus.allCases) { stim in
                        let selected = store.customDryName == nil && store.selectedStimulus == stim
                        Button {
                            store.clearCustomDryAudio()
                            store.selectedStimulus = stim
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: stim.symbolName)
                                    .font(.system(size: 11))
                                    .foregroundStyle(selected ? WavebenchTheme.cobalt : WavebenchTheme.textSecondary)
                                    .frame(width: 16)
                                Text(stim.displayName)
                                    .font(.system(size: 11.5, weight: selected ? .semibold : .regular))
                                    .foregroundStyle(WavebenchTheme.textPrimary)
                                Spacer()
                                if selected {
                                    Circle()
                                        .fill(WavebenchTheme.cobalt)
                                        .frame(width: 5, height: 5)
                                }
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                        }
                        .buttonStyle(.plain)
                    }

                    Button {
                        store.importCustomDryAudio()
                    } label: {
                        Label(store.customDryName ?? "Load Custom Audio…", systemImage: "folder")
                            .font(.system(size: 11))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .padding(.top, 2)
                }
            }
            .padding(14)
        }
        .frame(width: 248)
        .background(WavebenchTheme.panelSurface)
        .overlay(alignment: .trailing) {
            Rectangle().fill(WavebenchTheme.hairline).frame(width: 1)
        }
    }
}

struct SectionLabel: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
            .tracking(0.8)
            .foregroundStyle(WavebenchTheme.textSecondary)
            .padding(.horizontal, 2)
    }
}
