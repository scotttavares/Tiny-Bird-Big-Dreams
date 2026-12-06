import AVFoundation
import os

/// All sound is made live: a small synth plays the pops and a step sequencer plays the music.
final class Synth {
    private struct Voice {
        var active = false
        var kind = 0            // 0 tone, 1 kick, 2 noise
        var wave = Wave.sine
        var start = 0.0         // seconds on the synth clock
        var dur = 0.1
        var vol = 0.1
        var attack = 0.012
        var freq = 440.0, endFreq = 0.0
        var phase = 0.0
        var lowpass = 0.0       // cutoff in Hz, 0 for none
        var highpass = 0.0
        var lp = 0.0, hpLast = 0.0
    }

    private let engine = AVAudioEngine()
    private var source: AVAudioSourceNode?
    private let voices: UnsafeMutablePointer<Voice>
    private let voiceCount = 72
    private let lock = OSAllocatedUnfairLock()
    private var clock = 0.0
    private var sampleRate = 44100.0
    private var noiseSeed: UInt32 = 22222
    private(set) var running = false

    /// 0 everything, 1 no music, 2 silent.
    var level = 0
    private var nextNote = 0.0
    private var step = 0

    private var observers: [NSObjectProtocol] = []

    init() {
        voices = UnsafeMutablePointer<Voice>.allocate(capacity: voiceCount)
        voices.initialize(repeating: Voice(), count: voiceCount)
        // A phone call, Siri or an alarm stops the engine, and so does plugging in or pulling out
        // headphones. Without these the game would stay silent until the app is reopened.
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  AVAudioSession.InterruptionType(rawValue: raw) == .ended else { return }
            self?.resumeIfStopped()
        })
        observers.append(center.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            self?.resumeIfStopped()
        })
    }

    deinit {
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        voices.deallocate()
    }

    /// Starts the engine again when the system stopped it while the game still wants sound.
    private func resumeIfStopped() {
        guard running, !engine.isRunning else { return }
        running = false
        start()
    }

    func start() {
        guard !running, level != 2 else { return }
        do {
            // Playback, so the game is heard with the ring switch on silent; mixing, so the player's own music keeps going.
            try AVAudioSession.sharedInstance().setCategory(.playback, options: [.mixWithOthers])
            try AVAudioSession.sharedInstance().setActive(true)
            if source == nil {
                let format = engine.outputNode.inputFormat(forBus: 0)
                sampleRate = format.sampleRate > 0 ? format.sampleRate : 44100
                let mono = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)!
                let node = AVAudioSourceNode(format: mono) { [unowned self] _, _, frameCount, bufferList -> OSStatus in
                    self.render(frameCount, bufferList)
                    return noErr
                }
                engine.attach(node)
                engine.connect(node, to: engine.mainMixerNode, format: mono)
                engine.mainMixerNode.outputVolume = 0.9
                source = node
            }
            try engine.start()
            running = true
            nextNote = 0
        } catch {
            running = false
        }
    }

    func stop() {
        guard running else { return }
        engine.pause()
        running = false
    }

    private func render(_ frameCount: AVAudioFrameCount, _ bufferList: UnsafeMutablePointer<AudioBufferList>) {
        let buffers = UnsafeMutableAudioBufferListPointer(bufferList)
        guard let out = buffers.first?.mData?.assumingMemoryBound(to: Float.self) else { return }
        let n = Int(frameCount), dt = 1 / sampleRate
        for i in 0..<n { out[i] = 0 }
        lock.lock()
        let t0 = clock
        for v in 0..<voiceCount where voices[v].active {
            var voice = voices[v]
            let lpK = voice.lowpass > 0 ? 1 - exp(-2 * .pi * voice.lowpass * dt) : 1
            let hpK = voice.highpass > 0 ? 1 - exp(-2 * .pi * voice.highpass * dt) : 0
            for i in 0..<n {
                let t = t0 + Double(i) * dt - voice.start
                if t < 0 { continue }
                if t >= voice.dur { voice.active = false; break }
                let env = t < voice.attack ? voice.vol * t / voice.attack : voice.vol * pow(0.0001 / voice.vol, (t - voice.attack) / max(0.001, voice.dur - voice.attack))
                var s: Double
                if voice.kind == 2 {
                    noiseSeed = noiseSeed &* 1664525 &+ 1013904223
                    s = Double(noiseSeed >> 8) / 8388608.0 - 1
                } else {
                    var f = voice.freq
                    if voice.kind == 1 { f = 150 * pow(45.0 / 150.0, min(1, t / 0.12)) }
                    else if voice.endFreq > 0 { f = voice.freq * pow(voice.endFreq / voice.freq, min(1, t / (voice.dur * 0.8))) }
                    voice.phase += f * dt
                    if voice.phase >= 1 { voice.phase -= floor(voice.phase) }
                    let p = voice.phase
                    switch voice.wave {
                    case .sine: s = sin(2 * .pi * p)
                    case .triangle: s = 4 * abs(p - 0.5) - 1
                    case .square: s = p < 0.5 ? 0.6 : -0.6
                    case .sawtooth: s = (2 * p - 1) * 0.7
                    }
                }
                if voice.highpass > 0 { voice.hpLast += hpK * (s - voice.hpLast); s -= voice.hpLast }
                if voice.lowpass > 0 { voice.lp += lpK * (s - voice.lp); s = voice.lp }
                out[i] += Float(s * env)
            }
            voices[v] = voice
        }
        clock = t0 + Double(n) * dt
        lock.unlock()
        for i in 0..<n { out[i] = max(-1, min(1, out[i])) }
        for b in buffers.dropFirst() { // any further channels get the same signal
            if let p = b.mData?.assumingMemoryBound(to: Float.self) { for i in 0..<n { p[i] = out[i] } }
        }
    }

    private var now: Double {
        lock.lock(); defer { lock.unlock() }
        return clock
    }

    private func add(_ make: (inout Voice) -> Void) {
        guard running, level != 2 else { return }
        var v = Voice()
        v.active = true
        make(&v)
        lock.lock()
        if v.start < clock { v.start = clock }
        var slot = 0, oldest = Double.infinity
        for i in 0..<voiceCount {
            if !voices[i].active { slot = i; oldest = -1; break }
            if voices[i].start < oldest { oldest = voices[i].start; slot = i }
        }
        voices[slot] = v
        lock.unlock()
    }

    /// A single beep or sweep: the game's sound effects.
    func tone(_ freq: Double, _ dur: Double, _ vol: Double, _ wave: Wave, end: Double? = nil, delay: Double = 0) {
        guard freq > 0 else { return }
        let at = now + delay
        add { v in v.freq = freq; v.dur = dur; v.vol = vol; v.wave = wave; v.endFreq = end ?? 0; v.start = at }
    }

    private func note(_ freq: Double, _ t: Double, _ dur: Double, _ vol: Double, _ wave: Wave, lowpass: Double = 0) {
        add { v in v.freq = freq; v.dur = dur; v.vol = vol * 0.6; v.wave = wave; v.attack = 0.008; v.start = t; v.lowpass = lowpass }
    }
    private func kick(_ t: Double, _ vol: Double) { add { v in v.kind = 1; v.dur = 0.18; v.vol = vol * 0.6; v.attack = 0.001; v.start = t } }
    private func noise(_ t: Double, _ dur: Double, _ vol: Double, high: Double = 0, low: Double = 0) {
        add { v in v.kind = 2; v.dur = dur; v.vol = vol * 0.6; v.attack = 0.001; v.start = t; v.highpass = high; v.lowpass = low }
    }

    // MARK: Music

    private struct Bar { var bass: Int; var tones: [Int]; var lead: [[Int]] }
    private static let song = [
        Bar(bass: 45, tones: [69, 72, 76], lead: [[0, 76, 2], [3, 79, 1], [4, 81, 3], [8, 79, 2], [11, 76, 1], [12, 72, 3]]),
        Bar(bass: 41, tones: [65, 69, 72], lead: [[0, 72, 2], [3, 74, 1], [4, 76, 3], [8, 81, 2], [10, 79, 2], [12, 76, 3]]),
        Bar(bass: 48, tones: [67, 72, 76], lead: [[0, 79, 2], [3, 76, 1], [4, 72, 3], [8, 74, 2], [11, 76, 1], [12, 79, 3]]),
        Bar(bass: 43, tones: [67, 71, 74], lead: [[0, 74, 2], [2, 76, 2], [4, 79, 2], [6, 74, 2], [8, 71, 3], [12, 74, 2], [14, 76, 2]])
    ]
    private static let xmasSong = [
        Bar(bass: 48, tones: [67, 72, 76], lead: [[0, 76, 2], [2, 76, 2], [4, 76, 4], [8, 76, 2], [10, 76, 2], [12, 76, 4]]),
        Bar(bass: 48, tones: [67, 72, 76], lead: [[0, 76, 2], [2, 79, 2], [4, 72, 3], [7, 74, 1], [8, 76, 8]]),
        Bar(bass: 41, tones: [65, 69, 72], lead: [[0, 77, 2], [2, 77, 2], [4, 77, 3], [7, 77, 1], [8, 77, 2], [10, 76, 2], [12, 76, 2], [14, 76, 1], [15, 76, 1]]),
        Bar(bass: 43, tones: [67, 71, 74], lead: [[0, 76, 2], [2, 74, 2], [4, 74, 2], [6, 76, 2], [8, 74, 4], [12, 79, 4]])
    ]
    /// Title screen tune: a music-box melody over plucked bass, in C.
    private static let splashSong = [
        Bar(bass: 48, tones: [64, 67, 72], lead: [[0, 72, 2], [2, 76, 2], [4, 79, 2], [6, 76, 2], [8, 72, 2], [10, 76, 2], [12, 79, 4]]),
        Bar(bass: 45, tones: [64, 69, 72], lead: [[0, 81, 2], [2, 79, 2], [4, 76, 2], [6, 72, 2], [8, 69, 2], [10, 72, 2], [12, 76, 4]]),
        Bar(bass: 41, tones: [65, 69, 72], lead: [[0, 77, 2], [2, 81, 2], [4, 84, 2], [6, 81, 2], [8, 77, 2], [10, 74, 2], [12, 72, 4]]),
        Bar(bass: 43, tones: [62, 67, 71], lead: [[0, 74, 2], [2, 79, 2], [4, 83, 2], [6, 79, 2], [8, 74, 1], [9, 76, 1], [10, 79, 2], [12, 84, 4]])
    ]
    private static let arp = [0, 1, 2, 1, 0, 2, 1, 2]
    private static let bassSteps: Set<Int> = [0, 3, 6, 8, 11, 14]
    private struct ThemeSound { var shift: Int; var lead: Wave; var bass: Wave; var tempo: Double; var vol: Double }
    /// Every theme plays the tune in its own key and voice.
    private static let themeSounds: [String: ThemeSound] = [
        "cyber": ThemeSound(shift: 0, lead: .square, bass: .square, tempo: 1, vol: 1),
        "christmas": ThemeSound(shift: 0, lead: .square, bass: .square, tempo: 1, vol: 1),
        "sunset": ThemeSound(shift: -2, lead: .triangle, bass: .triangle, tempo: 0.9, vol: 1.5),
        "matrix": ThemeSound(shift: -5, lead: .sawtooth, bass: .sawtooth, tempo: 1.05, vol: 0.7),
        "synthwave": ThemeSound(shift: 3, lead: .sawtooth, bass: .square, tempo: 0.94, vol: 0.75),
        "solar": ThemeSound(shift: 5, lead: .sine, bass: .triangle, tempo: 1, vol: 1.7),
        "inferno": ThemeSound(shift: -7, lead: .sawtooth, bass: .sawtooth, tempo: 1.1, vol: 0.7)
    ]

    private func mtof(_ m: Int) -> Double { 440 * pow(2, Double(m - 69) / 12) }

    func restartBar() { step = (step + 15) / 16 * 16 }

    /// Call every frame. `mood`: 0 menus (calm), 1 countdown (drums), 2 playing, 3 Fever, 4 title screen.
    func scheduleMusic(mood: Int, theme: String) {
        guard running, level == 0 else { return }
        let t = now
        if nextNote < t { nextNote = t + 0.04 }
        let ts = Synth.themeSounds[theme] ?? Synth.themeSounds["cyber"]!
        while nextNote < t + 0.14 {
            let sd = 15 / ([96, 120, 126, 148, 108][mood] * (mood < 4 ? ts.tempo : 1)) // seconds per 16th note
            playStep(step, nextNote, mood, sd, ts, xmas: theme == "christmas")
            step += 1
            nextNote += sd
        }
    }

    private func playStep(_ n: Int, _ t: Double, _ lvl: Int, _ sd: Double, _ ts: ThemeSound, xmas: Bool) {
        let st = n % 16
        if lvl == 4 {
            let sb = Synth.splashSong[(n / 16) % 4]
            for l in sb.lead where l[0] == st {
                note(mtof(l[1]), t, 0.5, 0.11, .sine)         // music box
                note(mtof(l[1] + 12), t, 0.22, 0.03, .sine)   // its sparkle, an octave up
            }
            if st == 0 { note(mtof(sb.bass), t, 0.3, 0.2, .triangle, lowpass: 420) }
            if st == 8 { note(mtof(sb.bass + 7), t, 0.3, 0.16, .triangle, lowpass: 420) }
            if st == 4 || st == 12 { for m in sb.tones { note(mtof(m), t, 0.14, 0.035, .triangle) } }
            if st % 2 == 0 { noise(t, 0.03, st % 4 == 2 ? 0.03 : 0.015, high: 9000) }
            return
        }
        let bar = (xmas ? Synth.xmasSong : Synth.song)[(n / 16) % 4]
        let mt: (Int) -> Double = { self.mtof($0 + ts.shift) }
        let leadOn = xmas || lvl == 3 || (n / 64) % 2 == 1 // the tune sits out every other loop so it stays fresh
        if lvl == 0 {
            if st == 0 { for m in bar.tones { note(mt(m - 12), t, sd * 15, 0.035, .sine) } }
            if st % 4 == 0 { note(mt(bar.tones[(st / 4) % 3]), t, sd * 3.5, 0.05, .triangle) }
            if st == 0 || st == 8 { note(mt(bar.bass), t, sd * 6, 0.14, .triangle, lowpass: 420) }
            if st == 4 || st == 12 { noise(t, 0.04, 0.03, high: 7000) }
            if xmas { for l in bar.lead where l[0] == st { note(mt(l[1]), t, sd * Double(l[2]) * 0.9, 0.04, .sine) } }
            return
        }
        if st % 4 == 0 { kick(t, lvl == 1 ? 0.35 : 0.5) }
        if st % 4 == 2 { noise(t, 0.05, 0.08, high: 7000) } else if lvl == 3 || xmas { noise(t, 0.03, 0.035, high: 8000) }
        if lvl == 1 {
            if st % 2 == 0 { note(mt(bar.bass), t, sd * 1.5, 0.14, ts.bass, lowpass: 420) }
            return
        }
        if st == 4 || st == 12 { noise(t, 0.13, 0.16, high: 900, low: 2600); note(190, t, 0.08, 0.08, .triangle) }
        if Synth.bassSteps.contains(st) { note(mt(bar.bass + (st == 6 || st == 14 ? 12 : 0)), t, sd * 2.2, 0.18, ts.bass, lowpass: 420) }
        if st % 2 == 0 { note(mt(bar.tones[Synth.arp[st / 2]] + (lvl == 3 && st % 4 == 2 ? 12 : 0)), t, sd * 1.6, 0.05, .triangle) }
        if leadOn { for l in bar.lead where l[0] == st { note(mt(l[1]), t, sd * Double(l[2]) * 0.9, 0.06 * ts.vol, ts.lead, lowpass: 2400) } }
    }
}
