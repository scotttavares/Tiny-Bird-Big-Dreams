import SwiftUI

enum Panel: String, Identifiable {
    case story, vault, badges, boards, help, share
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
            FeverBar()
            ZStack {
                StageView()
                if model.state == .menu {
                    MenuCard(panel: $panel).padding(model.page).transition(.opacity)
                }
                if model.state == .perk { PerkCard().padding(model.page).transition(.scale(scale: 0.92).combined(with: .opacity)) }
                if model.paused { PauseCard(panel: $panel).padding(model.page).transition(.opacity) }
            }
            .animation(.easeOut(duration: 0.2), value: model.state)
            .animation(.easeOut(duration: 0.15), value: model.paused)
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
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                MascotView(mood: model.mood, outfit: model.profile.equipped(.outfit), hex: model.theme.accent)
                    .frame(width: 44, height: 44)
                Text("POPPIE").font(rounded(24, .heavy)).foregroundStyle(model.accent)
                Spacer()
                Button(model.paused ? "Resume" : "Pause") { model.togglePause() }
                    .buttonStyle(PillButton())
                    .disabled(model.state == .menu || model.state == .perk)
                    .opacity(model.state == .menu || model.state == .perk ? 0.4 : 1)
                Button { model.cycleSound() } label: {
                    Image(systemName: ["speaker.wave.2.fill", "speaker.fill", "speaker.slash.fill"][model.profile.data.audio])
                }
                .buttonStyle(PillButton())
                .accessibilityLabel(model.soundLabel)
            }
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

/// The home screen, shown over the stage between rounds.
struct MenuCard: View {
    @EnvironmentObject var model: GameModel
    @Binding var panel: Panel?
    @State private var code = ""
    @State private var name = ""
    @FocusState private var typing: Bool

    private var p: Profile { model.profile }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                header
                if let s = model.summary, s.played, s.showStats { summaryRow(s) }
                modePicker
                Button(startLabel) { model.start() }
                    .buttonStyle(BigButton())
                HStack(spacing: 8) {
                    Button { panel = .story } label: {
                        VStack(spacing: 2) {
                            Text("Story").font(rounded(16, .heavy))
                            Text("\(p.totalStars()) / \(GameData.levels.count * 3) ★").font(rounded(11, .semibold)).opacity(0.8)
                        }.frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PillButton(color: Color(hex: "#facc15")))
                    Button { model.startDaily() } label: {
                        VStack(spacing: 2) {
                            Text("Daily · \(p.dailyTwist().label)").font(rounded(15, .heavy)).lineLimit(1).minimumScaleFactor(0.7)
                            Text(p.dayStreak() > 0 ? "Day \(p.dayStreak()) streak · best \(grouped(p.best(.daily)))" : "Same orbs for everyone today").font(rounded(11, .semibold)).opacity(0.8).lineLimit(1).minimumScaleFactor(0.7)
                        }.frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PillButton(color: Color(hex: "#34d399")))
                }
                missions
                HStack(spacing: 6) {
                    Button("Vault") { panel = .vault }.buttonStyle(PillButton())
                    Button("Boards") { panel = .boards }.buttonStyle(PillButton())
                    Button("Badges") { panel = .badges }.buttonStyle(PillButton())
                    Button("Help") { panel = .help }.buttonStyle(PillButton())
                }
                codeRow
                settings
            }
            .padding(16)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color(hex: "#05080f").opacity(0.72))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .onAppear { name = p.data.name }
    }

    private var startLabel: String {
        let again = model.summary?.played == true && model.summary?.mode == model.mode
        if model.mode == .race { return again ? "Race Again" : "Start Race" }
        if model.mode == .duel { return again ? "Rematch" : "Start Duel" }
        if model.engine.challenge != nil && model.summary?.challengeWon == false { return "Retry Challenge" }
        return again ? "Play Again" : "Start"
    }

    private var header: some View {
        VStack(spacing: 6) {
            Text(model.summary?.title ?? "Ready, \(p.data.name)?")
                .font(rounded(26, .heavy)).foregroundStyle(.white).multilineTextAlignment(.center).minimumScaleFactor(0.6)
            Text(model.summary?.desc.isEmpty == false ? model.summary!.desc : (GameData.modes[model.mode]?.blurb ?? ""))
                .font(rounded(14, .medium)).foregroundStyle(Color(hex: "#cbd5e1")).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func summaryRow(_ s: RoundSummary) -> some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                tile("Pops", "\(s.hits)"); tile("Accuracy", "\(s.accuracy)%"); tile("Streak", "\(s.bestStreak)"); tile("Bullseyes", "\(s.bullseyes)"); tile("Earned", "+\(s.sparks) ⚡")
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

    private var modePicker: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                ForEach(GameData.pickerModes, id: \.self) { m in
                    Button(GameData.modes[m]!.label) { model.pick(m) }
                        .buttonStyle(PillButton(filled: m == model.mode, color: m == model.mode ? model.accent : .white))
                        .frame(maxWidth: .infinity)
                        .accessibilityAddTraits(m == model.mode ? .isSelected : [])
                }
            }
            HStack(spacing: 6) {
                ForEach(GameData.versusModes, id: \.self) { m in
                    Button { model.pick(m) } label: {
                        Text(m == .race ? "Race · vs 3 rivals" : "Duel · 2 players").lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PillButton(filled: m == model.mode, color: m == model.mode ? model.accent : Color(hex: "#fdba74")))
                    .accessibilityAddTraits(m == model.mode ? .isSelected : [])
                }
            }
            if model.summary != nil {
                Text(GameData.modes[model.mode]?.blurb ?? "").font(rounded(12, .medium)).foregroundStyle(Color(hex: "#94a3b8")).multilineTextAlignment(.center)
            }
        }
    }

    private var missions: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("MISSIONS").font(rounded(11, .heavy)).foregroundStyle(Color(hex: "#94a3b8"))
            ForEach(p.data.missions, id: \.id) { m in
                if let def = GameData.missions.first(where: { $0.id == m.id }) {
                    HStack {
                        Text(def.text).font(rounded(13, .semibold)).foregroundStyle(.white).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 8)
                        Text(def.goal > 1 ? "\(m.p)/\(def.goal) · +\(def.reward) ⚡" : "+\(def.reward) ⚡").font(rounded(12, .bold)).foregroundStyle(Color(hex: "#facc15")).lineLimit(1)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12).card(14)
        .id(model.revision)
    }

    private var codeRow: some View {
        HStack(spacing: 6) {
            TextField("Have a code?", text: $code)
                .textInputAutocapitalization(.characters).autocorrectionDisabled()
                .font(.system(size: 16, weight: .semibold, design: .monospaced))
                .focused($typing)
                .submitLabel(.go)
                .onSubmit(playCode)
                .padding(.horizontal, 12).frame(minHeight: 40)
                .background(RoundedRectangle(cornerRadius: 11).fill(Color.black.opacity(0.4)))
            Button("Play code", action: playCode).buttonStyle(PillButton())
        }
    }

    private func playCode() {
        typing = false
        if model.playCode(code) { code = "" } else { model.say("That code does not read. Check it and try again.") }
    }

    private var settings: some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                Text("Name").font(rounded(13, .bold)).foregroundStyle(Color(hex: "#94a3b8"))
                TextField("Player 1", text: $name)
                    .font(rounded(15, .semibold)).autocorrectionDisabled()
                    .submitLabel(.done)
                    .onSubmit { model.rename(name); name = p.data.name }
                    .padding(.horizontal, 12).frame(minHeight: 40)
                    .background(RoundedRectangle(cornerRadius: 11).fill(Color.black.opacity(0.4)))
            }
            HStack(spacing: 6) {
                Button(model.soundLabel) { model.cycleSound() }.buttonStyle(PillButton())
                Button(p.data.haptics ? "Haptics: On" : "Haptics: Off") { model.toggleHaptics() }.buttonStyle(PillButton())
            }
            Button(model.clipsLabel) { model.toggleClips() }.buttonStyle(PillButton())
            if p.isWeekend() {
                Text("Weekend: every round pays double sparks.").font(rounded(12, .semibold)).foregroundStyle(Color(hex: "#facc15"))
            }
        }
        .id(model.revision)
    }
}
