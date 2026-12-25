import AppKit
import SwiftUI
import WavebenchCore

struct WavebenchWindowView: View {
    @Bindable var store: WavebenchStore
    var snapshotImage: NSImage? = nil

    var body: some View {
        VStack(spacing: 0) {
            // Precision Instrument Header Bar
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 8) {
                        Text(store.chamberName)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(WavebenchTheme.textPrimary)
                        Text(store.activePresetID == "custom" ? "CUSTOM" : "PRESET")
                            .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(WavebenchTheme.brass)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(WavebenchTheme.brass.opacity(0.14), in: RoundedRectangle(cornerRadius: 3))
                    }
                    Text(store.statusMessage)
                        .font(.system(size: 10.5))
                        .foregroundStyle(WavebenchTheme.textSecondary)
                        .lineLimit(1)
                }

                Spacer()

                // Visualizer mode switcher (custom Braun-Bauhaus control)
                AcousticSegmentedPicker(
                    options: VisualMode.allCases,
                    selection: $store.visualMode,
                    title: { $0.displayName },
                    accent: WavebenchTheme.amber
                )
                .frame(width: 344)
                .accessibilityLabel("Wave field visualization mode")

                Divider().frame(height: 18).opacity(0.5)

                HStack(spacing: 4) {
                    Button {
                        store.undo()
                    } label: {
                        Image(systemName: "arrow.uturn.backward")
                    }
                    .disabled(!store.canUndo)
                    .help("Undo (⌘Z)")

                    Button {
                        store.redo()
                    } label: {
                        Image(systemName: "arrow.uturn.forward")
                    }
                    .disabled(!store.canRedo)
                    .help("Redo (⇧⌘Z)")

                    Button {
                        store.isSimulating.toggle()
                    } label: {
                        Image(systemName: store.isSimulating ? "pause.fill" : "play.fill")
                    }
                    .help("Pause / Resume Simulation")

                    Button {
                        store.clearWaves()
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                    }
                    .help("Reset Wave Field (⌘R)")

                    Button {
                        store.showInspector.toggle()
                    } label: {
                        Image(systemName: "sidebar.right")
                            .foregroundStyle(store.showInspector ? WavebenchTheme.amber : WavebenchTheme.textPrimary)
                    }
                    .help("Toggle Inspector (⌥⌘I)")
                }
                .buttonStyle(.borderless)
                .font(.system(size: 12.5))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
            .background(WavebenchTheme.panelSurface)
            .overlay(alignment: .bottom) {
                Rectangle().fill(WavebenchTheme.hairline).frame(height: 1)
            }

            // Main Split Workspace
            HStack(spacing: 0) {
                WavebenchSidebarView(store: store)

                VStack(spacing: 0) {
                    // Live Metal 2D Wave Field Canvas
                    ZStack(alignment: .topTrailing) {
                        MetalWaveCanvasView(store: store, snapshotImage: snapshotImage)
                        ChamberMarkersOverlay(store: store)

                        // Subtle toast feedback
                        if let toast = store.toastMessage {
                            Text(toast)
                                .font(.system(size: 11, weight: .medium, design: .monospaced))
                                .foregroundStyle(WavebenchTheme.textPrimary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(WavebenchTheme.elevatedSurface.opacity(0.95), in: RoundedRectangle(cornerRadius: 6))
                                .overlay(RoundedRectangle(cornerRadius: 6).stroke(WavebenchTheme.amber.opacity(0.5), lineWidth: 1))
                                .padding(12)
                                .transition(.opacity.combined(with: .move(edge: .top)))
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()

                    AcousticTelemetryDockView(store: store)
                }

                if store.showInspector {
                    WavebenchInspectorView(store: store)
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }
        }
        .background(WavebenchTheme.windowBackground)
        .tint(WavebenchTheme.amber)
        .alert("Wavebench", isPresented: Binding(
            get: { store.errorMessage != nil },
            set: { if !$0 { store.errorMessage = nil } }
        )) {
            Button("OK") { store.errorMessage = nil }
        } message: {
            Text(store.errorMessage ?? "")
        }
    }
}
