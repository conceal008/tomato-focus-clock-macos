import AVFoundation
import Foundation

final class AmbientSoundManager {
    private var engine: AVAudioEngine?
    private var sourceNode: AVAudioSourceNode?
    private(set) var currentPreset: SoundPreset = .none

    func play(_ preset: SoundPreset, volume: Double) {
        stop()
        guard preset != .none else { return }

        let engine = AVAudioEngine()
        let sampleRate: Double = 44_100
        let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2)
        var seed = UInt64(Date().timeIntervalSince1970 * 1_000_000) ^ UInt64(preset.rawValue.hashValue)
        var phase: Float = 0
        var secondaryPhase: Float = 0
        var crackleHold = 0
        var crackleValue: Float = 0

        func noise() -> Float {
            seed = seed &* 2_862_933_555_777_941_757 &+ 3_037_000_493
            let value = Float((seed >> 33) & 0xFFFF) / Float(UInt16.max)
            return (value * 2) - 1
        }

        let source = AVAudioSourceNode { _, _, frameCount, audioBufferList -> OSStatus in
            let buffers = UnsafeMutableAudioBufferListPointer(audioBufferList)
            for frame in 0..<Int(frameCount) {
                let n = noise()
                phase += 1 / Float(sampleRate)
                secondaryPhase += 1 / Float(sampleRate)
                if phase > 1 { phase -= 1 }
                if secondaryPhase > 1 { secondaryPhase -= 1 }

                let sample: Float
                switch preset {
                case .rain:
                    sample = n * 0.34 + sin(phase * 2 * .pi * 17) * 0.015
                case .forest:
                    sample = n * 0.09 + sin(phase * 2 * .pi * 2.3) * 0.055 + sin(secondaryPhase * 2 * .pi * 7.1) * 0.025
                case .cafe:
                    let murmur = sin(phase * 2 * .pi * 1.4) * 0.05 + sin(secondaryPhase * 2 * .pi * 3.2) * 0.025
                    sample = murmur + n * 0.055
                case .waves:
                    let swell = (sin(phase * 2 * .pi * 0.28) + 1) * 0.5
                    sample = n * (0.06 + swell * 0.24)
                case .fireplace:
                    if crackleHold <= 0 {
                        crackleHold = Int.random(in: 1...2_200)
                        crackleValue = abs(noise()) > 0.985 ? noise() * 0.8 : 0
                    }
                    crackleHold -= 1
                    sample = n * 0.055 + crackleValue
                    crackleValue *= 0.92
                case .breeze:
                    sample = n * 0.045 + sin(phase * 2 * .pi * 0.65) * 0.07
                case .keyboard:
                    let click = abs(n) > 0.996 ? n * 0.72 : 0
                    sample = n * 0.035 + click
                case .none:
                    sample = 0
                }

                for buffer in buffers {
                    guard let pointer = buffer.mData?.assumingMemoryBound(to: Float.self) else { continue }
                    pointer[frame] = sample
                }
            }
            return noErr
        }

        guard let format else { return }
        engine.attach(source)
        engine.connect(source, to: engine.mainMixerNode, format: format)
        engine.mainMixerNode.outputVolume = Float(max(0, min(1, volume)))
        engine.prepare()

        do {
            try engine.start()
            self.engine = engine
            self.sourceNode = source
            self.currentPreset = preset
        } catch {
            self.currentPreset = .none
        }
    }

    func updateVolume(_ volume: Double) {
        engine?.mainMixerNode.outputVolume = Float(max(0, min(1, volume)))
    }

    func stop() {
        engine?.stop()
        if let sourceNode, let engine {
            engine.detach(sourceNode)
        }
        sourceNode = nil
        engine = nil
        currentPreset = .none
    }
}
