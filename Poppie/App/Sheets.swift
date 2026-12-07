import AVKit
import SwiftUI

/// Shared frame for the panels that slide up over the game.
struct SheetFrame<Content: View>: View {
    var title: String
    @ViewBuilder var content: Content
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                content.padding(16).frame(maxWidth: 640).frame(maxWidth: .infinity)
            }
            .background(Color(hex: "#0b1020").ignoresSafeArea())
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}

struct StorySheet: View {
    @EnvironmentObject var model: GameModel
    @Environment(\.dismiss) private var dismiss
    @State private var world = 0

    var body: some View {
        let p = model.profile
        SheetFrame(title: "Story · \(p.totalStars()) / \(GameData.levels.count * 3) ★") {
            VStack(spacing: 14) {
                HStack(spacing: 6) {
                    ForEach(0..<GameData.worlds.count, id: \.self) { w in
                        Button("\(w + 1)") { world = w }
                            .buttonStyle(PillButton(filled: w == world, color: w == world ? Color(hex: GameData.theme(GameData.worlds[w].theme).accent) : .white))
                            .frame(maxWidth: .infinity)
                            .disabled(!p.levelOpen(w * 6))
                            .opacity(p.levelOpen(w * 6) ? 1 : 0.35)
                            .accessibilityLabel("World \(w + 1): \(GameData.worlds[w].name)")
                    }
                }
                let w = GameData.worlds[world]
                VStack(spacing: 4) {
                    Text(w.name).font(rounded(26, .heavy)).foregroundStyle(Color(hex: GameData.theme(w.theme).accent))
                    Text(w.intro).font(rounded(14, .medium)).foregroundStyle(Color(hex: "#cbd5e1")).multilineTextAlignment(.center)
                    Text(p.data.themes.contains(w.theme) ? "Finish this world for +30 ⚡" : "Finish this world to win the \(GameData.theme(w.theme).label) theme")
                        .font(rounded(12, .bold)).foregroundStyle(Color(hex: "#facc15"))
                }
                ForEach(0..<6, id: \.self) { k in
                    let i = world * 6 + k, lv = GameData.levels[i], open = p.levelOpen(i), st = p.stars(i)
                    Button {
                        dismiss()
                        model.startStory(i)
                    } label: {
                        HStack(spacing: 12) {
                            Text(GameData.levelName(i)).font(rounded(17, .heavy)).foregroundStyle(open ? .white : Color(hex: "#64748b")).frame(width: 44)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(lv.title + (k == 5 ? " · Boss" : "")).font(rounded(16, .bold)).foregroundStyle(open ? .white : Color(hex: "#64748b"))
                                Text(open ? GameData.goalText(lv, star: min(2, st)) : "Clear \(GameData.levelName(i - 1)) to open").font(rounded(12, .medium)).foregroundStyle(Color(hex: "#94a3b8")).multilineTextAlignment(.leading)
                            }
                            Spacer(minLength: 6)
                            Text(open ? String(repeating: "★", count: st) + String(repeating: "☆", count: 3 - st) : "🔒").font(rounded(16, .bold)).foregroundStyle(Color(hex: "#facc15"))
                        }
                        .padding(12).frame(maxWidth: .infinity, alignment: .leading).card(14)
                    }
                    .buttonStyle(.plain)
                    .disabled(!open)
                    .accessibilityLabel("Level \(GameData.levelName(i)), \(lv.title), \(open ? "\(st) of 3 stars" : "locked")")
                }
            }
        }
        .onAppear { world = min(GameData.worlds.count - 1, p.nextLevel() / 6) }
    }
}

struct VaultSheet: View {
    @EnvironmentObject var model: GameModel
    @State private var tab = 0 // 0 themes, then outfit, skin, pop

    private let grid = [GridItem(.adaptive(minimum: 150), spacing: 10)]

    var body: some View {
        let p = model.profile
        SheetFrame(title: "Vault · \(grouped(p.data.sparks)) ⚡") {
            VStack(spacing: 14) {
                HStack(spacing: 6) {
                    ForEach(Array(["Themes", "Poppie", "Orbs", "Pops"].enumerated()), id: \.offset) { i, name in
                        Button(name) { tab = i }.buttonStyle(PillButton(filled: i == tab, color: i == tab ? model.accent : .white)).frame(maxWidth: .infinity)
                    }
                }
                LazyVGrid(columns: grid, spacing: 10) {
                    if tab == 0 {
                        ForEach(GameData.themes, id: \.id) { t in
                            let owned = p.data.themes.contains(t.id), on = p.data.theme == t.id
                            item(label: t.label, note: on ? "In use" : owned ? "Owned · tap to use" : "\(t.cost) ⚡ · or \(t.win.replacingOccurrences(of: "Win: ", with: "earn "))", on: on, locked: !owned) {
                                HStack(spacing: 5) { ForEach(t.colors, id: \.self) { c in Circle().fill(Color(hex: c)).frame(width: 22, height: 22) } }.frame(height: 64)
                            } action: {
                                if p.chooseTheme(t.id) { model.applySettings(); model.save() } else { model.say("\(t.cost - p.data.sparks) more ⚡ needed for \(t.label)") }
                            }
                        }
                    } else {
                        let kind = ItemKind.allCases[tab - 1]
                        ForEach(GameData.items[kind]!, id: \.id) { it in
                            let owned = p.owns(kind, it.id), on = p.equipped(kind) == it.id
                            item(label: it.label, note: on ? "In use" : owned ? "Owned · tap to use" : "\(it.cost) ⚡", on: on, locked: !owned) {
                                preview(kind, it.id).frame(height: 64)
                            } action: {
                                if p.choose(kind, it.id) { model.applySettings(); model.save() } else { model.say("\(it.cost - p.data.sparks) more ⚡ needed for \(it.label)") }
                            }
                        }
                    }
                }
                Text("Sparks come from playing: every round, mission, story star and daily reward pays some.")
                    .font(rounded(12, .medium)).foregroundStyle(Color(hex: "#94a3b8")).multilineTextAlignment(.center)
            }
            .id(model.revision)
        }
    }

    private func item<Art: View>(label: String, note: String, on: Bool, locked: Bool, @ViewBuilder art: () -> Art, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                art()
                Text(label).font(rounded(15, .heavy)).foregroundStyle(.white)
                Text(note).font(rounded(11, .semibold)).foregroundStyle(Color(hex: on ? "#4ade80" : locked ? "#facc15" : "#94a3b8")).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.8)
            }
            .padding(10).frame(maxWidth: .infinity, minHeight: 138)
            .card(14)
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(on ? model.accent : .clear, lineWidth: 2))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(label). \(note)")
    }

    @ViewBuilder
    private func preview(_ kind: ItemKind, _ id: String) -> some View {
        let hex = model.theme.accent
        switch kind {
        case .outfit:
            MascotView(mood: .idle, outfit: id, hex: hex, still: true).frame(width: 84, height: 84)
        case .skin:
            Canvas { ctx, size in Painter.stampOrb(ctx, hex, size.width / 2, size.height / 2, 22, skin: id) }
        case .pop:
            Text(["sparks": "✨", "confetti": "🎊", "hearts": "💖", "fireworks": "🎆"][id] ?? "✨").font(.system(size: 38))
        }
    }
}

struct BadgesSheet: View {
    @EnvironmentObject var model: GameModel

    var body: some View {
        let have = model.profile.data.badges
        SheetFrame(title: "Badges · \(have.count) / \(GameData.badges.count)") {
            VStack(spacing: 8) {
                Button { model.showAchievements() } label: {
                    Label(model.online ? "Achievements on Game Center" : "Sign in to Game Center for achievements", systemImage: "rosette").frame(maxWidth: .infinity)
                }
                .buttonStyle(PillButton(color: Color(hex: "#facc15")))
                ForEach(GameData.badges, id: \.id) { b in
                    let got = have.contains(b.id)
                    HStack(spacing: 12) {
                        Text(got ? "🏅" : "🔒").font(.system(size: 26))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(b.label).font(rounded(16, .heavy)).foregroundStyle(got ? .white : Color(hex: "#94a3b8"))
                            Text(b.desc).font(rounded(13, .medium)).foregroundStyle(Color(hex: "#94a3b8"))
                            if let t = GameData.themes.first(where: { $0.badge == b.id }) {
                                Text("Wins the \(t.label) theme").font(rounded(11, .bold)).foregroundStyle(Color(hex: "#facc15"))
                            }
                        }
                        Spacer()
                    }
                    .padding(12).card(14)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}

struct BoardsSheet: View {
    @EnvironmentObject var model: GameModel
    @State private var mode = ModeID.arcade

    var body: some View {
        SheetFrame(title: "Leaderboards") {
            VStack(spacing: 12) {
                HStack(spacing: 5) {
                    ForEach(GameData.boardModes, id: \.self) { m in
                        Button(GameData.modes[m]!.label) { mode = m }.buttonStyle(PillButton(filled: m == mode, color: m == mode ? model.accent : .white)).frame(maxWidth: .infinity)
                    }
                }
                Button { model.showWorldBoard(mode) } label: {
                    Label(model.online ? "World ranking on Game Center" : "Sign in to Game Center for world rankings", systemImage: "globe").frame(maxWidth: .infinity)
                }
                .buttonStyle(PillButton(color: Color(hex: "#facc15")))
                let list = model.profile.board(mode)
                if list.isEmpty {
                    Text(mode == .daily ? "No Daily scores yet today." : "No scores yet. Play a \(GameData.modes[mode]!.label) round to set one.")
                        .font(rounded(14, .medium)).foregroundStyle(Color(hex: "#94a3b8")).padding(.top, 30)
                }
                ForEach(Array(list.enumerated()), id: \.offset) { i, e in
                    HStack {
                        Text("#\(i + 1)").font(rounded(15, .heavy)).foregroundStyle(Color(hex: i == 0 ? "#facc15" : "#94a3b8")).frame(width: 38, alignment: .leading)
                        Text(e.name).font(rounded(15, .bold)).foregroundStyle(.white).lineLimit(1)
                        Spacer()
                        Text("\(e.accuracy)% · \(e.streak) streak").font(rounded(12, .medium)).foregroundStyle(Color(hex: "#94a3b8"))
                        Text(grouped(e.score)).font(rounded(17, .heavy)).foregroundStyle(Color(hex: "#f472b6")).frame(minWidth: 62, alignment: .trailing)
                    }
                    .padding(.horizontal, 12).padding(.vertical, 10).card(12)
                    .accessibilityElement(children: .combine)
                }
                Text("These are the scores on this device. The Daily board starts fresh each day. Game Center ranks your best against everyone.")
                    .font(rounded(12, .medium)).foregroundStyle(Color(hex: "#64748b")).multilineTextAlignment(.center)
            }
        }
        .onAppear { mode = GameData.boardModes.contains(model.mode) ? model.mode : .arcade }
    }
}

struct HelpSheet: View {
    private let rows: [(String, String)] = [
        ("Pop", "Tap each orb before its ring runs out. Hit the white center for a bullseye worth half as much again."),
        ("Combo", "Every three pops in a row raises your multiplier, up to ×5. A miss or an escaped orb resets it."),
        ("Fever", "Pops fill the Fever bar. When it is full you get double points and three orbs at once."),
        ("Gold · Ice · Splitter", "Gold adds two seconds (a life in Survival). Ice slows everything. A Splitter breaks into three minis: pop all three for a Clean Sweep."),
        ("Flipper", "Red and spiked, then green and safe, and back again. Only tap it on green."),
        ("Fuse", "The one orb you must tap: leave a lit Fuse and it blows, costing points and time."),
        ("Traps", "Never tap these. Bomb: points and time. Poison: drains Fever. Ink: blots the stage. Thief: takes a tenth of your score."),
        ("Boss", "Takes three hits, then drops a prize. Tap the prize before its ring runs out. Some Bosses split, some bring fakes with broken rings, some are circled by bombs."),
        ("Survival", "No clock, three lives. Choose a perk every 15 pops."),
        ("Race", "Run against three rivals to 3,000 points. Orange ? orbs hand you a random power-up: freeze, ink, rob or zap your rivals, or shield and double yourself. They will do the same to you."),
        ("Duel", "Two players on one device, first to 1,500. Each of you takes half the screen. Pop ? orbs to ink, shrink, freeze or bomb the other side."),
        ("Sparks ⚡", "Earned every round and spent in the Vault on themes, hats, orb skins and pop effects."),
        ("Challenge codes", "After a round, share your code. A friend who enters it plays the exact same orbs and tries to beat your score."),
        ("Round clips", "Each round is saved as a short video you can share from the Share screen. It holds the first minute and is replaced when you play again. Turn clips off on the home screen if the game ever stutters."),
        ("Game Center", "Sign in to Game Center to rank your best scores against everyone and to keep your badges as achievements.")
    ]

    var body: some View {
        SheetFrame(title: "How to play") {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(rows, id: \.0) { row in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(row.0).font(rounded(16, .heavy)).foregroundStyle(.white)
                        Text(row.1).font(rounded(14, .medium)).foregroundStyle(Color(hex: "#cbd5e1")).fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12).card(14)
                }
            }
        }
    }
}

/// The picture that gets shared: score, stats and the challenge code.
struct ScoreCard: View {
    var s: RoundSummary
    var name: String
    var theme: ThemeDef
    var outfit: String
    var tall: Bool

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: "#0b1020"), Color(hex: "#1b1035")], startPoint: .topLeading, endPoint: .bottomTrailing)
            Canvas { ctx, size in
                var glow = ctx
                glow.blendMode = .plusLighter
                let spots: [(Double, Double)] = [(0.15, 0.12), (0.9, 0.2), (0.8, 0.85), (0.1, 0.75)]
                for (i, c) in theme.colors.enumerated() where i < spots.count {
                    let x = spots[i].0 * size.width, y = spots[i].1 * size.height, r = size.width * 0.55
                    glow.fill(circle(x, y, r), with: .radialGradient(Gradient(colors: [Color(hex: c, alpha: 0.35), Color(hex: c, alpha: 0)]), center: CGPoint(x, y), startRadius: 0, endRadius: r))
                }
                var faint = ctx
                faint.opacity = 0.16
                for i in 0..<9 {
                    let d = Double(i)
                    Painter.stampOrb(faint, theme.colors[i % theme.colors.count], sr(d + 20) * size.width, sr(d + 40) * size.height, 9 + sr(d) * 17, skin: "glass")
                }
            }
            VStack(spacing: 10) {
                Canvas { ctx, size in
                    Mascot.draw(ctx, x: size.width / 2, y: size.height * 0.6, R: size.width * 0.27, t: 1, mood: .happy, outfit: outfit, hex: theme.accent, still: true)
                }
                .frame(width: 112, height: 112)
                Text("POPPIE").font(rounded(22, .heavy)).foregroundStyle(Color(hex: theme.accent))
                Text("\(name) · \(s.label)").font(rounded(12, .semibold)).foregroundStyle(Color(hex: "#cbd5e1")).lineLimit(1)
                Text(grouped(s.score)).font(rounded(58, .heavy)).foregroundStyle(.white).shadow(color: Color(hex: theme.accent), radius: 12).minimumScaleFactor(0.5).lineLimit(1)
                HStack(spacing: 10) {
                    stat("Pops", "\(s.hits)"); stat("Accuracy", "\(s.accuracy)%"); stat("Best streak", "\(s.bestStreak)")
                }
                if !s.code.isEmpty {
                    Text("Think you can beat me? Play my code:").font(rounded(10.5, .semibold)).foregroundStyle(Color(hex: "#fdba74")).padding(.top, 8)
                    Text(s.code).font(.system(size: 18, weight: .bold, design: .monospaced)).foregroundStyle(.white)
                        .padding(.horizontal, 22).padding(.vertical, 8)
                        .background(RoundedRectangle(cornerRadius: 8).fill(Color(hex: "#fdba74").opacity(0.14)))
                }
                Text("A TINY BIRD, BIG DREAMS GAME").font(rounded(7.5, .semibold)).foregroundStyle(Color(hex: "#64748b")).padding(.top, tall ? 26 : 6)
            }
            .padding(.horizontal, 20)
        }
        .frame(width: 360, height: tall ? 640 : 450)
    }

    private func stat(_ k: String, _ v: String) -> some View {
        VStack(spacing: 2) {
            Text(k).font(rounded(9, .semibold)).foregroundStyle(Color(hex: "#94a3b8"))
            Text(v).font(rounded(17, .heavy)).foregroundStyle(.white)
        }
        .frame(width: 72, height: 44)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.08)))
    }
}

/// The round clip, playing silently on a loop.
struct ClipPlayer: View {
    let url: URL
    @State private var player: AVQueuePlayer?
    @State private var looper: AVPlayerLooper?

    var body: some View {
        ZStack {
            Color.black
            if let player { VideoPlayer(player: player) }
        }
        .onAppear {
            let queue = AVQueuePlayer()
            queue.isMuted = true
            looper = AVPlayerLooper(player: queue, templateItem: AVPlayerItem(url: url))
            player = queue
            queue.play()
        }
        .onDisappear { player?.pause() }
    }
}

struct ShareSheet: View {
    @EnvironmentObject var model: GameModel
    @State private var tab = 0 // 0 post, 1 story, 2 clip
    @State private var image: UIImage?

    private var tall: Bool { tab == 1 }

    var body: some View {
        SheetFrame(title: "Share your score") {
            if let s = model.summary {
                VStack(spacing: 14) {
                    HStack(spacing: 6) {
                        Button("Post") { tab = 0 }.buttonStyle(PillButton(filled: tab == 0, color: tab == 0 ? model.accent : .white))
                        Button("Story") { tab = 1 }.buttonStyle(PillButton(filled: tab == 1, color: tab == 1 ? model.accent : .white))
                        if model.clip != nil || model.clipBusy {
                            Button("Clip") { tab = 2 }.buttonStyle(PillButton(filled: tab == 2, color: tab == 2 ? model.accent : .white))
                        }
                    }
                    if tab == 2 {
                        clipPart(s)
                    } else {
                        card(s)
                            .scaleEffect(tall ? 0.62 : 0.8)
                            .frame(width: 360 * (tall ? 0.62 : 0.8), height: (tall ? 640 : 450) * (tall ? 0.62 : 0.8))
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                            .shadow(color: .black.opacity(0.5), radius: 14, y: 8)
                            .accessibilityLabel("Score card: \(model.shareCaption(s))")
                        if let ui = image {
                            ShareLink(item: Image(uiImage: ui), message: Text(model.shareCaption(s)), preview: SharePreview("Poppie score", image: Image(uiImage: ui))) {
                                Label("Share", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity)
                            }
                            .buttonStyle(BigButton())
                        }
                    }
                    if !s.code.isEmpty {
                        HStack {
                            Text(s.code).font(.system(size: 18, weight: .bold, design: .monospaced)).foregroundStyle(.white)
                                .padding(.horizontal, 14).frame(minHeight: 40).background(RoundedRectangle(cornerRadius: 11).fill(Color.black.opacity(0.4)))
                                .textSelection(.enabled)
                            Button("Copy code") { UIPasteboard.general.string = s.code; model.say("Code copied") }.buttonStyle(PillButton())
                        }
                        Text("Send the code, the picture or the clip. Your friend types the code under “Have a code?” and plays the exact same orbs.")
                            .font(rounded(13, .medium)).foregroundStyle(Color(hex: "#94a3b8")).multilineTextAlignment(.center)
                    }
                    HStack(spacing: 6) {
                        Button("Copy caption") { UIPasteboard.general.string = model.shareCaption(s); model.say("Caption copied") }.buttonStyle(PillButton())
                        Button(model.clipsLabel) { model.toggleClips() }.buttonStyle(PillButton())
                    }
                }
                .onAppear { render(s) }
                .onChange(of: tab) { _, _ in if tab != 2 { render(s) } }
                .onChange(of: model.clip) { _, url in if url == nil && !model.clipBusy && tab == 2 { tab = 0 } }
            } else {
                Text("Play a round first, then come back to share it.").font(rounded(15, .medium)).foregroundStyle(Color(hex: "#94a3b8")).padding(.top, 40)
            }
        }
    }

    @ViewBuilder
    private func clipPart(_ s: RoundSummary) -> some View {
        if let url = model.clip {
            let wide = model.engine.width / max(1, model.engine.height)
            ClipPlayer(url: url)
                .aspectRatio(wide, contentMode: .fit)
                .frame(maxHeight: 400)
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .shadow(color: .black.opacity(0.5), radius: 14, y: 8)
                .id(url)
                .accessibilityLabel("Video of your round")
            ShareLink(item: url, message: Text(model.shareCaption(s)), preview: SharePreview("Poppie clip")) {
                Label("Share clip", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity)
            }
            .buttonStyle(BigButton())
        } else {
            Text("Saving clip…").font(rounded(15, .medium)).foregroundStyle(Color(hex: "#94a3b8")).frame(height: 200)
        }
    }

    private func card(_ s: RoundSummary) -> ScoreCard {
        ScoreCard(s: s, name: model.profile.data.name, theme: model.theme, outfit: model.profile.equipped(.outfit), tall: tall)
    }

    private func render(_ s: RoundSummary) {
        let renderer = ImageRenderer(content: card(s))
        renderer.scale = 3 // 1080 pixels wide
        image = renderer.uiImage
    }
}
