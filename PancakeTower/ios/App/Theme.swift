import SwiftUI

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }
}

extension Font {
    /// The game's bubbly lettering.
    static func bubbly(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}

enum Palette {
    static let cocoa = Color(hex: 0x7B4A2D)
    static let cocoaSoft = Color(hex: 0x9A6D53)
    static let outline = Color(hex: 0x8B4E2D)
    static let pink = Color(hex: 0xFF6B98)
    static let berry = Color(hex: 0xD9487A)
    static let cream = Color(hex: 0xFFFDF8)
    static let sand = Color(hex: 0xF0DFCC)
}

func gradient(_ top: UInt32, _ bottom: UInt32) -> LinearGradient {
    LinearGradient(colors: [Color(hex: top), Color(hex: bottom)], startPoint: .top, endPoint: .bottom)
}

/// Text with a chunky outline, built from copies of itself nudged in eight directions.
struct OutlinedText: View {
    let text: String
    let size: CGFloat
    let fill: Color
    var stroke: Color = Palette.outline
    var width: CGFloat = 2

    var body: some View {
        ZStack {
            ForEach(0..<8, id: \.self) { i in
                Text(text)
                    .font(.bubbly(size, .heavy))
                    .foregroundColor(stroke)
                    .offset(x: CGFloat(cos(Double(i) * Double.pi / 4)) * width,
                            y: CGFloat(sin(Double(i) * Double.pi / 4)) * width)
            }
            Text(text)
                .font(.bubbly(size, .heavy))
                .foregroundColor(fill)
        }
        .fixedSize()
    }
}

/// "PANCAKE" over a rainbow "TOWER", as on the title screen and the header.
struct LogoView: View {
    let topSize: CGFloat
    let bottomSize: CGFloat
    let iconSize: CGFloat
    var strokeWidth: CGFloat = 2

    private let letters: [(String, UInt32)] = [
        ("T", 0xFFB36E), ("O", 0xFF8FB8), ("W", 0xFFE169), ("E", 0x7FDDB7), ("R", 0x8AC8FF),
    ]

    var body: some View {
        VStack(spacing: -bottomSize * 0.12) {
            OutlinedText(text: "PANCAKE", size: topSize, fill: Color(hex: 0xFFD875), width: strokeWidth)
            HStack(spacing: bottomSize * 0.06) {
                Text("🥞").font(.system(size: iconSize))
                ForEach(0..<letters.count, id: \.self) { i in
                    OutlinedText(text: letters[i].0, size: bottomSize, fill: Color(hex: letters[i].1), width: strokeWidth)
                }
                Text("🍓").font(.system(size: iconSize))
            }
        }
        .shadow(color: Color(hex: 0x8B4E2D, opacity: 0.22), radius: 4, x: 0, y: 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Pancake Tower")
    }
}

/// A big rounded button with a solid lip underneath that it presses down into.
struct ChunkyButtonStyle: ButtonStyle {
    enum Kind {
        case pink, mint, sky, cream
    }

    var kind: Kind = .pink
    var fontSize: CGFloat = 22
    var verticalPadding: CGFloat = 13
    var fullWidth = true

    private var top: UInt32 {
        switch kind {
        case .pink: return 0xFFA2BF
        case .mint: return 0x9CE7D7
        case .sky: return 0xA9E6FF
        case .cream: return 0xFFFFFF
        }
    }

    private var bottom: UInt32 {
        switch kind {
        case .pink: return 0xFF6B98
        case .mint: return 0x58C8AF
        case .sky: return 0x5BC4F5
        case .cream: return 0xFFFFFF
        }
    }

    private var lip: UInt32 {
        switch kind {
        case .pink: return 0xCE4572
        case .mint: return 0x379982
        case .sky: return 0x3194C7
        case .cream: return 0xDEC6AE
        }
    }

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        return configuration.label
            .font(.bubbly(fontSize, .heavy))
            .foregroundColor(kind == .cream ? Color(hex: 0x8B573A) : .white)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.vertical, verticalPadding)
            .padding(.horizontal, 20)
            .frame(maxWidth: fullWidth ? CGFloat.infinity : nil)
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(gradient(top, bottom))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(kind == .cream ? Palette.sand : Color.white, lineWidth: 3)
            )
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(Color(hex: lip))
                    .offset(y: pressed ? 2 : 5)
            )
            .offset(y: pressed ? 3 : 0)
            .animation(.easeOut(duration: 0.08), value: pressed)
    }
}

/// The round buttons tucked in the bottom corners.
struct ChipButton: View {
    let emoji: String
    let label: String
    let top: UInt32
    let bottom: UInt32
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(emoji)
                .font(.system(size: 20))
                .frame(width: 44, height: 44)
                .background(Circle().fill(gradient(top, bottom)))
                .overlay(Circle().stroke(Color.white, lineWidth: 2.5))
                .shadow(color: Color(hex: 0x7B4A2D, opacity: 0.22), radius: 0, x: 0, y: 3)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// The white-rimmed pill used for small status labels.
struct Pill<Content: View>: View {
    let top: UInt32
    let bottom: UInt32
    var border: Color = .white
    var borderWidth: CGFloat = 2
    let content: Content

    init(top: UInt32, bottom: UInt32, border: Color = .white, borderWidth: CGFloat = 2,
         @ViewBuilder content: () -> Content) {
        self.top = top
        self.bottom = bottom
        self.border = border
        self.borderWidth = borderWidth
        self.content = content()
    }

    var body: some View {
        content
            .background(Capsule().fill(gradient(top, bottom)))
            .overlay(Capsule().stroke(border, lineWidth: borderWidth))
    }
}

/// The dimmed backdrop and cream card that every pop-up sits on.
struct ModalCard<Content: View>: View {
    var wide = false
    let content: Content

    init(wide: Bool = false, @ViewBuilder content: () -> Content) {
        self.wide = wide
        self.content = content()
    }

    var body: some View {
        ZStack {
            Color(hex: 0x5E3E2E, opacity: 0.38)
                .ignoresSafeArea()
            VStack(spacing: 0) {
                content
            }
            .padding(.vertical, wide ? 20 : 26)
            .padding(.horizontal, wide ? 18 : 22)
            .frame(maxWidth: wide ? 340 : 310)
            .background(
                RoundedRectangle(cornerRadius: 32, style: .continuous)
                    .fill(gradient(0xFFFDF8, 0xFFF4E4))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 32, style: .continuous)
                    .stroke(Color.white, lineWidth: 4)
            )
            .shadow(color: Color(hex: 0x4A2A18, opacity: 0.28), radius: 22, x: 0, y: 14)
            .padding(20)
        }
        .transition(.opacity)
    }
}

struct ModalTitle: View {
    let emoji: String?
    let title: String
    var emojiSize: CGFloat = 56
    var titleSize: CGFloat = 28

    var body: some View {
        VStack(spacing: 4) {
            if let emoji = emoji {
                Text(emoji).font(.system(size: emojiSize))
            }
            Text(title)
                .font(.bubbly(titleSize, .heavy))
                .foregroundColor(Palette.cocoa)
                .multilineTextAlignment(.center)
        }
    }
}

struct StatBox: View {
    let label: String
    let value: String
    let tint: UInt32

    var body: some View {
        VStack(spacing: 2) {
            Text(label.uppercased())
                .font(.bubbly(11, .bold))
                .foregroundColor(Palette.cocoaSoft)
            Text(value)
                .font(.bubbly(24, .heavy))
                .foregroundColor(Palette.cocoa)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .padding(.horizontal, 8)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color(hex: tint)))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Color.white, lineWidth: 2.5))
    }
}

/// The small rounded tag showing a price or "owned".
struct PriceTag: View {
    let text: String
    var owned = false

    var body: some View {
        Text(text)
            .font(.bubbly(11, .bold))
            .foregroundColor(Color(hex: owned ? 0x2D8A6B : 0x9C6615))
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(Capsule().fill(Color(hex: owned ? 0xE3F9F1 : 0xFFF2C4)))
    }
}

/// A white card in one of the pop-up grids; pink when it is the chosen one.
struct TileCard<Content: View>: View {
    var active = false
    let content: Content

    init(active: Bool = false, @ViewBuilder content: () -> Content) {
        self.active = active
        self.content = content()
    }

    var body: some View {
        content
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .padding(.horizontal, 6)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(active ? Color(hex: 0xFFF0F6) : Color.white)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(active ? Color(hex: 0xFF7DA8) : Palette.sand, lineWidth: 2.5)
            )
    }
}
