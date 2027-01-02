import SwiftUI

/// Cream header with the star counter, logo and pause button.
struct TopBar: View {
    @EnvironmentObject var store: GameStore
    let onPause: () -> Void

    @State private var starScale: CGFloat = 1

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center) {
                starPill
                Spacer(minLength: 4)
                LogoView(topSize: 22, bottomSize: 21, iconSize: 16)
                Spacer(minLength: 4)
                pauseButton
            }
            .padding(.horizontal, 14)
            .padding(.top, 6)
            .padding(.bottom, 8)
            .background(gradient(0xFFFDF5, 0xFFF5E3).ignoresSafeArea(edges: .top))

            LinearGradient(colors: [Color(hex: 0xA9E6DA), Color(hex: 0xF7A8C4), Color(hex: 0xF7A8C4), Color(hex: 0xA9E6DA)],
                           startPoint: .leading, endPoint: .trailing)
                .frame(height: 6)
                .shadow(color: Color(hex: 0x7B4A2D, opacity: 0.12), radius: 5, x: 0, y: 5)
        }
    }

    private var starPill: some View {
        Pill(top: 0xFFE8A6, bottom: 0xFFD584, borderWidth: 2.5) {
            HStack(spacing: 6) {
                Text("⭐").font(.system(size: 22))
                OutlinedText(text: "\(store.save.stars)", size: 20, fill: .white,
                             stroke: Color(hex: 0xB56F1A), width: 1.5)
            }
            .padding(.leading, 6)
            .padding(.trailing, 14)
            .padding(.vertical, 4)
            .frame(minWidth: 78)
        }
        .scaleEffect(starScale)
        .onChange(of: store.starPulse) { _, _ in
            withAnimation(.easeOut(duration: 0.09)) { starScale = 1.18 }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.5)) { starScale = 1 }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(store.save.stars) stars")
    }

    private var pauseButton: some View {
        Button(action: onPause) {
            HStack(spacing: 5) {
                RoundedRectangle(cornerRadius: 4).fill(Color.white).frame(width: 5, height: 18)
                RoundedRectangle(cornerRadius: 4).fill(Color.white).frame(width: 5, height: 18)
            }
            .frame(width: 46, height: 46)
            .background(RoundedRectangle(cornerRadius: 15, style: .continuous).fill(gradient(0xFFA3B2, 0xF26B83)))
            .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).stroke(Color.white, lineWidth: 2.5))
            .shadow(color: Color(hex: 0xC44761), radius: 0, x: 0, y: 4)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Pause game")
    }
}

/// "LEVEL 3" and "COMBO x2", hanging under the header.
struct LevelBadges: View {
    @EnvironmentObject var store: GameStore
    @State private var comboScale: CGFloat = 1

    var body: some View {
        VStack(spacing: 5) {
            Pill(top: 0xFFFFFF, bottom: 0xFCEEF4, border: Color(hex: 0xA9E6DA), borderWidth: 2.5) {
                Text("LEVEL \(store.level)")
                    .font(.bubbly(13, .heavy))
                    .foregroundColor(Color(hex: 0x8B573A))
                    .padding(.horizontal, 18)
                    .padding(.vertical, 2)
            }
            Pill(top: 0xFFF7DC, bottom: 0xEDE2FF) {
                Text("COMBO x\(store.combo)")
                    .font(.bubbly(12, .heavy))
                    .foregroundColor(comboScale > 1.01 ? Palette.berry : Color(hex: 0x8B573A))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 1)
            }
            .scaleEffect(comboScale)
        }
        .onChange(of: store.comboPop) { _, _ in
            withAnimation(.easeOut(duration: 0.08)) { comboScale = 1.22 }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.5)) { comboScale = 1 }
            }
        }
    }
}

/// Who is being fed and how far along the order is; in other modes, that mode's own count.
struct CustomerCard: View {
    @EnvironmentObject var store: GameStore
    @State private var cheering = false

    private var emoji: String {
        switch store.mode {
        case .story: return store.order.emoji
        case .rush: return "⏱️"
        case .precision: return "🎯"
        case .zen: return "☁️"
        }
    }

    private var name: String {
        switch store.mode {
        case .story: return store.order.name
        case .rush: return "Rush"
        case .precision: return "Exact"
        case .zen: return "Zen"
        }
    }

    private var progress: String {
        switch store.mode {
        case .story: return "\(store.placed) / \(store.order.target) 🥞"
        case .rush: return "\(store.rushTimeLeft)s · \(store.placed) 🥞"
        case .precision: return "Combo x\(store.combo)"
        case .zen: return "\(store.placed) ∞"
        }
    }

    var body: some View {
        HStack(spacing: 6) {
            Text(emoji).font(.system(size: 26))
            VStack(alignment: .leading, spacing: 1) {
                Text(name.uppercased())
                    .font(.bubbly(10, .heavy))
                    .foregroundColor(Palette.cocoaSoft)
                Text(progress)
                    .font(.bubbly(12, .heavy))
                    .foregroundColor(Palette.berry)
                    .lineLimit(1)
            }
        }
        .padding(.leading, 6)
        .padding(.trailing, 12)
        .padding(.vertical, 4)
        .background(Capsule().fill(cheering ? Color(hex: 0xFFF6CC) : Color(hex: 0xFFFDF5, opacity: 0.94)))
        .overlay(Capsule().stroke(Color.white, lineWidth: 2.5))
        .shadow(color: Color(hex: 0x7B4A2D, opacity: 0.14), radius: 5, x: 0, y: 4)
        .scaleEffect(cheering ? 1.22 : 1)
        .rotationEffect(.degrees(cheering ? -3 : 0))
        .onChange(of: store.cheer) { _, _ in
            withAnimation(.spring(response: 0.25, dampingFraction: 0.5)) { cheering = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.65) {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { cheering = false }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name), \(progress)")
    }
}

/// Boosts waiting to be used, stacked under the pause button.
struct PowerUpPills: View {
    @EnvironmentObject var store: GameStore
    let onUseHoney: () -> Void

    var body: some View {
        VStack(alignment: .trailing, spacing: 5) {
            if store.save.magnetNext {
                badge("2x ⭐ ON")
            }
            if store.save.cushionCount > 0 {
                badge("🛡️ x\(store.save.cushionCount)")
            }
            if store.save.honeyCount > 0 {
                Button(action: onUseHoney) {
                    Text("🍯 x\(store.save.honeyCount) Use")
                        .font(.bubbly(12, .heavy))
                        .foregroundColor(Color(hex: 0x8A520D))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Color(hex: 0xFFF5CC, opacity: 0.95)))
                        .overlay(Capsule().stroke(Color.white, lineWidth: 2))
                        .shadow(color: Color(hex: 0xB57A1A, opacity: 0.25), radius: 0, x: 0, y: 3)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Use Honey Glue, \(store.save.honeyCount) left")
            }
        }
    }

    private func badge(_ text: String) -> some View {
        Text(text)
            .font(.bubbly(12, .heavy))
            .foregroundColor(Color(hex: 0x6B324B))
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(Capsule().fill(
                LinearGradient(colors: [Color(hex: 0xFFE484), Color(hex: 0xFFB8D8)],
                               startPoint: .leading, endPoint: .trailing)))
            .overlay(Capsule().stroke(Color.white, lineWidth: 2))
    }
}

/// The big pink DROP! button.
struct DropButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        return configuration.label
            .padding(.vertical, 12)
            .padding(.horizontal, 40)
            .frame(minWidth: 210)
            .background(
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .fill(LinearGradient(colors: [Color(hex: 0xFFA2BF), Color(hex: 0xFF6B98), Color(hex: 0xF15486)],
                                         startPoint: .top, endPoint: .bottom))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .stroke(Color.white, lineWidth: 3.5)
            )
            .background(
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .fill(Color(hex: 0xCE4572))
                    .offset(y: pressed ? 2 : 7)
            )
            .shadow(color: Color(hex: 0xCE4572, opacity: 0.3), radius: 10, x: 0, y: 10)
            .offset(y: pressed ? 5 : 0)
            .scaleEffect(pressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.08), value: pressed)
    }
}

/// DROP! in the middle, map and shop on the left, scoreboard and sound on the right.
struct BottomBar: View {
    @EnvironmentObject var store: GameStore
    let onDrop: () -> Void
    let onShop: () -> Void
    let onMap: () -> Void
    let onBoard: () -> Void
    let onMute: () -> Void

    var body: some View {
        ZStack(alignment: .bottom) {
            Button(action: onDrop) {
                HStack(spacing: 10) {
                    Text("DROP!")
                        .font(.bubbly(32, .heavy))
                        .foregroundColor(.white)
                        .shadow(color: Color(hex: 0xA82A52, opacity: 0.45), radius: 0, x: 0, y: 3)
                    Text("🥞").font(.system(size: 28))
                }
            }
            .buttonStyle(DropButtonStyle())
            .accessibilityLabel("Drop pancake")

            HStack(alignment: .bottom) {
                VStack(spacing: 8) {
                    ChipButton(emoji: "🗺️", label: "Breakfast Story Path", top: 0xD5F5FF, bottom: 0x8BD8FA, action: onMap)
                    ChipButton(emoji: "🛍️", label: "Kitchen Star Shop", top: 0xFFF3BF, bottom: 0xFFD670, action: onShop)
                }
                Spacer()
                VStack(spacing: 8) {
                    ChipButton(emoji: "🏆", label: "Leaderboard", top: 0xFFE8A3, bottom: 0xFFB84D, action: onBoard)
                    ChipButton(emoji: store.save.muted ? "🔇" : "🔊", label: "Toggle sound",
                               top: 0xFFFDF5, bottom: 0xFFFDF5, action: onMute)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 12)
    }
}
