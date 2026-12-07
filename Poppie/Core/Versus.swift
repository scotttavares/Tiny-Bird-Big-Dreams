import Foundation

// Versus: the Rival Race and the two-player Duel.
// A small separate rule set. Each human gets a "side" with its own orbs; in a race the rivals are simulated scores.

struct StageRect: Equatable {
    var x = 0.0, y = 0.0, w = 0.0, h = 0.0
    func contains(_ px: Double, _ py: Double) -> Bool { px >= x && px < x + w && py >= y && py < y + h }
}

enum RivalStyle { case sprint, steady, bully, closer, lucky }

struct RivalDef {
    var name: String
    var color: String
    var style: RivalStyle
    var tag: String
}

enum VersusPower: String {
    case ink, shrink, freeze, bomb, shield, boost, slow, zap, steal

    /// What landing on a player reads as.
    var attackText: String {
        switch self {
        case .ink: return "inked you"
        case .shrink: return "shrank your orbs"
        case .freeze: return "froze you"
        default: return "sent you a bomb"
        }
    }
}

/// Words that float up inside one side. They live with the side so a flipped half reads the right way up.
struct SidePopup {
    var x: Double, y: Double
    var text: String
    var color: String
    var life = 1.3
    var size = 17.0
}

/// Anyone with a place in the standings.
protocol Racer: AnyObject {
    var name: String { get }
    var color: String { get }
    var points: Double { get }
    var finishT: Double? { get }
}

/// One human's half of the stage (or all of it, in a race).
final class VersusSide: Racer {
    let name: String
    let color: String
    var rect = StageRect()
    var flip = false
    var orbs: [Orb] = []
    var bomb: Trap?
    var popups: [SidePopup] = []
    var score = 0, streak = 0, best = 0, mult = 1, hits = 0, clicks = 0, bull = 0, sent = 0
    var shield = 0
    var boostT = 0.0, shrinkT = 0.0, freezeT = 0.0
    var ink: [InkBlot] = []
    var inkT = 0.0
    var finishT: Double?

    var points: Double { Double(score) }
    var accuracy: Int { clicks > 0 ? Int((Double(hits) / Double(clicks) * 100).rounded()) : 0 }

    init(name: String, color: String) { self.name = name; self.color = color }
}

/// A simulated racer: a score that climbs in its own style.
final class Rival: Racer {
    let name: String
    let color: String
    let style: RivalStyle
    let tag: String
    var score = 0.0
    var rate: Double
    var stunT = 0.0, slowT = 0.0
    var shield: Int
    var nextPower: Double
    var finishT: Double?
    var ph: Double, w: Double
    var luck = 1.0, luckT = 0.0

    var points: Double { score }

    init(_ def: RivalDef, rate: Double, nextPower: Double, ph: Double, w: Double) {
        name = def.name; color = def.color; style = def.style; tag = def.tag
        self.rate = rate; self.nextPower = nextPower; self.ph = ph; self.w = w
        shield = def.style == .steady ? 1 : 0
    }
}

final class VersusGame {
    /// Five rivals with their own way of racing; three line up for each race.
    static let rivals: [RivalDef] = [
        RivalDef(name: "Zippy", color: "#22d3ee", style: .sprint, tag: "Fast start, fades late"),
        RivalDef(name: "Momo", color: "#f472b6", style: .steady, tag: "Slow and steady, hard to stop"),
        RivalDef(name: "Grumble", color: "#f97316", style: .bully, tag: "Slow, but loves to sabotage"),
        RivalDef(name: "Blink", color: "#a78bfa", style: .closer, tag: "Sleepy start, strong finish"),
        RivalDef(name: "Lucky", color: "#4ade80", style: .lucky, tag: "Hot streaks and stumbles")
    ]
    static let places = ["1st", "2nd", "3rd", "4th"]
    /// The strip at the top of a side that orbs keep out of (a Duel draws its score there).
    static let header = 26.0
    /// The race lanes sit above the play field.
    static let lanes = 92.0

    static func target(_ kind: ModeID) -> Int { kind == .race ? 3000 : 1500 }

    let kind: ModeID
    let target: Int
    private(set) var t = 0.0
    private(set) var sides: [VersusSide] = []
    private(set) var bots: [Rival] = []
    /// True once someone has won; the engine ends the round on the next look.
    private(set) var finished = false

    private let cfg: ModeConfig
    private let colors: [String]
    private let random: () -> Double
    private let emit: (GameEvent) -> Void
    private var width: Double, height: Double
    private var nextID = 0
    /// The fold of an open iPhone Duo, already checked against the stage size (see Fold.usable).
    var fold: StageRect? { didSet { if fold != oldValue { layout(width: width, height: height) } } }

    init(kind: ModeID, playerName: String, accent: String, colors: [String], rating: Double, width: Double, height: Double, fold: StageRect? = nil,
         random: @escaping () -> Double = { Double.random(in: 0..<1) }, emit: @escaping (GameEvent) -> Void) {
        self.kind = kind
        target = VersusGame.target(kind)
        cfg = GameData.modes[kind]!
        self.colors = colors.isEmpty ? ["#38bdf8"] : colors
        self.random = random
        self.emit = emit
        self.width = width; self.height = height
        self.fold = fold
        if kind == .race {
            sides = [VersusSide(name: playerName, color: accent)]
            var pool = VersusGame.rivals
            while pool.count > 3 { pool.remove(at: min(pool.count - 1, Int(random() * Double(pool.count)))) }
            for (i, r) in pool.enumerated() {
                let first = (r.style == .bully ? 8.0 : 12.0) + random() * 5 + Double(i) * 2
                bots.append(Rival(r, rate: 26 + 40 * rating, nextPower: first, ph: random() * 6.28, w: 0.5 + random() * 0.6))
            }
        } else {
            sides = [VersusSide(name: "Player 1", color: accent), VersusSide(name: "Player 2", color: "#f472b6")]
        }
        layout(width: width, height: height)
    }

    // MARK: Small helpers

    private func pick<T>(_ list: [T]) -> T { list[min(list.count - 1, Int(random() * Double(list.count)))] }
    private func tone(_ f: Double, _ dur: Double, _ vol: Double, _ wave: Wave = .sine, _ end: Double? = nil, delay: Double = 0) {
        emit(.tone(freq: f, dur: dur, vol: vol, wave: wave, end: end, delay: delay))
    }
    private func fanfare(_ notes: [Double]) { for (i, f) in notes.enumerated() { tone(f, 0.22, 0.18, .triangle, nil, delay: Double(i) * 0.09) } }
    private func missSound(_ boom: Bool) { if boom { tone(150, 0.26, 0.28, .sawtooth, 50) } else { tone(220, 0.14, 0.18, .triangle, 110) } }

    private func say(_ sd: VersusSide, _ x: Double, _ y: Double, _ text: String, _ color: String, _ size: Double = 17) {
        let r = sd.rect
        sd.popups.append(SidePopup(x: clamp(x, r.x + 70, max(r.x + 70, r.x + r.w - 70)), y: max(r.y + 40, y), text: text, color: color, size: size))
    }

    /// Sparks fly in screen space, so a flipped side mirrors where they start.
    private func burst(_ sd: VersusSide, _ x: Double, _ y: Double, _ color: String, _ count: Int) {
        let p = sd.flip ? mirror(sd, x, y) : (x, y)
        emit(.burst(x: p.0, y: p.1, color: color, count: count, radius: 26))
    }

    /// The same point seen from the other end of the side.
    func mirror(_ sd: VersusSide, _ x: Double, _ y: Double) -> (Double, Double) {
        (2 * sd.rect.x + sd.rect.w - x, 2 * sd.rect.y + sd.rect.h - y)
    }

    // MARK: Layout

    func layout(width W: Double, height H: Double) {
        width = W; height = H
        let a = sides[0]
        if sides.count < 2 {
            a.rect = StageRect(x: 0, y: VersusGame.lanes, w: W, h: H - VersusGame.lanes)
        } else if let f = fold { // an open iPhone Duo: one side of the fold each
            let b = sides[1], halves = Fold.sides(f, in: StageRect(x: 0, y: 0, w: W, h: H))
            if f.runsAcross { b.rect = halves.0; b.flip = true; a.rect = halves.1 }
            else { a.rect = halves.0; b.rect = halves.1; b.flip = false }
        } else if H >= W * 0.9 { // facing each other across a phone
            let b = sides[1]
            b.rect = StageRect(x: 0, y: 0, w: W, h: H / 2); b.flip = true
            a.rect = StageRect(x: 0, y: H / 2, w: W, h: H / 2)
        } else {
            let b = sides[1]
            a.rect = StageRect(x: 0, y: 0, w: W / 2, h: H)
            b.rect = StageRect(x: W / 2, y: 0, w: W / 2, h: H); b.flip = false
        }
        for sd in sides {
            let r = sd.rect
            for o in sd.orbs {
                o.x = clamp(o.x, r.x + o.maxR, max(r.x + o.maxR, r.x + r.w - o.maxR))
                o.y = clamp(o.y, r.y + VersusGame.header + o.maxR, max(r.y + VersusGame.header + o.maxR, r.y + r.h - o.maxR))
            }
        }
    }

    // MARK: Orbs

    private func spot(_ sd: VersusSide, _ pad: Double) -> (x: Double, y: Double) {
        let r = sd.rect
        var best = (x: r.x + r.w / 2, y: r.y + r.h / 2), bestD = -1.0
        for _ in 0..<10 {
            let field = StageRect(x: r.x, y: r.y + VersusGame.header, w: r.w, h: r.h - VersusGame.header)
            let p = Fold.clear(x: r.x + pad + random() * max(10, r.w - pad * 2), y: r.y + VersusGame.header + pad + random() * max(10, r.h - VersusGame.header - pad * 2),
                               pad: pad, fold: sides.count < 2 ? fold : nil, in: field)
            let x = p.x, y = p.y
            var d = Double.infinity
            for o in sd.orbs { d = min(d, hypot(x - o.x, y - o.y) - o.maxR) }
            if let b = sd.bomb { d = min(d, hypot(x - b.x, y - b.y) - b.maxR) }
            if d > bestD { bestD = d; best = (x, y) }
            if d > 60 { break }
        }
        return best
    }

    private func makeOrb(_ sd: VersusSide) -> Orb {
        let power = sd.hits >= 2 && random() < 0.15 && !sd.orbs.contains { $0.kind == .power }
        let maxR = power ? 30 : max(26, cfg.radius - Double(sd.hits / 12))
        let pos = spot(sd, maxR + 12)
        var vx = 0.0, vy = 0.0
        if sd.hits >= 10 {
            let a = random() * .pi * 2, sp = cfg.speed + Double(min(40, sd.hits))
            vx = cos(a) * sp; vy = sin(a) * sp
        }
        let ttl = cfg.ttl / (1 + min(0.7, Double(sd.hits) * 0.03))
        nextID += 1
        return Orb(id: nextID, kind: power ? .power : .normal, x: pos.x, y: pos.y, vx: vx, vy: vy, maxR: maxR, minR: 12, ttl: ttl, color: power ? "#f97316" : pick(colors))
    }

    /// Tops a side back up: one orb (two while Double is on), and now and then a bomb.
    func sync(_ sd: VersusSide) {
        let want = sd.boostT > 0 ? 2 : 1
        while sd.orbs.count < want { sd.orbs.append(makeOrb(sd)) }
        if sd.bomb == nil && sd.hits >= 4 && random() < cfg.bomb {
            let pos = spot(sd, 40)
            sd.bomb = Trap(type: .bomb, x: pos.x, y: pos.y, maxR: 26, minR: 8, ttl: 1.7, life: 1.7)
        }
    }

    func start() { for sd in sides { sync(sd) } }

    // MARK: Standings

    func ranking() -> [Racer] {
        var all: [Racer] = [sides[0]]
        for b in bots { all.append(b) }
        return all.enumerated().sorted { l, r in
            let a = l.element, b = r.element
            if a.finishT != nil || b.finishT != nil {
                guard let fa = a.finishT else { return false }
                guard let fb = b.finishT else { return true }
                if fa != fb { return fa < fb }
            } else if a.points != b.points {
                return a.points > b.points
            }
            return l.offset < r.offset
        }.map { $0.element }
    }

    /// The player's place in a race, from 1.
    var place: Int { (ranking().firstIndex { $0 === sides[0] } ?? 0) + 1 }

    /// The music speeds up when someone is close to the line or doubled.
    var tense: Bool {
        let near = Double(target) * 0.8
        return sides.contains { $0.boostT > 0 || Double($0.score) >= near } || bots.contains { $0.finishT == nil && $0.score >= near }
    }

    /// Who won a Duel: the higher score, and Player 1 on an exact tie.
    var duelWinner: VersusSide { sides.count > 1 && sides[1].score > sides[0].score ? sides[1] : sides[0] }

    // MARK: Attacks and power-ups

    /// An attack landing on a human player. Returns false if their shield ate it.
    @discardableResult
    func attack(_ sd: VersusSide, _ power: VersusPower, from: String) -> Bool {
        let r = sd.rect, cx = r.x + r.w / 2, cy = r.y + r.h / 2
        if sd.shield > 0 {
            sd.shield -= 1
            say(sd, cx, cy, "BLOCKED \(from.uppercased())!", "#4ade80", 20)
            tone(520, 0.18, 0.2, .triangle, 780)
            return false
        }
        var type = power
        if type == .bomb && sd.bomb != nil { type = .ink }
        switch type {
        case .ink:
            sd.inkT = 4.5
            sd.ink = (0..<6).map { _ in InkBlot(x: r.x + random() * r.w, y: r.y + 30 + random() * (r.h - 30), r: 36 + random() * 34, a: random() * 6.28) }
        case .shrink:
            sd.shrinkT = 5
        case .freeze:
            sd.freezeT = 1.4
        default:
            let ox = sd.orbs.first?.x ?? cx, oy = sd.orbs.first?.y ?? cy
            let a = random() * .pi * 2
            sd.bomb = Trap(type: .bomb, x: clamp(ox + cos(a) * 62, r.x + 34, max(r.x + 34, r.x + r.w - 34)), y: clamp(oy + sin(a) * 62, r.y + 60, max(r.y + 60, r.y + r.h - 34)), maxR: 30, minR: 10, ttl: 2.8, life: 2.8)
        }
        say(sd, cx, cy, "\(from) \(type.attackText)!", "#fca5a5", 20)
        tone(240, 0.3, 0.24, .sawtooth, 110)
        emit(.flash(type == .freeze ? "#67e8f9" : "#7c3aed"))
        emit(.shake(5, 0.25))
        emit(.haptic(.bad))
        return true
    }

    /// The player popped a ? orb.
    func power(_ sd: VersusSide, _ forced: VersusPower? = nil) {
        let r = sd.rect, cx = r.x + r.w / 2, cy = r.y + r.h / 2
        let duel = kind == .duel
        let p = forced ?? pick(duel ? [VersusPower.ink, .shrink, .freeze, .bomb, .shield, .boost] : [.freeze, .slow, .zap, .steal, .shield, .boost])
        fanfare([659, 988])
        if p == .shield { sd.shield = min(2, sd.shield + 1); say(sd, cx, cy, "SHIELD UP", "#4ade80", 20); return }
        if p == .boost { sd.boostT = 5; say(sd, cx, cy, "DOUBLE POINTS!", "#facc15", 22); return }
        sd.sent += 1
        if duel {
            guard let other = sides.first(where: { $0 !== sd }) else { return }
            let landed = attack(other, p, from: sd.name)
            say(sd, cx, cy, landed ? "\(p.rawValue.uppercased()) SENT!" : "THEY BLOCKED IT", landed ? "#fdba74" : "#94a3b8", 20)
            return
        }
        let open = bots.filter { $0.finishT == nil }
        if p == .zap {
            for b in open { if b.shield > 0 { b.shield -= 1 } else { b.stunT = max(b.stunT, 1.6) } }
            say(sd, cx, cy, "ZAP! All rivals stunned", "#fdba74", 20)
            return
        }
        // The rival just ahead, or the one chasing you.
        let ahead = open.filter { $0.score > Double(sd.score) }.min { $0.score < $1.score }
        guard let tgt = ahead ?? open.max(by: { $0.score < $1.score }) else {
            sd.score += 100; say(sd, cx, cy, "+100", "#fdba74", 20); return
        }
        if tgt.shield > 0 { tgt.shield -= 1; say(sd, cx, cy, "\(tgt.name) blocked it", "#94a3b8", 20); return }
        if p == .freeze { tgt.stunT = 3; say(sd, cx, cy, "You froze \(tgt.name)!", "#67e8f9", 20) }
        else if p == .slow { tgt.slowT = 6; say(sd, cx, cy, "You inked \(tgt.name)!", "#c4b5fd", 20) }
        else {
            let amt = Int(min(150, tgt.score).rounded())
            tgt.score -= Double(amt); sd.score += amt
            say(sd, cx, cy, "Stole \(amt) from \(tgt.name)!", "#fdba74", 20)
        }
    }

    private func miss(_ sd: VersusSide, _ x: Double, _ y: Double, _ text: String) {
        if sd.streak > 0 { missSound(false); say(sd, x, y, text, "#f87171") }
        sd.streak = 0; sd.mult = 1
    }

    // MARK: Touch

    /// A touch on the stage, in stage coordinates. Each side only hears touches inside its own half.
    func tap(x px: Double, y py: Double) {
        guard let sd = sides.first(where: { $0.rect.contains(px, py) }), sd.freezeT <= 0, sd.finishT == nil else { return }
        let (x, y) = sd.flip ? mirror(sd, px, py) : (px, py)
        sd.clicks += 1
        var target: Orb?, best = Double.infinity
        for o in sd.orbs {
            let d = hypot(x - o.x, y - o.y)
            if d <= o.radius + 8 && d < best { best = d; target = o }
        }
        if let bm = sd.bomb {
            let d = hypot(x - bm.x, y - bm.y)
            if d <= bm.radius + 3 && d < best {
                burst(sd, bm.x, bm.y, "#ef4444", 18)
                sd.score = max(0, sd.score - 50)
                missSound(true); emit(.shake(8, 0.3)); emit(.haptic(.bad))
                say(sd, bm.x, bm.y - 14, "BOOM! −50", "#f87171")
                sd.streak = 0; sd.mult = 1; sd.bomb = nil
                return
            }
        }
        guard let o = target else { miss(sd, x, y - 10, "MISS"); return }
        let rad = o.radius
        sd.orbs.removeAll { $0 === o }
        sd.hits += 1; sd.streak += 1; sd.best = max(sd.best, sd.streak)
        sd.mult = min(5, 1 + sd.streak / 3)
        let bull = best <= max(5, rad * 0.36)
        if bull { sd.bull += 1 }
        let pts = Int(((o.kind == .power ? 20.0 : 10.0) * (bull ? 1.5 : 1) * Double(sd.mult) * (sd.boostT > 0 ? 2 : 1)).rounded())
        sd.score += pts
        let pitch = 460 + min(Double(sd.streak) * 25, 450) // the pop gets higher as this side's streak grows
        tone(pitch, 0.14, 0.26, .sine, pitch * 1.6)
        if bull { tone(pitch * 2, 0.12, 0.12, .sine, pitch * 3, delay: 0.04) }
        emit(.haptic(bull ? .bullseye : .pop))
        burst(sd, o.x, o.y, o.color, bull ? 18 : 12)
        say(sd, o.x, o.y - rad - 4, bull ? "BULLSEYE +\(pts)" : "+\(pts)", sd.boostT > 0 ? "#facc15" : sd.mult > 1 ? "#fbbf24" : "#f8fafc")
        if o.kind == .power { power(sd) }
        sync(sd)
    }

    // MARK: The clock

    func update(_ dt: Double) {
        guard !finished else { return }
        t += dt
        for sd in sides {
            for i in sd.popups.indices.reversed() {
                sd.popups[i].y -= 30 * dt
                sd.popups[i].life -= dt
                if sd.popups[i].life <= 0 { sd.popups.remove(at: i) }
            }
            if sd.inkT > 0 { sd.inkT -= dt }
            if sd.freezeT > 0 { sd.freezeT -= dt; continue } // frozen: your orbs wait, your rivals do not
            if sd.shrinkT > 0 { sd.shrinkT -= dt }
            if sd.boostT > 0 {
                sd.boostT -= dt
                if sd.boostT <= 0 && sd.orbs.count > 1 { sd.orbs = Array(sd.orbs.prefix(1)) }
            }
            let r = sd.rect
            for i in sd.orbs.indices.reversed() {
                let o = sd.orbs[i]
                o.age += dt
                o.scale = sd.shrinkT > 0 ? 0.62 : 1
                o.x += o.vx * dt; o.y += o.vy * dt
                let pad = o.maxR * 0.6 + 12
                if o.x < r.x + pad { o.x = r.x + pad; o.vx = abs(o.vx) } else if o.x > r.x + r.w - pad { o.x = r.x + r.w - pad; o.vx = -abs(o.vx) }
                if o.y < r.y + VersusGame.header + pad { o.y = r.y + VersusGame.header + pad; o.vy = abs(o.vy) } else if o.y > r.y + r.h - pad { o.y = r.y + r.h - pad; o.vy = -abs(o.vy) }
                if sides.count < 2, o.vx != 0 || o.vy != 0 { Fold.bounce(o, pad: pad, fold: fold) }
                o.life -= dt
                if o.life <= 0 {
                    sd.orbs.remove(at: i)
                    if o.kind != .power { miss(sd, o.x, o.y, "TOO SLOW") }
                }
            }
            if var b = sd.bomb {
                b.age += dt; b.life -= dt
                sd.bomb = b.life <= 0 ? nil : b
            }
            sync(sd)
            if sd.score >= target && sd.finishT == nil { sd.finishT = t }
        }

        let me = sides[0]
        for b in bots where b.finishT == nil {
            if b.slowT > 0 { b.slowT -= dt }
            if b.stunT > 0 { b.stunT -= dt; continue }
            let wave = 0.5 + 0.5 * sin(t * b.w + b.ph), prog = b.score / Double(target)
            var rate = b.rate * min(1, 0.35 + t / 16) // everyone warms up, the way your combo does
            switch b.style {
            case .sprint: rate *= (1.3 - 0.6 * prog) * (0.8 + 0.4 * wave)
            case .steady: rate *= 0.92 + 0.12 * wave
            case .bully: rate *= 0.85 * (0.7 + 0.6 * wave)
            case .closer: rate *= (0.7 + 0.65 * prog) * (0.8 + 0.4 * wave)
            case .lucky:
                b.luckT -= dt
                if b.luckT <= 0 {
                    b.luckT = 2.5 + random() * 2.5
                    b.luck = random() < 0.5 ? 0.35 + random() * 0.3 : 1.3 + random() * 0.4
                }
                rate *= b.luck
            }
            if b.slowT > 0 { rate *= 0.5 }
            let gap = b.score - Double(me.score)
            if gap > 450 { rate *= 0.45 } else if gap > 200 { rate *= 0.7 } else if gap < -450 { rate *= 1.15 } // a rival who gets away waits for you
            b.score += rate * dt
            b.nextPower -= dt
            if b.nextPower <= 0 {
                b.nextPower = (b.style == .bully ? 6 : 10) + random() * 6
                let roll = b.style == .bully ? 1 : b.style == .steady ? random() * 0.6 : random()
                if roll < 0.25 { b.shield = 1 }
                else if roll < 0.4 { b.score += 90 }
                else {
                    let order = ranking()
                    let at = order.firstIndex { $0 === b } ?? 0
                    let tgt: Racer? = at > 0 ? order[at - 1] : order.count > 1 ? order[1] : nil
                    if let tgt = tgt, tgt.finishT == nil {
                        if tgt === me { attack(me, pick([VersusPower.ink, .shrink, .freeze, .bomb]), from: b.name) }
                        else if let other = tgt as? Rival {
                            if other.shield > 0 { other.shield -= 1 } else { other.stunT = 1.5 }
                        }
                    }
                }
            }
            if b.score >= Double(target) {
                b.score = Double(target); b.finishT = t
                say(me, me.rect.x + me.rect.w / 2, me.rect.y + 70, "\(b.name) finished!", b.color, 18)
                tone(392, 0.25, 0.18, .triangle, 196)
            }
        }
        finished = kind == .race ? (me.finishT != nil || bots.allSatisfy { $0.finishT != nil }) : sides.contains { $0.finishT != nil }
    }
}
