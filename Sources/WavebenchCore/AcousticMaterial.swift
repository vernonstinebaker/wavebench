import Foundation

/// Physical acoustic boundary materials supported on the 2D wave-equation grid.
/// Raw values are compact `UInt8` IDs uploaded directly to the Metal material texture.
public enum AcousticMaterial: UInt8, CaseIterable, Codable, Sendable, Identifiable {
    case air = 0
    case concrete = 1
    case glass = 2
    case timber = 3
    case foam = 4
    case velvet = 5

    public var id: UInt8 { rawValue }

    public var displayName: String {
        switch self {
        case .air: return "Air"
        case .concrete: return "Concrete"
        case .glass: return "Glass"
        case .timber: return "Timber"
        case .foam: return "Acoustic Foam"
        case .velvet: return "Velvet Drape"
        }
    }

    public var shortName: String {
        switch self {
        case .air: return "Air"
        case .concrete: return "Concrete"
        case .glass: return "Glass"
        case .timber: return "Timber"
        case .foam: return "Foam"
        case .velvet: return "Velvet"
        }
    }

    /// Sabine-inspired mid-band random-incidence energy absorption coefficient (0 = rigid reflector, 1 = perfect absorber).
    public var absorption: Float {
        switch self {
        case .air: return 0.0
        case .concrete: return 0.02
        case .glass: return 0.05
        case .timber: return 0.14
        case .foam: return 0.68
        case .velvet: return 0.88
        }
    }

    /// Per-step boundary velocity damping applied inside or directly adjacent to this material in the FDTD solver.
    /// Higher absorption maps to stronger pressure-velocity attenuation so reflections realistically lose energy.
    public var boundaryReflectionGain: Float {
        switch self {
        case .air: return 1.0
        case .concrete: return 0.992
        case .glass: return 0.978
        case .timber: return 0.935
        case .foam: return 0.56
        case .velvet: return 0.32
        }
    }

    /// Whether this material acts as a rigid/semi-rigid acoustic wall cell (versus porous air).
    public var isReflectiveWall: Bool {
        switch self {
        case .concrete, .glass, .timber: return true
        case .air, .foam, .velvet: return false
        }
    }

    /// Whether this material behaves as a porous energy absorber (waves enter slightly and dissipate rapidly).
    public var isPorousAbsorber: Bool {
        self == .foam || self == .velvet
    }

    /// Drawable materials exposed in the UI palette (excludes air).
    public static var drawable: [AcousticMaterial] {
        [.concrete, .glass, .timber, .foam, .velvet]
    }
}
