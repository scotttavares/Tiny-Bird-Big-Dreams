import SwiftUI

/// The legend for tiles that show pictures: the eleven pictures in the order they
/// merge, smallest first. The ones the board has reached are bright; the rest are
/// dim, so it also shows how far up the ladder the game has climbed.
struct SymbolLadder: View {
    /// The world whose pictures to show; nil shows the Fruit Salad game's fruit.
    let theme: String?
    /// The biggest tile on the board.
    let reached: Int
    let scale: CGFloat

    var body: some View {
        HStack(spacing: 1 * scale) {
            ForEach(0..<11, id: \.self) { place in
                let value = 2 << place
                Text(Fruit.face(for: value, theme: theme))
                    .font(.system(size: 17 * scale))
                    .opacity(value <= reached ? 1 : 0.5)
                    .scaleEffect(value == reached ? 1.2 : 1)
                if place < 10 {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 6 * scale, weight: .black))
                        .foregroundStyle(Color.white.opacity(0.5))
                }
            }
        }
        .lineLimit(1)
        .fixedSize()
        .padding(.horizontal, 9 * scale)
        .frame(height: 30 * scale)
        .background(Capsule().fill(Color.black.opacity(0.5)))
        .overlay(Capsule().strokeBorder(Theme.glassStroke, lineWidth: 1))
        .animation(.easeOut(duration: 0.2), value: reached)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("The pictures in the order they merge. The biggest on the board is number \(max(1, reached.trailingZeroBitCount)) of 11."))
    }
}

/// The Cube game's arrow: a chevron on the side of the board the cube will roll
/// toward, so the roll can be planned for. It throbs when the roll is a move away.
struct CubeArrow: View {
    let direction: Direction
    let side: CGFloat
    let isImminent: Bool

    @State private var throb = false

    private var turn: Double {
        switch direction {
        case .right: return 0
        case .down: return 90
        case .left: return 180
        case .up: return 270
        }
    }

    private var push: CGSize {
        let reach = side * 0.555
        switch direction {
        case .right: return CGSize(width: reach, height: 0)
        case .left: return CGSize(width: -reach, height: 0)
        case .down: return CGSize(width: 0, height: reach)
        case .up: return CGSize(width: 0, height: -reach)
        }
    }

    var body: some View {
        Image(systemName: "chevron.right.2")
            .font(.system(size: side * 0.085, weight: .black))
            .foregroundStyle(LinearGradient(colors: [Color.white, Theme.arrowLight], startPoint: .leading, endPoint: .trailing))
            .shadow(color: Theme.arrowDark.opacity(0.9), radius: side * 0.02)
            .rotationEffect(.degrees(turn))
            .scaleEffect(isImminent && throb ? 1.3 : 1)
            .opacity(isImminent ? 1 : 0.7)
            .offset(push)
            .animation(.easeInOut(duration: 0.5).repeatForever(autoreverses: true), value: throb)
            .animation(.spring(response: 0.35, dampingFraction: 0.7), value: direction)
            .onAppear {
                throb = true
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// The Cube game's board: a cube seen from the front, a little from above and from
/// the right, so its top and side show. The tiles are on the front face. When the
/// cube rolls, the front face turns away round the cube's middle and the next face
/// turns in behind it.
struct CubeBoard: View {
    let store: GameStore
    /// The square the cube is drawn in. The front face takes most of it.
    let side: CGFloat
    /// The axis the cube turns about when it rolls.
    let axis: (x: CGFloat, y: CGFloat, z: CGFloat)

    /// The front face's share of the square; the rest is the cube's depth.
    static let shrink: CGFloat = 0.86

    var body: some View {
        let face = side * Self.shrink
        let depth = side - face
        let angle = store.rollAngle
        let isRolling = angle != 0

        ZStack(alignment: .bottomLeading) {
            // The top and the right side, drawn at a slant. They are out of the way
            // while the cube is turning.
            ZStack {
                slab(points: [
                    CGPoint(x: 0, y: depth), CGPoint(x: face, y: depth),
                    CGPoint(x: side, y: 0), CGPoint(x: depth, y: 0),
                ], shade: 0.05, lines: true, isTop: true, face: face, depth: depth)
                slab(points: [
                    CGPoint(x: face, y: depth), CGPoint(x: side, y: 0),
                    CGPoint(x: side, y: face), CGPoint(x: face, y: side),
                ], shade: 0.4, lines: true, isTop: false, face: face, depth: depth)
            }
            .frame(width: side, height: side)
            .opacity(isRolling ? 0 : 1)

            ZStack {
                // The face coming round: a quarter turn behind the front one.
                if isRolling {
                    BoardView(store: store, side: face)
                        .rotation3DEffect(.degrees(angle - 90), axis: axis, anchor: .center, anchorZ: -face / 2, perspective: 0.45)
                        .zIndex(angle > 45 ? 2 : 0)
                }
                BoardView(store: store, side: face)
                    .rotation3DEffect(.degrees(angle), axis: axis, anchor: .center, anchorZ: -face / 2, perspective: 0.45)
                    .zIndex(1)
            }
            .frame(width: face, height: face)
        }
        .frame(width: side, height: side, alignment: .bottomLeading)
    }

    /// One slanted side of the cube: a glassy panel in the board's colour, with the
    /// lines of its four rows.
    private func slab(points: [CGPoint], shade: Double, lines: Bool, isTop: Bool, face: CGFloat, depth: CGFloat) -> some View {
        var outline = Path()
        outline.addLines(points)
        outline.closeSubpath()
        var rules = Path()
        for step in 1..<4 {
            let t = CGFloat(step) / 4
            if isTop {
                // Lines running back from the front edge.
                rules.move(to: CGPoint(x: face * t, y: depth))
                rules.addLine(to: CGPoint(x: face * t + depth, y: 0))
            } else {
                rules.move(to: CGPoint(x: face, y: depth + face * t))
                rules.addLine(to: CGPoint(x: face + depth, y: face * t))
            }
        }
        return ZStack {
            outline.fill(Theme.boardFill)
            outline.fill(Color.black.opacity(shade))
            outline.fill(LinearGradient(colors: [Color.white.opacity(isTop ? 0.22 : 0.06), Color.white.opacity(0)], startPoint: .top, endPoint: .bottom))
            rules.stroke(Theme.boardStroke.opacity(0.6), lineWidth: 1)
            outline.stroke(Theme.boardStroke, style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
        }
        .accessibilityHidden(true)
    }
}
