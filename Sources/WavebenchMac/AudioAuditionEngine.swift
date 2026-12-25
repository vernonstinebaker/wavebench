import AVFoundation
import Foundation
import WavebenchCore

@MainActor
@Observable
final class AudioAuditionEngine {
    private var engine: AVAudioEngine?
    private var player: AVAudioPlayerNode?
    private(set) var isPlaying = false
    private(set) var lastStatus: String = "Audio ready"
    private(set) var hasAudioDevice = true
    private var currentSampleRate: Double = 44100

    func play(buffer: StereoAudioBuffer) {
        guard buffer.frameCount > 0 else { return }
        stop()

        do {
            let sr = Double(max(8000, buffer.sampleRate))
            let engine = self.engine ?? AVAudioEngine()
            let player = self.player ?? AVAudioPlayerNode()

            if self.engine == nil {
                engine.attach(player)
                self.engine = engine
                self.player = player
                currentSampleRate = 0
            }

            guard let format = AVAudioFormat(standardFormatWithSampleRate: sr, channels: 2) else {
                lastStatus = "Unsupported audio format"
                return
            }

            if currentSampleRate != sr || !engine.isRunning {
                engine.disconnectNodeOutput(player)
                engine.connect(player, to: engine.mainMixerNode, format: format)
                engine.prepare()
                try engine.start()
                currentSampleRate = sr
            }

            guard let pcm = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(buffer.frameCount)) else {
                lastStatus = "Could not allocate audio buffer"
                return
            }
            pcm.frameLength = AVAudioFrameCount(buffer.frameCount)
            if let channels = pcm.floatChannelData {
                buffer.left.withUnsafeBufferPointer { srcL in
                    if let base = srcL.baseAddress {
                        channels[0].update(from: base, count: buffer.frameCount)
                    }
                }
                buffer.right.withUnsafeBufferPointer { srcR in
                    if let base = srcR.baseAddress {
                        channels[1].update(from: base, count: buffer.frameCount)
                    }
                }
            }

            isPlaying = true
            hasAudioDevice = true
            lastStatus = String(format: "Playing %.2f s", Double(buffer.frameCount) / sr)

            player.scheduleBuffer(pcm, at: nil, options: .interrupts) { [weak self] in
                Task { @MainActor [weak self] in
                    self?.isPlaying = false
                    self?.lastStatus = "Audio ready"
                }
            }
            player.play()
        } catch {
            hasAudioDevice = false
            isPlaying = false
            lastStatus = "No audio output (\(error.localizedDescription))"
        }
    }

    func stop() {
        player?.stop()
        isPlaying = false
    }

    /// Loads a mono-mixed floating-point dry buffer from a user-selected audio file (`.wav`, `.aiff`, `.m4a`).
    static func loadAudioFile(at url: URL) throws -> (name: String, samples: [Float], sampleRate: Int) {
        let file = try AVAudioFile(forReading: url)
        let format = file.processingFormat
        let maxFrames = min(AVAudioFrameCount(file.length), AVAudioFrameCount(format.sampleRate * 8.0))
        guard maxFrames > 0, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: maxFrames) else {
            throw NSError(domain: "WavebenchAudio", code: 1, userInfo: [NSLocalizedDescriptionKey: "Audio file is empty or unreadable."])
        }
        try file.read(into: buffer, frameCount: maxFrames)
        let count = Int(buffer.frameLength)
        let chCount = Int(format.channelCount)
        var mono = [Float](repeating: 0, count: count)
        if let floatData = buffer.floatChannelData {
            for c in 0..<chCount {
                let ptr = floatData[c]
                for i in 0..<count { mono[i] += ptr[i] }
            }
            let inv = 1.0 / Float(max(1, chCount))
            for i in 0..<count { mono[i] *= inv }
        }
        return (url.deletingPathExtension().lastPathComponent, mono, Int(format.sampleRate.rounded()))
    }
}
