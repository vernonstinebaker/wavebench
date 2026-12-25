import AppKit
import SwiftUI
import WavebenchCore

public enum VisualMode: Int, CaseIterable, Identifiable, Sendable {
    case schlieren = 0
    case interference = 1
    case energySPL = 2
    case blueprint = 3

    public var id: Int { rawValue }

    public var displayName: String {
        switch self {
        case .schlieren: return "Schlieren"
        case .interference: return "Interference"
        case .energySPL: return "Energy SPL"
        case .blueprint: return "Blueprint"
        }
    }

    public var shortcutKey: Character {
        switch self {
        case .schlieren: return "1"
        case .interference: return "2"
        case .energySPL: return "3"
        case .blueprint: return "4"
        }
    }
}

public enum WaveTool: String, CaseIterable, Identifiable, Sendable {
    case pulse
    case wall
    case brush
    case move
    case erase

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .pulse: return "Pulse"
        case .wall: return "Wall"
        case .brush: return "Brush"
        case .move: return "Move"
        case .erase: return "Erase"
        }
    }

    public var symbolName: String {
        switch self {
        case .pulse: return "dot.radiowaves.left.and.right"
        case .wall: return "line.diagonal"
        case .brush: return "paintbrush"
        case .move: return "hand.draw"
        case .erase: return "eraser"
        }
    }
}

public enum TelemetryTab: String, CaseIterable, Identifiable, Sendable {
    case waveform
    case schroeder
    case spectrum

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .waveform: return "Impulse (L/R)"
        case .schroeder: return "Schroeder EDC"
        case .spectrum: return "1/3-Octave"
        }
    }
}

public enum WavebenchTheme {
    private static func adaptive(dark: (CGFloat, CGFloat, CGFloat, CGFloat), light: (CGFloat, CGFloat, CGFloat, CGFloat)) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            let c = isDark ? dark : light
            return NSColor(srgbRed: c.0, green: c.1, blue: c.2, alpha: c.3)
        })
    }

    /// Anechoic Slate (dark) / Drafting Vellum (light) window background.
    static let windowBackground = adaptive(
        dark: (0.068, 0.075, 0.088, 1.0),
        light: (0.945, 0.928, 0.892, 1.0)
    )

    static let panelSurface = adaptive(
        dark: (0.098, 0.108, 0.125, 1.0),
        light: (0.978, 0.968, 0.944, 1.0)
    )

    static let elevatedSurface = adaptive(
        dark: (0.132, 0.145, 0.168, 1.0),
        light: (1.0, 0.996, 0.985, 1.0)
    )

    static let hairline = adaptive(
        dark: (1.0, 1.0, 1.0, 0.10),
        light: (0.18, 0.16, 0.12, 0.14)
    )

    static let textPrimary = adaptive(
        dark: (0.935, 0.922, 0.890, 1.0),
        light: (0.12, 0.115, 0.105, 1.0)
    )

    static let textSecondary = adaptive(
        dark: (0.61, 0.635, 0.68, 1.0),
        light: (0.39, 0.37, 0.33, 1.0)
    )

    /// Warm amber compression accent (signature Wavebench hue).
    static let amber = adaptive(
        dark: (0.96, 0.64, 0.25, 1.0),
        light: (0.79, 0.39, 0.08, 1.0)
    )

    /// Cool cobalt rarefaction / microphone accent.
    static let cobalt = adaptive(
        dark: (0.33, 0.66, 0.98, 1.0),
        light: (0.12, 0.42, 0.76, 1.0)
    )

    /// Brushed architectural brass highlight.
    static let brass = adaptive(
        dark: (0.85, 0.70, 0.44, 1.0),
        light: (0.62, 0.46, 0.21, 1.0)
    )

    static func materialColor(_ material: AcousticMaterial) -> Color {
        switch material {
        case .air: return .clear
        case .concrete: return adaptive(dark: (0.66, 0.69, 0.74, 1.0), light: (0.36, 0.38, 0.42, 1.0))
        case .glass: return adaptive(dark: (0.42, 0.79, 0.92, 1.0), light: (0.18, 0.56, 0.70, 1.0))
        case .timber: return adaptive(dark: (0.78, 0.56, 0.32, 1.0), light: (0.62, 0.40, 0.19, 1.0))
        case .foam: return adaptive(dark: (0.38, 0.43, 0.50, 1.0), light: (0.40, 0.44, 0.50, 1.0))
        case .velvet: return adaptive(dark: (0.76, 0.27, 0.33, 1.0), light: (0.62, 0.19, 0.25, 1.0))
        }
    }
}

/// Custom Braun-Bauhaus segmented control eliminating default macOS system-blue pills.
struct AcousticSegmentedPicker<T: Hashable & Identifiable>: View {
    let options: [T]
    @Binding var selection: T
    let title: (T) -> String
    var accent: Color = WavebenchTheme.amber

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options) { option in
                let isSelected = option == selection
                Button {
                    withAnimation(.spring(response: 0.24, dampingFraction: 0.86)) {
                        selection = option
                    }
                } label: {
                    Text(title(option))
                        .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .foregroundStyle(isSelected ? WavebenchTheme.textPrimary : WavebenchTheme.textSecondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4.5)
                        .frame(maxWidth: .infinity)
                        .background(
                            RoundedRectangle(cornerRadius: 4.5)
                                .fill(isSelected ? accent.opacity(0.22) : Color.clear)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 4.5)
                                .stroke(isSelected ? accent.opacity(0.55) : Color.clear, lineWidth: 0.8)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(2.5)
        .background(WavebenchTheme.windowBackground.opacity(0.85), in: RoundedRectangle(cornerRadius: 6.5))
        .overlay(RoundedRectangle(cornerRadius: 6.5).stroke(WavebenchTheme.hairline, lineWidth: 0.85))
    }
}
