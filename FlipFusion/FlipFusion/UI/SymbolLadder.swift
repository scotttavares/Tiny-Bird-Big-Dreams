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
