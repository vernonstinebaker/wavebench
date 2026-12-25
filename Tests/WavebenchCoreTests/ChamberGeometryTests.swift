import Foundation
import Testing
@testable import WavebenchCore

@Suite("Chamber Geometry & Materials")
struct ChamberGeometryTests {
    @Test("Material absorption coefficients are physically ordered")
    func materialAbsorptionOrdering() {
        #expect(AcousticMaterial.air.absorption == 0.0)
        #expect(AcousticMaterial.concrete.absorption < AcousticMaterial.glass.absorption)
        #expect(AcousticMaterial.glass.absorption < AcousticMaterial.timber.absorption)
        #expect(AcousticMaterial.timber.absorption < AcousticMaterial.foam.absorption)
        #expect(AcousticMaterial.foam.absorption < AcousticMaterial.velvet.absorption)
        #expect(AcousticMaterial.velvet.absorption < 1.0)
    }

    @Test("Wall line rasterizer clips cleanly to grid bounds")
    func wallRasterizationBounds() {
        var chamber = ChamberGeometry(width: 80, height: 50, physicalWidthMeters: 8.0)
        chamber.drawWallLine(
            from: GridPoint(x: -10, y: -5),
            to: GridPoint(x: 95, y: 60),
            thickness: 3,
            material: .concrete
        )
        #expect(chamber.solidCellCount > 0)
        #expect(chamber.material(atX: 40, y: 25) == .concrete)
        #expect(chamber.material(atX: -1, y: 0) == .air)
        #expect(chamber.material(atX: 80, y: 50) == .air)
    }

    @Test("Ellipse preset places source and microphone near geometric foci")
    func whisperingGalleryFoci() {
        let preset = ChamberPresets.whisperingGallery
        let geom = preset.geometry
        let cx = Double(geom.width) / 2.0
        let cy = Double(geom.height) / 2.0
        // Distance from center to source should equal distance from center to mic
        let dSource = hypot(geom.source.x - cx, geom.source.y - cy)
        let dMic = hypot(geom.micCenter.x - cx, geom.micCenter.y - cy)
        #expect(abs(dSource - dMic) < 1.5)
        #expect(dSource > Double(geom.width) * 0.15)
        // Both foci should sit in open air
        #expect(geom.material(atX: Int(geom.source.x.rounded()), y: Int(geom.source.y.rounded())) == .air)
        #expect(geom.material(atX: Int(geom.micCenter.x.rounded()), y: Int(geom.micCenter.y.rounded())) == .air)
    }

    @Test("Stereo microphone pair respects spacing and rotation angle")
    func stereoMicPair() {
        var geom = ChamberGeometry(width: 320, height: 200, physicalWidthMeters: 12.0)
        geom.micCenter = Vec2(x: 200, y: 100)
        geom.micSpacingMeters = 0.60
        geom.micAngleDegrees = 90.0 // vertical spread (perpendicular to horizontal source)

        let left = geom.leftMicPosition
        let right = geom.rightMicPosition
        let separationMeters = hypot(left.x - right.x, left.y - right.y) * geom.cellSizeMeters
        #expect(abs(separationMeters - 0.60) < 0.005)
        #expect(abs(left.x - right.x) < 0.001)
    }

    @Test("ChamberDocument JSON Codable round-trip preserves exact state")
    func codableRoundTrip() throws {
        let doc = ChamberDocument(
            name: "Test Hall",
            geometry: ChamberPresets.doubleSlit.geometry,
            notes: "Verify JSON persistence"
        )
        let data = try JSONEncoder().encode(doc)
        let decoded = try JSONDecoder().decode(ChamberDocument.self, from: data)
        #expect(decoded.name == doc.name)
        #expect(decoded.geometry.width == doc.geometry.width)
        #expect(decoded.geometry.height == doc.geometry.height)
        #expect(decoded.geometry.cells == doc.geometry.cells)
        #expect(decoded.geometry.source == doc.geometry.source)
        #expect(decoded.geometry.micCenter == doc.geometry.micCenter)
    }

    @Test("All 6 architectural presets are distinct and valid")
    func allPresetsValid() {
        let presets = ChamberPresets.all
        #expect(presets.count == 6)
        let ids = Set(presets.map(\.id))
        #expect(ids.count == 6)
        for preset in presets {
            let g = preset.geometry
            #expect(g.width == ChamberGeometry.defaultWidth)
            #expect(g.height == ChamberGeometry.defaultHeight)
            if preset.id != "anechoic" {
                #expect(g.solidCellCount > 100)
            }
            #expect(g.material(atX: Int(g.source.x.rounded()), y: Int(g.source.y.rounded())) == .air)
            #expect(g.material(atX: Int(g.micCenter.x.rounded()), y: Int(g.micCenter.y.rounded())) == .air)
        }
    }
}
