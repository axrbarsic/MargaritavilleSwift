import Foundation

enum RunnerSoundSynthesizer {
    private static let sampleRate = 22_050.0

    private enum Wave { case sine, triangle, square }
    private enum FilterKind { case bandpass, lowpass }

    private struct Tone {
        let freq: Double
        let at: Double
        let dur: Double
        var wave: Wave = .sine
        var gain: Double = 0.5
        var slide: Double? = nil
        var attack: Double = 0.004
    }

    private struct Noise {
        let at: Double
        let dur: Double
        var gain: Double = 0.3
        var from: Double = 800
        var to: Double = 2400
        var q: Double = 1.2
        var filter: FilterKind = .bandpass
    }

    static func renderWAV(for kind: RunnerFeedbackKind) -> Data {
        let (tones, noises) = recipe(for: kind)
        let maxTime = max(
            tones.map { $0.at + $0.dur + 0.02 }.max() ?? 0.05,
            noises.map { $0.at + $0.dur + 0.02 }.max() ?? 0.05
        )
        let sampleCount = max(1, Int(ceil(maxTime * sampleRate)))
        var mix = [Double](repeating: 0, count: sampleCount)

        for tone in tones { add(tone: tone, into: &mix) }
        for noise in noises { add(noise: noise, into: &mix) }

        return encodePCM16WAV(samples: mix, sampleRate: Int(sampleRate))
    }

    private static func recipe(for kind: RunnerFeedbackKind) -> ([Tone], [Noise]) {
        switch kind {
        case .touch:
            return ([Tone(freq: 1500, at: 0, dur: 0.035, wave: .triangle, gain: 0.22)], [])
        case .press:
            return ([Tone(freq: 420, at: 0, dur: 0.06, wave: .triangle, gain: 0.35, slide: 620)], [])
        case .action:
            return ([
                Tone(freq: 260, at: 0, dur: 0.11, wave: .sine, gain: 0.85, slide: 980),
                Tone(freq: 1960, at: 0.03, dur: 0.06, wave: .square, gain: 0.10)
            ], [])
        case .open:
            return (
                [Tone(freq: 392, at: 0, dur: 0.18, wave: .sine, gain: 0.40, slide: 784)],
                [Noise(at: 0, dur: 0.20, gain: 0.45, from: 500, to: 3200)]
            )
        case .close:
            return (
                [Tone(freq: 660, at: 0, dur: 0.12, wave: .sine, gain: 0.30, slide: 330)],
                [Noise(at: 0, dur: 0.16, gain: 0.35, from: 2800, to: 500)]
            )
        case .select:
            return ([
                Tone(freq: 1046.5, at: 0, dur: 0.07, wave: .square, gain: 0.20),
                Tone(freq: 1568, at: 0.035, dur: 0.09, wave: .sine, gain: 0.35)
            ], [])
        case .deselect:
            return ([Tone(freq: 784, at: 0, dur: 0.08, wave: .square, gain: 0.16, slide: 523)], [])
        case .lift:
            return (
                [Tone(freq: 196, at: 0, dur: 0.14, wave: .sine, gain: 0.70, slide: 523)],
                [Noise(at: 0, dur: 0.12, gain: 0.25, from: 400, to: 2000)]
            )
        case .step:
            return ([Tone(freq: 1760, at: 0, dur: 0.03, wave: .square, gain: 0.18)], [])
        case .drop:
            return (
                [
                    Tone(freq: 160, at: 0, dur: 0.18, wave: .sine, gain: 0.95, slide: 70),
                    Tone(freq: 1318, at: 0.04, dur: 0.08, wave: .triangle, gain: 0.20)
                ],
                [Noise(at: 0, dur: 0.09, gain: 0.45, from: 900, to: 200, q: 0.7, filter: .lowpass)]
            )
        case .cancel:
            return ([Tone(freq: 330, at: 0, dur: 0.09, wave: .triangle, gain: 0.35, slide: 220)], [])
        case .done:
            return (
                [
                    Tone(freq: 880, at: 0, dur: 0.13, wave: .triangle, gain: 0.75),
                    Tone(freq: 1318.5, at: 0.075, dur: 0.26, wave: .triangle, gain: 0.70),
                    Tone(freq: 2637, at: 0.075, dur: 0.20, wave: .sine, gain: 0.18)
                ],
                [Noise(at: 0.07, dur: 0.14, gain: 0.12, from: 4000, to: 8000)]
            )
        case .undo:
            return ([
                Tone(freq: 740, at: 0, dur: 0.11, wave: .triangle, gain: 0.65),
                Tone(freq: 494, at: 0.07, dur: 0.20, wave: .triangle, gain: 0.60)
            ], [])
        case .confirm:
            let freqs = [523.3, 659.3, 784.0, 1046.5]
            return (freqs.enumerated().map { i, f in
                Tone(freq: f, at: Double(i) * 0.06, dur: 0.20, wave: .triangle, gain: 0.55)
            }, [])
        case .warning:
            return ([
                Tone(freq: 220, at: 0, dur: 0.12, wave: .square, gain: 0.35),
                Tone(freq: 196, at: 0.14, dur: 0.16, wave: .square, gain: 0.35)
            ], [])
        case .celebrate:
            let fanfare = [523.3, 659.3, 784.0, 1046.5, 1318.5].enumerated().map { i, f in
                Tone(freq: f, at: Double(i) * 0.07, dur: 0.24, wave: .triangle, gain: 0.60)
            }
            let shimmer = [2093.0, 2637.0, 3136.0].enumerated().map { i, f in
                Tone(freq: f, at: 0.38 + Double(i) * 0.05, dur: 0.30, wave: .sine, gain: 0.18)
            }
            return (fanfare + shimmer, [Noise(at: 0.36, dur: 0.40, gain: 0.15, from: 5000, to: 10000)])
        }
    }

    private static func add(tone: Tone, into mix: inout [Double]) {
        let startIdx = Int(tone.at * sampleRate)
        let totalSamples = Int(tone.dur * sampleRate)
        guard totalSamples > 0 else { return }
        var phase = 0.0
        for i in 0..<totalSamples {
            let idx = startIdx + i
            guard idx >= 0 && idx < mix.count else { continue }
            let localT = Double(i) / sampleRate
            let progress = min(1, max(0, localT / tone.dur))
            let freq: Double = if let slide = tone.slide, tone.freq > 0, slide > 0 {
                tone.freq * pow(slide / tone.freq, progress)
            } else {
                tone.freq
            }
            phase += 2.0 * .pi * freq / sampleRate
            let sample: Double = switch tone.wave {
            case .sine: sin(phase)
            case .triangle: (2.0 / .pi) * asin(sin(phase))
            case .square: sin(phase) >= 0 ? 1.0 : -1.0
            }
            let env: Double
            if localT < tone.attack {
                env = tone.gain * (localT / max(0.0005, tone.attack))
            } else {
                let decayFrac = (localT - tone.attack) / max(0.001, tone.dur - tone.attack)
                env = tone.gain * pow(0.0008, decayFrac)
            }
            mix[idx] += sample * env
        }
    }

    private static func add(noise: Noise, into mix: inout [Double]) {
        let startIdx = Int(noise.at * sampleRate)
        let totalSamples = Int(noise.dur * sampleRate)
        guard totalSamples > 0 else { return }
        var seed: UInt64 = 0x9E3779B97F4A7C15
        var lp = 0.0
        var hp = 0.0
        var prevIn = 0.0
        for i in 0..<totalSamples {
            let idx = startIdx + i
            guard idx >= 0 && idx < mix.count else { continue }
            let localT = Double(i) / sampleRate
            let progress = min(1, max(0, localT / noise.dur))
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            let white = (Double((seed >> 33) & 0x7FFF_FFFF) / Double(0x7FFF_FFFF)) * 2.0 - 1.0
            let cutoff = min(sampleRate * 0.45, max(80, noise.from * pow(max(1, noise.to) / max(1, noise.from), progress)))
            let rc = 1.0 / (2.0 * .pi * cutoff)
            let dt = 1.0 / sampleRate
            let alphaLP = dt / (rc + dt)
            lp += alphaLP * (white - lp)
            let filtered: Double
            switch noise.filter {
            case .lowpass:
                filtered = lp
            case .bandpass:
                let alphaHP = rc / (rc + dt)
                hp = alphaHP * (hp + lp - prevIn)
                prevIn = lp
                filtered = hp * min(2.2, max(0.8, noise.q))
            }
            let env: Double
            if localT < 0.01 {
                env = noise.gain * (localT / 0.01)
            } else {
                let decayFrac = (localT - 0.01) / max(0.001, noise.dur - 0.01)
                env = noise.gain * pow(0.001, decayFrac)
            }
            mix[idx] += filtered * env
        }
    }

    private static func encodePCM16WAV(samples: [Double], sampleRate: Int) -> Data {
        let dataSize = samples.count * 2
        var wav = Data(capacity: 44 + dataSize)
        func appendLE<T: FixedWidthInteger>(_ value: T) {
            var v = value.littleEndian
            withUnsafeBytes(of: &v) { wav.append(contentsOf: $0) }
        }
        wav.append(contentsOf: "RIFF".utf8)
        appendLE(UInt32(36 + dataSize))
        wav.append(contentsOf: "WAVE".utf8)
        wav.append(contentsOf: "fmt ".utf8)
        appendLE(UInt32(16))
        appendLE(UInt16(1))
        appendLE(UInt16(1))
        appendLE(UInt32(sampleRate))
        appendLE(UInt32(sampleRate * 2))
        appendLE(UInt16(2))
        appendLE(UInt16(16))
        wav.append(contentsOf: "data".utf8)
        appendLE(UInt32(dataSize))
        for sample in samples {
            let clamped = max(-1.0, min(1.0, tanh(sample * 0.9)))
            appendLE(Int16((clamped * 32767.0).rounded()))
        }
        return wav
    }
}
