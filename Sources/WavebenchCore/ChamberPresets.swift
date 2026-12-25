import Foundation

public struct ChamberPreset: Identifiable, Sendable {
    public let id: String
    public let name: String
    public let subtitle: String
    public let symbolName: String
    public let shortcutKey: Character
    public let description: String
    public let build: @Sendable () -> ChamberGeometry

    public var geometry: ChamberGeometry { build() }
}

public enum ChamberPresets {
    public static let all: [ChamberPreset] = [
        whisperingGallery,
        baffledStudio,
        doubleSlit,
        cathedralTransept,
        helmholtzResonator,
        anechoicReference
    ]

    public static func preset(withID id: String) -> ChamberPreset? {
        all.first { $0.id == id }
    }

    /// Elliptical concrete/timber chamber with source and stereo mic pair placed at the two geometric foci.
    public static let whisperingGallery = ChamberPreset(
        id: "whispering-gallery",
        name: "Whispering Gallery",
        subtitle: "Elliptical focal convergence",
        symbolName: "oval",
        shortcutKey: "1",
        description: "Source and stereo mic sit at the exact foci of a concrete-and-timber ellipse so every reflected wave arrives back in phase."
    ) {
        let w = ChamberGeometry.defaultWidth
        let h = ChamberGeometry.defaultHeight
        let cx = Double(w) * 0.5
        let cy = Double(h) * 0.5
        let rx = 126.0
        let ry = 76.0
        let focalOffset = sqrt(rx * rx - ry * ry)

        var g = ChamberGeometry(
            width: w,
            height: h,
            physicalWidthMeters: 14.0,
            source: Vec2(x: cx - focalOffset, y: cy),
            micCenter: Vec2(x: cx + focalOffset, y: cy),
            micSpacingMeters: 0.34,
            micAngleDegrees: 90.0
        )
        g.drawEllipseBoundary(center: Vec2(x: cx, y: cy), rx: rx, ry: ry, thickness: 5, material: .concrete)
        // Subtle timber acoustic diffuser segments along top and bottom crowns
        g.drawEllipseBoundary(center: Vec2(x: cx, y: cy), rx: rx - 4, ry: ry - 4, thickness: 2, material: .timber, startAngle: 0.35 * .pi, endAngle: 0.65 * .pi)
        g.drawEllipseBoundary(center: Vec2(x: cx, y: cy), rx: rx - 4, ry: ry - 4, thickness: 2, material: .timber, startAngle: 1.35 * .pi, endAngle: 1.65 * .pi)
        // Low glass acoustic baffle arcs near outer flanks for secondary sheen
        g.drawEllipseBoundary(center: Vec2(x: cx, y: cy), rx: rx - 4, ry: ry - 4, thickness: 2, material: .glass, startAngle: -0.18 * .pi, endAngle: 0.18 * .pi)
        g.drawEllipseBoundary(center: Vec2(x: cx, y: cy), rx: rx - 4, ry: ry - 4, thickness: 2, material: .glass, startAngle: 0.82 * .pi, endAngle: 1.18 * .pi)
        return g
    }

    /// Asymmetric timber-and-foam control room designed to scatter early flutter echoes.
    public static let baffledStudio = ChamberPreset(
        id: "baffled-studio",
        name: "Baffled Studio",
        subtitle: "Treated live room & gobos",
        symbolName: "rectangle.split.2x2",
        shortcutKey: "2",
        description: "Concrete shell lined with corner bass traps, angled timber clouds, and a velvet back wall for tight vocal clarity."
    ) {
        let w = ChamberGeometry.defaultWidth
        let h = ChamberGeometry.defaultHeight
        var g = ChamberGeometry(
            width: w,
            height: h,
            physicalWidthMeters: 9.5,
            source: Vec2(x: 78, y: 100),
            micCenter: Vec2(x: 238, y: 104),
            micSpacingMeters: 0.28,
            micAngleDegrees: 90.0
        )
        g.drawRectBoundary(x0: 28, y0: 22, x1: 292, y1: 178, thickness: 5, material: .concrete)
        // Velvet absorption wall behind the engineer/mic position
        g.drawWallLine(from: GridPoint(x: 284, y: 36), to: GridPoint(x: 284, y: 164), thickness: 7, material: .velvet)
        // Corner foam bass traps
        g.drawWallLine(from: GridPoint(x: 34, y: 52), to: GridPoint(x: 58, y: 28), thickness: 9, material: .foam)
        g.drawWallLine(from: GridPoint(x: 34, y: 148), to: GridPoint(x: 58, y: 172), thickness: 9, material: .foam)
        g.drawWallLine(from: GridPoint(x: 262, y: 28), to: GridPoint(x: 286, y: 52), thickness: 9, material: .foam)
        g.drawWallLine(from: GridPoint(x: 262, y: 172), to: GridPoint(x: 286, y: 148), thickness: 9, material: .foam)
        // Angled timber reflector baffles
        g.drawWallLine(from: GridPoint(x: 118, y: 40), to: GridPoint(x: 158, y: 56), thickness: 4, material: .timber)
        g.drawWallLine(from: GridPoint(x: 118, y: 160), to: GridPoint(x: 158, y: 144), thickness: 4, material: .timber)
        // Glass observation window on north wall
        g.drawWallLine(from: GridPoint(x: 165, y: 22), to: GridPoint(x: 228, y: 22), thickness: 5, material: .glass)
        // Acoustic foam gobo partially dividing the live end
        g.drawWallLine(from: GridPoint(x: 164, y: 82), to: GridPoint(x: 176, y: 118), thickness: 6, material: .foam)
        return g
    }

    /// Classic Young's double-slit diffraction barrier showing constructive & destructive interference fringes.
    public static let doubleSlit = ChamberPreset(
        id: "double-slit",
        name: "Double-Slit",
        subtitle: "Wave diffraction & fringes",
        symbolName: "line.3.horizontal.decrease",
        shortcutKey: "3",
        description: "Coherent wavefronts pass through two precision concrete apertures to paint textbook interference nodal lines across an open hall."
    ) {
        let w = ChamberGeometry.defaultWidth
        let h = ChamberGeometry.defaultHeight
        var g = ChamberGeometry(
            width: w,
            height: h,
            physicalWidthMeters: 10.0,
            source: Vec2(x: 72, y: 100),
            micCenter: Vec2(x: 248, y: 100),
            micSpacingMeters: 0.72,
            micAngleDegrees: 90.0
        )
        // Barrier wall with two cleanly spaced slits
        g.drawWallLine(from: GridPoint(x: 146, y: 16), to: GridPoint(x: 146, y: 66), thickness: 6, material: .concrete)
        g.drawWallLine(from: GridPoint(x: 146, y: 84), to: GridPoint(x: 146, y: 116), thickness: 6, material: .concrete)
        g.drawWallLine(from: GridPoint(x: 146, y: 134), to: GridPoint(x: 146, y: 184), thickness: 6, material: .concrete)
        // Velvet damping lining on far outer perimeter to keep interference fringes razor clean
        g.drawWallLine(from: GridPoint(x: 292, y: 20), to: GridPoint(x: 292, y: 180), thickness: 5, material: .velvet)
        // Thin glass edge trim on center divider
        g.drawWallLine(from: GridPoint(x: 149, y: 86), to: GridPoint(x: 149, y: 114), thickness: 2, material: .glass)
        return g
    }

    /// Cruciform stone cathedral nave with reflective apse, timber pews, and pillared side aisles.
    public static let cathedralTransept = ChamberPreset(
        id: "cathedral-transept",
        name: "Cathedral Transept",
        subtitle: "Long stone reverberant tail",
        symbolName: "plus.square",
        shortcutKey: "4",
        description: "Cruciform limestone vault with colonnade pillars and a curved reflective apse producing a lush, sweeping decay."
    ) {
        let w = ChamberGeometry.defaultWidth
        let h = ChamberGeometry.defaultHeight
        var g = ChamberGeometry(
            width: w,
            height: h,
            physicalWidthMeters: 24.0,
            source: Vec2(x: 92, y: 100),
            micCenter: Vec2(x: 222, y: 100),
            micSpacingMeters: 0.45,
            micAngleDegrees: 90.0
        )
        // Nave walls (left & right horizontal arms)
        g.drawWallLine(from: GridPoint(x: 34, y: 58), to: GridPoint(x: 124, y: 58), thickness: 5, material: .concrete)
        g.drawWallLine(from: GridPoint(x: 34, y: 142), to: GridPoint(x: 124, y: 142), thickness: 5, material: .concrete)
        g.drawWallLine(from: GridPoint(x: 196, y: 58), to: GridPoint(x: 266, y: 58), thickness: 5, material: .concrete)
        g.drawWallLine(from: GridPoint(x: 196, y: 142), to: GridPoint(x: 266, y: 142), thickness: 5, material: .concrete)
        // Curved east apse
        g.drawEllipseBoundary(center: Vec2(x: 262, y: 100), rx: 32, ry: 42, thickness: 5, material: .concrete, startAngle: -.pi * 0.5, endAngle: .pi * 0.5)
        // West narthex wall with glass rose window inset
        g.drawWallLine(from: GridPoint(x: 34, y: 58), to: GridPoint(x: 34, y: 84), thickness: 5, material: .concrete)
        g.drawWallLine(from: GridPoint(x: 34, y: 84), to: GridPoint(x: 34, y: 116), thickness: 5, material: .glass)
        g.drawWallLine(from: GridPoint(x: 34, y: 116), to: GridPoint(x: 34, y: 142), thickness: 5, material: .concrete)
        // North and south transepts
        g.drawWallLine(from: GridPoint(x: 124, y: 58), to: GridPoint(x: 124, y: 20), thickness: 5, material: .concrete)
        g.drawWallLine(from: GridPoint(x: 196, y: 58), to: GridPoint(x: 196, y: 20), thickness: 5, material: .concrete)
        g.drawWallLine(from: GridPoint(x: 124, y: 20), to: GridPoint(x: 196, y: 20), thickness: 5, material: .concrete)
        g.drawWallLine(from: GridPoint(x: 124, y: 142), to: GridPoint(x: 124, y: 180), thickness: 5, material: .concrete)
        g.drawWallLine(from: GridPoint(x: 196, y: 142), to: GridPoint(x: 196, y: 180), thickness: 5, material: .concrete)
        g.drawWallLine(from: GridPoint(x: 124, y: 180), to: GridPoint(x: 196, y: 180), thickness: 5, material: .concrete)
        // Crossing stone pillars
        for px in [128.0, 192.0] {
            for py in [68.0, 132.0] {
                g.fillCircle(center: Vec2(x: px, y: py), radius: 5.5, material: .concrete)
            }
        }
        // Timber choir benches
        g.drawWallLine(from: GridPoint(x: 208, y: 74), to: GridPoint(x: 238, y: 74), thickness: 3, material: .timber)
        g.drawWallLine(from: GridPoint(x: 208, y: 126), to: GridPoint(x: 238, y: 126), thickness: 3, material: .timber)
        return g
    }

    /// Acoustic bottle-shaped Helmholtz resonator cavity tuned to ring distinctly when pulsed.
    public static let helmholtzResonator = ChamberPreset(
        id: "helmholtz",
        name: "Helmholtz Cavity",
        subtitle: "Coupled neck & chamber ring",
        symbolName: "waveform.path.ecg",
        shortcutKey: "5",
        description: "A narrow concrete neck couples the source room into a timber-lined resonant cavity that rings long after the direct pulse passes."
    ) {
        let w = ChamberGeometry.defaultWidth
        let h = ChamberGeometry.defaultHeight
        var g = ChamberGeometry(
            width: w,
            height: h,
            physicalWidthMeters: 8.0,
            source: Vec2(x: 68, y: 100),
            micCenter: Vec2(x: 226, y: 100),
            micSpacingMeters: 0.24,
            micAngleDegrees: 90.0
        )
        // Resonator box
        g.drawRectBoundary(x0: 162, y0: 46, x1: 278, y1: 154, thickness: 5, material: .concrete)
        // Carve neck opening
        g.drawWallLine(from: GridPoint(x: 162, y: 88), to: GridPoint(x: 162, y: 112), thickness: 7, material: .air)
        // Neck walls
        g.drawWallLine(from: GridPoint(x: 124, y: 85), to: GridPoint(x: 164, y: 85), thickness: 5, material: .concrete)
        g.drawWallLine(from: GridPoint(x: 124, y: 115), to: GridPoint(x: 164, y: 115), thickness: 5, material: .concrete)
        // Timber inner lining on back of cavity
        g.drawWallLine(from: GridPoint(x: 273, y: 54), to: GridPoint(x: 273, y: 146), thickness: 3, material: .timber)
        // Secondary side reflector wing behind source
        g.drawWallLine(from: GridPoint(x: 34, y: 46), to: GridPoint(x: 34, y: 154), thickness: 4, material: .glass)
        return g
    }

    /// Empty open-field chamber surrounded only by the PML absorbing boundary.
    public static let anechoicReference = ChamberPreset(
        id: "anechoic",
        name: "Anechoic Room",
        subtitle: "Pure free-field reference",
        symbolName: "scope",
        shortcutKey: "6",
        description: "Open-field acoustic reference with zero reflecting walls — only the pure direct arrival reaches the stereo microphone."
    ) {
        ChamberGeometry(
            width: ChamberGeometry.defaultWidth,
            height: ChamberGeometry.defaultHeight,
            physicalWidthMeters: 12.0,
            source: Vec2(x: 100, y: 100),
            micCenter: Vec2(x: 220, y: 100),
            micSpacingMeters: 0.30,
            micAngleDegrees: 90.0
        )
    }
}
