import AVFoundation
import UIKit

/// Every sound in the game is a short synthesised tone, mixed by one audio source node.
/// The session is `.ambient`: it obeys the silent switch and plays alongside other audio.
final class Sound {
    static let shared = Sound()

    var muted = false
    /// The music box rests while the game is paused.
    var musicPaused = false

    private enum Wave {
        case sine, triangle
    }

    private struct Voice {
        var wave: Wave
        var startFreq: Double
        var endFreq: Double
        var duration: Double
        var volume: Double
        /// Seconds of linear fade-in; 0 starts at full volume.
        var attack: Double
        var endGain: Double
        /// Samples still to wait before the voice starts.
        var delaySamples: Int
        var sample: Int = 0
        var phase: Double = 0
    }

    private let engine = AVAudioEngine()
    private var source: AVAudioSourceNode?
    private let sampleRate: Double = 44_100
    private let lock = NSLock()
    private var voices: [Voice] = []
    private var configured = false

    private var musicTimer: Timer?
    private var musicStep = 0

    // A soft C-major / F-major pentatonic tune; 0 is a rest.
    private let melody: [Double] = [
        523.25, 659.25, 783.99, 659.25, 698.46, 880.00, 783.99, 0,
        659.25, 587.33, 523.25, 587.33, 659.25, 0, 523.25, 0,
        587.33, 659.25, 783.99, 880.00, 1046.5, 880.00, 783.99, 0,
        698.46, 659.25, 587.33, 659.25, 523.25, 0, 0, 0,
    ]

    private init() {}

    // MARK: Engine

    private func configureIfNeeded() {
        if configured { return }
        configured = true

        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
        try? session.setActive(true)

        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1) else { return }
        let node = AVAudioSourceNode { [weak self] _, _, frameCount, audioBufferList -> OSStatus in
            let buffers = UnsafeMutableAudioBufferListPointer(audioBufferList)
            let frames = Int(frameCount)
            for buffer in buffers {
                guard let raw = buffer.mData else { continue }
                let out = raw.assumingMemoryBound(to: Float.self)
                for i in 0..<frames { out[i] = 0 }
            }
            guard let self = self, let first = buffers.first, let raw = first.mData else { return noErr }
            let out = raw.assumingMemoryBound(to: Float.self)
            self.render(into: out, frames: frames)
            // Copy the mono mix to any further channels.
            var index = 0
            for buffer in buffers {
                if index > 0, let other = buffer.mData {
                    let dst = other.assumingMemoryBound(to: Float.self)
                    for i in 0..<frames { dst[i] = out[i] }
                }
                index += 1
            }
            return noErr
        }
        source = node
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        engine.mainMixerNode.outputVolume = 1.0
    }

    private func ensureRunning() {
        configureIfNeeded()
        if !engine.isRunning {
            try? AVAudioSession.sharedInstance().setActive(true)
            engine.prepare()
            try? engine.start()
        }
    }

    private func render(into out: UnsafeMutablePointer<Float>, frames: Int) {
        lock.lock()
        defer { lock.unlock() }
        if voices.isEmpty { return }

        var v = 0
        while v < voices.count {
            var voice = voices[v]
            let total = Int(voice.duration * sampleRate)
            var i = 0
            while i < frames {
                if voice.delaySamples > 0 {
                    voice.delaySamples -= 1
                    i += 1
                    continue
                }
                if voice.sample >= total { break }
                let t = Double(voice.sample) / sampleRate
                let progress = t / voice.duration
                let freq = voice.startFreq * pow(voice.endFreq / voice.startFreq, progress)
                voice.phase += freq / sampleRate
                if voice.phase >= 1 { voice.phase -= floor(voice.phase) }

                let value: Double
                switch voice.wave {
                case .sine:
                    value = sin(2 * Double.pi * voice.phase)
                case .triangle:
                    value = 4 * abs(voice.phase - 0.5) - 1
                }

                let gain: Double
                if voice.attack > 0 && t < voice.attack {
                    gain = voice.volume * (t / voice.attack)
                } else {
                    let span = max(0.001, voice.duration - voice.attack)
                    let decay = (t - voice.attack) / span
                    gain = voice.volume * pow(voice.endGain / voice.volume, decay)
                }

                out[i] += Float(value * gain)
                voice.sample += 1
                i += 1
            }
            if voice.sample >= total {
                voices.remove(at: v)
            } else {
                voices[v] = voice
                v += 1
            }
        }

        // Keep several voices at once from clipping.
        for i in 0..<frames {
            if out[i] > 0.9 { out[i] = 0.9 }
            if out[i] < -0.9 { out[i] = -0.9 }
        }
    }

    private func add(_ voice: Voice) {
        lock.lock()
        if voices.count < 24 { voices.append(voice) }
        lock.unlock()
    }

    private func tone(_ freq: Double, _ duration: Double, _ wave: Wave = .sine,
                      volume: Double = 0.14, slide: Double? = nil, delay: Double = 0) {
        if muted { return }
        ensureRunning()
        add(Voice(wave: wave, startFreq: freq, endFreq: slide ?? freq, duration: duration,
                  volume: volume, attack: 0, endGain: 0.001,
                  delaySamples: Int(delay * sampleRate)))
    }

    // MARK: Effects

    func drop() {
        tone(440, 0.11, .sine, volume: 0.11, slide: 280)
    }

    func plop() {
        tone(210, 0.12, .triangle, volume: 0.16, slide: 130)
    }

    func perfect(combo: Int) {
        let base = 523.0 + Double(min(combo, 8)) * 58.0
        tone(base, 0.13, .sine, volume: 0.15, slide: base * 1.25)
        tone(base * 1.5, 0.18, .triangle, volume: 0.12, delay: 0.065)
    }

    func levelUp() {
        let notes: [Double] = [523.25, 659.25, 783.99, 1046.5]
        for (i, f) in notes.enumerated() {
            tone(f, 0.2, .triangle, volume: 0.12, delay: Double(i) * 0.07)
        }
    }

    func tumble() {
        tone(340, 0.34, .sine, volume: 0.12, slide: 135)
    }

    func click() {
        tone(620, 0.06, .sine, volume: 0.08, slide: 760)
    }

    // MARK: Music box

    private func musicNote(_ freq: Double) {
        if muted || freq <= 0 { return }
        ensureRunning()
        // A soft chime: the note and its octave, quick in and slow out.
        add(Voice(wave: .sine, startFreq: freq, endFreq: freq, duration: 0.42,
                  volume: 0.045, attack: 0.025, endGain: 0.0008, delaySamples: 0))
        add(Voice(wave: .triangle, startFreq: freq * 2, endFreq: freq * 2, duration: 0.42,
                  volume: 0.045, attack: 0.025, endGain: 0.0008, delaySamples: 0))
    }

    func startMusic() {
        if musicTimer != nil || muted { return }
        ensureRunning()
        let timer = Timer(timeInterval: 0.28, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            if self.muted || self.musicPaused { return }
            self.musicNote(self.melody[self.musicStep % self.melody.count])
            self.musicStep += 1
        }
        RunLoop.main.add(timer, forMode: .common)
        musicTimer = timer
    }

    func stopMusic() {
        musicTimer?.invalidate()
        musicTimer = nil
    }

    /// Call when the app comes back to the front: the engine may have been stopped.
    func resume() {
        if configured && !muted { ensureRunning() }
    }
}

/// Light taps for landings and a firmer one when the stack goes over.
@MainActor
enum Haptics {
    private static let light = UIImpactFeedbackGenerator(style: .light)
    private static let medium = UIImpactFeedbackGenerator(style: .medium)
    private static let heavy = UIImpactFeedbackGenerator(style: .heavy)

    static func landing() { light.impactOccurred() }
    static func perfect() { medium.impactOccurred() }
    static func topple() { heavy.impactOccurred() }
}
