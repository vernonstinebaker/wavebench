import Foundation

public struct AcousticReportPayload: Codable, Sendable {
    public let chamberName: String
    public let physicalDimensionsMeters: String
    public let gridResolution: String
    public let directDistanceMeters: Double
    public let rt60Seconds: Double
    public let edtSeconds: Double
    public let clarityC80DB: Double
    public let definitionD50Percent: Double
    public let directToReverbDB: Double
    public let stereoIACC: Double
    public let directDelayMs: Double
    public let materialCells: [String: Int]
    public let frequencyBands: [FrequencyBand]
}

public enum ReportExporter {
    public static func makePayload(chamberName: String, geometry: ChamberGeometry, metrics: AcousticMetrics) -> AcousticReportPayload {
        var mats: [String: Int] = [:]
        for (mat, count) in geometry.materialCounts() {
            mats[mat.displayName] = count
        }
        return AcousticReportPayload(
            chamberName: chamberName,
            physicalDimensionsMeters: String(format: "%.2f m × %.2f m", geometry.physicalWidthMeters, geometry.physicalHeightMeters),
            gridResolution: "\(geometry.width) × \(geometry.height)",
            directDistanceMeters: geometry.directDistanceMeters,
            rt60Seconds: metrics.rt60Seconds,
            edtSeconds: metrics.edtSeconds,
            clarityC80DB: metrics.clarityC80DB,
            definitionD50Percent: metrics.definitionD50Percent,
            directToReverbDB: metrics.directToReverbDB,
            stereoIACC: metrics.stereoIACC,
            directDelayMs: metrics.directDelayMs,
            materialCells: mats,
            frequencyBands: metrics.frequencyBands
        )
    }

    public static func markdown(chamberName: String, geometry: ChamberGeometry, metrics: AcousticMetrics) -> String {
        let p = makePayload(chamberName: chamberName, geometry: geometry, metrics: metrics)
        var lines: [String] = [
            "# Wavebench Acoustic Report — \(chamberName)",
            "",
            "| Parameter | Value |",
            "|---|---|",
            "| Physical Size | \(p.physicalDimensionsMeters) |",
            "| FDTD Grid | \(p.gridResolution) |",
            String(format: "| Source → Mic Distance | %.2f m (%.1f ms) |", p.directDistanceMeters, p.directDelayMs),
            String(format: "| RT60 (Reverb Time) | %.2f s |", p.rt60Seconds),
            String(format: "| EDT (Early Decay Time) | %.2f s |", p.edtSeconds),
            String(format: "| C80 (Clarity) | %+.1f dB |", p.clarityC80DB),
            String(format: "| D50 (Definition) | %.0f%% |", p.definitionD50Percent),
            String(format: "| DRR (Direct-to-Reverb) | %+.1f dB |", p.directToReverbDB),
            String(format: "| IACC (Stereo Correlation) | %.2f |", p.stereoIACC),
            "",
            "## Material Breakdown",
            ""
        ]
        if p.materialCells.isEmpty {
            lines.append("- Free-field anechoic (no solid boundaries)")
        } else {
            for key in p.materialCells.keys.sorted() {
                lines.append("- **\(key)**: \(p.materialCells[key] ?? 0) cells")
            }
        }
        lines.append("")
        lines.append("## 1/3-Octave Relative Magnitude")
        lines.append("")
        lines.append("| Band (Hz) | Level (dB) |")
        lines.append("|---|---|")
        for band in p.frequencyBands {
            lines.append(String(format: "| %@ | %+.1f |", band.label, band.magnitudeDB))
        }
        return lines.joined(separator: "\n") + "\n"
    }

    public static func json(chamberName: String, geometry: ChamberGeometry, metrics: AcousticMetrics) throws -> Data {
        let p = makePayload(chamberName: chamberName, geometry: geometry, metrics: metrics)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(p)
    }
}
