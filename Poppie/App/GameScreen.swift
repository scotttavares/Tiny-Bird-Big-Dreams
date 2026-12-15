import SwiftUI

enum Panel: String, Identifiable {
    case story, vault, badges, boards, help, share, modes, missions, settings
    var id: String { rawValue }
}

extension View {
    func card(_ radius: CGFloat = 16) -> some View {
        self.background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(Color(hex: "#0f172a").opacity(0.82)))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).stroke(Color.white.opacity(0.1), lineWidth: 1))
    }
}

struct PillButton: ButtonStyle {
    var filled = false
    var color = Color.white
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(rounded(14, .bold))
            .foregroundStyle(filled ? Color(hex: "#0b0f19") : color)
            .padding(.horizontal, 13).padding(.vertical, 9)
            .frame(minHeight: 40)
            .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(filled ? color : Color.white.opacity(0.07)))
            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(color.opacity(filled ? 0 : 0.28), lineWidth: 1))
            .opacity(configuration.isPressed ? 0.7 : 1)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
    }
}

struct BigButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(rounded(20, .heavy))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(LinearGradient(colors: [Color(hex: "#ec4899"), Color(hex: "#8b5cf6")], startPoint: .leading, endPoint: .trailing)))
            .shadow(color: Color(hex: "#ec4899").opacity(0.45), radius: 12, y: 5)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
    }
}

struct GameScreen: View {
    @EnvironmentObject var model: GameModel
    @State private var panel: Panel?

    var body: some View {
        VStack(spacing: 8) {
            HUDBar()
            if model.state != .menu { FeverBar() }
            ZStack {
                StageView()
                if model.state == .menu && !model.tutorial {
                    MenuCard(panel: $panel).padding(model.page).transition(.opacity)
                }
                if model.tutorial { TutorialView(tutor: model.tutor).transition(.opacity) }
                if model.state == .perk { PerkCard().padding(model.page).transition(.scale(scale: 0.92).combined(with: .opacity)) }
                if model.paused { PauseCard(panel: $panel).padding(model.page).transition(.opacity) }
            }
            .animation(.easeOut(duration: 0.2), value: model.state)
            .animation(.easeOut(duration: 0.15), value: model.paused)
            .animation(.easeOut(duration: 0.25), value: model.tutorial)
        }
        .padding(.horizontal, 10)
        .padding(.bottom, 6)
        .frame(maxWidth: 900)
        .onChange(of: model.shotPanel) { _, name in panel = name.flatMap { Panel(rawValue: $0) } }
        .sheet(item: $panel) { p in
            Group {
                switch p {
                case .story: StorySheet()
                case .vault: VaultSheet()
                case .badges: BadgesSheet()
                case .boards: BoardsSheet()
                case .help: HelpSheet()
                case .share: ShareSheet()
                case .modes: ModeSheet()
                case .missions: MissionsSheet()
                case .settings: SettingsSheet()
                }
            }
            .environmentObject(model)
            .preferredColorScheme(.dark)
        }
    }
}

struct HUDBar: View {
    @EnvironmentObject var model: GameModel

    private func stat(_ label: String, _ value: String, _ color: Color) -> some View {
        VStack(spacing: 1) {
            Text(label.uppercased()).font(rounded(10, .bold)).foregroundStyle(Color(hex: "#94a3b8")).lineLimit(1)
            Text(value).font(rounded(19, .heavy)).foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.5).contentTransition(.numericText())
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(label) \(value)")
    }

    var body: some View {
        let h = model.hud
        let home = model.state == .menu // between rounds there is no score to show, so the bar stays small
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                MascotView(mood: model.mood, outfit: model.profile.equipped(.outfit), hex: model.theme.accent)
                    .frame(width: 44, height: 44)
                Text("POPPIE").font(rounded(24, .heavy)).foregroundStyle(model.accent)
                Spacer()
                if home {
                    Text("\(grouped(h.sparks)) ⚡").font(rounded(17, .heavy)).foregroundStyle(Color(hex: "#facc15"))
                        .padding(.horizontal, 12).frame(minHeight: 40)
                        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.black.opacity(0.3)))
                        .contentTransition(.numericText())
                        .accessibilityLabel("\(h.sparks) sparks")
                } else {
                    Button(model.paused ? "Resume" : "Pause") { model.togglePause() }
                        .buttonStyle(PillButton())
                        .disabled(model.state == .perk)
                        .opacity(model.state == .perk ? 0.4 : 1)
                }
                Button { model.cycleSound() } label: {
                    Image(systemName: ["speaker.wave.2.fill", "speaker.fill", "speaker.slash.fill"][model.profile.data.audio])
                }
                .buttonStyle(PillButton())
                .accessibilityLabel(model.soundLabel)
            }
            if !home {
                HStack(spacing: 4) {
                    stat("Score", h.scoreText ?? grouped(h.score), Color(hex: "#f472b6"))
                    stat("Combo", "×\(h.mult)", Color(hex: "#fbbf24"))
                    stat(h.thirdLabel, h.third, Color(hex: "#a78bfa"))
                    stat(h.timeLabel, h.time, Color(hex: h.timeLow ? "#f87171" : "#34d399"))
                    stat("Sparks", "\(grouped(h.sparks)) ⚡", Color(hex: "#facc15"))
                }
                .padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.black.opacity(0.3)))
            }
        }
        .padding(8)
        .card()
    }
}

struct FeverBar: View {
    @EnvironmentObject var model: GameModel

    var body: some View {
        let h = model.hud
        HStack(spacing: 10) {
            Text(h.feverText)
                .font(rounded(12, .heavy))
                .foregroundStyle(Color(hex: h.feverOn ? "#facc15" : h.slow ? "#67e8f9" : "#94a3b8"))
                .frame(minWidth: 96, alignment: .leading)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.black.opacity(0.45))
                    Capsule()
                        .fill(LinearGradient(colors: h.feverOn ? [Color(hex: "#facc15"), Color(hex: "#f97316")] : [Color(hex: "#ec4899"), Color(hex: "#facc15")], startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(0, geo.size.width * h.feverFill))
                }
            }
            .frame(height: 9)
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .card(12)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(h.feverText)
    }
}

struct PauseCard: View {
    @EnvironmentObject var model: GameModel
    @Binding var panel: Panel?

    var body: some View {
        VStack(spacing: 12) {
            Text("Paused").font(rounded(30, .heavy)).foregroundStyle(.white)
            Text("The orbs wait for you.").font(rounded(15, .medium)).foregroundStyle(Color(hex: "#cbd5e1"))
            Button("Resume") { model.togglePause() }.buttonStyle(BigButton())
            HStack {
                Button("How to play") { panel = .help }.buttonStyle(PillButton())
                Button("Quit round") { model.quit() }.buttonStyle(PillButton(color: Color(hex: "#fca5a5")))
            }
        }
        .padding(22)
        .frame(maxWidth: 340)
        .card(22)
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black.opacity(0.55).clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous)))
    }
}

struct PerkCard: View {
    @EnvironmentObject var model: GameModel

    var body: some View {
        VStack(spacing: 12) {
            Text("Pick a perk").font(rounded(28, .heavy)).foregroundStyle(Color(hex: "#4ade80"))
            Text("\(model.engine.hits) pops. Pick one. The orbs wait for you.").font(rounded(14, .medium)).foregroundStyle(Color(hex: "#cbd5e1"))
            ForEach(model.engine.perkPicks, id: \.id) { p in
                Button { model.takePerk(p.id) } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(p.label).font(rounded(18, .heavy)).foregroundStyle(.white)
                        Text("\(p.desc). \(model.engine.perkNote(p)).").font(rounded(13, .medium)).foregroundStyle(Color(hex: "#cbd5e1"))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .card(14)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(20)
        .frame(maxWidth: 380)
        .card(22)
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black.opacity(0.5).clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous)))
    }
}

/// The home screen, shown over the stage between rounds: one way to play, two side trips, and a bar for the rest.
struct MenuCard: View {
    @EnvironmentObject var model: GameModel
    @Binding var panel: Panel?

    private var p: Profile { model.profile }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 14) {
                    header
                    if let s = model.summary, s.played, s.showStats { summaryRow(s) }
                    VStack(spacing: 8) {
                        Button(startLabel) { model.start() }.buttonStyle(BigButton())
                        modeRow
                    }
                    HStack(spacing: 8) {
                        Button { panel = .story } label: {
                            side("Story", "\(p.totalStars()) / \(GameData.levels.count * 3) ★")
                        }
                        .buttonStyle(PillButton(color: Color(hex: "#facc15")))
                        Button { model.startDaily() } label: {
                            side("Daily", p.dayStreak() > 0 ? "Day \(p.dayStreak()) streak" : p.dailyTwist().label)
                        }
                        .buttonStyle(PillButton(color: Color(hex: "#34d399")))
                    }
                    missionsRow
                }
                .padding(16)
                .frame(maxWidth: 520)
                .frame(maxWidth: .infinity)
            }
            HStack(spacing: 0) {
                tab("Vault", "bag.fill", .vault)
                tab("Boards", "trophy.fill", .boards)
                tab("Badges", "rosette", .badges)
                tab("How to play", "questionmark.circle.fill", .help)
                tab("Settings", "gearshape.fill", .settings)
            }
            .padding(.horizontal, 6).padding(.vertical, 4)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
            .background(Color.black.opacity(0.35))
        }
        .background(Color(hex: "#05080f").opacity(0.72))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var startLabel: String {
        let again = model.summary?.played == true && model.summary?.mode == model.mode
        if model.mode == .race { return again ? "Race Again" : "Start Race" }
        if model.mode == .duel { return again ? "Rematch" : "Start Duel" }
        if model.engine.challenge != nil && model.summary?.challengeWon == false { return "Retry Challenge" }
        return again ? "Play Again" : "Play \(GameData.modes[model.mode]?.label ?? "")"
    }

    private var header: some View {
        VStack(spacing: 6) {
            Text(model.summary?.title ?? "Ready, \(p.data.name)?")
                .font(rounded(26, .heavy)).foregroundStyle(.white).multilineTextAlignment(.center).minimumScaleFactor(0.6)
            if let desc = model.summary?.desc, !desc.isEmpty {
                Text(desc).font(rounded(14, .medium)).foregroundStyle(Color(hex: "#cbd5e1")).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func summaryRow(_ s: RoundSummary) -> some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                tile("Pops", "\(s.hits)"); tile("Accuracy", "\(s.accuracy)%"); tile("Streak", "\(s.bestStreak)"); tile("Earned", "+\(s.sparks) ⚡")
            }
            if s.score > 0 && s.canShare {
                Button { panel = .share } label: { Label(s.code.isEmpty ? "Share score" : "Share and challenge", systemImage: "square.and.arrow.up") }
                    .buttonStyle(PillButton(color: Color(hex: "#fdba74")))
            }
        }
    }

    private func tile(_ k: String, _ v: String) -> some View {
        VStack(spacing: 2) {
            Text(k).font(rounded(10, .bold)).foregroundStyle(Color(hex: "#94a3b8")).lineLimit(1).minimumScaleFactor(0.6)
            Text(v).font(rounded(15, .heavy)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.5)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 7).card(10)
        .accessibilityElement(children: .combine)
    }

    /// The chosen mode in one line. Tapping it opens the full list.
    private var modeRow: some View {
        Button { panel = .modes } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("MODE").font(rounded(10, .heavy)).foregroundStyle(Color(hex: "#94a3b8"))
                    Text(GameData.modes[model.mode]?.label ?? "").font(rounded(17, .heavy)).foregroundStyle(.white)
                }
                Spacer(minLength: 6)
                if GameData.boardModes.contains(model.mode), p.best(model.mode) > 0 {
                    Text("Best \(grouped(p.best(model.mode)))").font(rounded(13, .bold)).foregroundStyle(Color(hex: "#a78bfa"))
                }
                Text("Change").font(rounded(13, .bold)).foregroundStyle(model.accent)
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(model.accent)
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .frame(maxWidth: .infinity)
            .card(14)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Mode: \(GameData.modes[model.mode]?.label ?? ""). Change")
    }

    private func side(_ title: String, _ note: String) -> some View {
        VStack(spacing: 2) {
            Text(title).font(rounded(16, .heavy))
            Text(note).font(rounded(11, .semibold)).opacity(0.8).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
    }

    private var missionsRow: some View {
        let first = p.data.missions.first.flatMap { m in GameData.missions.first { $0.id == m.id } }
        return Button { panel = .missions } label: {
            HStack(spacing: 10) {
                Image(systemName: "checklist").font(.system(size: 15, weight: .bold)).foregroundStyle(Color(hex: "#facc15"))
                VStack(alignment: .leading, spacing: 2) {
                    Text("MISSIONS").font(rounded(10, .heavy)).foregroundStyle(Color(hex: "#94a3b8"))
                    Text(first?.text ?? "All done for now").font(rounded(14, .bold)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.75)
                }
                Spacer(minLength: 6)
                if p.data.missions.count > 1 {
                    Text("+\(p.data.missions.count - 1) more").font(rounded(12, .bold)).foregroundStyle(Color(hex: "#94a3b8"))
                }
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(Color(hex: "#94a3b8"))
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .frame(maxWidth: .infinity)
            .card(14)
        }
        .buttonStyle(.plain)
        .id(model.revision)
    }

    private func tab(_ title: String, _ icon: String, _ to: Panel) -> some View {
        Button { panel = to } label: {
            VStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 19, weight: .semibold))
                Text(title).font(rounded(11, .bold)).lineLimit(1).minimumScaleFactor(0.7)
            }
            .foregroundStyle(Color(hex: "#cbd5e1"))
            .frame(maxWidth: .infinity, minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
