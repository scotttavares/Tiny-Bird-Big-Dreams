import SwiftUI

/// Draws the stage: backdrop, orbs, traps, prizes and effects. Works in stage units (see GameModel.stageScale).
struct Painter {
    let engine: GameEngine
    let fx: FX
    let W: Double
    let H: Double
    let t: Double          // seconds, for anything that animates on its own
    let themeID: String
    let skin: String
    let accent: Color

    private var theme: ThemeDef { GameData.theme(themeID) }
    private var xmas: Bool { themeID == "christmas" }
    private var still: Bool { fx.reducedMotion }

    func label(_ ctx: GraphicsContext, _ text: String, _ x: Double, _ y: Double, _ px: Double, _ color: Color, weight: Font.Weight = .bold) {
        ctx.draw(Text(text).font(rounded(px, weight)).foregroundStyle(color), at: CGPoint(x, y), anchor: .center)
    }

    // MARK: Orbs

    /// A glossy ball in the equipped skin.
    static func stampOrb(_ ctx: GraphicsContext, _ hex: String, _ x: Double, _ y: Double, _ r: Double, skin: String) {
        guard r > 0.5 else { return }
        let glow = Gradient(stops: [
            .init(color: tint(hex, to: 1, 0.1, alpha: 0.55), location: 0),
            .init(color: tint(hex, to: 1, 0, alpha: 0.16), location: 0.45),
            .init(color: tint(hex, to: 1, 0, alpha: 0), location: 1)
        ])
        ctx.fill(circle(x, y, r * 1.625), with: .radialGradient(glow, center: CGPoint(x, y), startRadius: r * 0.7, endRadius: r * 1.625))

        var c = ctx
        c.clip(to: circle(x, y, r))
        let body: Gradient
        if skin == "bubble" {
            body = Gradient(stops: [.init(color: tint(hex, to: 1, 0.7, alpha: 0.1), location: 0), .init(color: tint(hex, to: 1, 0.2, alpha: 0.22), location: 0.7), .init(color: tint(hex, to: 1, 0.3, alpha: 0.85), location: 1)])
        } else {
            body = Gradient(stops: [.init(color: tint(hex, to: 1, 0.55), location: 0), .init(color: Color(hex: hex), location: 0.5), .init(color: tint(hex, to: 0, 0.55), location: 1)])
        }
        c.fill(circle(x, y, r), with: .radialGradient(body, center: CGPoint(x - r * 0.32, y - r * 0.38), startRadius: r * 0.08, endRadius: r * 1.45))
        if skin == "candy" { // swirl of white stripes
            for i in 0..<6 {
                let a = Double(i) * .pi / 3
                var s = c
                s.translateBy(x: x, y: y); s.rotate(by: .radians(a))
                let p = Path { p in p.move(to: .zero); p.addQuadCurve(to: CGPoint(r * 1.05, r * 0.25), control: CGPoint(r * 0.6, -r * 0.35)) }
                s.stroke(p, with: .color(.white.opacity(0.7)), style: StrokeStyle(lineWidth: r * 0.2, lineCap: .round))
            }
        } else if skin == "planet" { // cloud bands
            let bands: [(Double, Double, Double)] = [(-0.5, 0.16, 0.3), (-0.12, 0.1, 0.22), (0.22, 0.2, 0.32), (0.62, 0.12, 0.25)]
            for (i, b) in bands.enumerated() {
                c.fill(ellipse(x, y + b.0 * r, r * 1.1, b.1 * r), with: .color(i % 2 == 1 ? tint(hex, to: 1, 0.6, alpha: b.2) : tint(hex, to: 0, 0.6, alpha: b.2)))
            }
        } else if skin == "gem" { // cut facets
            for i in 0..<8 {
                let a0 = Double(i) * .pi / 4, a1 = a0 + .pi / 4
                c.fill(line([(x, y), (x + cos(a0) * r * 1.1, y + sin(a0) * r * 1.1), (x + cos(a1) * r * 1.1, y + sin(a1) * r * 1.1)], closed: true), with: .color(i % 2 == 1 ? .white.opacity(0.2) : .black.opacity(0.18)))
            }
            let table = line((0..<8).map { i in let a = Double(i) * .pi / 4 + .pi / 8; return (x + cos(a) * r * 0.56, y + sin(a) * r * 0.56) }, closed: true)
            c.fill(table, with: .color(.white.opacity(0.14)))
            c.stroke(table, with: .color(.white.opacity(0.45)), lineWidth: max(0.6, r / 43))
        }
        // light bouncing up from below
        let bounce = Gradient(colors: [tint(hex, to: 1, 0.6, alpha: 0.55), tint(hex, to: 1, 0.6, alpha: 0)])
        c.fill(circle(x, y, r), with: .radialGradient(bounce, center: CGPoint(x + r * 0.15, y + r * 0.75), startRadius: 0, endRadius: r * 0.75))
        // the wet highlight
        var h = c
        h.translateBy(x: x - r * 0.26, y: y - r * 0.46); h.rotate(by: .radians(-0.42))
        h.fill(ellipse(0, 0, r * 0.46, r * 0.25), with: .linearGradient(Gradient(colors: [.white.opacity(0.92), .white.opacity(0)]), startPoint: CGPoint(0, -r * 0.26), endPoint: CGPoint(0, r * 0.26)))

        ctx.fill(circle(x + r * 0.42, y + r * 0.44, r * 0.07), with: .color(.white.opacity(0.55)))
        ctx.stroke(circle(x, y, r - 0.5), with: .color(.white.opacity(0.28)), lineWidth: max(0.7, r / 32))
        if skin == "planet" { // the near half of its ring
            var ring = ctx
            ring.translateBy(x: x, y: y); ring.rotate(by: .radians(-0.3)); ring.scaleBy(x: 1, y: 0.3 / 1.42)
            ring.stroke(arc(0, 0, r * 1.42, .pi * 0.02, .pi * 0.98), with: .color(tint(hex, to: 1, 0.65, alpha: 0.8)), lineWidth: max(1.5, r / 9))
        }
    }

    private func stamp(_ ctx: GraphicsContext, _ hex: String, _ x: Double, _ y: Double, _ r: Double) {
        Painter.stampOrb(ctx, hex, x, y, r, skin: skin)
    }

    func drawOrb(_ base: GraphicsContext, _ o: Orb) {
        let r = o.radius
        let frac = clamp(o.life / o.ttl, 0, 1)
        let feverOn = engine.feverT > 0
        let special = o.kind != .normal || feverOn
        var ctx = base
        if !still { // jelly: squash in on spawn, then breathe
            let born = max(0, 1 - o.age / 0.45)
            let w = 0.035 * sin(o.age * 7 + o.x * 0.05) + 0.16 * born * cos(o.age * 26)
            ctx.translateBy(x: o.x, y: o.y); ctx.scaleBy(x: 1 + w, y: 1 - w); ctx.translateBy(x: -o.x, y: -o.y)
        }
        if special && !still {
            var g = ctx
            g.blendMode = .plusLighter; g.opacity = 0.3 + 0.2 * sin(o.age * 9)
            stamp(g, o.color, o.x, o.y, r * 1.16)
        }
        stamp(ctx, o.color, o.x, o.y, r)

        if !feverOn || o.kind == .mini { // the countdown ring
            ctx.stroke(circle(o.x, o.y, r + 6), with: .color(.white.opacity(0.1)), lineWidth: 3)
            ctx.stroke(arc(o.x, o.y, r + 6, -.pi / 2, -.pi / 2 + .pi * 2 * frac), with: .color(frac < 0.3 ? Color(hex: "#f87171") : .white.opacity(0.8)), style: StrokeStyle(lineWidth: 3, lineCap: .round))
        }
        if xmas && o.kind != .boss { // bauble cap
            ctx.fill(Path(CGRect(x: o.x - r * 0.22, y: o.y - r - 4, width: r * 0.44, height: 5)), with: .color(Color(hex: "#facc15")))
            ctx.stroke(circle(o.x, o.y - r - 7, 3.5), with: .color(Color(hex: "#fde047")), lineWidth: 1.6)
        }
        switch o.kind {
        case .boss, .decoy:
            // The tell: a fake has a broken ring.
            ctx.stroke(circle(o.x, o.y, r), with: .color(Color(hex: "#fdf4ff")), style: StrokeStyle(lineWidth: 3, dash: o.kind == .decoy ? [7, 6] : []))
            if o.bossType == .guarded {
                for g in engine.guards(of: o) { stamp(ctx, "#991b1b", g.x, g.y, 11); label(ctx, "✕", g.x, g.y, 11, Color(hex: "#fee2e2")) }
            }
            if xmas { // ribbon
                let gold = Color(hex: "#facc15").opacity(0.85)
                ctx.fill(Path(CGRect(x: o.x - r * 0.1, y: o.y - r * 0.98, width: r * 0.2, height: r * 1.96)), with: .color(gold))
                ctx.fill(Path(CGRect(x: o.x - r * 0.98, y: o.y - r * 0.1, width: r * 1.96, height: r * 0.2)), with: .color(gold))
            }
            label(ctx, xmas ? "GIFT" : "BOSS", o.x, o.y - r * 0.34, r * 0.34, .white)
            for i in 0..<3 {
                ctx.fill(circle(o.x + Double(i - 1) * r * 0.3, o.y + r * 0.42, r * 0.09), with: .color(i < o.hp ? .white : .white.opacity(0.25)))
            }
        case .gold:
            let heart = engine.mode == .survival
            label(ctx, heart ? "♥" : "+2s", o.x, o.y, r * (heart ? 0.8 : 0.55), Color(hex: "#422006"))
        case .ice:
            label(ctx, "❄", o.x, o.y, r * 0.75, Color(hex: "#083344"))
        case .fuse:
            let lit = still ? 1 : 0.6 + 0.4 * sin(o.age * 30)
            let cord = Path { p in p.move(to: CGPoint(o.x + r * 0.3, o.y - r * 0.85)); p.addQuadCurve(to: CGPoint(o.x + r * 0.95, o.y - r * 1.05), control: CGPoint(o.x + r * 0.75, o.y - r * 1.35)) }
            ctx.stroke(cord, with: .color(Color(hex: "#fed7aa")), style: StrokeStyle(lineWidth: 3, lineCap: .round))
            var s = ctx
            s.addFilter(.shadow(color: Color(hex: "#facc15"), radius: 7))
            s.fill(circle(o.x + r * 0.95, o.y - r * 1.05, 3 + 3 * lit), with: .color(Color(hex: "#fde047")))
            label(ctx, String(format: "%.1f", max(0, o.life)), o.x, o.y, r * 0.62, Color(hex: "#431407"))
        case .flip:
            let danger = o.flipDanger
            if danger { // spikes all round
                for i in 0..<10 {
                    let a = Double(i) * .pi / 5 + o.age * 0.8
                    ctx.fill(line([(o.x + cos(a - 0.14) * r * 0.96, o.y + sin(a - 0.14) * r * 0.96), (o.x + cos(a) * r * 1.3, o.y + sin(a) * r * 1.3), (o.x + cos(a + 0.14) * r * 0.96, o.y + sin(a + 0.14) * r * 0.96)], closed: true), with: .color(Color(hex: "#fecaca")))
                }
            }
            label(ctx, danger ? "✕" : "✓", o.x, o.y, r * 0.9, Color(hex: danger ? "#450a0a" : "#052e16"))
        case .split:
            for i in 0..<3 {
                let a = -.pi / 2 + Double(i) * .pi * 2 / 3
                ctx.fill(circle(o.x + cos(a) * r * 0.36, o.y + sin(a) * r * 0.36, r * 0.17), with: .color(Color(hex: "#2e1065")))
            }
        case .power:
            label(ctx, "?", o.x, o.y, r * 1.05, Color(hex: "#431407"))
        case .normal, .mini:
            let er = r * 0.36 * engine.bullseyeScale // the bullseye: a lit pearl with a ring
            ctx.fill(circle(o.x, o.y, er + 2), with: .color(.white.opacity(0.25)))
            ctx.fill(circle(o.x, o.y, er), with: .color(.white.opacity(0.96)))
            ctx.stroke(circle(o.x, o.y, er + 3.5), with: .color(.white.opacity(0.45)), lineWidth: 1.5)
        }
    }

    func drawTrap(_ base: GraphicsContext, _ b: Trap) {
        let r = b.minR + (b.maxR - b.minR) * clamp(b.life / b.ttl, 0, 1) * min(1, b.age / 0.14 + 0.2)
        var ctx = base
        if !still { ctx.translateBy(x: b.x, y: b.y); ctx.rotate(by: .radians(sin(t * 30) * 0.08)); ctx.translateBy(x: -b.x, y: -b.y) }
        stamp(ctx, b.type.body, b.x, b.y, r)
        ctx.stroke(circle(b.x, b.y, r + 4), with: .color(Color(hex: b.type.ring)), style: StrokeStyle(lineWidth: 2.5, dash: [5, 4], dashPhase: still ? 0 : t * 30))
        label(ctx, b.type.icon, b.x, b.y, max(11, r * 0.9), Color(hex: b.type.ink))
    }

    func drawPickup(_ ctx: GraphicsContext, _ k: Pickup) {
        let grow = min(1, k.age / 0.2)
        let r = 30 * grow, y = k.y + (still ? 0 : sin(t * 8) * 4)
        let color = Color(hex: k.item.color)
        var glow = ctx
        glow.addFilter(.shadow(color: color, radius: 15))
        glow.fill(circle(k.x, y, r), with: .color(Color(hex: "#0b0f19")))
        ctx.stroke(circle(k.x, y, r), with: .color(color), lineWidth: 3)
        ctx.stroke(arc(k.x, y, r + 8, -.pi / 2, -.pi / 2 + .pi * 2 * clamp(k.life / k.ttl, 0, 1)), with: .color(k.life < 1 ? Color(hex: "#f87171") : .white), style: StrokeStyle(lineWidth: 4, lineCap: .round))
        ctx.draw(Text(k.item.icon).font(.system(size: 32 * grow)), at: CGPoint(k.x, y + 1), anchor: .center)
        label(ctx, "TAP TO GRAB", k.x, y + r + 24, 13, .white)
    }

    func drawShowcase(_ base: GraphicsContext, _ sc: Showcase) {
        let fly = min(1, sc.t / 0.35), ease = 1 - pow(1 - fly, 3)
        let x = sc.x + (W / 2 - sc.x) * ease, y = sc.y + (H * 0.42 - sc.y) * ease
        let fade = max(0, min(1, (sc.dur - sc.t) / 0.3))
        let size = (0.35 + 0.65 * ease) * (1 + (still ? 0 : 0.04 * sin(t * 12)))
        let color = Color(hex: sc.item.color)
        var ctx = base
        ctx.opacity = fade
        ctx.fill(Path(CGRect(x: 0, y: 0, width: W, height: H)), with: .color(Color(hex: "#05080f").opacity(0.78))) // dim the round so the prize reads clearly
        ctx.translateBy(x: x, y: y); ctx.scaleBy(x: size, y: size)
        var rays = ctx
        rays.opacity = fade * 0.3
        let spin = still ? 0 : t * 1.2
        for i in 0..<10 { // rays behind the prize
            let a = spin + Double(i) * .pi / 5
            rays.fill(line([(0, 0), (cos(a - 0.13) * 150, sin(a - 0.13) * 150), (cos(a + 0.13) * 150, sin(a + 0.13) * 150)], closed: true), with: .color(color))
        }
        var glow = ctx
        glow.addFilter(.shadow(color: color, radius: 20))
        glow.fill(circle(0, 0, 58), with: .color(Color(hex: "#0b0f19")))
        ctx.stroke(circle(0, 0, 58), with: .color(color), lineWidth: 4)
        ctx.draw(Text(sc.item.icon).font(.system(size: 56)), at: CGPoint(0, 2), anchor: .center)
        label(ctx, "CAPTURED", 0, -84, 14, Color(hex: "#cbd5e1"))
        label(ctx, sc.item.name, 0, 88, 28, color)
        label(ctx, sc.desc, 0, 118, 17, Color(hex: "#f8fafc"))
    }

    // MARK: Backdrop

    private func ridge(_ ctx: GraphicsContext, base: Double, amp: Double, seed: Double, step: Double, color: Color, drift: Double = 0) {
        var pts: [(Double, Double)] = [(0, H)]
        var x = 0.0
        while x <= W + step {
            pts.append((x, base + sin(x * 0.011 + seed + drift) * amp + sin(x * 0.027 + seed * 2.3) * amp * 0.45))
            x += step
        }
        pts.append((W, H))
        ctx.fill(line(pts, closed: true), with: .color(color))
    }

    private func drawRain(_ ctx: GraphicsContext) {
        let glyphs = Array("ｱｲｳｴｵｶｷｸｹｺ0123456789Z:.=*+<>")
        let cell = 16.0
        let green = glyphs.map { ctx.resolve(Text(String($0)).font(.system(size: 13, weight: .semibold, design: .monospaced)).foregroundStyle(Color(hex: "#22c55e"))) }
        let white = glyphs.map { ctx.resolve(Text(String($0)).font(.system(size: 13, weight: .bold, design: .monospaced)).foregroundStyle(Color(hex: "#dcfce7"))) }
        let cols = Int(W / cell) + 1, tt = still ? 3.0 : t
        for c in 0..<cols {
            let sp = 5 + sr(Double(c)) * 9, len = 8 + Int(sr(Double(c) + 50) * 10)
            let rows = Int(H / cell) + len + 4
            let head = Int(tt * sp + sr(Double(c) + 9) * 60) % rows
            for k in 0..<len {
                let row = head - k
                guard row >= 0, Double(row) * cell < H + cell else { continue }
                let pick = Int(sr(Double(c) * 31 + Double(row) * 7 + floor(tt * 3 + sr(Double(row + c)) * 3)) * Double(glyphs.count)) % glyphs.count
                var g = ctx
                g.opacity = k == 0 ? 0.95 : 0.6 * (1 - Double(k) / Double(len))
                g.draw(k == 0 ? white[pick] : green[pick], at: CGPoint(Double(c) * cell + cell / 2, Double(row) * cell), anchor: .center)
            }
        }
    }

    private func drawScene(_ ctx: GraphicsContext) {
        let tt = still ? 0 : t
        switch themeID {
        case "cyber": // rainy neon megacity
            ctx.fill(Path(CGRect(x: 0, y: H * 0.45, width: W, height: H * 0.55)), with: .linearGradient(Gradient(colors: [.clear, Color(hex: "#f97316").opacity(0.12)]), startPoint: CGPoint(0, H * 0.45), endPoint: CGPoint(0, H)))
            var x = -10.0, i = 0.0
            while x < W {
                let w = 26 + sr(i) * 34, h = H * (0.14 + sr(i + 20) * 0.3)
                ctx.fill(Path(CGRect(x: x, y: H - h, width: w, height: h)), with: .color(Color(hex: "#05080f").opacity(0.86)))
                var wy = H - h + 8
                while wy < H - 6 {
                    var wx = x + 5
                    while wx < x + w - 5 {
                        if sr(wx * 3.1 + wy * 1.7) > 0.72 { ctx.fill(Path(CGRect(x: wx, y: wy, width: 2, height: 2)), with: .color(Color(hex: sr(wx + wy) > 0.5 ? "#fdba74" : "#67e8f9").opacity(0.55))) }
                        wx += 7
                    }
                    wy += 9
                }
                if sr(i + 40) > 0.55 { // a neon sign
                    let hex = ["#f472b6", "#f97316", "#a78bfa", "#38bdf8"][Int(sr(i + 60) * 4) % 4]
                    let flick = 0.6 + 0.4 * sin(tt * (2 + sr(i) * 5) + i)
                    ctx.stroke(Path(roundedRect: CGRect(x: x + w * 0.3, y: H - h + 14, width: 8, height: 30), cornerRadius: 2), with: .color(Color(hex: hex).opacity(0.5 + 0.4 * flick)), lineWidth: 1.5)
                }
                x += w + 3; i += 1
            }
            for k in 0..<46 { // rain
                let kx = sr(Double(k)) * (W + 60) - 30, sp = 500 + sr(Double(k) + 7) * 380
                let ky = (tt * sp + sr(Double(k) + 3) * H * 2).truncatingRemainder(dividingBy: H + 60) - 30
                ctx.stroke(line([(kx, ky), (kx - 4, ky + 16)]), with: .color(Color(hex: "#93c5fd").opacity(0.22)), lineWidth: 1)
            }
        case "sunset":
            ctx.fill(circle(W * 0.5, H * 0.62, H * 0.2), with: .radialGradient(Gradient(colors: [Color(hex: "#fde68a").opacity(0.75), Color(hex: "#fb923c").opacity(0.35), .clear]), center: CGPoint(W * 0.5, H * 0.62), startRadius: 0, endRadius: H * 0.2))
            ridge(ctx, base: H * 0.7, amp: 22, seed: 1, step: 14, color: Color(hex: "#7c2d5a").opacity(0.55), drift: tt * 0.02)
            ridge(ctx, base: H * 0.8, amp: 26, seed: 4, step: 14, color: Color(hex: "#4a1942").opacity(0.75), drift: tt * 0.04)
            ridge(ctx, base: H * 0.9, amp: 18, seed: 8, step: 14, color: Color(hex: "#1f0a24").opacity(0.9))
        case "synthwave":
            let hy = H * 0.62
            var sun = ctx
            sun.clip(to: Path(CGRect(x: 0, y: 0, width: W, height: hy)))
            sun.fill(circle(W / 2, hy - 10, H * 0.17), with: .linearGradient(Gradient(colors: [Color(hex: "#fde047").opacity(0.8), Color(hex: "#f472b6").opacity(0.8)]), startPoint: CGPoint(0, hy - H * 0.2), endPoint: CGPoint(0, hy)))
            for k in 0..<5 { ctx.fill(Path(CGRect(x: W / 2 - H * 0.18, y: hy - 14 - Double(k) * 15, width: H * 0.36, height: 3 + Double(k) * 0.4)), with: .color(Color(hex: theme.bg[0]).opacity(0.9))) }
            let grid = Color(hex: "#e879f9").opacity(0.4)
            for k in -12...12 { ctx.stroke(line([(W / 2 + Double(k) * 9, hy), (W / 2 + Double(k) * 70, H)]), with: .color(grid), lineWidth: 1) }
            for k in 0..<9 {
                let f = (Double(k) + (tt * 0.6).truncatingRemainder(dividingBy: 1)) / 9
                ctx.stroke(line([(0, hy + (H - hy) * f * f), (W, hy + (H - hy) * f * f)]), with: .color(grid), lineWidth: 1)
            }
        case "solar":
            var rays = ctx
            rays.blendMode = .plusLighter
            for k in 0..<14 {
                let a = tt * 0.05 + Double(k) * .pi * 2 / 14
                rays.fill(line([(W / 2, -40), (W / 2 + cos(a - 0.07) * H * 1.4, -40 + sin(a - 0.07) * H * 1.4), (W / 2 + cos(a + 0.07) * H * 1.4, -40 + sin(a + 0.07) * H * 1.4)], closed: true), with: .color(Color(hex: "#facc15").opacity(0.05)))
            }
            ctx.fill(circle(W / 2, -40, H * 0.32), with: .radialGradient(Gradient(colors: [Color(hex: "#fef08a").opacity(0.6), .clear]), center: CGPoint(W / 2, -40), startRadius: 0, endRadius: H * 0.32))
        case "inferno":
            ctx.fill(Path(CGRect(x: 0, y: H * 0.5, width: W, height: H * 0.5)), with: .linearGradient(Gradient(colors: [.clear, Color(hex: "#ef4444").opacity(0.28)]), startPoint: CGPoint(0, H * 0.5), endPoint: CGPoint(0, H)))
            ridge(ctx, base: H * 0.86, amp: 16, seed: 2, step: 12, color: Color(hex: "#7f1d1d").opacity(0.8), drift: tt * 0.5)
            ridge(ctx, base: H * 0.91, amp: 12, seed: 6, step: 12, color: Color(hex: "#f97316").opacity(0.75), drift: -tt * 0.7)
            ridge(ctx, base: H * 0.95, amp: 9, seed: 9, step: 12, color: Color(red: 245 / 255, green: 158 / 255, blue: 11 / 255).opacity(0.88), drift: tt * 0.9)
        case "christmas":
            ctx.fill(Path(CGRect(x: 0, y: H - 36, width: W, height: 36)), with: .linearGradient(Gradient(colors: [.clear, Color(hex: "#f8fafc").opacity(0.22)]), startPoint: CGPoint(0, H - 36), endPoint: CGPoint(0, H)))
            let colors = ["#ef4444", "#22c55e", "#facc15", "#38bdf8"], n = max(8, Int(W / 46))
            ctx.stroke(line((0...n).map { (W / Double(n) * Double($0), 8 + sin(Double($0) * 1.1) * 4) }), with: .color(Color(hex: "#94a3b8").opacity(0.35)), lineWidth: 1.5)
            for i in 1..<n {
                var b = ctx
                b.opacity = still ? 0.85 : 0.55 + 0.45 * sin(tt * 5 + Double(i) * 1.7)
                b.fill(circle(W / Double(n) * Double(i), 11 + sin(Double(i) * 1.1) * 4, 6.5), with: .color(Color(hex: colors[i % 4]).opacity(0.3)))
                b.fill(circle(W / Double(n) * Double(i), 11 + sin(Double(i) * 1.1) * 4, 4), with: .color(Color(hex: colors[i % 4])))
            }
        default:
            break
        }
    }

    func drawBackdrop(_ ctx: GraphicsContext) {
        ctx.fill(Path(CGRect(x: 0, y: 0, width: W, height: H)), with: .linearGradient(Gradient(colors: theme.bg.map { Color(hex: $0) }), startPoint: .zero, endPoint: CGPoint(W, H)))
        if themeID == "matrix" { drawRain(ctx); return }
        var glowCtx = ctx
        glowCtx.blendMode = .plusLighter
        let feverOn = engine.feverT > 0 && engine.state == .playing
        for b in fx.blobs { // slow drifting color clouds give the stage depth
            let x = b.x * W, y = b.y * H, r = b.r * max(W, H)
            let hex = feverOn ? "#f59e0b" : theme.colors[b.i % theme.colors.count]
            glowCtx.fill(circle(x, y, r), with: .radialGradient(Gradient(colors: [Color(hex: hex, alpha: 0.13), Color(hex: hex, alpha: 0)]), center: CGPoint(x, y), startRadius: 0, endRadius: r))
        }
        drawScene(ctx)
        for m in fx.motes {
            let x = m.x * W + sin(m.ph) * 8, y = m.y * H
            if xmas { // snowflakes
                let r = m.r + 1.5, d = r * 0.7
                let flake = Path { p in
                    p.move(to: CGPoint(x - r, y)); p.addLine(to: CGPoint(x + r, y)); p.move(to: CGPoint(x, y - r)); p.addLine(to: CGPoint(x, y + r))
                    p.move(to: CGPoint(x - d, y - d)); p.addLine(to: CGPoint(x + d, y + d)); p.move(to: CGPoint(x + d, y - d)); p.addLine(to: CGPoint(x - d, y + d))
                }
                ctx.stroke(flake, with: .color(Color(hex: "#f8fafc").opacity(0.3)), lineWidth: 1.1)
            } else {
                let tw = 0.5 + 0.5 * sin(m.ph * 1.3)
                ctx.fill(circle(x, y, m.r * 0.8), with: .color(accent.opacity(0.08 + 0.2 * tw)))
                if m.r > 3 { ctx.fill(circle(x, y, 1), with: .color(.white.opacity(0.5 * tw))) } // a few stars twinkle
            }
        }
    }

    // MARK: The whole frame

    private func chip(_ ctx: GraphicsContext, _ text: String, _ x: Double, _ y: Double, _ color: Color) {
        let resolved = ctx.resolve(Text(text).font(rounded(13, .semibold)).foregroundStyle(color))
        let size = resolved.measure(in: CGSize(width: W - 2 * x - 16, height: 40))
        ctx.fill(Path(roundedRect: CGRect(x: x, y: y - 11, width: size.width + 16, height: 22), cornerRadius: 6), with: .color(Color(hex: "#05080f").opacity(0.62)))
        ctx.draw(resolved, in: CGRect(x: x + 8, y: y - size.height / 2, width: size.width, height: size.height))
    }

    private func drawChips(_ ctx: GraphicsContext) {
        if let lv = engine.level {
            let v = engine.storyValue, st = engine.storyStarsNow
            let stars = String(repeating: "★", count: st) + String(repeating: "☆", count: 3 - st)
            chip(ctx, "\(stars)  \(v)/\(lv.t[min(2, st)]) \(lv.goal.unit)", 12, 22, Color(hex: st > 0 ? "#facc15" : "#cbd5e1"))
        } else if let c = engine.challenge {
            let ahead = engine.score > c.target
            chip(ctx, ahead ? "▲ Challenge beaten by \(grouped(engine.score - c.target))" : "Challenge: beat \(grouped(c.target)) · \(grouped(c.target - engine.score + 1)) to go", 12, 22, Color(hex: ahead ? "#4ade80" : "#fdba74"))
        } else if let target = engine.paceTarget() {
            let diff = Int((Double(engine.score) - target).rounded())
            if engine.score > engine.startBest { chip(ctx, "▲ New best, +\(grouped(engine.score - engine.startBest))", 12, 22, Color(hex: "#facc15")) }
            else if diff >= 0 { chip(ctx, "▲ \(grouped(diff)) ahead of your best run", 12, 22, Color(hex: "#4ade80")) }
            else { chip(ctx, "▼ \(grouped(-diff)) behind your best run", 12, 22, Color(hex: "#f87171")) }
        }
        let held = engine.heldPerks
        if !held.isEmpty { chip(ctx, held.joined(separator: " · "), 12, H - 20, Color(hex: "#cbd5e1")) }
    }

    // MARK: Race and Duel

    /// A rival's face for the race lanes: a small ball with eyes, dimmed while stunned or slowed.
    private func drawRival(_ base: GraphicsContext, _ hex: String, _ x: Double, _ y: Double, _ r: Double, dim: Bool = false) {
        var ctx = base
        if dim { ctx.opacity = 0.45 }
        ctx.fill(circle(x, y, r), with: .color(Color(hex: hex)))
        ctx.stroke(circle(x, y, r), with: .color(.white.opacity(0.55)), lineWidth: max(1, r * 0.14))
        for side in [-1.0, 1.0] {
            ctx.fill(circle(x + side * r * 0.36, y - r * 0.12, r * 0.24), with: .color(.white))
            ctx.fill(circle(x + side * r * 0.36 + r * 0.08, y - r * 0.1, r * 0.11), with: .color(Color(hex: "#0b0f19")))
        }
        ctx.stroke(arc(x, y + r * 0.1, r * 0.42, 0.25 * .pi, 0.75 * .pi), with: .color(Color(hex: "#0b0f19").opacity(0.8)), style: StrokeStyle(lineWidth: max(1, r * 0.12), lineCap: .round))
    }

    /// One lane per racer, so every character stays readable.
    private func drawRankBar(_ ctx: GraphicsContext, _ v: VersusGame) {
        let me = v.sides[0], x0 = 78.0, x1 = W - 30, lane = 21.0
        var racers: [Racer] = [me]
        for b in v.bots { racers.append(b) }
        for (i, q) in racers.enumerated() {
            let mine = q === me, y = 15 + Double(i) * lane
            ctx.stroke(line([(x0, y), (x1, y)]), with: .color(.white.opacity(mine ? 0.3 : 0.16)), style: StrokeStyle(lineWidth: 3, lineCap: .round))
            for k in 0..<4 { // the finish flag
                ctx.fill(Path(CGRect(x: x1 + 6 + Double(k % 2) * 5, y: y - 5 + Double(k / 2) * 5, width: 5, height: 5)), with: .color((k == 0 || k == 3) ? .white.opacity(0.85) : .white.opacity(0.25)))
            }
            ctx.draw(Text(mine ? "YOU" : q.name).font(rounded(11, .bold)).foregroundStyle(mine ? Color.white : Color(hex: q.color)), at: CGPoint(10, y), anchor: .leading)
            let x = x0 + (x1 - x0) * clamp(q.points / Double(v.target), 0, 1)
            if mine {
                stamp(ctx, q.color, x, y, 9)
                ctx.stroke(circle(x, y, 9), with: .color(.white), lineWidth: 2)
                ctx.fill(circle(x, y, 3), with: .color(.white))
            } else if let b = q as? Rival {
                drawRival(ctx, b.color, x, y, 8.5, dim: b.stunT > 0 || b.slowT > 0)
                if b.shield > 0 { ctx.stroke(circle(x, y, 11.5), with: .color(Color(hex: "#4ade80")), lineWidth: 1.5) }
            }
        }
    }

    private func drawVersus(_ base: GraphicsContext, _ v: VersusGame) {
        let duel = v.kind == .duel
        for sd in v.sides {
            let r = sd.rect, cx = r.x + r.w / 2, cy = r.y + r.h / 2
            var ctx = base
            if sd.flip { ctx.translateBy(x: cx, y: cy); ctx.rotate(by: .radians(.pi)); ctx.translateBy(x: -cx, y: -cy) }
            ctx.clip(to: Path(CGRect(x: r.x, y: r.y, width: r.w, height: r.h)))
            if engine.state == .playing {
                if let b = sd.bomb { drawTrap(ctx, b) }
                for o in sd.orbs { drawOrb(ctx, o) }
            }
            if sd.inkT > 0 {
                var ink = ctx
                ink.opacity = min(1, sd.inkT / 0.7) * 0.94
                let dark = Color(hex: "#12061f")
                for k in sd.ink {
                    ink.fill(circle(k.x, k.y, k.r), with: .color(dark))
                    for i in 0..<4 { ink.fill(circle(k.x + cos(k.a + Double(i) * 1.7) * k.r * 0.95, k.y + sin(k.a + Double(i) * 1.7) * k.r * 0.95, k.r * 0.34), with: .color(dark)) }
                }
            }
            if sd.freezeT > 0 {
                ctx.fill(Path(CGRect(x: r.x, y: r.y, width: r.w, height: r.h)), with: .color(Color(red: 103 / 255, green: 232 / 255, blue: 249 / 255).opacity(0.24)))
                label(ctx, "FROZEN", cx, cy, 34, Color(hex: "#cffafe"))
            }
            if duel {
                ctx.fill(Path(CGRect(x: r.x, y: r.y, width: r.w, height: 4)), with: .color(Color(hex: "#94a3b8").opacity(0.25)))
                ctx.fill(Path(CGRect(x: r.x, y: r.y, width: r.w * clamp(Double(sd.score) / Double(v.target), 0, 1), height: 4)), with: .color(Color(hex: sd.color)))
                ctx.draw(Text("\(sd.name)   \(sd.score) / \(v.target)   x\(sd.mult)").font(rounded(14, .semibold)).foregroundStyle(Color(hex: sd.color)), at: CGPoint(r.x + 12, r.y + 18), anchor: .leading)
            }
            var held: [String] = []
            if sd.shield > 0 { held.append(sd.shield > 1 ? "Shield ×\(sd.shield)" : "Shield") }
            if sd.boostT > 0 { held.append("Double \(Int(sd.boostT.rounded(.up)))s") }
            if sd.shrinkT > 0 { held.append("Shrunk \(Int(sd.shrinkT.rounded(.up)))s") }
            if !held.isEmpty {
                let text = ctx.resolve(Text(held.joined(separator: " · ")).font(rounded(13, .semibold)).foregroundStyle(Color(hex: "#cbd5e1")))
                let size = text.measure(in: CGSize(width: max(40, r.w - 40), height: 40))
                ctx.fill(Path(roundedRect: CGRect(x: r.x + 12, y: r.y + r.h - 33, width: size.width + 16, height: 22), cornerRadius: 6), with: .color(Color(hex: "#05080f").opacity(0.62)))
                ctx.draw(text, in: CGRect(x: r.x + 20, y: r.y + r.h - 22 - size.height / 2, width: size.width, height: size.height))
            }
            for p in sd.popups {
                var k = ctx
                k.opacity = min(1, max(0, p.life) * 1.6)
                let dark = k.resolve(Text(p.text).font(rounded(p.size, .semibold)).foregroundStyle(Color(hex: "#05080f").opacity(0.75)))
                for d in [(-1.5, 0.0), (1.5, 0.0), (0.0, -1.5), (0.0, 1.5)] { k.draw(dark, at: CGPoint(p.x + d.0, p.y + d.1), anchor: .center) }
                k.draw(Text(p.text).font(rounded(p.size, .semibold)).foregroundStyle(Color(hex: p.color)), at: CGPoint(p.x, p.y), anchor: .center)
            }
        }
        if duel {
            let a = v.sides[0].rect, seam = Color(hex: "#f8fafc").opacity(0.35)
            if v.sides[1].flip { base.fill(Path(CGRect(x: 0, y: a.y - 1, width: W, height: 2)), with: .color(seam)) }
            else { base.fill(Path(CGRect(x: a.w - 1, y: 0, width: 2, height: H)), with: .color(seam)) }
        } else {
            drawRankBar(base, v)
            if engine.state == .countdown { // meet today's rivals
                let top = H / 2 + 150
                for (i, b) in v.bots.enumerated() {
                    let y = top + Double(i) * 46
                    if y > H - 20 { break }
                    drawRival(base, b.color, W / 2 - 120, y, 15)
                    base.draw(Text(b.name).font(rounded(15, .semibold)).foregroundStyle(Color(hex: b.color)), at: CGPoint(W / 2 - 94, y - 8), anchor: .leading)
                    base.draw(Text(b.tag).font(rounded(12, .semibold)).foregroundStyle(Color(hex: "#cbd5e1")), at: CGPoint(W / 2 - 94, y + 10), anchor: .leading)
                }
            }
        }
    }

    func draw(_ root: GraphicsContext) {
        var ctx = root
        if fx.shakeT > 0 {
            let k = fx.shakeMag * (fx.shakeT / fx.shakeDur)
            ctx.translateBy(x: .random(in: -k...k), y: .random(in: -k...k))
        }
        if fx.punchT > 0 {
            let z = 1 + 0.022 * sin(fx.punchT / 0.16 * .pi)
            ctx.translateBy(x: W / 2, y: H / 2); ctx.scaleBy(x: z, y: z); ctx.translateBy(x: -W / 2, y: -H / 2)
        }
        drawBackdrop(ctx)

        let live = engine.state == .playing || engine.state == .perk
        if let v = engine.versus {
            drawVersus(ctx, v)
        } else if live {
            if let b = engine.trap { drawTrap(ctx, b) }
            for o in engine.orbs { drawOrb(ctx, o) }
            if engine.inkT > 0 {
                var ink = ctx
                ink.opacity = min(1, engine.inkT / 0.7) * 0.94
                let dark = Color(hex: "#12061f")
                for k in engine.inkBlots {
                    ink.fill(circle(k.x, k.y, k.r), with: .color(dark))
                    for i in 0..<4 { ink.fill(circle(k.x + cos(k.a + Double(i) * 1.7) * k.r * 0.95, k.y + sin(k.a + Double(i) * 1.7) * k.r * 0.95, k.r * 0.34), with: .color(dark)) }
                }
            }
            if let p = engine.pickup { drawPickup(ctx, p) }
        }

        var add = ctx
        add.blendMode = .plusLighter
        for gh in fx.ghosts { // the popped orb swells and flashes out
            let k = 1 - gh.life
            var g = add
            g.opacity = gh.life * 0.75
            stamp(g, gh.hex, gh.x, gh.y, gh.r * (1 + k * 0.55))
            add.fill(circle(gh.x, gh.y, gh.r * (0.9 + k * 0.4)), with: .color(.white.opacity(gh.life * gh.life * 0.55)))
        }
        for r in fx.rings {
            add.stroke(circle(r.x, r.y, r.r), with: .color(r.color.opacity(clamp(r.life, 0, 1) * 0.7)), lineWidth: 3 * min(1, r.life) + 0.5)
        }
        for p in fx.particles {
            let a = max(0, p.life)
            switch p.kind {
            case 1:
                add.stroke(line([(p.x, p.y), (p.x - p.vx * 0.045, p.y - p.vy * 0.045)]), with: .color(p.color.opacity(a)), style: StrokeStyle(lineWidth: p.r, lineCap: .round))
            case 2: // four-point sparkle
                let q = p.r * a, c = cos(p.rot), s = sin(p.rot)
                let pts: [(Double, Double)] = (0..<8).map { j in
                    let an = Double(j) * .pi / 4, d = j % 2 == 1 ? q * 0.28 : q * 1.2
                    let px = cos(an) * d, py = sin(an) * d
                    return (p.x + px * c - py * s, p.y + px * s + py * c)
                }
                add.fill(line(pts, closed: true), with: .color(p.color.opacity(a)))
            case 3: // confetti
                var k = add
                k.translateBy(x: p.x, y: p.y); k.rotate(by: .radians(p.rot))
                k.fill(Path(CGRect(x: -p.r / 2, y: -p.r / 4, width: p.r, height: p.r / 2 * abs(cos(p.rot * 2)) + 1)), with: .color(p.color.opacity(a)))
            case 4: // heart
                let q = p.r * (0.5 + 0.5 * a)
                let heart = Path { h in
                    h.move(to: CGPoint(p.x, p.y + q * 0.9))
                    h.addCurve(to: CGPoint(p.x, p.y - q * 0.3), control1: CGPoint(p.x - q * 1.4, p.y - q * 0.2), control2: CGPoint(p.x - q * 0.6, p.y - q * 1.1))
                    h.addCurve(to: CGPoint(p.x, p.y + q * 0.9), control1: CGPoint(p.x + q * 0.6, p.y - q * 1.1), control2: CGPoint(p.x + q * 1.4, p.y - q * 0.2))
                }
                add.fill(heart, with: .color(p.color.opacity(a)))
            default:
                add.fill(circle(p.x, p.y, p.r * (0.4 + a * 0.6)), with: .color(p.color.opacity(a)))
            }
        }

        for p in fx.popups {
            let age = (1.1 - p.life) / 1.15
            let spring = still ? 1 : 1 + 0.55 * exp(-9 * age) * cos(20 * age) - exp(-30 * age) // pops in and settles
            var k = ctx
            k.opacity = min(1, p.life * 1.6)
            k.translateBy(x: p.x, y: p.y); k.rotate(by: .radians(still ? 0 : p.rot)); k.scaleBy(x: max(0.01, spring), y: max(0.01, spring))
            let dark = k.resolve(Text(p.text).font(rounded(p.size, .semibold)).foregroundStyle(Color(hex: "#05080f").opacity(0.75)))
            for d in [(-1.5, 0.0), (1.5, 0.0), (0.0, -1.5), (0.0, 1.5)] { k.draw(dark, at: CGPoint(d.0, d.1), anchor: .center) }
            k.draw(Text(p.text).font(rounded(p.size, .semibold)).foregroundStyle(p.color), at: .zero, anchor: .center)
        }

        // Nothing below moves with the shake.
        let full = Path(CGRect(x: 0, y: 0, width: W, height: H))
        if engine.state == .playing && (engine.feverT > 0 || engine.slowT > 0) {
            let c = engine.feverT > 0 ? Color(red: 250 / 255, green: 204 / 255, blue: 21 / 255) : Color(red: 103 / 255, green: 232 / 255, blue: 249 / 255)
            let a = 0.16 + (still ? 0 : 0.06 * sin(t * 12))
            root.fill(full, with: .radialGradient(Gradient(colors: [c.opacity(0), c.opacity(a)]), center: CGPoint(W / 2, H / 2), startRadius: min(W, H) * 0.35, endRadius: max(W, H) * 0.75))
        }
        if fx.flashT > 0 { root.fill(full, with: .color(fx.flashColor.opacity(fx.flashT / 0.18 * 0.22))) }
        if engine.state == .playing && engine.versus == nil { drawChips(root) }
        if let sc = engine.showcase, engine.state == .playing { drawShowcase(root, sc) }
        if engine.state == .countdown {
            let n = Int((engine.countdown / engine.cdStep).rounded(.up))
            let f = engine.countdown.truncatingRemainder(dividingBy: engine.cdStep) / engine.cdStep
            var k = root
            k.opacity = min(1, f * 2)
            k.stroke(arc(W / 2, H / 2, 86, -.pi / 2, -.pi / 2 + .pi * 2 * f), with: .color(accent), style: StrokeStyle(lineWidth: 5, lineCap: .round))
            label(k, String(max(1, n)), W / 2, H / 2, still ? 96 : 70 + 50 * f, Color(hex: "#f8fafc"))
            var s = root
            s.opacity = 0.85
            let lv = engine.level
            let line1 = engine.mode == .daily ? "Daily · \(engine.twist?.label ?? "")" : lv != nil ? "\(GameData.levelName(engine.storyIndex)) · \(lv!.title)" : "\(engine.cfg.label) · get ready"
            label(s, line1, W / 2, H / 2 + 112, 16, accent)
            if let lv = lv {
                label(root, GameData.goalText(lv, star: 0), W / 2, H / 2 + 138, 14, Color(hex: "#f8fafc"), weight: .semibold)
                label(root, lv.tip, W / 2, H / 2 + 160, 12.5, Color(hex: "#cbd5e1"), weight: .medium)
            }
        }
    }
}

/// Poppie, the mascot: a glossy ball with a face, a mood and an optional hat.
enum Mascot {
    static func draw(_ base: GraphicsContext, x: Double, y: Double, R: Double, t: Double, mood: Mood, outfit: String, hex: String, still: Bool = false) {
        let lively = mood == .happy || mood == .fever
        let bounce = still ? 0 : lively ? abs(sin(t * 9)) * R * 0.14 : mood == .wow ? R * 0.1 : sin(t * 2.2) * R * 0.03
        let sq = still ? 0 : mood == .ouch ? 0.12 * sin(t * 40) : 0.035 * sin(t * 2.2)
        let ink = Color(hex: "#0b0f19")
        var g = base
        g.translateBy(x: x, y: y)
        let feet = tint(hex, to: 0, 0.5)
        g.fill(ellipse(-R * 0.4, R * 0.95, R * 0.27, R * 0.13), with: .color(feet))
        g.fill(ellipse(R * 0.4, R * 0.95, R * 0.27, R * 0.13), with: .color(feet))
        g.translateBy(x: 0, y: -bounce); g.scaleBy(x: 1 + sq, y: 1 - sq)
        if outfit == "headphones" { g.stroke(arc(0, 0, R * 1.03, .pi * 1.12, .pi * 1.88), with: .color(Color(hex: "#1e293b")), lineWidth: R * 0.16) }
        Painter.stampOrb(g, hex, 0, 0, R, skin: "glass")
        let blush = Color(red: 1, green: 110 / 255, blue: 150 / 255).opacity(0.45)
        g.fill(circle(-R * 0.58, R * 0.2, R * 0.14), with: .color(blush))
        g.fill(circle(R * 0.58, R * 0.2, R * 0.14), with: .color(blush))
        let ex = R * 0.3, ey = -R * 0.08
        let pen = StrokeStyle(lineWidth: max(1.5, R * 0.09), lineCap: .round, lineJoin: .round)
        let blink = !still && t.truncatingRemainder(dividingBy: 3.4) < 0.12
        if outfit == "shades" {
            let dark = Color(hex: "#0f172a")
            g.fill(Path(roundedRect: CGRect(x: -ex - R * 0.27, y: ey - R * 0.17, width: R * 0.54, height: R * 0.36), cornerRadius: R * 0.1), with: .color(dark))
            g.fill(Path(roundedRect: CGRect(x: ex - R * 0.27, y: ey - R * 0.17, width: R * 0.54, height: R * 0.36), cornerRadius: R * 0.1), with: .color(dark))
            g.stroke(line([(-ex + R * 0.27, ey - R * 0.05), (ex - R * 0.27, ey - R * 0.05)]), with: .color(ink), style: pen)
            for sx in [-ex, ex] { g.stroke(line([(sx - R * 0.14, ey - R * 0.08), (sx - R * 0.02, ey + R * 0.08)]), with: .color(.white.opacity(0.5)), style: StrokeStyle(lineWidth: R * 0.05, lineCap: .round)) }
        } else if mood == .ouch {
            for sx in [-ex, ex] {
                g.stroke(line([(sx - R * 0.12, ey - R * 0.12), (sx + R * 0.12, ey + R * 0.12)]), with: .color(ink), style: pen)
                g.stroke(line([(sx + R * 0.12, ey - R * 0.12), (sx - R * 0.12, ey + R * 0.12)]), with: .color(ink), style: pen)
            }
        } else if lively || blink {
            for sx in [-ex, ex] {
                if blink && !lively { g.stroke(line([(sx - R * 0.12, ey), (sx + R * 0.12, ey)]), with: .color(ink), style: pen) }
                else { g.stroke(arc(sx, ey + R * 0.06, R * 0.14, .pi * 1.1, .pi * 1.9), with: .color(ink), style: pen) }
            }
        } else {
            let er = mood == .wow ? 0.2 : 0.14
            for sx in [-ex, ex] {
                g.fill(ellipse(sx, ey, R * er, R * er * 1.25), with: .color(ink))
                g.fill(circle(sx - R * er * 0.3, ey - R * er * 0.45, R * er * 0.38), with: .color(.white))
            }
            if mood == .sad {
                g.stroke(line([(-ex - R * 0.2, ey - R * 0.24), (-ex + R * 0.12, ey - R * 0.34)]), with: .color(ink), style: pen)
                g.stroke(line([(ex + R * 0.2, ey - R * 0.24), (ex - R * 0.12, ey - R * 0.34)]), with: .color(ink), style: pen)
            }
        }
        let my = R * 0.32
        if mood == .wow { g.fill(ellipse(0, my + R * 0.06, R * 0.12, R * 0.16), with: .color(ink)) }
        else if lively {
            var mouth = arc(0, my - R * 0.04, R * 0.26, 0, .pi)
            mouth.closeSubpath()
            g.fill(mouth, with: .color(ink))
            g.fill(circle(0, my + R * 0.14, R * 0.12), with: .color(Color(hex: "#fb7185")))
        } else if mood == .sad { g.stroke(arc(0, my + R * 0.2, R * 0.18, .pi * 1.15, .pi * 1.85), with: .color(ink), style: pen) }
        else if mood == .ouch { g.stroke(line([(-R * 0.2, my + R * 0.06), (-R * 0.07, my - R * 0.02), (R * 0.07, my + R * 0.08), (R * 0.2, my)]), with: .color(ink), style: pen) }
        else { g.stroke(arc(0, my - R * 0.06, R * 0.18, .pi * 0.15, .pi * 0.85), with: .color(ink), style: pen) }

        switch outfit {
        case "cap":
            var dome = arc(0, -R * 0.52, R * 0.72, .pi, .pi * 2)
            dome.closeSubpath()
            g.fill(dome, with: .color(Color(hex: "#ef4444")))
            g.fill(ellipse(R * 0.62, -R * 0.5, R * 0.52, R * 0.12), with: .color(Color(hex: "#b91c1c")))
            g.fill(circle(0, -R * 1.2, R * 0.08), with: .color(.white))
        case "crown":
            let pts: [(Double, Double)] = [(-0.6, -0.68), (-0.66, -1.3), (-0.3, -0.98), (0, -1.46), (0.3, -0.98), (0.66, -1.3), (0.6, -0.68)]
            g.fill(line(pts.map { ($0.0 * R, $0.1 * R) }, closed: true), with: .color(Color(hex: "#facc15")))
            g.fill(circle(0, -R * 0.86, R * 0.09), with: .color(Color(hex: "#ef4444")))
        case "wizard":
            let hat = Path { p in
                p.move(to: CGPoint(-R * 0.66, -R * 0.62))
                p.addQuadCurve(to: CGPoint(R * 0.34, -R * 1.9), control: CGPoint(-R * 0.1, -R * 1.2))
                p.addQuadCurve(to: CGPoint(R * 0.66, -R * 0.62), control: CGPoint(R * 0.3, -R * 1.1))
                p.closeSubpath()
            }
            g.fill(hat, with: .color(Color(hex: "#6d28d9")))
            g.fill(ellipse(0, -R * 0.62, R * 0.92, R * 0.16), with: .color(Color(hex: "#4c1d95")))
            let star: [(Double, Double)] = (0..<10).map { i in
                let a = Double(i) * .pi / 5 - .pi / 2, d = i % 2 == 1 ? R * 0.07 : R * 0.17
                return (R * 0.1 + cos(a) * d, -R * 1.12 + sin(a) * d)
            }
            g.fill(line(star, closed: true), with: .color(Color(hex: "#fde047")))
        case "headphones":
            for sx in [-1.0, 1.0] {
                g.fill(Path(roundedRect: CGRect(x: sx > 0 ? R * 0.86 : -R * 1.16, y: -R * 0.3, width: R * 0.3, height: R * 0.6), cornerRadius: R * 0.1), with: .color(Color(hex: "#1e293b")))
                g.fill(Path(roundedRect: CGRect(x: sx > 0 ? R * 1.1 : -R * 1.2, y: -R * 0.2, width: R * 0.1, height: R * 0.4), cornerRadius: R * 0.04), with: .color(Color(hex: "#f472b6")))
            }
        case "halo":
            var glow = g
            glow.addFilter(.shadow(color: Color(hex: "#facc15"), radius: R * 0.2))
            glow.stroke(ellipse(0, -R * 1.22, R * 0.52, R * 0.14), with: .color(Color(hex: "#fde047")), lineWidth: R * 0.11)
        default:
            break
        }
    }
}
