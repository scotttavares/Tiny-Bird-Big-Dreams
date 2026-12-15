import SwiftUI

/// Every way to play, with what each one is. Picking one goes back to the home screen with it chosen.
struct ModeSheet: View {
    @EnvironmentObject var model: GameModel
    @Environment(\.dismiss) private var dismiss
    @State private var code = ""
    @State private var codeError = false
    @FocusState private var typing: Bool

    var body: some View {
        SheetFrame(title: "Choose a mode") {
            VStack(alignment: .leading, spacing: 10) {
                heading("ON YOUR OWN")
                ForEach(GameData.pickerModes, id: \.self) { row($0) }
                heading("AGAINST OTHERS")
                ForEach(GameData.versusModes, id: \.self) { row($0) }
                heading("A FRIEND'S CHALLENGE")
                HStack(spacing: 6) {
                    TextField("Enter a code", text: $code)
                        .textInputAutocapitalization(.characters).autocorrectionDisabled()
                        .font(.system(size: 16, weight: .semibold, design: .monospaced))
                        .focused($typing)
                        .submitLabel(.go)
                        .onSubmit(playCode)
                        .padding(.horizontal, 12).frame(minHeight: 44)
                        .background(RoundedRectangle(cornerRadius: 11).fill(Color.black.opacity(0.4)))
                    Button("Play code", action: playCode).buttonStyle(PillButton())
                }
                if codeError {
                    Text("That code does not read. Check it and try again.").font(rounded(13, .semibold)).foregroundStyle(Color(hex: "#fca5a5"))
                }
            }
        }
    }

    private func heading(_ text: String) -> some View {
        Text(text).font(rounded(11, .heavy)).foregroundStyle(Color(hex: "#94a3b8")).padding(.top, 6)
    }

    private func row(_ m: ModeID) -> some View {
        let on = m == model.mode
        let best = GameData.boardModes.contains(m) ? model.profile.best(m) : 0
        return Button {
            model.pick(m)
            dismiss()
        } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(GameData.modes[m]?.label ?? "").font(rounded(18, .heavy)).foregroundStyle(.white)
                    Text(GameData.modes[m]?.blurb ?? "").font(rounded(13, .medium)).foregroundStyle(Color(hex: "#cbd5e1"))
                        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    if best > 0 {
                        Text("Best \(grouped(best))").font(rounded(12, .bold)).foregroundStyle(Color(hex: "#a78bfa"))
                    }
                }
                Spacer(minLength: 6)
                Image(systemName: on ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 22)).foregroundStyle(on ? model.accent : Color(hex: "#475569"))
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(14)
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(on ? model.accent : .clear, lineWidth: 2))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func playCode() {
        typing = false
        if model.playCode(code) { dismiss() } else { codeError = true }
    }
}

struct MissionsSheet: View {
    @EnvironmentObject var model: GameModel

    var body: some View {
        let p = model.profile
        SheetFrame(title: "Missions") {
            VStack(spacing: 10) {
                ForEach(p.data.missions, id: \.id) { m in
                    if let def = GameData.missions.first(where: { $0.id == m.id }) {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(alignment: .top) {
                                Text(def.text).font(rounded(16, .bold)).foregroundStyle(.white).fixedSize(horizontal: false, vertical: true)
                                Spacer(minLength: 8)
                                Text("+\(def.reward) ⚡").font(rounded(15, .heavy)).foregroundStyle(Color(hex: "#facc15"))
                            }
                            if def.goal > 1 {
                                HStack(spacing: 8) {
                                    ProgressView(value: Double(min(m.p, def.goal)), total: Double(def.goal)).tint(model.accent)
                                    Text("\(grouped(m.p)) / \(grouped(def.goal))").font(rounded(12, .bold)).foregroundStyle(Color(hex: "#94a3b8"))
                                }
                            }
                        }
                        .padding(14).frame(maxWidth: .infinity, alignment: .leading).card(14)
                        .accessibilityElement(children: .combine)
                    }
                }
                Text(p.isWeekend() ? "It is the weekend: every round pays double sparks." : "Finish a mission and a new one takes its place.")
                    .font(rounded(12, .medium)).foregroundStyle(Color(hex: p.isWeekend() ? "#facc15" : "#94a3b8")).multilineTextAlignment(.center)
            }
            .id(model.revision)
        }
    }
}

struct SettingsSheet: View {
    @EnvironmentObject var model: GameModel
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""

    var body: some View {
        let p = model.profile
        SheetFrame(title: "Settings") {
            VStack(spacing: 10) {
                line("Name") {
                    TextField("Player 1", text: $name)
                        .font(rounded(15, .semibold)).autocorrectionDisabled().multilineTextAlignment(.trailing)
                        .submitLabel(.done)
                        .onSubmit { model.rename(name); name = p.data.name }
                        .padding(.horizontal, 12).frame(maxWidth: 190, minHeight: 40)
                        .background(RoundedRectangle(cornerRadius: 11).fill(Color.black.opacity(0.4)))
                }
                line("Sound") {
                    Button(["On", "No music", "Off"][p.data.audio]) { model.cycleSound() }.buttonStyle(PillButton())
                }
                line("Haptics") {
                    Button(p.data.haptics ? "On" : "Off") { model.toggleHaptics() }.buttonStyle(PillButton())
                }
                line("Round clips", note: "Saves each round as a short video to share. Turn off if the game ever stutters.") {
                    Button(p.data.clips ? "On" : "Off") { model.toggleClips() }.buttonStyle(PillButton())
                }
                if model.state == .menu {
                    Button {
                        dismiss()
                        model.startTutorial()
                    } label: { Label("Play the practice round", systemImage: "graduationcap.fill").frame(maxWidth: .infinity) }
                        .buttonStyle(PillButton(color: Color(hex: "#34d399")))
                        .padding(.top, 6)
                }
            }
            .id(model.revision)
        }
        .onAppear { name = p.data.name }
        .onDisappear { model.rename(name) }
    }

    private func line<Control: View>(_ title: String, note: String? = nil, @ViewBuilder control: () -> Control) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(rounded(16, .bold)).foregroundStyle(.white)
                if let note {
                    Text(note).font(rounded(12, .medium)).foregroundStyle(Color(hex: "#94a3b8")).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            control()
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .card(14)
    }
}

/// What a purchase in the Vault looks like: the new thing, big, in a shower of confetti.
struct UnlockBurst<Art: View>: View {
    var label: String
    var colors: [String]
    var art: Art
    var close: () -> Void

    @State private var began = Date()
    @State private var shown = false

    init(label: String, colors: [String], @ViewBuilder art: () -> Art, close: @escaping () -> Void) {
        self.label = label
        self.colors = colors
        self.art = art()
        self.close = close
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.78).ignoresSafeArea()
            TimelineView(.animation) { timeline in
                let t = timeline.date.timeIntervalSince(began)
                let hues = colors.isEmpty ? ["#facc15"] : colors
                Canvas { ctx, size in
                    let cx = Double(size.width) / 2, cy = Double(size.height) * 0.4
                    let far = Double(max(size.width, size.height))
                    var glow = ctx
                    glow.blendMode = .plusLighter
                    for i in 0..<12 { // slow turning rays behind the prize
                        let a = Double(i) * Double.pi / 6 + t * 0.5
                        let ray = line([(cx, cy), (cx + cos(a - 0.1) * far, cy + sin(a - 0.1) * far), (cx + cos(a + 0.1) * far, cy + sin(a + 0.1) * far)], closed: true)
                        glow.fill(ray, with: .color(Color(hex: hues[i % hues.count], alpha: 0.1 * min(1, t * 3))))
                    }
                    let fade = clamp(2.1 - t, 0, 1)
                    for i in 0..<80 { // confetti: thrown out, then falling
                        let k = Double(i)
                        let a = sr(k) * 2 * Double.pi, speed = 150 + sr(k + 50) * 330
                        let reach = speed * t / (1 + t * 0.7)
                        var bit = ctx
                        bit.translateBy(x: cx + cos(a) * reach, y: cy + sin(a) * reach + 240 * t * t)
                        bit.rotate(by: .radians(t * (4 + sr(k + 9) * 8)))
                        bit.fill(box(-4.5, -2.5, 9, 5), with: .color(Color(hex: hues[i % hues.count], alpha: fade)))
                    }
                }
            }
            .allowsHitTesting(false)
            VStack(spacing: 8) {
                art
                    .scaleEffect(shown ? 2 : 0.2)
                    .frame(height: 190)
                Text("UNLOCKED").font(rounded(14, .heavy)).foregroundStyle(Color(hex: "#facc15"))
                Text(label).font(rounded(32, .heavy)).foregroundStyle(.white).multilineTextAlignment(.center)
                Text("Now in use · tap to carry on").font(rounded(13, .semibold)).foregroundStyle(Color(hex: "#94a3b8"))
            }
            .opacity(shown ? 1 : 0)
            .padding()
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: close)
        .onAppear {
            began = Date()
            withAnimation(.spring(duration: 0.55, bounce: 0.5)) { shown = true }
        }
        .task {
            try? await Task.sleep(nanoseconds: 2_600_000_000)
            close()
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Unlocked \(label)")
        .accessibilityAddTraits(.isButton)
    }
}
