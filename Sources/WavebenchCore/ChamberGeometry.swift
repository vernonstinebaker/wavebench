import Foundation

public struct GridPoint: Equatable, Hashable, Codable, Sendable {
    public var x: Int
    public var y: Int

    public init(x: Int, y: Int) {
        self.x = x
        self.y = y
    }
}

public struct Vec2: Equatable, Hashable, Codable, Sendable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    public func distance(to other: Vec2) -> Double {
        hypot(x - other.x, y - other.y)
    }
}

/// 2D architectural chamber geometry and transducer placement on a uniform Cartesian FDTD grid.
public struct ChamberGeometry: Equatable, Codable, Sendable {
    public static let defaultWidth = 320
    public static let defaultHeight = 200
    public static let defaultPhysicalWidthMeters = 12.0
    public static let speedOfSoundMetersPerSec = 343.0

    public let width: Int
    public let height: Int
    public var physicalWidthMeters: Double
    public var cells: [UInt8]
    public var source: Vec2
    public var micCenter: Vec2
    public var micSpacingMeters: Double
    public var micAngleDegrees: Double

    public init(
        width: Int = Self.defaultWidth,
        height: Int = Self.defaultHeight,
        physicalWidthMeters: Double = Self.defaultPhysicalWidthMeters,
        source: Vec2? = nil,
        micCenter: Vec2? = nil,
        micSpacingMeters: Double = 0.28,
        micAngleDegrees: Double = 90.0
    ) {
        let clampedW = max(16, width)
        let clampedH = max(16, height)
        self.width = clampedW
        self.height = clampedH
        self.physicalWidthMeters = max(1.0, physicalWidthMeters)
        self.cells = Array(repeating: AcousticMaterial.air.rawValue, count: clampedW * clampedH)
        self.source = source ?? Vec2(x: Double(clampedW) * 0.30, y: Double(clampedH) * 0.50)
        self.micCenter = micCenter ?? Vec2(x: Double(clampedW) * 0.70, y: Double(clampedH) * 0.50)
        self.micSpacingMeters = max(0.05, min(2.0, micSpacingMeters))
        self.micAngleDegrees = micAngleDegrees
    }

    public var cellSizeMeters: Double {
        physicalWidthMeters / Double(width)
    }

    public var physicalHeightMeters: Double {
        Double(height) * cellSizeMeters
    }

    public var solidCellCount: Int {
        cells.reduce(0) { $0 + ($1 != 0 ? 1 : 0) }
    }

    public var leftMicPosition: Vec2 {
        let halfCells = (micSpacingMeters / 2.0) / cellSizeMeters
        let rad = micAngleDegrees * .pi / 180.0
        return clampPoint(Vec2(x: micCenter.x - cos(rad) * halfCells, y: micCenter.y - sin(rad) * halfCells))
    }

    public var rightMicPosition: Vec2 {
        let halfCells = (micSpacingMeters / 2.0) / cellSizeMeters
        let rad = micAngleDegrees * .pi / 180.0
        return clampPoint(Vec2(x: micCenter.x + cos(rad) * halfCells, y: micCenter.y + sin(rad) * halfCells))
    }

    public var directDistanceMeters: Double {
        source.distance(to: micCenter) * cellSizeMeters
    }

    public var directDelayMilliseconds: Double {
        (directDistanceMeters / Self.speedOfSoundMetersPerSec) * 1000.0
    }

    @inline(__always)
    public func isInBounds(x: Int, y: Int) -> Bool {
        x >= 0 && x < width && y >= 0 && y < height
    }

    @inline(__always)
    public func index(x: Int, y: Int) -> Int {
        y * width + x
    }

    public func material(atX x: Int, y: Int) -> AcousticMaterial {
        guard isInBounds(x: x, y: y) else { return .air }
        return AcousticMaterial(rawValue: cells[index(x: x, y: y)]) ?? .air
    }

    public mutating func setMaterial(_ material: AcousticMaterial, atX x: Int, y: Int) {
        guard isInBounds(x: x, y: y) else { return }
        cells[index(x: x, y: y)] = material.rawValue
    }

    public mutating func clear() {
        cells = Array(repeating: AcousticMaterial.air.rawValue, count: width * height)
    }

    public mutating func stampBrush(at center: GridPoint, radius: Int, material: AcousticMaterial) {
        let r = max(0, radius)
        let r2 = r * r
        let minY = max(0, center.y - r)
        let maxY = min(height - 1, center.y + r)
        let minX = max(0, center.x - r)
        let maxX = min(width - 1, center.x + r)
        guard minY <= maxY && minX <= maxX else { return }
        let raw = material.rawValue
        for y in minY...maxY {
            let dy = y - center.y
            for x in minX...maxX {
                let dx = x - center.x
                if dx * dx + dy * dy <= r2 {
                    cells[y * width + x] = raw
                }
            }
        }
    }

    public mutating func drawWallLine(from start: GridPoint, to end: GridPoint, thickness: Int = 3, material: AcousticMaterial) {
        let radius = max(0, thickness / 2)
        let steps = max(abs(end.x - start.x), abs(end.y - start.y), 1)
        for i in 0...steps {
            let t = Double(i) / Double(steps)
            let x = Int((Double(start.x) + Double(end.x - start.x) * t).rounded())
            let y = Int((Double(start.y) + Double(end.y - start.y) * t).rounded())
            stampBrush(at: GridPoint(x: x, y: y), radius: radius, material: material)
        }
    }

    public mutating func drawRectBoundary(x0: Int, y0: Int, x1: Int, y1: Int, thickness: Int = 3, material: AcousticMaterial) {
        let p0 = GridPoint(x: x0, y: y0)
        let p1 = GridPoint(x: x1, y: y0)
        let p2 = GridPoint(x: x1, y: y1)
        let p3 = GridPoint(x: x0, y: y1)
        drawWallLine(from: p0, to: p1, thickness: thickness, material: material)
        drawWallLine(from: p1, to: p2, thickness: thickness, material: material)
        drawWallLine(from: p2, to: p3, thickness: thickness, material: material)
        drawWallLine(from: p3, to: p0, thickness: thickness, material: material)
    }

    public mutating func drawEllipseBoundary(
        center: Vec2,
        rx: Double,
        ry: Double,
        thickness: Int = 3,
        material: AcousticMaterial,
        startAngle: Double = 0,
        endAngle: Double = .pi * 2.0
    ) {
        let radius = max(0, thickness / 2)
        let circumference = 2.0 * .pi * sqrt((rx * rx + ry * ry) * 0.5)
        let arcFraction = abs(endAngle - startAngle) / (.pi * 2.0)
        let steps = max(32, Int((circumference * arcFraction * 2.2).rounded()))
        for i in 0...steps {
            let t = Double(i) / Double(steps)
            let angle = startAngle + (endAngle - startAngle) * t
            let x = Int((center.x + cos(angle) * rx).rounded())
            let y = Int((center.y + sin(angle) * ry).rounded())
            stampBrush(at: GridPoint(x: x, y: y), radius: radius, material: material)
        }
    }

    public mutating func fillCircle(center: Vec2, radius: Double, material: AcousticMaterial) {
        let r = max(0.5, radius)
        let r2 = r * r
        let minY = max(0, Int(floor(center.y - r)))
        let maxY = min(height - 1, Int(ceil(center.y + r)))
        let minX = max(0, Int(floor(center.x - r)))
        let maxX = min(width - 1, Int(ceil(center.x + r)))
        guard minY <= maxY && minX <= maxX else { return }
        let raw = material.rawValue
        for y in minY...maxY {
            let dy = Double(y) - center.y
            for x in minX...maxX {
                let dx = Double(x) - center.x
                if dx * dx + dy * dy <= r2 {
                    cells[y * width + x] = raw
                }
            }
        }
    }

    public func clampPoint(_ p: Vec2) -> Vec2 {
        Vec2(
            x: max(14.0, min(Double(width - 15), p.x)),
            y: max(14.0, min(Double(height - 15), p.y))
        )
    }

    /// Approximate Sabine absorption area (per-cell perimeter average) used for UI diagnostics.
    public func materialCounts() -> [AcousticMaterial: Int] {
        var counts: [AcousticMaterial: Int] = [:]
        for raw in cells where raw != 0 {
            if let mat = AcousticMaterial(rawValue: raw) {
                counts[mat, default: 0] += 1
            }
        }
        return counts
    }
}

/// Serializable `.wavebench` architectural chamber document.
public struct ChamberDocument: Codable, Equatable, Sendable {
    public var schemaVersion: Int
    public var name: String
    public var geometry: ChamberGeometry
    public var notes: String

    public init(schemaVersion: Int = 1, name: String, geometry: ChamberGeometry, notes: String = "") {
        self.schemaVersion = schemaVersion
        self.name = name
        self.geometry = geometry
        self.notes = notes
    }
}
