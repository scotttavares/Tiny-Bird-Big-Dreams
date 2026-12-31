import SwiftUI

/// Draws the Heirloom, Studio and Naturalist covers. Works in units of 1/300 of the cover's width,
/// so a cover keeps its proportions from a thumbnail to the outer screen and simply gains height.
struct LookCoverPainter {
    let context: GraphicsContext
    let width: CGFloat
    let height: CGFloat
    /// The part above any buttons shown over the cover.
    let clearHeight: CGFloat
    let theme: NotebookTheme
    let title: String

    private var board: CGRect { CGRect(x: 0, y: 0, width: width, height: height) }

    init(context: GraphicsContext, size: CGSize, bottomInset: CGFloat, theme: NotebookTheme, title: String) {
        let scale = min(size.width / 300, size.height / 380)
        var scaled = context
        scaled.scaleBy(x: scale, y: scale)
        self.context = scaled
        width = size.width / scale
        height = size.height / scale
        clearHeight = max(size.height - bottomInset, size.height / 2) / scale
        self.theme = theme
        self.title = title
    }

    func paint() {
        context.fill(Path(board), with: .color(theme.board))
        switch theme.look {
        case .heirloom: paintHeirloom()
        case .studio: paintStudio()
        case .naturalist: paintNaturalist()
        case .classic: break
        }
    }

    // MARK: Heirloom

    private static let gold = Gradient(colors: [Color(hex: 0xF3DDA0), Color(hex: 0xC89B4A), Color(hex: 0xF7E8B8), Color(hex: 0xB98B3C)])

    private func paintHeirloom() {
        texture(MaterialTexture.cloth, opacity: 0.55)
        // The rounded spine, then the groove where the board hinges.
        context.fill(Path(CGRect(x: 0, y: 0, width: 24, height: height)), with: .linearGradient(
            Gradient(stops: [.init(color: .black.opacity(0.35), location: 0), .init(color: .white.opacity(0.13), location: 0.45),
                             .init(color: .black.opacity(0.4), location: 1)]),
            startPoint: .zero, endPoint: CGPoint(x: 24, y: 0)))

        let foil = GraphicsContext.Shading.linearGradient(Self.gold, startPoint: .zero, endPoint: CGPoint(x: width, y: height * 0.8))
        // The frame ends above any buttons, rather than running behind them.
        let frame = CGRect(x: 40, y: 18, width: width - 58, height: min(height - 36, clearHeight - 26))
        context.stroke(Path(roundedRect: frame, cornerRadius: 5), with: foil, lineWidth: 1.4)

        let middle = frame.midX
        let titleBottom = drawTitle(centerX: middle, top: 48, maxWidth: frame.width - 36, maxSize: 40, shading: foil)
        let room = clearHeight - titleBottom - 60
        let side = min(176, frame.width * 0.72, max(room, 60))
        let center = CGPoint(x: middle, y: titleBottom + 20 + (clearHeight - 40 - titleBottom - 20) / 2)
        let art = box(center: center, side: side)
        let stamp = GraphicsContext.Shading.linearGradient(Self.gold, startPoint: .zero, endPoint: CGPoint(x: 100, y: 100))
        switch theme {
        case .peaks: stampPeaks(art, stamp)
        case .compass: stampCompass(art, stamp)
        case .swallow: stampSwallow(art, stamp)
        default: stampMonogram(art, stamp)
        }

        // Light across the cloth.
        context.fill(Path(board), with: .linearGradient(Gradient(stops: [
            .init(color: .white.opacity(0.14), location: 0), .init(color: .clear, location: 0.4), .init(color: .black.opacity(0.22), location: 1),
        ]), startPoint: .zero, endPoint: CGPoint(x: width, y: height)))
    }

    private func stampPeaks(_ art: GraphicsContext, _ gold: GraphicsContext.Shading) {
        // Cut out, not painted over, so the cloth shows through the dark of the moon.
        var moon = art
        moon.clip(to: Path(ellipseIn: CGRect(x: 52.5, y: 10.5, width: 18, height: 18)), options: .inverse)
        fillCircle(moon, 66, 22, 10, gold)
        stroke(art, "M4 72L34 26L50 50L62 36L96 72Z", gold, 1.6)
        fill(art, "M34 26L25 40l5-2 3 5 4-6 6 3z M62 36l-6 8 4-1 3 4 3-4 4 1z", gold)
        for i in 0..<9 {
            let i = CGFloat(i)
            line(art, CGPoint(x: 36 + i * 2.2, y: 46 + i * 2.6), CGPoint(x: 33 + i * 3.6, y: 72), gold, 0.55)
        }
        for (x, h) in [(12.0, 17.0), (20, 22), (78, 20), (87, 15)] {
            fill(art, "M\(x) \(74 - h)l\(h * 0.2) \(h * 0.4)h\(-h * 0.09)l\(h * 0.2) \(h * 0.42)h\(-h * 0.62)l\(h * 0.2) \(-h * 0.42)h\(-h * 0.09)z", gold)
        }
        for (y, from, to) in [(78.0, 8.0, 92.0), (82, 18, 80), (86, 30, 70), (90, 42, 58)] {
            line(art, CGPoint(x: from, y: y), CGPoint(x: to, y: y), gold, 1)
        }
    }

    private func stampCompass(_ art: GraphicsContext, _ gold: GraphicsContext.Shading) {
        for (radius, weight) in [(46.0, 1.4), (42, 0.6), (24, 0.6)] { strokeCircle(art, 50, 50, radius, gold, weight) }
        for step in 0..<48 {
            let angle = Double(step) * 7.5
            line(art, polar(42, angle), polar(step % 6 == 0 ? 37 : 39.5, angle), gold, 0.7)
        }
        func ray(_ angle: Double, _ reach: CGFloat, _ waist: CGFloat) {
            var left = Path(), right = Path()
            left.addLines([polar(reach, angle), polar(waist, angle - 45), CGPoint(x: 50, y: 50)])
            left.closeSubpath()
            right.addLines([polar(reach, angle), polar(waist, angle + 45), CGPoint(x: 50, y: 50)])
            right.closeSubpath()
            art.fill(left, with: gold)
            art.fill(right, with: .color(theme.board))
            art.stroke(right, with: gold, lineWidth: 0.7)
        }
        for angle in [45.0, 135, 225, 315] { ray(angle, 28, 7) }
        for angle in [0.0, 90, 180, 270] { ray(angle, 38, 8) }
    }

    private func stampSwallow(_ art: GraphicsContext, _ gold: GraphicsContext.Shading) {
        var art = art
        art.translateBy(x: 50, y: 50)
        art.rotate(by: .degrees(-14))
        art.translateBy(x: -50, y: -50)
        let cloth = GraphicsContext.Shading.color(theme.board)
        fill(art, CoverArtwork.swallow, gold)
        stroke(art, CoverArtwork.swallowThroat, cloth, 1.2)
        stroke(art, CoverArtwork.swallowFeathers, cloth, 0.9)
        fillCircle(art, 77, 34.5, 1.1, cloth)
    }

    private func stampMonogram(_ art: GraphicsContext, _ gold: GraphicsContext.Shading) {
        for step in 0..<36 {
            let angle = Double(step) * 10, isLong = step % 2 == 0
            line(art, polar(27, angle), polar(isLong ? 46 : 39, angle), gold, isLong ? 1.6 : 0.8)
        }
        strokeCircle(art, 50, 50, 24, gold, 1.6)
        strokeCircle(art, 50, 50, 21, gold, 0.6)
        var letter = art.resolve(Text(Self.monogram(for: title)).font(.system(size: 30, weight: .medium, design: .serif)))
        letter.shading = gold
        art.draw(letter, at: CGPoint(x: 50, y: 50), anchor: .center)
    }

    /// The first letter or number of the title, or a star when it has neither.
    static func monogram(for title: String) -> String {
        title.first { $0.isLetter || $0.isNumber }.map { String($0).uppercased() } ?? "✦"
    }

    // MARK: Studio

    /// Flat artwork on a field 100 wide, standing on the bottom edge.
    private func paintStudio() {
        let unit = width / 100
        var field = context
        field.scaleBy(x: unit, y: unit)
        let depth = height / unit
        // The title keeps its own space, and the picture is sized to what's left.
        let titleHeight = studioTitleText.height
        let titleBottom = (30 + titleHeight) / unit + 4
        switch theme {
        case .tide:
            // The sand holds the title, so it stays clear of the buttons.
            let sand = clearHeight / unit - max(40, (titleHeight + 40) / unit)
            let step = min(17, max(sand, 0) / 6)
            fillCircle(field, 68, max(sand - 5.4 * step, 3), min(11, step * 0.8), .color(Color(hex: 0xF0B45A)))
            for (i, hex) in [UInt32(0x2C6A82), 0x4A8D9C, 0x86B6B4, 0xD9DCC4, 0xF0E6CF].enumerated() {
                let y = sand - CGFloat(4 - i) * step
                var wave = "M0 \(y)"
                for _ in 0..<4 { wave += "q6.25 \(i % 2 == 0 ? -7 : 7) 12.5 0t12.5 0" }
                fill(field, wave + "V\(max(depth, y))H0Z", .color(Color(hex: hex)))
            }
            studioTitle(bottom: clearHeight - 26)
        case .sundown:
            let horizon = max(depth * 0.56, min(titleBottom + 16, depth - 8))
            let glow = min(1, max(horizon - titleBottom, 6) / 52)
            for (radius, hex) in [(52.0, UInt32(0xE88148)), (41, 0xF0A055), (30, 0xF6C36D), (19, 0xFCE5A8)] {
                fillCircle(field, 50, horizon, radius * glow, .color(Color(hex: hex)))
            }
            field.fill(Path(CGRect(x: 0, y: horizon, width: 100, height: depth - horizon)), with: .color(Color(hex: 0x6D2740)))
            for (i, drop) in [8.0, 17, 28, 42].enumerated() {
                let inset = 22 + CGFloat(i) * 5
                line(field, CGPoint(x: inset, y: horizon + drop), CGPoint(x: 100 - inset, y: horizon + drop),
                     .color(Color(hex: 0xF0A055)), 2 + CGFloat(i) * 0.8)
            }
            studioTitle(top: 30)
        case .openRoad:
            var land = field
            let squash = min(1, max(depth - titleBottom, 20) / 132)
            fillCircle(field, 78, depth - 122 * squash, 8 * squash, .color(Color(hex: 0xFBF0D5)))
            land.translateBy(x: 0, y: depth - 186 * squash)
            land.scaleBy(x: 1, y: squash)
            fill(land, "M0 96Q30 66 58 88T100 78V186H0Z", .color(Color(hex: 0xC9803B)))
            fill(land, "M0 118Q34 92 100 112V186H0Z", .color(Color(hex: 0x7C5A34)))
            fill(land, "M0 140Q50 118 100 136V186H0Z", .color(Color(hex: 0x33432F)))
            fill(land, "M66 89C58 98 84 104 70 116C54 128 30 126 44 146C52 158 40 172 22 186H72C78 166 72 152 62 142C54 132 84 128 86 112C87 100 68 98 69 89Z",
                 .color(Color(hex: 0x23231F)))
            land.stroke(SVGPath.path("M68 92C64 100 80 104 78 113C74 126 48 126 53 143C60 158 54 172 47 186"), with: .color(Color(hex: 0xFBF0D5)),
                        style: StrokeStyle(lineWidth: 1.3, dash: [4, 4]))
            studioTitle(top: 30)
        default:
            paintBlocks(field, rows: max(Int((clearHeight / unit - (titleHeight + 30) / unit) / 25), 1))
            studioTitle(bottom: clearHeight - 26)
        }
        texture(MaterialTexture.grain, opacity: 0.2)
        // The fold of the cover.
        context.fill(Path(CGRect(x: 14, y: 0, width: 1.2, height: height)), with: .color(.black.opacity(0.18)))
    }

    private func paintBlocks(_ field: GraphicsContext, rows: Int) {
        let navy = Color(hex: 0x26334D), red = Color(hex: 0xD4573A), gold = Color(hex: 0xE7B04B), green = Color(hex: 0x4F7A6B)
        let pattern: [[(color: Color, shape: Int)?]] = [
            [(navy, 0), (red, 1), (gold, 2), (green, 3)],
            [(gold, 4), nil, (navy, 0), (red, 1)],
            [(green, 2), (red, 3), nil, (navy, 4)],
            [(red, 3), (navy, 0), (gold, 1), (green, 2)],
        ]
        for row in 0..<rows {
            for (column, cell) in pattern[row % 4].enumerated() {
                guard let cell else { continue }
                let x = CGFloat(column) * 25, y = CGFloat(row) * 25
                var path = Path()
                switch cell.shape {
                case 0:
                    path.move(to: CGPoint(x: x + 25, y: y))
                    path.addArc(center: CGPoint(x: x + 25, y: y), radius: 25, startAngle: .degrees(90), endAngle: .degrees(180), clockwise: false)
                    path.closeSubpath()
                case 1:
                    path.addEllipse(in: CGRect(x: x, y: y, width: 25, height: 25))
                case 2:
                    path.addLines([CGPoint(x: x, y: y + 25), CGPoint(x: x + 25, y: y), CGPoint(x: x + 25, y: y + 25)])
                    path.closeSubpath()
                case 3:
                    for base in [y + 12.5, y + 25] {
                        path.move(to: CGPoint(x: x, y: base))
                        path.addArc(center: CGPoint(x: x + 12.5, y: base), radius: 12.5, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
                        path.closeSubpath()
                    }
                default:
                    path.addRect(CGRect(x: x, y: y, width: 25, height: 25))
                }
                field.fill(path, with: .color(cell.color))
            }
        }
    }

    private var studioTitleText: FittedTitle { fittedTitle(maxWidth: width - 56, maxSize: 44) }

    private func studioTitle(top: CGFloat? = nil, bottom: CGFloat? = nil) {
        let text = studioTitleText
        let first = top ?? (bottom ?? height) - text.height
        for (index, line) in text.lines.enumerated() {
            context.draw(Text(line).font(theme.titleFont(size: text.size)).foregroundStyle(theme.coverInk),
                         at: CGPoint(x: 34, y: first + CGFloat(index) * text.leading), anchor: .topLeading)
        }
    }

    // MARK: Naturalist

    private func paintNaturalist() {
        texture(MaterialTexture.grain, opacity: 0.5)
        context.fill(Path(CGRect(x: 0, y: 0, width: 26, height: height)), with: .color(theme.line))
        texture(MaterialTexture.cloth, opacity: 0.35, in: CGRect(x: 0, y: 0, width: 26, height: height))
        context.fill(Path(CGRect(x: 26, y: 0, width: 1.5, height: height)), with: .color(.black.opacity(0.22)))

        let text = fittedTitle(maxWidth: width - 76, maxSize: 32)
        let titleTop = clearHeight - 34 - text.height
        let plate = CGRect(x: 48, y: 36, width: width - 72, height: max(titleTop - 24 - 36, 80))
        context.fill(Path(plate), with: .color(Color(hex: 0xFBF6E9)))
        context.stroke(Path(plate), with: .color(Color(hex: 0xB9A67F)), lineWidth: 1.2)
        context.stroke(Path(plate.insetBy(dx: 6, dy: 6)), with: .color(Color(hex: 0xCBB98F)), lineWidth: 1)
        let art = box(center: CGPoint(x: plate.midX, y: plate.midY), side: min(plate.width * 0.84, plate.height * 0.84))
        switch theme {
        case .butterfly: paintButterfly(art)
        case .toadstool: paintToadstools(art)
        case .trout: paintTrout(art)
        default: paintFern(art)
        }
        for (index, line) in text.lines.enumerated() {
            context.draw(Text(line).font(theme.titleFont(size: text.size)).foregroundStyle(theme.coverInk),
                         at: CGPoint(x: plate.midX, y: titleTop + CGFloat(index) * text.leading), anchor: .top)
        }
        context.fill(Path(board), with: .linearGradient(Gradient(colors: [.white.opacity(0.1), .black.opacity(0.08)]),
                                                         startPoint: .zero, endPoint: CGPoint(x: width, y: height)))
    }

    private func paintButterfly(_ art: GraphicsContext) {
        let dark = GraphicsContext.Shading.color(Color(hex: 0x2B2320)), spot = GraphicsContext.Shading.color(Color(hex: 0xFBF0D5))
        for mirrored in [false, true] {
            var wing = art
            if mirrored {
                wing.translateBy(x: 100, y: 0)
                wing.scaleBy(x: -1, y: 1)
            }
            fill(wing, "M50 44C56 22 76 6 95 13C99 30 88 48 52 52Z", .color(Color(hex: 0xDD7F2C)))
            fill(wing, "M51 52C70 50 86 58 84 74C80 90 62 88 51 58Z", .color(Color(hex: 0xE8A13D)))
            fill(wing, "M95 13C99 30 88 48 66 51C82 40 90 28 88 13Z", dark)
            fill(wing, "M84 74C80 90 66 90 58 76C68 82 77 80 79 66Z", dark)
            for (x, y) in [(92.0, 19.0), (92, 26), (89, 33), (83, 40)] { fillCircle(wing, x, y, 1.3, spot) }
            stroke(wing, "M51 48L84 17M51 49L86 26M51 50L80 38M52 54L79 66M52 56L70 80M51 47L70 15", dark, 0.8)
            stroke(wing, "M51 35C54 26 58 22 62 20", dark, 0.8)
        }
        art.fill(Path(ellipseIn: CGRect(x: 47.7, y: 37, width: 4.6, height: 34)), with: dark)
        fillCircle(art, 50, 37, 2.7, dark)
    }

    private func paintToadstools(_ art: GraphicsContext) {
        func toadstool(_ x: CGFloat, _ y: CGFloat, _ scale: CGFloat, _ cap: UInt32) {
            var one = art
            one.translateBy(x: x, y: y)
            one.scaleBy(x: scale, y: scale)
            fill(one, "M-6 2C-5 16 -8 28 -9 38Q0 42 9 38C7 28 5 16 6 2Z", .color(Color(hex: 0xF0E3C6)))
            fill(one, "M2 4C3 18 4 30 5 38L9 38C7 28 5 16 6 2Z", .color(Color(hex: 0xD8C49C)))
            fill(one, "M-9 11Q0 18 9 11L7 6H-7Z", .color(Color(hex: 0xE5D3AB)))
            fill(one, "M-30 4C-29 -18 -14 -28 0 -28C14 -28 29 -18 30 4Q0 12 -30 4Z", .color(Color(hex: cap)))
            fill(one, "M-28 4Q0 11 28 4Q0 7 -28 4", .color(Color(hex: 0x8C2F20)))
            for (a, b, r) in [(-14.0, -12.0, 4.0), (0, -20, 3.5), (13, -13, 4.5), (3, -7, 3), (-22, -1, 2.5), (21, -2, 2.8), (-6, -3, 2.2)] {
                one.fill(Path(ellipseIn: CGRect(x: a - r, y: b - r * 0.78, width: 2 * r, height: r * 1.56)), with: .color(Color(hex: 0xFBF0D5)))
            }
        }
        toadstool(40, 42, 1.15, 0xC4452E)
        toadstool(78, 64, 0.62, 0xD2603A)
        stroke(art, "M8 88Q30 82 52 86Q74 90 96 85", .color(Color(hex: 0x6F7D3C)), 2)
        for (i, x) in [10.0, 16, 24, 62, 70, 88, 94].enumerated() {
            let lean = i % 2 == 0 ? -1 : 1
            stroke(art, "M\(x) 87q\(lean * 3) -7 \(lean) \(-(10 + i % 3 * 3))", .color(Color(hex: 0x7D8D45)), 1.2)
        }
    }

    private func paintTrout(_ art: GraphicsContext) {
        let fin = GraphicsContext.Shading.color(Color(hex: 0xC4603C)), dark = GraphicsContext.Shading.color(Color(hex: 0x33524E))
        fill(art, "M34 33C42 18 56 20 62 37Z M36 68L46 82L52 66Z", fin)
        fill(art, "M95 28C91 42 91 60 96 75L72 57V45Z", fin)
        fill(art, "M4 52C18 30 48 26 72 44L80 41C78 48 78 56 80 62L72 58C50 76 18 74 4 52Z", .color(Color(hex: 0x6F9A92)))
        fill(art, "M4 52C20 60 50 64 72 52L72 58C50 76 18 74 4 52Z", .color(Color(hex: 0xE6C79A)))
        stroke(art, "M22 38Q30 52 22 65", dark, 1.2)
        fillCircle(art, 14, 48, 2.6, .color(Color(hex: 0xFBF0D5)))
        fillCircle(art, 14, 48, 1.4, .color(Color(hex: 0x1F2A28)))
        for i in 0..<26 {
            fillCircle(art, CGFloat(30 + (i * 13) % 40), CGFloat(38 + (i * 7) % 15), 1 + CGFloat(i % 3) * 0.35,
                       i % 4 == 0 ? .color(Color(hex: 0xB5432C)) : dark)
        }
    }

    private func paintFern(_ art: GraphicsContext) {
        let greens = [Color(hex: 0x55733C), Color(hex: 0x6C8A4A), Color(hex: 0x486433)]
        func stem(_ t: CGFloat) -> CGPoint { CGPoint(x: 50 + 5 * sin(t * 2.6), y: 98 - 95 * t) }
        for index in 0..<17 {
            let t = 0.14 + CGFloat(index) * 0.05
            let base = stem(t)
            // Longest a third of the way up, tapering to the tip.
            let reach = 34 * sin(.pi * pow(1 - t, 0.75)) + 3
            for side in [CGFloat(-1), 1] {
                let tip = CGPoint(x: base.x + side * reach, y: base.y - reach * 0.32)
                line(art, base, tip, .color(greens[2]), 0.6)
                let leaflets = max(Int(reach / 3), 2)
                for step in 1...leaflets {
                    let along = CGFloat(step) / CGFloat(leaflets)
                    let at = CGPoint(x: base.x + (tip.x - base.x) * along, y: base.y + (tip.y - base.y) * along)
                    let size = 3.4 * (1 - along * 0.6)
                    for lift in [CGFloat(-1), 1] {
                        var leaf = art
                        leaf.translateBy(x: at.x, y: at.y)
                        leaf.rotate(by: .degrees(Double(side * lift) * 62 + (side < 0 ? 180 : 0)))
                        leaf.fill(Path(ellipseIn: CGRect(x: 0, y: -size * 0.28, width: size, height: size * 0.56)),
                                  with: .color(greens[(index + step) % 3]))
                    }
                }
            }
        }
        var rachis = Path()
        rachis.addLines((0...24).map { stem(CGFloat($0) / 24) })
        art.stroke(rachis, with: .color(Color(hex: 0x6B4A2B)), style: StrokeStyle(lineWidth: 1.3, lineCap: .round))
    }

    // MARK: Title

    private struct FittedTitle {
        var lines: [String]
        var size: CGFloat
        var leading: CGFloat
        var height: CGFloat { leading * CGFloat(lines.count) }
    }

    /// The title on at most three lines, as large as fits.
    private func fittedTitle(maxWidth: CGFloat, maxSize: CGFloat) -> FittedTitle {
        let lines = CoverPainter.wrap(title, maxCharacters: 13)
        let widest = lines.map { context.resolve(Text($0).font(theme.titleFont(size: 100))).measure(in: CGSize(width: 10_000, height: 1_000)).width }.max() ?? 1
        let size = min(maxSize, maxWidth / max(widest, 1) * 100)
        return FittedTitle(lines: lines, size: size, leading: size * 1.1)
    }

    /// Draws a centred title and returns its bottom.
    private func drawTitle(centerX: CGFloat, top: CGFloat, maxWidth: CGFloat, maxSize: CGFloat, shading: GraphicsContext.Shading) -> CGFloat {
        let text = fittedTitle(maxWidth: maxWidth, maxSize: maxSize)
        for (index, line) in text.lines.enumerated() {
            var resolved = context.resolve(Text(line).font(theme.titleFont(size: text.size)))
            resolved.shading = shading
            context.draw(resolved, at: CGPoint(x: centerX, y: top + CGFloat(index) * text.leading), anchor: .top)
        }
        return top + text.height
    }

    // MARK: Pieces

    private func texture(_ image: UIImage, opacity: Double, in rect: CGRect? = nil) {
        var layer = context
        layer.opacity = opacity
        layer.fill(Path(rect ?? board), with: .tiledImage(Image(uiImage: image)))
    }

    /// A 100 × 100 drawing area centred on a point.
    private func box(center: CGPoint, side: CGFloat) -> GraphicsContext {
        var art = context
        art.translateBy(x: center.x - side / 2, y: center.y - side / 2)
        art.scaleBy(x: side / 100, y: side / 100)
        return art
    }

    private func polar(_ radius: CGFloat, _ degrees: Double) -> CGPoint {
        CGPoint(x: 50 + radius * sin(degrees * .pi / 180), y: 50 - radius * cos(degrees * .pi / 180))
    }

    private func fill(_ art: GraphicsContext, _ outline: String, _ shading: GraphicsContext.Shading) {
        art.fill(SVGPath.path(outline), with: shading)
    }

    private func stroke(_ art: GraphicsContext, _ outline: String, _ shading: GraphicsContext.Shading, _ weight: CGFloat) {
        art.stroke(SVGPath.path(outline), with: shading, style: StrokeStyle(lineWidth: weight, lineCap: .round, lineJoin: .round))
    }

    private func line(_ art: GraphicsContext, _ from: CGPoint, _ to: CGPoint, _ shading: GraphicsContext.Shading, _ weight: CGFloat) {
        var path = Path()
        path.move(to: from)
        path.addLine(to: to)
        art.stroke(path, with: shading, style: StrokeStyle(lineWidth: weight, lineCap: .round))
    }

    private func fillCircle(_ art: GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ radius: CGFloat, _ shading: GraphicsContext.Shading) {
        art.fill(Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: 2 * radius, height: 2 * radius)), with: shading)
    }

    private func strokeCircle(_ art: GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ radius: CGFloat, _ shading: GraphicsContext.Shading, _ weight: CGFloat) {
        art.stroke(Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: 2 * radius, height: 2 * radius)), with: shading, lineWidth: weight)
    }
}

/// Outlines used in more than one place, on a 100 × 100 area.
enum CoverArtwork {
    static let swallow = """
        M82 34C77 30 71 31 67 35C58 34 50 31 42 22C35 14 24 8 8 6C22 14 30 24 37 34C41 40 45 44 49 47C41 53 32 59 20 64L2 72L22 69L8 86\
        L33 70C42 66 50 62 56 57C56 68 52 80 42 94C58 84 68 70 70 52C76 48 80 43 82 38L90 36Z
        """
    static let swallowThroat = "M67 35C70 40 76 41 81 38"
    static let swallowFeathers = "M40 27C47 35 55 41 63 43M30 17C38 29 48 38 58 43M61 56C61 66 57 76 51 85M54 58L30 68"
}
