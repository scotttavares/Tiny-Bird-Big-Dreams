import SwiftUI

/// The practice round a new player gets before the home screen: five small lessons, one idea at a time.
/// It keeps its own few orbs rather than running the real rules, so nothing here can cost a score or a streak.
@MainActor
final class Tutorial: ObservableObject {
    struct Ball {
        var x: Double, y: Double, r: Double
        var hex: String
        var life = 0.0
        /// Seconds until the ring runs out. Zero means the orb waits for ever.
        var ttl = 0.0
        var bomb = false
    }

    static let reward = 25
    static let steps: [(title: String, text: String)] = [
        ("Pop it", "Tap the orb."),
        ("Bullseye", "Hit the white center. A bullseye is worth half as much again."),
        ("Beat the ring", "The ring is the orb's timer. Pop it before the ring runs out."),
        ("Combo", "Pop three in a row without a miss to raise your multiplier."),
        ("Traps", "Red bombs cost points and time. Pop the orb and leave the bomb alone.")
    ]
    private static let spots: [(Double, Double)] = [(0.3, 0.56), (0.7, 0.7), (0.4, 0.82), (0.68, 0.52), (0.26, 0.74), (0.56, 0.62)]

    @Published private(set) var step = 0
    /// What Poppie says about the last tap.
    @Published private(set) var note = ""
    @Published private(set) var done = false
    private(set) var balls: [Ball] = []
    weak var model: GameModel?

    private var chain = 0, offCenter = 0, spot = 0
    /// A beat between lessons, so the praise can be read.
    private var rest = 0.0

    private var W: Double { model?.engine.width ?? 0 }
    private var H: Double { model?.engine.height ?? 0 }

    func begin() {
        step = 0; note = ""; done = false
        balls = []; chain = 0; offCenter = 0; spot = 0; rest = 0
    }

    func tick(_ dt: Double) {
        guard !done else { return }
        if rest > 0 {
            rest -= dt
            if rest <= 0 { next() }
            return
        }
        if balls.isEmpty {
            if W > 50 && H > 50 { spawn() } // the stage may not be laid out on the very first frame
            return
        }
        for i in balls.indices where balls[i].ttl > 0 { balls[i].life += dt }
        if let b = balls.first, b.ttl > 0, b.life >= b.ttl {
            balls = []
            model?.synth.tone(180, 0.2, 0.1, .triangle, end: 110)
            model?.haptics.play(.bad)
            if step == 3 && chain > 0 {
                chain = 0
                note = "It got away, so the combo starts over. Three in a row."
            } else {
                note = "Too slow. Here comes another."
            }
        }
    }

    private func next() {
        step += 1
        note = ""
        chain = 0
        if step >= Tutorial.steps.count {
            step = Tutorial.steps.count - 1
            done = true
            model?.synth.tone(660, 0.12, 0.12, .triangle)
            model?.synth.tone(990, 0.2, 0.12, .triangle, delay: 0.12)
            model?.haptics.play(.prize)
        }
    }

    private func spawn() {
        let colors = model?.theme.colors ?? ["#38bdf8"]
        spot += 1
        let hex = colors[spot % colors.count]
        let s = Tutorial.spots[spot % Tutorial.spots.count]
        switch step {
        case 0, 1: // big, still and in no hurry
            balls = [Ball(x: W / 2, y: H * 0.64, r: 50, hex: hex)]
        case 2:
            balls = [Ball(x: s.0 * W, y: s.1 * H, r: 44, hex: hex, ttl: 3.4)]
        case 3:
            balls = [Ball(x: s.0 * W, y: s.1 * H, r: 44, hex: hex, ttl: 4)]
        default:
            balls = [Ball(x: W * 0.3, y: H * 0.66, r: 44, hex: hex), Ball(x: W * 0.7, y: H * 0.66, r: 40, hex: "#ef4444", bomb: true)]
        }
    }

    /// A touch on the stage, in stage units.
    func tap(_ x: Double, _ y: Double) {
        guard !done, rest <= 0 else { return }
        guard let i = balls.firstIndex(where: { hypot($0.x - x, $0.y - y) <= $0.r + 8 }) else {
            if step == 3 && chain > 0 {
                chain = 0
                note = "A miss resets the combo. Three in a row."
                model?.haptics.play(.bad)
            }
            return
        }
        let b = balls[i]
        if b.bomb {
            model?.fx.burst(b.x, b.y, "#ef4444", 22, b.r)
            model?.fx.shake(7, 0.3)
            model?.synth.tone(120, 0.3, 0.16, .sawtooth, end: 50)
            model?.haptics.play(.bad)
            note = "Boom! In a real round that costs points and time. Now pop the other one."
            return
        }
        let bull = hypot(b.x - x, b.y - y) <= b.r * 0.36
        model?.fx.burst(b.x, b.y, b.hex, bull ? 18 : 12, b.r)
        model?.fx.popup(b.x, b.y - b.r - 6, bull ? "BULLSEYE" : "POP", bull ? "#ffffff" : b.hex, bull ? 19 : 17)
        model?.synth.tone(520 + Double(chain) * 90, 0.09, 0.13, .triangle, end: 780 + Double(chain) * 90)
        if bull { model?.synth.tone(1040, 0.12, 0.1, .sine, end: 1560, delay: 0.04) }
        model?.haptics.play(bull ? .bullseye : .pop)
        balls = []

        switch step {
        case 0:
            finish("Nice pop!")
        case 1:
            if bull {
                finish("Bullseye!")
            } else if offCenter >= 2 {
                finish("Close enough. Keep aiming for the middle.")
            } else {
                offCenter += 1
                note = "Popped, but off center. Aim for the white dot."
            }
        case 2:
            finish("In time!")
        case 3:
            chain += 1
            if chain >= 3 { finish("Combo ×2! It climbs every three pops, up to ×5.") } else { note = "\(chain) of 3" }
        default:
            finish("That is the idea. Bombs are for looking at.")
        }
    }

    private func finish(_ praise: String) {
        note = praise
        rest = 1.3
    }
}

/// The practice round, laid over the stage in place of the home screen.
struct TutorialView: View {
    @EnvironmentObject var model: GameModel
    @ObservedObject var tutor: Tutorial

    var body: some View {
        ZStack(alignment: .top) {
            TimelineView(.animation) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                let scale = model.stageScale
                let skin = model.profile.equipped(.skin)
                let aim = tutor.step == 1
                let balls = tutor.balls
                Canvas { ctx, _ in
                    var c = ctx
                    c.scaleBy(x: scale, y: scale)
                    for b in balls { TutorialView.draw(c, b, t: t, skin: skin, aim: aim) }
                }
            }
            .overlay(TouchCatcher { p in tutor.tap(Double(p.x) / model.stageScale, Double(p.y) / model.stageScale) })
            if tutor.done { finished } else { lesson }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.easeOut(duration: 0.2), value: tutor.step)
        .animation(.easeOut(duration: 0.2), value: tutor.done)
    }

    private static func draw(_ ctx: GraphicsContext, _ b: Tutorial.Ball, t: Double, skin: String, aim: Bool) {
        var r = b.r
        if b.ttl > 0 {
            let left = clamp(1 - b.life / b.ttl, 0, 1)
            ctx.stroke(circle(b.x, b.y, b.r + 10), with: .color(.white.opacity(0.16)), lineWidth: 4)
            ctx.stroke(arc(b.x, b.y, b.r + 10, -Double.pi / 2, -Double.pi / 2 + 2 * Double.pi * left),
                       with: .color(Color(hex: left < 0.3 ? "#f87171" : "#ffffff")), style: StrokeStyle(lineWidth: 4, lineCap: .round))
        } else {
            r *= 1 + 0.04 * sin(t * 4) // a slow breath, so a waiting orb still looks alive
        }
        Painter.stampOrb(ctx, b.hex, b.x, b.y, r, skin: skin)
        if b.bomb {
            ctx.draw(Text("✕").font(rounded(b.r * 0.95, .heavy)).foregroundStyle(.white), at: CGPoint(b.x, b.y), anchor: .center)
        } else if aim {
            let dot = b.r * 0.36
            ctx.fill(circle(b.x, b.y, dot), with: .color(.white.opacity(0.6 + 0.3 * sin(t * 5))))
            ctx.stroke(circle(b.x, b.y, dot), with: .color(.white), lineWidth: 2)
        } else {
            ctx.fill(circle(b.x, b.y, b.r * 0.13), with: .color(.white.opacity(0.85)))
        }
    }

    private var lesson: some View {
        let s = Tutorial.steps[min(tutor.step, Tutorial.steps.count - 1)]
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                MascotView(mood: .happy, outfit: model.profile.equipped(.outfit), hex: model.theme.accent)
                    .frame(width: 52, height: 52)
                VStack(alignment: .leading, spacing: 3) {
                    Text("PRACTICE · \(tutor.step + 1) OF \(Tutorial.steps.count)").font(rounded(11, .heavy)).foregroundStyle(Color(hex: "#94a3b8"))
                    Text(s.title).font(rounded(22, .heavy)).foregroundStyle(.white)
                    Text(s.text).font(rounded(15, .medium)).foregroundStyle(Color(hex: "#cbd5e1")).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                Button("Skip") { model.endTutorial() }.buttonStyle(PillButton())
            }
            if !tutor.note.isEmpty {
                Text(tutor.note).font(rounded(15, .heavy)).foregroundStyle(Color(hex: "#facc15")).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(12)
        .frame(maxWidth: 520, alignment: .leading)
        .card(18)
        .padding(10)
        .accessibilityElement(children: .contain)
    }

    private var finished: some View {
        VStack(spacing: 12) {
            MascotView(mood: .wow, outfit: model.profile.equipped(.outfit), hex: model.theme.accent)
                .frame(width: 96, height: 96)
            Text("You are ready!").font(rounded(28, .heavy)).foregroundStyle(.white)
            Text("Pop fast, aim for the middle, keep your combo and leave the traps alone. New orbs explain themselves as you meet them.")
                .font(rounded(15, .medium)).foregroundStyle(Color(hex: "#cbd5e1")).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if !model.profile.data.taught {
                Text("+\(Tutorial.reward) ⚡ to spend in the Vault").font(rounded(14, .heavy)).foregroundStyle(Color(hex: "#facc15"))
            }
            Button("Start playing") { model.endTutorial() }.buttonStyle(BigButton())
        }
        .padding(22)
        .frame(maxWidth: 360)
        .card(22)
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
