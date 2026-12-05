import SwiftUI

/// The arrow beside the board, showing which way it will turn: one calm curve down
/// the board's side, ending in an arrowhead. It does not move. It only brightens and
/// dims when the turn is one move away, and changes colour as the game heats up.
/// Drawn in a square the same size as the board; it overflows that square.
struct RotationArrow: View {
    let side: CGFloat
    /// True when the next move triggers the rotation.
    let isImminent: Bool
    /// True when the board will turn to the left: the arrow is drawn mirrored.
    var isReversed = false
    /// How excited the game is: 0 calm, 1 warming up (a speed streak), 2 wild (double
    /// points, a long streak or a nearly full board). The arrow is the theme's own
    /// colour when calm, orange when warming up and gold when wild.
    var heat = 0

    @State private var pulse = false

    var body: some View {
        let warmth = heat
        Canvas { context, size in
            RotationArrow.draw(in: &context, size: size, heat: warmth)
        }
        // Room around the board for the arrow to overflow into.
        .frame(width: side * 1.3, height: side * 1.3)
        .scaleEffect(x: isReversed ? -1 : 1, y: 1)
        .animation(.spring(response: 0.45, dampingFraction: 0.6), value: isReversed)
        .shadow(color: (DecorStyle.forSkin(Skin.current.id)?.arrowDark ?? Theme.arrowDark).opacity(0.9), radius: side * 0.03, x: 0, y: 0)
        .opacity(isImminent ? (pulse ? 1.0 : 0.55) : 0.8)
        .onChange(of: isImminent, initial: true) { _, imminent in
            if imminent {
                withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) {
                    pulse = true
                }
            } else {
                withAnimation(.easeOut(duration: 0.2)) {
                    pulse = false
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// A point on the rounded-square path around the board. 0° is the middle of the
    /// right side and angles grow clockwise on screen.
    nonisolated private static func point(_ degrees: Double, center: CGPoint, reach: CGFloat) -> CGPoint {
        let radians = degrees * Double.pi / 180
        let c = cos(radians)
        let s = sin(radians)
        let x = (c < 0 ? -1.0 : 1.0) * abs(c).squareRoot()
        let y = (s < 0 ? -1.0 : 1.0) * abs(s).squareRoot()
        return CGPoint(x: center.x + reach * CGFloat(x), y: center.y + reach * CGFloat(y))
    }

    /// Draws the arrow: a curve from the board's top corner down its side to the
    /// bottom corner, thin where it starts and full where it ends, with an arrowhead
    /// on the end and a soft glow under it.
    nonisolated private static func draw(in context: inout GraphicsContext, size: CGSize, heat: Int) {
        let look = DecorStyle.forSkin(Skin.current.id)
        var light = look?.arrowLight ?? Theme.arrowLight
        var dark = look?.arrowDark ?? Theme.arrowDark
        if heat >= 2 {
            light = Color(hue: 0.13, saturation: 0.75, brightness: 1)
            dark = Color(hue: 0.09, saturation: 0.95, brightness: 0.8)
        } else if heat == 1 {
            light = Color(hue: 0.09, saturation: 0.85, brightness: 1)
            dark = Color(hue: 0.04, saturation: 0.95, brightness: 0.8)
        }
        // The canvas is 1.3 boards wide, so one board side is size / 1.3.
        let board = size.width / 1.3
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let reach = board * 0.585
        let thickness = board * 0.02

        // From the top corner, clear of the pill and the button beside it, to the
        // bottom corner, clear of the boosters.
        let startAngle = -40.0
        let endAngle = 44.0
        let span = endAngle - startAngle

        // The glow: the whole curve drawn fat and blurred, under everything else.
        var whole = Path()
        whole.move(to: point(startAngle, center: center, reach: reach))
        var angle = startAngle
        while angle < endAngle {
            angle += 3
            whole.addLine(to: point(min(angle, endAngle), center: center, reach: reach))
        }
        context.drawLayer { layer in
            layer.addFilter(.blur(radius: board * 0.025))
            layer.stroke(
                whole,
                with: .color(light.opacity(0.55)),
                style: StrokeStyle(lineWidth: thickness * 2.6, lineCap: .round, lineJoin: .round)
            )
        }

        // The curve itself: a tube that grows and brightens toward the arrowhead.
        let steps = 28
        for step in 0..<steps {
            let t0 = Double(step) / Double(steps)
            let t1 = Double(step + 1) / Double(steps)
            var piece = Path()
            piece.move(to: point(startAngle + span * t0, center: center, reach: reach))
            piece.addLine(to: point(startAngle + span * t1, center: center, reach: reach))
            let fade = 0.25 + 0.75 * t1
            let width = max(1, thickness * 1.9 * CGFloat(0.3 + 0.7 * t1))
            context.stroke(piece, with: .color(dark.opacity(fade)), style: StrokeStyle(lineWidth: width, lineCap: .round))
            context.stroke(piece, with: .color(light.opacity(fade)), style: StrokeStyle(lineWidth: width * 0.66, lineCap: .round))
            context.stroke(piece, with: .color(Color.white.opacity(fade * 0.7)), style: StrokeStyle(lineWidth: max(1, width * 0.22), lineCap: .round))
        }

        // In a leafy theme the curve is a vine: leaves grow off it on both sides.
        if let look, look.isLeafy {
            for leaf in 0..<6 {
                let along = (Double(leaf) + 0.7) / 7.0
                let here = point(startAngle + span * along, center: center, reach: reach)
                let next = point(startAngle + span * along + 2, center: center, reach: reach)
                let heading = atan2(Double(next.y - here.y), Double(next.x - here.x))
                let sideways = leaf % 2 == 0 ? 1.0 : -1.0
                var copy = context
                copy.opacity = 0.4 + 0.6 * along
                copy.translateBy(x: here.x, y: here.y)
                copy.rotate(by: .radians(heading + sideways + Double.pi / 2))
                DecorArt.leaf(in: &copy, size: board * 0.05 * CGFloat(0.6 + 0.4 * along), light: light, dark: dark)
            }
        }

        // The arrowhead, on the end of the curve, pointing the way the board turns.
        let head = arrowhead(at: endAngle + 3, center: center, reach: reach, half: board * 0.042)
        context.fill(head, with: .color(dark))
        context.stroke(head, with: .color(dark), style: StrokeStyle(lineWidth: board * 0.012, lineJoin: .round))
        context.fill(head, with: .linearGradient(Gradient(colors: [Color.white.opacity(0.95), light]), startPoint: point(endAngle - 8, center: center, reach: reach), endPoint: point(endAngle + 9, center: center, reach: reach)))
    }

    /// An arrowhead on the path at `degrees`, pointing the way the angles grow.
    nonisolated private static func arrowhead(at degrees: Double, center: CGPoint, reach: CGFloat, half: CGFloat) -> Path {
        let tip = point(degrees + 6, center: center, reach: reach)
        let back = point(degrees - 6, center: center, reach: reach)
        let dx = tip.x - back.x
        let dy = tip.y - back.y
        let length = max(0.001, (dx * dx + dy * dy).squareRoot())
        let ux = dx / length
        let uy = dy / length
        // The head is as long as it is wide, whatever the path is doing at that spot.
        let tail = CGPoint(x: tip.x - ux * half * 2, y: tip.y - uy * half * 2)
        var head = Path()
        head.move(to: tip)
        head.addLine(to: CGPoint(x: tail.x - uy * half, y: tail.y + ux * half))
        head.addLine(to: CGPoint(x: tail.x + uy * half, y: tail.y - ux * half))
        head.closeSubpath()
        return head
    }
}
