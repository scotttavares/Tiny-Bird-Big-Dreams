import SwiftUI

// The pop-up cards: title screen, pause, shop, story map, scoreboard, modes and the result.

struct SplashView: View {
    let onPlay: () -> Void
    @State private var wiggle = false
    @State private var breathe = false
    @State private var bob = false

    var body: some View {
        ZStack {
            GeometryReader { geo in
                ZStack {
                    // The painting breathes in and out very slowly.
                    Image("splash_art")
                        .resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .scaleEffect(breathe ? 1.045 : 1.0, anchor: .center)
                        .clipped()
                        .accessibilityLabel("Pancake Tower friends cheering around a tall syrup pancake stack")

                    ForEach(SplashSparkle.all) { item in
                        TwinkleView(item: item)
                            .position(x: geo.size.width * item.x, y: geo.size.height * item.y)
                    }
                    ForEach(SplashFloater.all) { item in
                        FloaterView(item: item, height: geo.size.height)
                            .position(x: geo.size.width * item.x, y: geo.size.height * 0.5)
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height)
                .clipped()
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)

            VStack(spacing: 0) {
                LogoView(topSize: 52, bottomSize: 48, iconSize: 32, strokeWidth: 3.5)
                    .padding(.top, 24)
                    .offset(y: bob ? -5 : 5)
                    .rotationEffect(.degrees(bob ? -1.2 : 1.2))
                Text("✨ The Great Breakfast Journey! ✨")
                    .font(.bubbly(14, .heavy))
                    .foregroundColor(Palette.berry)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(Color(hex: 0xFFFDF5, opacity: 0.92)))
                    .overlay(Capsule().stroke(Color.white, lineWidth: 2.5))
                    .shadow(color: Color(hex: 0x7B4A2D, opacity: 0.14), radius: 5, x: 0, y: 4)
                    .padding(.top, 10)
                    .scaleEffect(bob ? 1.04 : 0.98)

                Spacer()

                Button(action: onPlay) {
                    Text("PLAY! ▶")
                        .font(.bubbly(34, .heavy))
                        .foregroundColor(.white)
                        .shadow(color: Color(hex: 0xA82A52, opacity: 0.45), radius: 0, x: 0, y: 3)
                }
                .buttonStyle(DropButtonStyle())
                .rotationEffect(.degrees(wiggle ? 2.4 : -2.4))
                .scaleEffect(wiggle ? 1.05 : 0.97)
                .padding(.bottom, 26)
            }
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) {
                wiggle = true
            }
            withAnimation(.easeInOut(duration: 5.5).repeatForever(autoreverses: true)) {
                breathe = true
            }
            withAnimation(.easeInOut(duration: 2.3).repeatForever(autoreverses: true)) {
                bob = true
            }
        }
    }
}

/// A sparkle that twinkles in place on the title screen.
struct SplashSparkle: Identifiable {
    let id: Int
    let x: CGFloat
    let y: CGFloat
    let size: CGFloat
    let duration: Double
    let delay: Double

    static let all: [SplashSparkle] = [
        SplashSparkle(id: 0, x: 0.12, y: 0.30, size: 22, duration: 1.3, delay: 0.0),
        SplashSparkle(id: 1, x: 0.86, y: 0.27, size: 26, duration: 1.7, delay: 0.5),
        SplashSparkle(id: 2, x: 0.22, y: 0.44, size: 16, duration: 1.1, delay: 0.9),
        SplashSparkle(id: 3, x: 0.78, y: 0.42, size: 18, duration: 1.5, delay: 0.2),
        SplashSparkle(id: 4, x: 0.50, y: 0.33, size: 20, duration: 1.9, delay: 1.2),
        SplashSparkle(id: 5, x: 0.92, y: 0.58, size: 15, duration: 1.2, delay: 0.7),
        SplashSparkle(id: 6, x: 0.07, y: 0.60, size: 17, duration: 1.6, delay: 1.5),
    ]
}

struct TwinkleView: View {
    let item: SplashSparkle
    @State private var lit = false

    var body: some View {
        Text("✨")
            .font(.system(size: item.size))
            .opacity(lit ? 1 : 0.1)
            .scaleEffect(lit ? 1.2 : 0.5)
            .rotationEffect(.degrees(lit ? 18 : -18))
            .onAppear {
                withAnimation(.easeInOut(duration: item.duration)
                    .repeatForever(autoreverses: true)
                    .delay(item.delay)) {
                    lit = true
                }
            }
    }
}

/// A heart, star or strawberry that drifts up the title screen over and over.
struct SplashFloater: Identifiable {
    let id: Int
    let emoji: String
    let x: CGFloat
    let size: CGFloat
    let duration: Double
    let delay: Double
    let sway: CGFloat

    static let all: [SplashFloater] = [
        SplashFloater(id: 0, emoji: "💗", x: 0.10, size: 22, duration: 7.0, delay: 0.0, sway: 14),
        SplashFloater(id: 1, emoji: "⭐", x: 0.30, size: 18, duration: 8.5, delay: 2.2, sway: -12),
        SplashFloater(id: 2, emoji: "🍓", x: 0.52, size: 20, duration: 9.0, delay: 4.0, sway: 10),
        SplashFloater(id: 3, emoji: "💛", x: 0.72, size: 18, duration: 7.5, delay: 1.1, sway: -16),
        SplashFloater(id: 4, emoji: "💗", x: 0.90, size: 24, duration: 8.0, delay: 3.1, sway: 12),
        SplashFloater(id: 5, emoji: "🧈", x: 0.40, size: 16, duration: 10.0, delay: 5.5, sway: -10),
    ]
}

struct FloaterView: View {
    let item: SplashFloater
    let height: CGFloat
    @State private var risen = false
    @State private var swung = false

    var body: some View {
        Text(item.emoji)
            .font(.system(size: item.size))
            .opacity(risen ? 0 : 0.9)
            .offset(x: swung ? item.sway : -item.sway,
                    y: risen ? -height * 0.62 : height * 0.56)
            .onAppear {
                withAnimation(.linear(duration: item.duration)
                    .repeatForever(autoreverses: false)
                    .delay(item.delay)) {
                    risen = true
                }
                withAnimation(.easeInOut(duration: 1.8).repeatForever(autoreverses: true)) {
                    swung = true
                }
            }
    }
}

struct PauseCard: View {
    @EnvironmentObject var store: GameStore
    let onResume: () -> Void
    let onModes: () -> Void
    let onRestart: () -> Void
    let onMap: () -> Void
    let onShop: () -> Void
    let onBoard: () -> Void
    let onMute: () -> Void

    var body: some View {
        ModalCard {
            ModalTitle(emoji: "☕", title: "Take a Break!")
            Text("Your pancake tower is waiting warmly on the plate.")
                .font(.bubbly(15, .medium))
                .foregroundColor(Palette.cocoaSoft)
                .multilineTextAlignment(.center)
                .padding(.top, 6)
                .padding(.bottom, 14)
            HStack(alignment: .top, spacing: 0) {
                tile("🗺️", "Journey", 0xD5F5FF, 0x8BD8FA, onMap)
                tile("🛍️", "Shop", 0xFFF3BF, 0xFFD670, onShop)
                tile("🏆", "Trophies", 0xFFE8A3, 0xFFB84D, onBoard)
                tile(store.save.muted ? "🔇" : "🔊", store.save.muted ? "Sound off" : "Sound on",
                     0xFFFDF5, 0xFFE9D6, onMute)
            }
            .padding(.bottom, 18)
            VStack(spacing: 15) {
                Button("RESUME ▶", action: onResume)
                    .buttonStyle(ChunkyButtonStyle(kind: .pink))
                Button("CHANGE MODE 🎮", action: onModes)
                    .buttonStyle(ChunkyButtonStyle(kind: .sky))
                Button("RESTART ↻", action: onRestart)
                    .buttonStyle(ChunkyButtonStyle(kind: .mint))
            }
            .padding(.bottom, 5)
        }
    }

    private func tile(_ emoji: String, _ label: String, _ top: UInt32, _ bottom: UInt32,
                      _ action: @escaping () -> Void) -> some View {
        VStack(spacing: 5) {
            ChipButton(emoji: emoji, label: label, top: top, bottom: bottom, action: action)
            Text(label)
                .font(.bubbly(12, .heavy))
                .foregroundColor(Palette.cocoaSoft)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
    }
}

struct GameOverCard: View {
    let result: GameResult
    let onRetry: () -> Void

    var body: some View {
        ModalCard {
            ModalTitle(emoji: "🍓", title: "Yummy Stack!")
            Text(result.message)
                .font(.bubbly(15, .medium))
                .foregroundColor(Palette.cocoaSoft)
                .multilineTextAlignment(.center)
                .padding(.top, 6)
                .padding(.bottom, 16)
            HStack(spacing: 10) {
                StatBox(label: "Pancakes", value: "\(result.pancakes)", tint: 0xFFEAF2)
                StatBox(label: "Earned", value: "+\(result.earned) ⭐", tint: 0xFFF2C4)
            }
            .padding(.bottom, 10)
            StatBox(label: "Personal Best", value: "\(result.best) pancakes", tint: 0xE3F9F1)
                .padding(.bottom, 16)
            Button("STACK AGAIN!", action: onRetry)
                .buttonStyle(ChunkyButtonStyle(kind: .pink))
                .padding(.bottom, 5)
        }
    }
}

struct ModesCard: View {
    @EnvironmentObject var store: GameStore
    let onPlay: () -> Void

    private let columns = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]

    var body: some View {
        ModalCard(wide: true) {
            ModalTitle(emoji: "🎮", title: "Choose a Mode", emojiSize: 38, titleSize: 23)
            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(GameMode.allCases) { mode in
                    Button {
                        Sound.shared.click()
                        store.mode = mode
                    } label: {
                        TileCard(active: store.mode == mode) {
                            VStack(spacing: 3) {
                                Text(mode.icon).font(.system(size: 26))
                                Text(mode.title)
                                    .font(.bubbly(13, .heavy))
                                    .foregroundColor(Palette.cocoa)
                                Text(mode.blurb)
                                    .font(.bubbly(10, .medium))
                                    .foregroundColor(Palette.cocoaSoft)
                                    .multilineTextAlignment(.center)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.top, 10)
            .padding(.bottom, 14)
            Button("PLAY!", action: onPlay)
                .buttonStyle(ChunkyButtonStyle(kind: .mint, fontSize: 18, verticalPadding: 10))
                .padding(.bottom, 5)
        }
    }
}

struct ShopCard: View {
    @EnvironmentObject var store: GameStore
    let onClose: () -> Void

    private enum Tab: String, CaseIterable, Identifiable {
        case flavors, decor, boosts
        var id: String { rawValue }
        var label: String {
            switch self {
            case .flavors: return "🥞 Flavors"
            case .decor: return "🎈 Decor"
            case .boosts: return "✨ Boosts"
            }
        }
    }

    @State private var tab: Tab = .flavors
    private let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    var body: some View {
        ModalCard(wide: true) {
            HStack {
                Text("🛍️ Star Shop")
                    .font(.bubbly(24, .heavy))
                    .foregroundColor(Palette.cocoa)
                Spacer()
                Text("⭐ \(store.save.stars)")
                    .font(.bubbly(15, .heavy))
                    .foregroundColor(Color(hex: 0x8A520D))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Color(hex: 0xFFF2C4)))
                    .overlay(Capsule().stroke(Color.white, lineWidth: 2))
            }

            HStack(spacing: 6) {
                ForEach(Tab.allCases) { item in
                    Button {
                        Sound.shared.click()
                        tab = item
                    } label: {
                        Text(item.label)
                            .font(.bubbly(12, .heavy))
                            .foregroundColor(tab == item ? Palette.berry : Color(hex: 0x8C6349))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(tab == item ? Color.white : Color.clear)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(4)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(hex: 0xF6E9DA)))
            .padding(.vertical, 10)

            ScrollView {
                LazyVGrid(columns: columns, spacing: 10) {
                    switch tab {
                    case .flavors: flavorTiles
                    case .decor: decorTiles
                    case .boosts: boostTiles
                    }
                }
                .padding(2)
            }
            .frame(maxHeight: 290)
            .padding(.bottom, 14)

            Button("BACK TO KITCHEN", action: onClose)
                .buttonStyle(ChunkyButtonStyle(kind: .mint, fontSize: 18, verticalPadding: 10))
                .padding(.bottom, 5)
        }
    }

    private func play(_ result: ShopResult) {
        switch result {
        case .bought:
            Sound.shared.levelUp()
            store.starPulse += 1
        case .equipped, .alreadyOwned:
            Sound.shared.click()
        case .tooPoor:
            Sound.shared.tumble()
        }
    }

    private var flavorTiles: some View {
        ForEach(PancakeFlavor.all) { flavor in
            let owned = store.save.unlockedFlavors.contains(flavor.id)
            let active = store.save.activeFlavor == flavor.id
            Button {
                play(store.save.chooseFlavor(flavor))
            } label: {
                TileCard(active: active) {
                    VStack(spacing: 4) {
                        Image(flavor.spriteName)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 68, height: 40)
                        Text(flavor.name)
                            .font(.bubbly(13, .heavy))
                            .foregroundColor(Palette.cocoa)
                        PriceTag(text: active ? "Using ✓" : (owned ? "Equip" : "\(flavor.cost) ⭐"), owned: owned)
                    }
                }
            }
            .buttonStyle(.plain)
        }
    }

    private var decorTiles: some View {
        ForEach(DecorItem.all) { item in
            let owned = store.save.unlockedDecor.contains(item.id)
            Button {
                play(store.save.buyDecor(item))
            } label: {
                TileCard(active: owned) {
                    VStack(spacing: 4) {
                        Text(item.emoji).font(.system(size: 32))
                        Text(item.name)
                            .font(.bubbly(13, .heavy))
                            .foregroundColor(Palette.cocoa)
                        Text(item.blurb)
                            .font(.bubbly(10, .medium))
                            .foregroundColor(Palette.cocoaSoft)
                        PriceTag(text: owned ? "Active ✓" : "\(item.cost) ⭐", owned: owned)
                    }
                }
            }
            .buttonStyle(.plain)
        }
    }

    private var boostTiles: some View {
        ForEach(PowerUp.all) { item in
            Button {
                play(store.save.buyPowerUp(item))
            } label: {
                TileCard {
                    VStack(spacing: 4) {
                        Text(item.emoji).font(.system(size: 32))
                        Text(item.name)
                            .font(.bubbly(13, .heavy))
                            .foregroundColor(Palette.cocoa)
                        Text(item.blurb)
                            .font(.bubbly(10, .medium))
                            .foregroundColor(Palette.cocoaSoft)
                        PriceTag(text: "\(item.cost) ⭐ (\(store.save.ownedLabel(item)))")
                    }
                }
            }
            .buttonStyle(.plain)
        }
    }
}

struct MapCard: View {
    @EnvironmentObject var store: GameStore
    let onOpen: (Int) -> Void
    let onClose: () -> Void

    var body: some View {
        ModalCard(wide: true) {
            ModalTitle(emoji: "🗺️", title: "Breakfast Journey", emojiSize: 40, titleSize: 23)
            Text("Stack tall to feed every hungry friend on the path!")
                .font(.bubbly(13, .medium))
                .foregroundColor(Palette.cocoaSoft)
                .multilineTextAlignment(.center)
                .padding(.top, 2)
                .padding(.bottom, 6)

            ScrollView {
                VStack(spacing: 8) {
                    ForEach(0..<StoryCustomer.all.count, id: \.self) { idx in
                        row(idx)
                    }
                }
                .padding(.horizontal, 2)
                .padding(.vertical, 4)
            }
            .frame(maxHeight: 330)
            .padding(.bottom, 14)

            Button("KEEP STACKING!", action: onClose)
                .buttonStyle(ChunkyButtonStyle(kind: .mint, fontSize: 18, verticalPadding: 10))
                .padding(.bottom, 5)
        }
    }

    private func row(_ idx: Int) -> some View {
        let customer = StoryCustomer.all[idx]
        let cleared = store.save.storyCleared.contains(customer.id)
        let current = idx == store.customerIdx
        let locked = !cleared && !current && idx > store.customerIdx

        var fill = Color.white
        var border = Palette.sand
        if cleared {
            fill = Color(hex: 0xEDFAF3)
            border = Color(hex: 0x7ED8B2)
        } else if current {
            fill = Color(hex: 0xFFF0F6)
            border = Color(hex: 0xFF7DA8)
        } else if locked {
            fill = Color(hex: 0xFAF5EE)
        }

        return Button {
            Sound.shared.click()
            onOpen(idx)
        } label: {
            HStack(spacing: 10) {
                Text(customer.emoji)
                    .font(.system(size: 22))
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Color(hex: 0xFFF8E6)))
                    .overlay(Circle().stroke(Color.white, lineWidth: 2))
                VStack(alignment: .leading, spacing: 2) {
                    Text(customer.title)
                        .font(.bubbly(13, .heavy))
                        .foregroundColor(Palette.cocoa)
                    Text(customer.story)
                        .font(.bubbly(11, .medium))
                        .foregroundColor(Palette.cocoaSoft)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                PriceTag(text: cleared ? "Done ✓" : "\(customer.target) 🥞", owned: cleared)
            }
            .padding(.vertical, 8)
            .padding(.horizontal, 10)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(fill))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(border, lineWidth: 2.5))
            .opacity(locked ? 0.6 : 1)
        }
        .buttonStyle(.plain)
    }
}

struct StoryCard: View {
    let index: Int
    let onPlay: () -> Void
    let onBack: () -> Void

    var body: some View {
        let customer = StoryCustomer.all[min(max(0, index), StoryCustomer.all.count - 1)]
        return ModalCard(wide: true) {
            ModalTitle(emoji: customer.emoji, title: customer.title, emojiSize: 48, titleSize: 22)
            Text("Order: \(customer.target) pancakes · Reward: +\(customer.bonus) ⭐")
                .font(.bubbly(12, .heavy))
                .foregroundColor(Palette.berry)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 5) {
                ForEach(0..<customer.beats.count, id: \.self) { i in
                    Text(customer.beats[i])
                        .font(.bubbly(12, .medium))
                        .foregroundColor(Palette.cocoa)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 10)
            .padding(.horizontal, 12)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(hex: 0xFFF9EC)))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(Color(hex: 0xEBC79B), style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
            )
            .padding(.top, 8)
            .padding(.bottom, 12)

            VStack(spacing: 14) {
                Button("COOK FOR FRIEND! ▶", action: onPlay)
                    .buttonStyle(ChunkyButtonStyle(kind: .pink, fontSize: 19, verticalPadding: 11))
                Button("← Back to Map", action: onBack)
                    .buttonStyle(ChunkyButtonStyle(kind: .cream, fontSize: 18, verticalPadding: 10))
            }
            .padding(.bottom, 5)
        }
    }
}

struct BoardCard: View {
    @EnvironmentObject var store: GameStore
    let onClose: () -> Void

    @State private var name = ""

    var body: some View {
        ModalCard(wide: true) {
            ModalTitle(emoji: "🏆", title: "Top Pancake Stackers", emojiSize: 40, titleSize: 23)

            TextField("Your cute nickname!", text: $name)
                .font(.bubbly(14, .semibold))
                .foregroundColor(Palette.cocoa)
                .multilineTextAlignment(.center)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .padding(.vertical, 8)
                .padding(.horizontal, 12)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Palette.sand, lineWidth: 2))
                .padding(.top, 8)
                .onChange(of: name) { _, newValue in
                    if newValue.count > 16 {
                        name = String(newValue.prefix(16))
                    } else {
                        store.setPlayerName(newValue)
                    }
                }

            ScrollView {
                VStack(spacing: 6) {
                    let rows = Board.rows(playerName: store.save.playerName, best: store.save.best)
                    ForEach(0..<rows.count, id: \.self) { i in
                        boardRow(rows[i], place: i)
                    }
                }
                .padding(2)
            }
            .frame(maxHeight: 250)
            .padding(.top, 8)
            .padding(.bottom, 12)

            Button("BACK TO KITCHEN", action: onClose)
                .buttonStyle(ChunkyButtonStyle(kind: .mint, fontSize: 18, verticalPadding: 10))
                .padding(.bottom, 5)
        }
        .onAppear {
            name = store.save.playerName
        }
    }

    private func medal(_ place: Int) -> String {
        switch place {
        case 0: return "🥇"
        case 1: return "🥈"
        case 2: return "🥉"
        default: return "\(place + 1)"
        }
    }

    private func boardRow(_ row: BoardRow, place: Int) -> some View {
        HStack(spacing: 8) {
            Text(medal(place))
                .font(.bubbly(14, .heavy))
                .frame(width: 26)
            Text(row.avatar).font(.system(size: 18))
            Text(row.name)
                .font(.bubbly(13, .heavy))
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text("\(row.score) 🥞")
                .font(.bubbly(12, .heavy))
                .foregroundColor(Color(hex: 0x8A520D))
                .padding(.horizontal, 8)
                .padding(.vertical, 2)
                .background(Capsule().fill(Color(hex: 0xFFF2C4)))
        }
        .foregroundColor(Palette.cocoa)
        .padding(.vertical, 6)
        .padding(.horizontal, 10)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(row.isMe ? Color(hex: 0xFFF0F6) : Color.white)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(row.isMe ? Color(hex: 0xFF7DA8) : Palette.sand, lineWidth: 2)
        )
    }
}
