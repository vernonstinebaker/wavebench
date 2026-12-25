import Foundation

public enum WAVBitDepth: String, CaseIterable, Identifiable, Codable, Sendable {
    case pcm24
    case float32

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .pcm24: return "24-bit PCM"
        case .float32: return "32-bit Float"
        }
    }

    public var bitsPerSample: UInt16 {
        switch self {
        case .pcm24: return 24
        case .float32: return 32
        }
    }

    public var audioFormatCode: UInt16 {
        switch self {
        case .pcm24: return 1 // PCM
        case .float32: return 3 // IEEE Float
        }
    }
}

public struct WAVHeader: Equatable, Sendable {
    public let audioFormat: UInt16
    public let channels: UInt16
    public let sampleRate: UInt32
    public let byteRate: UInt32
    public let blockAlign: UInt16
    public let bitsPerSample: UInt16
    public let dataByteCount: UInt32
}

public enum WAVError: Error, LocalizedError, Equatable {
    case invalidHeader
    case unsupportedFormat

    public var errorDescription: String? {
        switch self {
        case .invalidHeader: return "The WAV file header is missing or malformed."
        case .unsupportedFormat: return "Only 32-bit IEEE Float stereo decoding is supported."
        }
    }
}

/// Pure-Swift RIFF/WAVE encoder for studio-grade 24-bit PCM and 32-bit IEEE Float stereo Impulse Responses.
public enum WAVExporter {
    public static func encode(ir: StereoImpulseResponse, bitDepth: WAVBitDepth = .pcm24) throws -> Data {
        let frames = min(ir.left.count, ir.right.count)
        let channels: UInt16 = 2
        let bytesPerSample = Int(bitDepth.bitsPerSample / 8)
        let blockAlign = UInt16(Int(channels) * bytesPerSample)
        let sampleRate = UInt32(max(1, ir.sampleRate))
        let byteRate = sampleRate * UInt32(blockAlign)
        let dataSize = UInt32(frames * Int(blockAlign))
        let riffSize = UInt32(36) + dataSize

        var data = Data()
        data.reserveCapacity(44 + Int(dataSize))

        data.append(contentsOf: "RIFF".utf8)
        appendLE(&data, riffSize)
        data.append(contentsOf: "WAVE".utf8)

        data.append(contentsOf: "fmt ".utf8)
        appendLE(&data, UInt32(16)) // PCM/IEEE fmt chunk size
        appendLE(&data, bitDepth.audioFormatCode)
        appendLE(&data, channels)
        appendLE(&data, sampleRate)
        appendLE(&data, byteRate)
        appendLE(&data, blockAlign)
        appendLE(&data, bitDepth.bitsPerSample)

        data.append(contentsOf: "data".utf8)
        appendLE(&data, dataSize)

        switch bitDepth {
        case .pcm24:
            for i in 0..<frames {
                appendPCM24(&data, ir.left[i])
                appendPCM24(&data, ir.right[i])
            }
        case .float32:
            for i in 0..<frames {
                appendLE(&data, ir.left[i].isFinite ? ir.left[i].bitPattern : UInt32(0))
                appendLE(&data, ir.right[i].isFinite ? ir.right[i].bitPattern : UInt32(0))
            }
        }

        return data
    }

    public static func parseHeader(_ data: Data) throws -> WAVHeader {
        guard data.count >= 44 else { throw WAVError.invalidHeader }
        guard String(decoding: data[0..<4], as: UTF8.self) == "RIFF",
              String(decoding: data[8..<12], as: UTF8.self) == "WAVE",
              String(decoding: data[12..<16], as: UTF8.self) == "fmt ",
              String(decoding: data[36..<40], as: UTF8.self) == "data" else {
            throw WAVError.invalidHeader
        }
        return WAVHeader(
            audioFormat: readUInt16LE(data, at: 20),
            channels: readUInt16LE(data, at: 22),
            sampleRate: readUInt32LE(data, at: 24),
            byteRate: readUInt32LE(data, at: 28),
            blockAlign: readUInt16LE(data, at: 32),
            bitsPerSample: readUInt16LE(data, at: 34),
            dataByteCount: readUInt32LE(data, at: 40)
        )
    }

    public static func decodeFloat32Stereo(_ data: Data) throws -> StereoAudioBuffer {
        let header = try parseHeader(data)
        guard header.audioFormat == 3, header.channels == 2, header.bitsPerSample == 32 else {
            throw WAVError.unsupportedFormat
        }
        let frames = Int(header.dataByteCount) / 8
        var left = [Float](repeating: 0, count: frames)
        var right = [Float](repeating: 0, count: frames)
        for i in 0..<frames {
            let offset = 44 + i * 8
            left[i] = Float(bitPattern: readUInt32LE(data, at: offset))
            right[i] = Float(bitPattern: readUInt32LE(data, at: offset + 4))
        }
        return StereoAudioBuffer(sampleRate: Int(header.sampleRate), left: left, right: right)
    }

    private static func appendPCM24(_ data: inout Data, _ sample: Float) {
        let clamped = max(-1.0, min(1.0, sample.isFinite ? sample : 0))
        let scaled = Int32((Double(clamped) * 8_388_607.0).rounded())
        let b0 = UInt8(truncatingIfNeeded: scaled)
        let b1 = UInt8(truncatingIfNeeded: scaled >> 8)
        let b2 = UInt8(truncatingIfNeeded: scaled >> 16)
        data.append(contentsOf: [b0, b1, b2])
    }

    private static func appendLE<T: FixedWidthInteger>(_ data: inout Data, _ value: T) {
        var le = value.littleEndian
        withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
    }

    private static func readUInt16LE(_ data: Data, at offset: Int) -> UInt16 {
        UInt16(data[offset]) | (UInt16(data[offset + 1]) << 8)
    }

    private static func readUInt32LE(_ data: Data, at offset: Int) -> UInt32 {
        UInt32(data[offset])
            | (UInt32(data[offset + 1]) << 8)
            | (UInt32(data[offset + 2]) << 16)
            | (UInt32(data[offset + 3]) << 24)
    }
}
