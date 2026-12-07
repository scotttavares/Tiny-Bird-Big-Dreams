import SwiftUI

// The scenery behind the orbs. Every theme has its own place: nothing here is stored, each
// building, pine and wave comes from `sr(index)` so it sits in the same spot on every frame.

extension Painter {
    /// A silhouette of hills.
    private func ridge(_ ctx: GraphicsContext, _ base: Double, _ amp: Double, _ seed: Double, _ step: Double, _ color: Color) {
        var pts: [(Double, Double)] = [(0, H)]
        var x = 0.0
        while x <= W + step {
            let i = x / step
            let wave = 0.5 * sin(i * 0.9 + seed) + 0.5 * sin(i * 0.37 + seed * 2.1)
            pts.append((x, base - amp * wave - amp * 0.3 * sr(i + seed * 10)))
            x += step
        }
        pts.append((W, H))
        ctx.fill(line(pts, closed: true), with: .color(color))
    }

    private func fade(_ a: Color, _ b: Color) -> Gradient { Gradient(colors: [a, b]) }

    // MARK: Matrix

    private static let rainGlyphs = Array("ｱｲｳｴｵｶｷｸｹｺｻｼｽｾｿﾀﾁﾂﾃﾄﾅﾆﾇﾈﾉﾊﾋﾌﾍﾎﾏﾐﾑﾒﾓﾔﾕﾖﾗﾘﾙﾚﾛﾜﾝ0123456789Z:=*+<>|")

    /// Falling code. The columns live in FX so they stop with the game and speed up in Fever.
    func drawRain(_ ctx: GraphicsContext) {
        let glyphs = Painter.rainGlyphs, cell = FX.rainCell
        let rows = Int((H / cell).rounded(.up)) + 1
        let font = Font.system(size: 15, weight: .semibold, design: .monospaced)
        let trail = glyphs.map { ctx.resolve(Text(String($0)).font(font).foregroundStyle(rgba(34, 197, 94))) }
        let heads = glyphs.map { ctx.resolve(Text(String($0)).font(font).foregroundStyle(rgba(220, 255, 230, 0.85))) }
        let tick = still ? 0 : Int(t / 0.09)
        var glow = ctx
        glow.addFilter(.shadow(color: Color(hex: "#4ade80"), radius: 4))
        for (i, c) in fx.rain.enumerated() {
            let head = Int(c.y.rounded(.down)), x = Double(i) * cell + cell / 2
            for k in 0..<c.len {
                let row = head - k
                guard row >= 0, row <= rows else { continue }
                // Some cells keep changing.
                let pick = (row * 31 + c.seed + ((row + c.seed) % 5 == 0 ? tick : 0)) % glyphs.count
                if k == 0 {
                    glow.draw(heads[pick], at: CGPoint(x, Double(row) * cell), anchor: .center)
                } else {
                    var g = ctx
                    g.opacity = 0.5 * (1 - Double(k) / Double(c.len))
                    g.draw(trail[pick], at: CGPoint(x, Double(row) * cell), anchor: .center)
                }
            }
        }
    }

    // MARK: Cyber

    /// A rain-soaked neon megacity: smog glow, towers, signs and flying traffic.
    private func cyber(_ ctx: GraphicsContext, _ tt: Double) {
        ctx.fill(box(0, H * 0.3, W, H * 0.7), with: .linearGradient(Gradient(stops: [
            .init(color: rgba(20, 184, 166, 0), location: 0), .init(color: rgba(13, 148, 136, 0.14), location: 0.55),
            .init(color: rgba(251, 146, 60, 0.26), location: 0.85), .init(color: rgba(244, 63, 94, 0.2), location: 1)
        ]), startPoint: CGPoint(0, H * 0.3), endPoint: CGPoint(0, H)))
        for k in 0..<2 { // searchlights sweeping the smog
            let bx = W * (0.25 + 0.5 * Double(k)), a = -.pi / 2 + sin(tt * 0.25 + Double(k) * 2.4) * 0.5
            ctx.fill(line([(bx, H), (bx + cos(a - 0.07) * H * 1.2, H + sin(a - 0.07) * H * 1.2), (bx + cos(a + 0.07) * H * 1.2, H + sin(a + 0.07) * H * 1.2)], closed: true),
                     with: .color(rgba(165, 243, 252, 0.045)))
        }
        for n in 0..<3 { // distant megastructures with slanted sides
            let i = Double(n)
            let cx = W * (0.14 + 0.36 * i) + sr(i + 70) * 30, bw = 90 + sr(i + 71) * 70, h = H * (0.3 + sr(i + 72) * 0.16)
            ctx.fill(line([(cx - bw, H), (cx - bw * 0.3, H - h), (cx + bw * 0.3, H - h), (cx + bw, H)], closed: true), with: .color(rgba(15, 26, 38, 0.82)))
            var lit = Path()
            for r in 0..<14 {
                let y = H - h + 10 + Double(r) * (h / 15)
                let half = bw * (0.3 + 0.7 * (y - (H - h)) / h) - 6
                for c in 0..<9 where sr(i * 31 + Double(r) * 5 + Double(c)) > 0.6 {
                    lit.addRect(CGRect(x: cx - half + Double(c) / 8 * half * 2, y: y, width: 2, height: 1.5))
                }
            }
            ctx.fill(lit, with: .color(rgba(253, 186, 116, 0.32)))
            if n != 1 { // a stack burning off gas
                let f = 0.5 + 0.5 * sin(tt * 1.7 + i * 3), top = H - h - 8
                ctx.fill(box(cx - 44, top - 44, 88, 88), with: .radialGradient(fade(rgba(253, 186, 116, 0.6), rgba(249, 115, 22, 0)), center: CGPoint(cx, top), startRadius: 0, endRadius: 26 + 14 * f))
            }
        }
        let lanes: [(Double, Double)] = [(H * 0.5, 34), (H * 0.58, 22), (H * 0.66, 48)]
        for (k, lane) in lanes.enumerated() { // flying cars: white nose, red tail, long light trail
            let dir = k % 2 == 1 ? -1.0 : 1.0, run = wrap(tt * lane.1 + sr(Double(k)) * W, W + 160)
            let x = dir > 0 ? run - 80 : W + 80 - run, y = lane.0
            ctx.fill(box(min(x, x - dir * 70), y - 0.75, 70, 1.5), with: .linearGradient(fade(rgba(248, 113, 113, 0), rgba(248, 113, 113, 0.5)), startPoint: CGPoint(x - dir * 70, 0), endPoint: CGPoint(x, 0)))
            ctx.fill(box(min(x, x + dir * 5), y - 1.25, 5, 2.5), with: .color(rgba(224, 242, 254, 0.9)))
        }
        let signs = ["#f0abfc", "#22d3ee", "#fb923c", "#f43f5e"]
        let wall = rgba(5, 8, 14, 0.97)
        var towers = Path(), edges = Path(), teal = Path(), amber = Path()
        var neon: [(Double, Double, Double, Double, String, Double)] = [] // x, y, height, seed, color, brightness
        var x = -8.0, i = 200.0
        while x < W { // near towers
            let w = 26 + sr(i) * 40, h = 70 + sr(i + 50) * H * 0.2
            towers.addRect(CGRect(x: x, y: H - h, width: w - 3, height: h))
            edges.addRect(CGRect(x: x, y: H - h, width: w - 3, height: 1))
            var wy = H - h + 9, r = 0.0
            while wy < H - 6 {
                var wx = x + 4, c = 0.0
                while wx < x + w - 8 {
                    if sr(i * 13 + r * 7 + c * 3) > 0.8 {
                        if sr(i + r + c) > 0.45 { teal.addRect(CGRect(x: wx, y: wy, width: 2.5, height: 3)) } else { amber.addRect(CGRect(x: wx, y: wy, width: 2.5, height: 3)) }
                    }
                    wx += 6; c += 1
                }
                wy += 8; r += 1
            }
            if sr(i + 9) > 0.5 { // a mast with a warning light
                towers.addRect(CGRect(x: x + w * 0.45, y: H - h - 22, width: 1.5, height: 22))
                neon.append((x + w * 0.45 + 0.75, H - h - 23, 0, i, "", 0.3 + (sin(tt * 3 + i) > 0.6 ? 0.6 : 0)))
            }
            if sr(i + 17) > 0.45 && w > 34 { // a tall neon sign
                let flick = sin(tt * 23 + i) > 0.96 || sr((tt * 6).rounded(.down) + i) > 0.95 ? 0.35 : 1.0
                neon.append((x + 5, H - h + 12, min(h - 26, 46 + sr(i + 4) * 40), i, signs[min(3, Int(sr(i + 3) * 4))], flick))
            }
            x += w; i += 1
        }
        ctx.fill(towers, with: .color(wall))
        ctx.fill(edges, with: .color(rgba(45, 212, 191, 0.22)))
        ctx.fill(teal, with: .color(rgba(94, 234, 212, 0.38)))
        ctx.fill(amber, with: .color(rgba(253, 186, 116, 0.42)))
        for s in neon {
            if s.4.isEmpty { ctx.fill(circle(s.0, s.1, 2), with: .color(rgba(248, 113, 113, s.5))); continue }
            let color = Color(hex: s.4), sx = s.0, sy = s.1, sh = s.2
            var marks = Path()
            var q = 0.0, yy = sy + 5
            while yy < sy + sh - 6 { // made-up lettering down the sign
                let v = sr(s.3 * 7 + q)
                marks.addRect(CGRect(x: sx + 3, y: yy, width: 5, height: 1.6))
                if v > 0.4 { marks.addRect(CGRect(x: sx + (v > 0.7 ? 3 : 6.4), y: yy, width: 1.6, height: 6)) }
                if v < 0.5 { marks.addRect(CGRect(x: sx + 3, y: yy + 4.4, width: 5, height: 1.6)) }
                q += 1; yy += 9
            }
            var g = ctx
            g.opacity = s.5
            g.addFilter(.shadow(color: color, radius: 8))
            g.stroke(box(sx, sy, 11, sh), with: .color(color), lineWidth: 1.5)
            g.fill(marks, with: .color(color))
        }
        ctx.fill(box(0, H - 70, W, 70), with: .linearGradient(fade(rgba(148, 163, 184, 0), rgba(148, 163, 184, 0.2)), startPoint: CGPoint(0, H - 70), endPoint: CGPoint(0, H))) // street fog
        var rain = Path()
        for n in 0..<80 {
            let k = Double(n), sp = 520 + sr(k) * 380
            let ry = wrap(tt * sp + sr(k + 40) * H * 2, H + 40) - 20
            let rx = wrap(sr(k + 80) * (W + 80) - ry * 0.18, W + 80) - 40, len = 9 + sr(k + 5) * 12
            rain.move(to: CGPoint(rx, ry)); rain.addLine(to: CGPoint(rx - len * 0.18, ry + len))
        }
        ctx.stroke(rain, with: .color(rgba(186, 230, 253, 0.16)), lineWidth: 1)
    }

    // MARK: Sunset

    /// A striped sun sinking behind dunes, with birds drifting past.
    private func sunset(_ ctx: GraphicsContext, _ tt: Double) {
        let cx = W * 0.5, cy = H * 0.74, R = min(W, H) * 0.3
        ctx.fill(box(0, 0, W, H), with: .radialGradient(fade(rgba(251, 146, 60, 0.3), rgba(251, 146, 60, 0)), center: CGPoint(cx, cy), startRadius: R * 0.6, endRadius: R * 2.4))
        var sun = ctx
        sun.clip(to: circle(cx, cy, R))
        sun.drawLayer { layer in
            layer.fill(box(cx - R, cy - R, R * 2, R * 2), with: .linearGradient(Gradient(stops: [
                .init(color: rgba(253, 224, 71, 0.75), location: 0), .init(color: rgba(251, 113, 133, 0.7), location: 0.55), .init(color: rgba(192, 38, 211, 0.6), location: 1)
            ]), startPoint: CGPoint(0, cy - R), endPoint: CGPoint(0, cy + R)))
            layer.blendMode = .destinationOut // bands of sky showing through, sliding down as it sets
            for k in 0..<7 {
                let f = (Double(k) + wrap(tt * 0.12, 1)) / 7
                layer.fill(box(cx - R, cy - R * 0.1 + f * f * R * 1.1, R * 2, 1.5 + f * 7), with: .color(.black))
            }
        }
        for n in 0..<5 {
            let k = Double(n)
            let bx = wrap(tt * (9 + k * 3) + sr(k) * W, W + 60) - 30
            let by = H * (0.2 + 0.07 * k) + sin(tt * 1.3 + k) * 5, fl = 3 + sin(tt * 7 + k) * 2
            let bird = Path { p in
                p.move(to: CGPoint(bx - 7, by - fl))
                p.addQuadCurve(to: CGPoint(bx, by), control: CGPoint(bx - 3, by - fl - 2))
                p.addQuadCurve(to: CGPoint(bx + 7, by - fl), control: CGPoint(bx + 3, by - fl - 2))
            }
            ctx.stroke(bird, with: .color(rgba(30, 10, 24, 0.8)), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
        }
        ridge(ctx, H * 0.84, 46, 1, 14, rgba(74, 24, 60, 0.92))
        ridge(ctx, H * 0.93, 38, 4, 10, rgba(26, 10, 22))
    }

    // MARK: Synthwave

    /// A glowing sun over a neon grid that rolls toward you.
    private func synthwave(_ ctx: GraphicsContext, _ tt: Double) {
        let hz = H * 0.62, cx = W / 2, R = min(W, H) * 0.24
        var sky = ctx
        sky.clip(to: box(0, 0, W, hz))
        sky.fill(box(0, 0, W, hz), with: .radialGradient(fade(rgba(232, 121, 249, 0.35), rgba(232, 121, 249, 0)), center: CGPoint(cx, hz), startRadius: R * 0.5, endRadius: R * 2.6))
        sky.clip(to: circle(cx, hz - R * 0.35, R))
        sky.drawLayer { layer in
            layer.fill(box(cx - R, hz - R * 1.4, R * 2, R * 1.4), with: .linearGradient(fade(rgba(253, 224, 71, 0.8), rgba(236, 72, 153, 0.8)), startPoint: CGPoint(0, hz - R * 1.35), endPoint: CGPoint(0, hz)))
            layer.blendMode = .destinationOut
            for k in 0..<5 { layer.fill(box(cx - R, hz - R * 0.55 + Double(k) * R * 0.12, R * 2, 1.5 + Double(k) * 1.2), with: .color(.black)) }
        }
        var pts: [(Double, Double)] = [(0, hz)] // a jagged skyline, flat where the sun sits
        var x = 0.0, i = 0.0
        while x <= W + 24 {
            pts.append((x, hz - (abs(x - cx) < R * 1.2 ? 4 : 14 + sr(i) * 46)))
            x += 24; i += 1
        }
        pts.append((W, hz))
        let skyline = line(pts, closed: true)
        ctx.fill(skyline, with: .color(rgba(13, 5, 26, 0.9)))
        ctx.stroke(line(pts), with: .color(rgba(34, 211, 238, 0.5)), lineWidth: 1.4)
        var floor = ctx
        floor.clip(to: box(0, hz, W, H - hz))
        floor.fill(box(0, hz, W, H - hz), with: .linearGradient(fade(rgba(232, 121, 249, 0.28), rgba(13, 5, 26, 0.2)), startPoint: CGPoint(0, hz), endPoint: CGPoint(0, H)))
        var grid = Path()
        for k in -14...14 { grid.move(to: CGPoint(cx + Double(k) * 9, hz)); grid.addLine(to: CGPoint(cx + Double(k) * W * 0.22, H)) }
        for k in 0..<10 {
            let f = (Double(k) + wrap(tt * 0.5, 1)) / 10, y = hz + f * f * (H - hz)
            grid.move(to: CGPoint(0, y)); grid.addLine(to: CGPoint(W, y))
        }
        floor.stroke(grid, with: .color(rgba(232, 121, 249, 0.55)), lineWidth: 1.2)
    }

    // MARK: Solar

    /// A great sun overhead with planets circling below.
    private func solar(_ ctx: GraphicsContext, _ tt: Double) {
        let cx = W / 2, R = max(W, H) * 0.3, cy = -R * 0.35
        var rays = ctx
        rays.translateBy(x: cx, y: cy); rays.rotate(by: .radians(tt * 0.04))
        let ray = line([(0, 0), (-R * 0.16, R * 3), (R * 0.16, R * 3)], closed: true)
        for _ in 0..<16 { rays.rotate(by: .radians(.pi / 8)); rays.fill(ray, with: .color(rgba(250, 204, 21, 0.07))) }
        ctx.fill(box(0, 0, W, R * 2), with: .radialGradient(Gradient(stops: [
            .init(color: rgba(254, 240, 138, 0.9), location: 0), .init(color: rgba(245, 158, 11, 0.75), location: 0.55),
            .init(color: rgba(245, 158, 11, 0.25), location: 0.62), .init(color: rgba(245, 158, 11, 0), location: 1)
        ]), center: CGPoint(cx, cy), startRadius: R * 0.3, endRadius: R * 1.7))
        let oy = H * 0.62
        let planets: [(Double, Double, Double, String)] = [(0.3, 0.6, 5, "#fde68a"), (0.42, 0.38, 8, "#fb923c"), (0.56, 0.24, 6, "#fef3c7")]
        for (k, p) in planets.enumerated() {
            let a = W * p.0 * 1.5, b = a * 0.32
            ctx.stroke(ellipse(cx, oy, a, b), with: .color(rgba(250, 204, 21, 0.16)), lineWidth: 1)
            let an = tt * p.1 + Double(k) * 2.1
            var g = ctx
            g.opacity = 0.75
            Painter.stampOrb(g, p.3, cx + cos(an) * a, oy + sin(an) * b, p.2, skin: skin)
        }
    }

    // MARK: Inferno

    /// Dripping rock above, a lake of lava below.
    private func inferno(_ ctx: GraphicsContext, _ tt: Double) {
        var roof: [(Double, Double)] = [(0, 0)]
        var x = 0.0, i = 0
        while x <= W + 20 {
            roof.append((x, 6 + sr(Double(i)) * 10))
            roof.append((x + 10, 14 + sr(Double(i) + 30) * (i % 3 != 0 ? 26 : 62))) // every third tooth hangs low
            x += 20; i += 1
        }
        roof.append((W, 0))
        ctx.fill(line(roof, closed: true), with: .color(rgba(10, 3, 3, 0.95)))
        let top = H * 0.86
        ctx.fill(box(0, top - H * 0.3, W, H), with: .linearGradient(fade(rgba(239, 68, 68, 0), rgba(249, 115, 22, 0.38)), startPoint: CGPoint(0, top - H * 0.3), endPoint: CGPoint(0, H)))
        let bands: [(Color, Double, Double)] = [(rgba(153, 27, 27, 0.9), 0, 1), (rgba(234, 88, 12, 0.9), 12, -1.4), (rgba(245, 158, 11, 0.88), 28, 0.8)]
        for (k, band) in bands.enumerated() {
            var pts: [(Double, Double)] = [(0, H)]
            var wx = 0.0
            while wx <= W + 12 {
                let swell = sin(wx * 0.03 + tt * band.2 + Double(k)) * 7, roll = sin(wx * 0.011 - tt * band.2 * 0.6) * 5
                pts.append((wx, top + band.1 + swell + roll))
                wx += 12
            }
            pts.append((W, H))
            ctx.fill(line(pts, closed: true), with: .color(band.0))
        }
        for n in 0..<6 { // bubbles rising off the lava
            let k = Double(n), f = wrap(tt * (0.25 + sr(k) * 0.3) + sr(k + 9), 1)
            ctx.fill(circle(sr(k + 3) * W, top + 8 - f * 26, 2 + f * 5), with: .color(rgba(253, 224, 71, 0.6 * (1 - f))))
        }
    }

    // MARK: Christmas

    /// A moon, northern lights and snowy pines.
    private func christmas(_ ctx: GraphicsContext, _ tt: Double) {
        let mx = W * 0.8, my = H * 0.14
        ctx.fill(box(mx - 110, my - 110, 220, 220), with: .radialGradient(fade(rgba(248, 250, 252, 0.3), rgba(248, 250, 252, 0)), center: CGPoint(mx, my), startRadius: 10, endRadius: 110))
        ctx.fill(circle(mx, my, 20), with: .color(rgba(248, 250, 252, 0.85)))
        var lights = ctx
        lights.blendMode = .plusLighter
        for n in 0..<3 { // three curtains of aurora, each a row of soft columns
            let k = Double(n), top = n == 1 ? rgba(34, 211, 238, 0.055) : rgba(74, 222, 128, 0.06)
            var x = 0.0
            while x < W {
                let y = H * (0.2 + 0.07 * k) + sin(x * 0.012 + tt * 0.35 + k * 2) * 26
                let h = 70 + 40 * sin(x * 0.02 - tt * 0.5 + k)
                lights.fill(box(x, y, 6, h), with: .linearGradient(fade(top, rgba(74, 222, 128, 0)), startPoint: CGPoint(0, y), endPoint: CGPoint(0, y + h)))
                x += 6
            }
        }
        ridge(ctx, H * 0.9, 34, 2, 14, rgba(203, 213, 225, 0.5))
        var pines = Path(), caps = Path()
        for n in 0..<Int((W / 46).rounded(.up)) {
            let i = Double(n)
            let x = i * 46 + sr(i) * 30, base = H * 0.9 - 6 + sr(i + 5) * 26, h = 34 + sr(i + 20) * 40
            for k in 0..<3 {
                let ty = base - h + Double(k) * h * 0.28, w = (10 + Double(k) * 7) * (h / 60)
                pines.move(to: CGPoint(x, ty)); pines.addLine(to: CGPoint(x - w, ty + h * 0.42)); pines.addLine(to: CGPoint(x + w, ty + h * 0.42)); pines.closeSubpath()
            }
            caps.move(to: CGPoint(x, base - h)); caps.addLine(to: CGPoint(x - 4, base - h + 9)); caps.addLine(to: CGPoint(x + 4, base - h + 9)); caps.closeSubpath()
        }
        ctx.fill(pines, with: .color(rgba(6, 40, 26, 0.95)))
        ctx.fill(caps, with: .color(rgba(248, 250, 252, 0.75)))
        ridge(ctx, H * 0.99, 22, 6, 12, rgba(241, 245, 249, 0.85))
        // Snow on the ground and a string of lights across the top.
        ctx.fill(box(0, H - 36, W, 36), with: .linearGradient(fade(rgba(248, 250, 252, 0), rgba(248, 250, 252, 0.22)), startPoint: CGPoint(0, H - 36), endPoint: CGPoint(0, H)))
        let colors = ["#ef4444", "#22c55e", "#facc15", "#38bdf8"], n = max(8, Int(W / 46))
        ctx.stroke(line((0...n).map { (W / Double(n) * Double($0), 8 + sin(Double($0) * 1.1) * 4) }), with: .color(rgba(148, 163, 184, 0.35)), lineWidth: 1.5)
        for i in 1..<n {
            var b = ctx
            b.opacity = still ? 0.85 : 0.55 + 0.45 * sin(tt * 5 + Double(i) * 1.7)
            let x = W / Double(n) * Double(i), y = 11 + sin(Double(i) * 1.1) * 4, color = Color(hex: colors[i % 4])
            b.fill(circle(x, y, 9), with: .radialGradient(fade(color.opacity(0.5), color.opacity(0)), center: CGPoint(x, y), startRadius: 2, endRadius: 9))
            b.fill(circle(x, y, 4), with: .color(color))
        }
    }

    // MARK: The backdrop

    func drawBackdrop(_ ctx: GraphicsContext) {
        let far = hypot(W, H) / 2
        ctx.fill(box(0, 0, W, H), with: .radialGradient(Gradient(colors: theme.stage.map { Color(hex: $0) }), center: CGPoint(W / 2, H / 2), startRadius: 0, endRadius: far))
        if themeID == "matrix" { drawRain(ctx); return }
        var glowCtx = ctx
        glowCtx.blendMode = .plusLighter
        let feverOn = engine.feverT > 0 && engine.state == .playing
        for b in fx.blobs { // slow drifting color clouds give the stage depth
            let x = b.x * W, y = b.y * H, r = b.r * max(W, H)
            let hex = feverOn ? "#f59e0b" : theme.colors[b.i % theme.colors.count]
            glowCtx.fill(circle(x, y, r), with: .radialGradient(Gradient(colors: [Color(hex: hex, alpha: 0.13), Color(hex: hex, alpha: 0)]), center: CGPoint(x, y), startRadius: 0, endRadius: r))
        }
        let tt = still ? 0 : t
        switch themeID {
        case "cyber": cyber(ctx, tt)
        case "sunset": sunset(ctx, tt)
        case "synthwave": synthwave(ctx, tt)
        case "solar": solar(ctx, tt)
        case "inferno": inferno(ctx, tt)
        case "christmas": christmas(ctx, tt)
        default: break
        }
        var flakes = Path()
        for m in fx.motes {
            let x = m.x * W + sin(m.ph) * 8, y = m.y * H
            if xmas { // snowflakes
                let r = m.r + 1.5, d = r * 0.7
                flakes.move(to: CGPoint(x - r, y)); flakes.addLine(to: CGPoint(x + r, y)); flakes.move(to: CGPoint(x, y - r)); flakes.addLine(to: CGPoint(x, y + r))
                flakes.move(to: CGPoint(x - d, y - d)); flakes.addLine(to: CGPoint(x + d, y + d)); flakes.move(to: CGPoint(x + d, y - d)); flakes.addLine(to: CGPoint(x - d, y + d))
            } else {
                let tw = 0.5 + 0.5 * sin(m.ph * 1.3)
                ctx.fill(circle(x, y, m.r * 0.8), with: .color(accent.opacity(0.08 + 0.2 * tw)))
                if m.r > 3 { ctx.fill(circle(x, y, 1), with: .color(.white.opacity(0.5 * tw))) } // a few stars twinkle
            }
        }
        if xmas { ctx.stroke(flakes, with: .color(rgba(248, 250, 252, 0.3)), lineWidth: 1.1) }
    }

    /// A sheen along the top and darker corners, laid over the finished frame so the stage reads as glass.
    func drawGlass(_ ctx: GraphicsContext) {
        ctx.fill(box(0, 0, W, H * 0.16), with: .linearGradient(fade(.white.opacity(0.07), .white.opacity(0)), startPoint: .zero, endPoint: CGPoint(0, H * 0.16)))
        var v = ctx
        v.translateBy(x: W / 2, y: H / 2); v.scaleBy(x: W, y: H)
        v.fill(box(-0.5, -0.5, 1, 1), with: .radialGradient(Gradient(stops: [
            .init(color: .black.opacity(0), location: 0.55), .init(color: .black.opacity(0.38), location: 1)
        ]), center: .zero, startRadius: 0, endRadius: 0.7071))
    }
}
