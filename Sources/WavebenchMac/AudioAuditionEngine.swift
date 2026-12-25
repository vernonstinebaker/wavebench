import AVFoundation
import Foundation
import WavebenchCore

@MainActor
@Observable
final class AudioAuditionEngine {
    private var engine: AVAudioEngine?
    private var player: AVAudioPlayerNode?
    private var configObserver: NSObjectProtocol?
    private(set) var isPlaying = false
    private(set) var lastStatus: String = "Audio ready"
    private(set) var hasAudioDevice = true
    private var currentSampleRate: Double = 44100

    init() {
        warmUp(sampleRate: 44100)
    }

    func warmUp(sampleRate: Double) {
        let sr = max(8000, sampleRate)
        do {
            try prepareAndStartIfNeeded(sampleRate: sr)
            hasAudioDevice = true
        } catch {
            hasAudioDevice = false
            lastStatus = "No audio output (\(error.localizedDescription))"
        }
    }

    private func prepareAndStartIfNeeded(sampleRate sr: Double) throws {
        let engine: AVAudioEngine
        let player: AVAudioPlayerNode

        if let existingEngine = self.engine, let existingPlayer = self.player {
            engine = existingEngine
            player = existingPlayer
        } else {
            engine = AVAudioEngine()
            player = AVAudioPlayerNode()
            engine.attach(player)
            self.engine = engine
            self.player = player
            currentSampleRate = 0

            configObserver = NotificationCenter.default.addObserver(
                forName: .AVAudioEngineConfigurationChange,
                object: engine,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.handleConfigurationChange()
                }
            }
        }

        guard let format = AVAudioFormat(standardFormatWithSampleRate: sr, channels: 2) else {
            throw NSError(domain: "WavebenchAudio", code: 2, userInfo: [NSLocalizedDescriptionKey: "Unsupported audio format."])
        }

        if currentSampleRate != sr || !engine.isRunning {
            engine.disconnectNodeOutput(player)
            engine.connect(player, to: engine.mainMixerNode, format: format)
            engine.mainMixerNode.outputVolume = 1.0
            engine.prepare()
            try engine.start()
            currentSampleRate = sr
        }
    }

    private func handleConfigurationChange() {
        // Output route changed (e.g. Bluetooth ↔ built-in speakers); reconnect cleanly on next play
        player?.stop()
        engine?.stop()
        isPlaying = false
        currentSampleRate = 0
        lastStatus = "Audio route updated"
    }

    @discardableResult
    func play(buffer: StereoAudioBuffer) -> String? {
        guard buffer.frameCount > 0 else { return nil }
        stop()

        do {
            let sr = Double(max(8000, buffer.sampleRate))
            try prepareAndStartIfNeeded(sampleRate: sr)

            guard let player = self.player,
                  let format = AVAudioFormat(standardFormatWithSampleRate: sr, channels: 2),
                  let pcm = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(buffer.frameCount)) else {
                let msg = "Could not allocate audio buffer"
                lastStatus = msg
                return msg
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
            if !player.isPlaying {
                player.play()
            }
            return nil
        } catch {
            hasAudioDevice = false
            isPlaying = false
            let msg = "Audio output unavailable: \(error.localizedDescription)"
            lastStatus = msg
            return msg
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
