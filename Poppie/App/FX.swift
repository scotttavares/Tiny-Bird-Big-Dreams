import SwiftUI

/// Everything that is only for show: sparks, rings, floating score text, screen shake.
final class FX {
    struct Particle {
        var kind = 0 // 0 dot, 1 streak, 2 sparkle, 3 confetti, 4 heart
        var x: Double, y: Double, vx: Double, vy: Double
        var life = 1.0, decay: Double, r: Double
        var color: Color
        var g: Double
        var rot = 0.0
    }
    struct Ring { var x: Double, y: Double, r: Double, life: Double, color: Color, sp: Double }
    struct Popup { var x: Double, y: Double, text: String, color: Color, life = 1.1, size: Double, rot: Double }
    struct Ghost { var x: Double, y: Double, r: Double, hex: String, life = 1.0 }
    struct Delayed { var t: Double, x: Double, y: Double, hex: String }
    struct Blob { var x: Double, y: Double, r: Double, a: Double, sp: Double, i: Int }
    struct Mote { var x: Double, y: Double, r: Double, v: Double, ph: Double }
    /// One falling column of the Matrix theme's code rain. `y` is the head's row.
    struct RainColumn { var y: Double, sp: Double, len: Int, seed: Int }
    static let rainCell = 18.0

    var particles: [Particle] = []
    var rings: [Ring] = []
    var popups: [Popup] = []
    var ghosts: [Ghost] = []
    var delayed: [Delayed] = []
    var blobs: [Blob] = (0..<4).map { Blob(x: .random(in: 0...1), y: .random(in: 0...1), r: .random(in: 0.32...0.54), a: .random(in: 0...6.28), sp: .random(in: 0.012...0.026), i: $0) }
    var motes: [Mote] = (0..<30).map { _ in Mote(x: .random(in: 0...1), y: .random(in: 0...1), r: .random(in: 1.2...3.8), v: .random(in: 0.012...0.042), ph: .random(in: 0...6.28)) }
    var rain: [RainColumn] = []
    private var rainWidth = 0.0
    var shakeT = 0.0, shakeDur = 1.0, shakeMag = 0.0
    var flashT = 0.0, flashColor = Color.white
    var punchT = 0.0
    var emberT = 0.0
    var reducedMotion = false
    var popStyle = "sparks"
    var palette: [String] = ["#38bdf8"]

    func clear() { particles = []; rings = []; popups = []; ghosts = []; delayed = [] }

    func shake(_ mag: Double, _ dur: Double) {
        guard !reducedMotion else { return }
        if mag >= shakeMag * (shakeDur > 0 ? shakeT / shakeDur : 0) { shakeMag = mag; shakeDur = dur; shakeT = dur }
    }

    func flash(_ hex: String) { if !reducedMotion { flashColor = Color(hex: hex); flashT = 0.18 } }

    func ring(_ x: Double, _ y: Double, _ hex: String) {
        if reducedMotion && hex == "#ffffff" { return }
        rings.append(Ring(x: x, y: y, r: 4, life: 0.6, color: Color(hex: hex), sp: 120))
    }

    /// Stage width from the last update, so score text stays on screen.
    private var stageWidth = 0.0

    func popup(_ at: Double, _ y: Double, _ text: String, _ hex: String, _ size: Double) {
        let half = Double(text.count) * size * 0.3 + 6
        let x = stageWidth > half * 2 ? clamp(at, half, stageWidth - half) : at
        popups.append(Popup(x: x, y: y, text: text, color: Color(hex: hex), size: size, rot: .random(in: -0.07...0.07)))
    }

    func burst(_ x: Double, _ y: Double, _ hex: String, _ count: Int, _ r: Double, echo: Bool = false) {
        let big = count >= 18
        let color = Color(hex: hex)
        for i in 0..<count {
            let a = .pi * 2 * Double(i) / Double(count) + .random(in: 0...0.4), sp = Double.random(in: 110...340)
            particles.append(Particle(x: x, y: y, vx: cos(a) * sp, vy: sin(a) * sp, decay: .random(in: 1.6...2.8), r: .random(in: 2.5...5), color: color, g: 320))
        }
        if !reducedMotion {
            let light = tint(hex, to: 1, 0.55)
            for _ in 0..<Int((Double(count) * 0.6).rounded()) { // fast light streaks
                let a = Double.random(in: 0...(.pi * 2)), sp = Double.random(in: 300...680)
                particles.append(Particle(kind: 1, x: x, y: y, vx: cos(a) * sp, vy: sin(a) * sp, decay: .random(in: 2.6...4.2), r: .random(in: 1.6...2.6), color: light, g: 60))
            }
            for _ in 0..<(big ? 6 : 3) { // slow glints
                let a = Double.random(in: 0...(.pi * 2)), sp = Double.random(in: 50...180)
                particles.append(Particle(kind: 2, x: x, y: y, vx: cos(a) * sp, vy: sin(a) * sp - 40, decay: .random(in: 1...1.6), r: .random(in: 5...10), color: .white, g: 90, rot: .random(in: 0...3)))
            }
            ghosts.append(Ghost(x: x, y: y, r: r, hex: hex))
            if popStyle == "confetti" {
                let pal = palette + ["#facc15", "#f8fafc"]
                for _ in 0..<(big ? 22 : 12) {
                    let a = Double.random(in: 0...(.pi * 2)), sp = Double.random(in: 120...380)
                    particles.append(Particle(kind: 3, x: x, y: y, vx: cos(a) * sp, vy: sin(a) * sp - 120, decay: .random(in: 0.8...1.3), r: .random(in: 4...8), color: Color(hex: pal.randomElement()!), g: 420, rot: .random(in: 0...6)))
                }
            } else if popStyle == "hearts" {
                for _ in 0..<(big ? 9 : 5) {
                    particles.append(Particle(kind: 4, x: x + .random(in: -15...15), y: y, vx: .random(in: -60...60), vy: -.random(in: 60...180), decay: .random(in: 0.9...1.4), r: .random(in: 6...12), color: Color(hex: Bool.random() ? "#fb7185" : "#f9a8d4"), g: -60))
                }
            } else if popStyle == "fireworks" && count >= 12 && !echo {
                for i in 0..<(big ? 4 : 2) {
                    delayed.append(Delayed(t: 0.1 + Double(i) * 0.09, x: x + .random(in: -65...65), y: y + .random(in: -65...65), hex: palette.randomElement()!))
                }
            }
            if big { rings.append(Ring(x: x, y: y, r: 4, life: 1.25, color: .white, sp: 320)); punchT = 0.16 }
        }
        rings.append(Ring(x: x, y: y, r: 10, life: 1, color: color, sp: 190))
        if particles.count > 520 { particles.removeFirst(particles.count - 520) }
    }

    private func updateRain(_ dt: Double, width: Double, height: Double, pace: Double) {
        let cols = Int((width / FX.rainCell).rounded(.up)), rows = Double(Int((height / FX.rainCell).rounded(.up)) + 1)
        if rain.count != cols || rainWidth != width {
            rainWidth = width
            rain = (0..<cols).map { _ in RainColumn(y: .random(in: -rows...rows), sp: .random(in: 5...16), len: .random(in: 8...23), seed: .random(in: 0..<997)) }
        }
        guard !reducedMotion else { return }
        for i in rain.indices {
            rain[i].y += rain[i].sp * dt * pace
            if rain[i].y - Double(rain[i].len) > rows { rain[i] = RainColumn(y: -.random(in: 0...8), sp: .random(in: 5...16), len: .random(in: 8...23), seed: rain[i].seed) }
        }
    }

    /// Moves the effects on by `dt` seconds. `fever` adds rising embers.
    func update(_ dt: Double, width: Double, height: Double, fever: Bool, slow: Bool = false, snow: Bool = false, rains: Bool = false) {
        stageWidth = width
        if rains { updateRain(dt, width: width, height: height, pace: fever ? 1.9 : slow ? 0.4 : 1) }
        if shakeT > 0 { shakeT = max(0, shakeT - dt) }
        if flashT > 0 { flashT = max(0, flashT - dt) }
        if punchT > 0 { punchT = max(0, punchT - dt) }
        var i = particles.count - 1
        while i >= 0 {
            particles[i].x += particles[i].vx * dt; particles[i].y += particles[i].vy * dt
            particles[i].vy += particles[i].g * dt; particles[i].vx *= 1 - 1.5 * dt
            particles[i].rot += 4 * dt
            particles[i].life -= particles[i].decay * dt
            if particles[i].life <= 0 { particles.remove(at: i) }
            i -= 1
        }
        i = rings.count - 1
        while i >= 0 {
            rings[i].r += rings[i].sp * dt * (0.4 + min(1, rings[i].life)); rings[i].life -= 2.6 * dt
            if rings[i].life <= 0 { rings.remove(at: i) }
            i -= 1
        }
        i = popups.count - 1
        while i >= 0 {
            popups[i].y -= 34 * dt; popups[i].life -= dt
            if popups[i].life <= 0 { popups.remove(at: i) }
            i -= 1
        }
        i = ghosts.count - 1
        while i >= 0 { ghosts[i].life -= 6.5 * dt; if ghosts[i].life <= 0 { ghosts.remove(at: i) }; i -= 1 }
        i = delayed.count - 1
        while i >= 0 {
            delayed[i].t -= dt
            if delayed[i].t <= 0 { let d = delayed.remove(at: i); burst(d.x, d.y, d.hex, 10, 26, echo: true) }
            i -= 1
        }
        for k in blobs.indices {
            blobs[k].a += dt * 0.12
            blobs[k].x = clamp(blobs[k].x + cos(blobs[k].a) * blobs[k].sp * dt, -0.1, 1.1)
            blobs[k].y = clamp(blobs[k].y + sin(blobs[k].a * 1.3) * blobs[k].sp * dt, -0.1, 1.1)
        }
        for k in motes.indices {
            motes[k].y += motes[k].v * dt * (snow ? 2.2 : -1) * (slow ? 0.45 : 1); motes[k].ph += dt // snow falls, everything else rises
            if motes[k].y > 1.03 { motes[k].y = -0.03; motes[k].x = .random(in: 0...1) }
            if motes[k].y < -0.03 { motes[k].y = 1.03; motes[k].x = .random(in: 0...1) }
        }
        if fever && !reducedMotion { // embers rise while Fever burns
            emberT -= dt
            while emberT <= 0 {
                emberT += 0.035
                particles.append(Particle(x: .random(in: 0...width), y: height + 6, vx: .random(in: -25...25), vy: -.random(in: 120...340), decay: .random(in: 0.55...1.05), r: .random(in: 1.5...4), color: Color(hex: Bool.random() ? "#facc15" : "#fb923c"), g: -30))
            }
        }
    }
}
