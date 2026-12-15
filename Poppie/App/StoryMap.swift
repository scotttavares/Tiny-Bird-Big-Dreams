import SwiftUI

/// One line of story for each level, in order: what Poppie finds there.
let storyBeats: [String] = [
    "The first sparks are still warm on the pavement. Scoop them up.",
    "The thief left a trail of perfect little targets. Show off.",
    "Rooftop to rooftop. Do not let a single one slip past.",
    "Golden sparks buy you time, and the thief is not far ahead.",
    "The thief has started leaving bombs behind. Rude.",
    "The Gatekeeper blocks the road out of the city. Knock three times.",

    "Night falls cold on the dunes. Use it.",
    "The sparks out here break apart when touched. Catch every piece.",
    "Something is hissing in the sand. Put it out, fast.",
    "The heat plays tricks. Everything feels twice as bright.",
    "An oasis at last. Do not drink, and do not touch the green ones.",
    "Two shapes on the ridge. The Twins never fight alone.",

    "Inside the machine, red means stop. Wait for green.",
    "The sparks are hiding in the small print.",
    "Someone has cut the lights.",
    "Nothing in here stays where you left it.",
    "The machine counts every wasted tap. Be exact.",
    "Three Bosses, and only one is real. Read the rings.",

    "The thief's helpers work this stretch. Keep your score close.",
    "Some orbs want speed and some want patience. Guess which is which.",
    "The grid speeds up. So must you.",
    "A trap on every square. Step lightly.",
    "A storm of Splitters rolls across the grid.",
    "The Warden keeps the last gate, with bombs for company.",

    "Down into the heat. Everything you have met is waiting.",
    "The last sparks are tiny, and well guarded.",
    "The thief has wired the floor. Defuse it.",
    "One long chain to the door. Do not drop it.",
    "Every trap the thief owns is in this room.",
    "The Spark Thief, at last. Take back what is Poppie's."
]

struct StorySheet: View {
    @EnvironmentObject var model: GameModel
    @Environment(\.dismiss) private var dismiss
    @State private var world = 0
    /// The level whose card is showing under the map.
    @State private var pick = 0

    var body: some View {
        let p = model.profile
        SheetFrame(title: "Story · \(p.totalStars()) / \(GameData.levels.count * 3) ★") {
            VStack(spacing: 12) {
                worldTabs
                let w = GameData.worlds[world]
                VStack(spacing: 4) {
                    Text(w.name).font(rounded(26, .heavy)).foregroundStyle(Color(hex: GameData.theme(w.theme).accent))
                    Text(w.intro).font(rounded(14, .medium)).foregroundStyle(Color(hex: "#cbd5e1")).multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                StoryMap(world: world, pick: $pick)
                levelCard
                Text(p.data.themes.contains(w.theme) ? "Beat this world's Boss for +30 ⚡" : "Beat this world's Boss to win the \(GameData.theme(w.theme).label) theme")
                    .font(rounded(12, .bold)).foregroundStyle(Color(hex: "#facc15"))
            }
        }
        .onAppear {
            pick = p.nextLevel()
            world = min(GameData.worlds.count - 1, pick / 6)
        }
    }

    private var worldTabs: some View {
        let p = model.profile
        return HStack(spacing: 6) {
            ForEach(0..<GameData.worlds.count, id: \.self) { w in
                let open = p.levelOpen(w * 6)
                let stars = (w * 6..<w * 6 + 6).reduce(0) { $0 + p.stars($1) }
                Button { go(w) } label: {
                    VStack(spacing: 1) {
                        Text(open ? "\(w + 1)" : "🔒").font(rounded(16, .heavy))
                        Text("\(stars)/18 ★").font(rounded(10, .semibold)).opacity(0.8)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(PillButton(filled: w == world, color: w == world ? Color(hex: GameData.theme(GameData.worlds[w].theme).accent) : .white))
                .disabled(!open)
                .opacity(open ? 1 : 0.4)
                .accessibilityLabel("World \(w + 1): \(GameData.worlds[w].name), \(stars) of 18 stars")
            }
        }
    }

    private func go(_ w: Int) {
        let p = model.profile
        world = w
        pick = (w * 6..<w * 6 + 6).first { p.levelOpen($0) && p.stars($0) == 0 } ?? w * 6
    }

    private var levelCard: some View {
        let p = model.profile
        let i = pick, lv = GameData.levels[i]
        let open = p.levelOpen(i), st = p.stars(i)
        return VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 8) {
                Text("\(GameData.levelName(i)) · \(lv.title)").font(rounded(20, .heavy)).foregroundStyle(.white).minimumScaleFactor(0.7).lineLimit(1)
                Spacer(minLength: 4)
                if i % 6 == 5 {
                    Text("BOSS").font(rounded(11, .heavy)).foregroundStyle(.white)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Capsule().fill(Color(hex: "#ef4444")))
                }
            }
            Text(storyBeats[i]).font(rounded(14, .medium)).italic().foregroundStyle(Color(hex: "#cbd5e1"))
                .fixedSize(horizontal: false, vertical: true)
            if open {
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(0..<3, id: \.self) { s in
                        HStack(spacing: 8) {
                            Text(String(repeating: "★", count: s + 1)).font(rounded(14, .heavy))
                                .foregroundStyle(Color(hex: st > s ? "#facc15" : "#64748b")).frame(width: 50, alignment: .leading)
                            Text(GameData.goalText(lv, star: s)).font(rounded(14, .semibold))
                                .foregroundStyle(st > s ? Color(hex: "#94a3b8") : .white)
                            Spacer(minLength: 4)
                            if st > s { Image(systemName: "checkmark.circle.fill").foregroundStyle(Color(hex: "#34d399")) }
                        }
                    }
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.black.opacity(0.3)))
                .accessibilityElement(children: .combine)
                if !lv.tip.isEmpty {
                    Text("Tip: \(lv.tip)").font(rounded(13, .medium)).foregroundStyle(Color(hex: "#94a3b8"))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Button(st > 0 ? "Play \(GameData.levelName(i)) again" : "Play \(GameData.levelName(i))") {
                    dismiss()
                    model.startStory(i)
                }
                .buttonStyle(BigButton())
                Text("One star clears the level and opens the next. Two and three ask for more in the same round.")
                    .font(rounded(11, .medium)).foregroundStyle(Color(hex: "#64748b")).fixedSize(horizontal: false, vertical: true)
            } else {
                Text("🔒 Earn a star on \(GameData.levelName(i - 1)) to open this level.")
                    .font(rounded(14, .semibold)).foregroundStyle(Color(hex: "#94a3b8"))
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(18)
    }
}

/// A world drawn as a trail: six stops climbing to the Boss, over that world's own scenery.
struct StoryMap: View {
    @EnvironmentObject var model: GameModel
    var world: Int
    @Binding var pick: Int

    private static let across: [Double] = [0.24, 0.6, 0.8, 0.44, 0.2, 0.5]

    var body: some View {
        let p = model.profile
        let w = GameData.worlds[world]
        let hex = GameData.theme(w.theme).accent
        let next = p.nextLevel()
        let done: [Bool] = (0..<6).map { p.stars(world * 6 + $0) > 0 }
        GeometryReader { geo in
            let W = Double(geo.size.width), H = Double(geo.size.height)
            let pts: [CGPoint] = (0..<6).map { k in CGPoint(StoryMap.across[k] * W, H - 66 - Double(k) * (H - 150) / 5) }
            ZStack {
                TimelineView(.animation(minimumInterval: 1.0 / 30)) { timeline in
                    let t = timeline.date.timeIntervalSinceReferenceDate
                    let painter = Painter(engine: model.engine, fx: model.fx, W: W, H: H, t: t, themeID: w.theme,
                                          skin: "classic", accent: Color(hex: hex))
                    Canvas { ctx, _ in
                        painter.drawBackdrop(ctx)
                        ctx.fill(box(0, 0, W, H), with: .color(.black.opacity(0.22)))
                        for k in 1..<6 {
                            let a = pts[k - 1], b = pts[k], mid = (a.y + b.y) / 2
                            let leg = Path { path in
                                path.move(to: a)
                                path.addCurve(to: b, control1: CGPoint(x: a.x, y: mid), control2: CGPoint(x: b.x, y: mid))
                            }
                            ctx.stroke(leg, with: .color(.black.opacity(0.4)), style: StrokeStyle(lineWidth: 11, lineCap: .round))
                            if done[k - 1] {
                                ctx.stroke(leg, with: .color(Color(hex: hex)), style: StrokeStyle(lineWidth: 5, lineCap: .round))
                            } else {
                                ctx.stroke(leg, with: .color(.white.opacity(0.45)), style: StrokeStyle(lineWidth: 4, lineCap: .round, dash: [1, 11]))
                            }
                        }
                    }
                }
                ForEach(0..<6, id: \.self) { k in
                    let i = world * 6 + k
                    Button { pick = i } label: { stop(i, k, hex) }
                        .buttonStyle(.plain)
                        .position(pts[k])
                        .accessibilityLabel("Level \(GameData.levelName(i)), \(GameData.levels[i].title), \(p.levelOpen(i) ? "\(p.stars(i)) of 3 stars" : "locked")")
                }
                if next / 6 == world { // Poppie waits at the next level to play
                    let at = pts[next % 6]
                    MascotView(mood: .happy, outfit: p.equipped(.outfit), hex: model.theme.accent)
                        .frame(width: 58, height: 58)
                        .position(x: at.x + (Double(at.x) > W / 2 ? -58 : 58), y: at.y - 14)
                        .allowsHitTesting(false)
                }
            }
        }
        .frame(height: 460)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Color.white.opacity(0.12), lineWidth: 1.5))
        .animation(.spring(duration: 0.25), value: pick)
    }

    private func stop(_ i: Int, _ k: Int, _ hex: String) -> some View {
        let p = model.profile
        let open = p.levelOpen(i), st = p.stars(i), boss = k == 5, on = pick == i
        let d: CGFloat = boss ? 92 : 70
        return VStack(spacing: 0) {
            ZStack {
                Canvas { ctx, size in
                    Painter.stampOrb(ctx, open ? (boss ? "#ef4444" : hex) : "#475569", size.width / 2, size.height / 2, size.width * 0.3, skin: "classic")
                }
                Text(open ? (boss ? "👑" : "\(k + 1)") : "🔒")
                    .font(rounded(boss ? 26 : 21, .heavy)).foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.6), radius: 2, y: 1)
            }
            .frame(width: d, height: d)
            .overlay(Circle().stroke(Color.white, lineWidth: on ? 3 : 0).padding(d * 0.15))
            .scaleEffect(on ? 1.12 : 1)
            Text(open ? String(repeating: "★", count: st) + String(repeating: "☆", count: 3 - st) : " ")
                .font(rounded(13, .heavy)).foregroundStyle(Color(hex: "#facc15"))
                .shadow(color: .black, radius: 2)
                .offset(y: -9)
        }
    }
}
