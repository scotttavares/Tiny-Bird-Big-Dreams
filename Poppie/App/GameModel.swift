import SwiftUI
import UIKit

/// What the bar above the stage shows. Published only when it changes.
struct HUD: Equatable {
    var score = 0
    /// Set when the score is not one number, as in a Duel ("320–410").
    var scoreText: String? = nil
    var mult = 1
    var thirdLabel = "Best"
    var third = "0"
    var timeLabel = "Time"
    var time = "20s"
    var timeLow = false
    var sparks = 0
    var feverText = "FEVER 0%"
    var feverFill = 0.0
    var feverOn = false
    var slow = false
}

/// Ties the rules, the effects, the sound and the saved progress together for the views.
@MainActor
final class GameModel: ObservableObject {
    let profile: Profile
    let engine: GameEngine
    let fx = FX()
    let synth = Synth()
    let haptics = Haptics()
    let gameCenter = GameCenter()
    private let clips = ClipRecorder()
    let tutor = Tutorial()

    @Published var hud = HUD()
    @Published var state = GameState.menu
    @Published var paused = false
    @Published var splash = true
    @Published var summary: RoundSummary?
    @Published var toast: String?
    @Published var mood = Mood.idle
    /// Bumped whenever saved progress changes, so menus redraw.
    @Published var revision = 0
    @Published var mode: ModeID
    /// The video of the round just played, once it is saved.
    @Published var clip: URL?
    @Published var clipBusy = false
    /// True while the player is signed in to Game Center.
    @Published var online = false
    /// Keeps menus on one side of an open iPhone Duo's fold: padding inside the stage.
    @Published var page = EdgeInsets()
    /// True while the practice round is on the stage instead of the home screen.
    @Published var tutorial = false

    /// Screenshot mode, used by scripts/screenshots.sh: launch with `-shot menu|play|result|story|vault|badges|boards|help|share|modes|settings|tutorial`,
    /// `-shot fold` (a round on a stage with a fold) or `-shot scene-<theme>` (a round in that theme).
    let shot = UserDefaults.standard.string(forKey: "shot")
    @Published var shotPanel: String?
    private var shotClock = 0.0, shotTap = 0.0, shotStep = 0

    private(set) var stageScale = 1.0
    private var stageSize = CGSize.zero
    /// `-fold h` or `-fold v` at launch pretends the stage has a fold, to try the layout on any device.
    private var fakeFold = UserDefaults.standard.string(forKey: "fold")
    private var link: CADisplayLink?
    private var lastFrame: CFTimeInterval = 0
    private var toasts: [String] = []
    private var toastUntil: CFTimeInterval = 0
    private static let saveKey = "poppie_save_v1"

    init() {
        var data = SaveData()
        if let raw = UserDefaults.standard.data(forKey: GameModel.saveKey), let saved = try? JSONDecoder().decode(SaveData.self, from: raw) { data = saved }
        profile = Profile(data: data)
        engine = GameEngine(profile: profile)
        mode = profile.data.mode
        if let shot, shot.hasPrefix("scene-"), let t = GameData.themes.first(where: { "scene-\($0.id)" == shot }) {
            if !profile.data.themes.contains(t.id) { profile.data.themes.append(t.id) }
            profile.data.theme = t.id
        }
        if shot == "fold", fakeFold == nil { fakeFold = "h" }
        profile.onToast = { [weak self] text in self?.toasts.append(text) }
        profile.onChange = { [weak self] in self?.save() }
        profile.onBadge = { [weak self] id in self?.gameCenter.earn([id], banner: true) }
        gameCenter.onChange = { [weak self] on in self?.signedIn(on) }
        ClipRecorder.sweep()
        applySettings()
        refreshHUD()
    }

    var themeID: String { state == .menu ? profile.data.theme : engine.themeID }
    var theme: ThemeDef { GameData.theme(themeID) }
    var accent: Color { Color(hex: theme.accent) }

    func save() {
        if let raw = try? JSONEncoder().encode(profile.data) { UserDefaults.standard.set(raw, forKey: GameModel.saveKey) }
        revision += 1
    }

    func applySettings() {
        synth.level = profile.data.audio
        haptics.enabled = profile.data.haptics
        fx.reducedMotion = UIAccessibility.isReduceMotionEnabled
        fx.popStyle = profile.equipped(.pop)
        fx.palette = theme.colors
        if profile.data.audio == 2 { synth.stop() } else if link != nil { synth.start() }
    }

    // MARK: The frame loop

    func startLoop() {
        guard link == nil else { return }
        let l = CADisplayLink(target: LinkTarget { [weak self] t in self?.frame(t) }, selector: #selector(LinkTarget.tick(_:)))
        l.add(to: .main, forMode: .common)
        link = l
        synth.start()
        haptics.prepare()
    }

    func stopLoop() {
        link?.invalidate()
        link = nil
        lastFrame = 0
        synth.stop()
    }

    private func frame(_ time: CFTimeInterval) {
        let dt = lastFrame == 0 ? 0 : min(0.05, time - lastFrame)
        lastFrame = time
        if let shot { runShot(shot, dt) }
        if tutorial { tutor.tick(dt) }
        if !engine.paused {
            engine.tick(dt)
            drainEvents()
            let playing = engine.state == .playing
            fx.update(dt, width: engine.width, height: engine.height, fever: playing && engine.feverT > 0, slow: playing && engine.slowT > 0,
                      snow: themeID == "christmas", rains: themeID == "matrix")
            if clips.recording { // film the stage with the same painter the screen uses
                let painter = Painter(engine: engine, fx: fx, W: engine.width, H: engine.height, t: time, themeID: engine.themeID, skin: profile.equipped(.skin),
                                      accent: Color(hex: GameData.theme(engine.themeID).accent), fold: engine.liveFold, record: true)
                let scale = stageScale
                clips.tick(dt) { ctx, _ in
                    var c = ctx
                    c.scaleBy(x: scale, y: scale)
                    painter.draw(c)
                }
            }
            synth.scheduleMusic(mood: musicMood, theme: themeID)
        }
        if state != engine.state { state = engine.state }
        if paused != engine.paused { paused = engine.paused }
        let live = engine.state == .playing && !engine.paused
        let m: Mood = live && engine.mood != .idle ? engine.mood : live && engine.feverT > 0 ? .fever : engine.state == .menu ? engine.mood : .idle
        if m != mood { mood = m }
        refreshHUD()
        if toast != nil && time > toastUntil { toast = nil }
        if toast == nil, !toasts.isEmpty {
            toast = toasts.removeFirst()
            toastUntil = time + (toasts.isEmpty ? 2.4 : 1.4)
        }
    }

    /// Drives the app by itself so a simulator screenshot shows a real screen.
    private func runShot(_ shot: String, _ dt: Double) {
        shotClock += dt
        guard shot != "splash", shotClock > 0.4 else { return }
        if splash { dismissSplash(); return }
        if shot == "tutorial" {
            if shotStep == 0 { shotStep = 1; startTutorial() }
            return
        }
        let plays = ["play", "result", "share", "fold"].contains(shot) || shot.hasPrefix("scene-")
        if !plays {
            if shotStep == 0, shotClock > 1.4 { shotStep = 1; shotPanel = shot }
            return
        }
        if shotStep == 0 { shotStep = 1; start() }
        if engine.state == .playing {
            shotTap += dt
            if shotTap > 0.2, let o = engine.orbs.first(where: { $0.kind != .decoy && ($0.kind != .flip || !$0.flipDanger) }) {
                shotTap = 0
                engine.tap(x: o.x, y: o.y)
            }
        }
        if shot != "play", shotStep == 1, shotClock > 9 { shotStep = 2; quit() }
        if shot == "share", shotStep == 2, shotClock > 10 { shotStep = 3; shotPanel = "share" }
    }

    private var musicMood: Int {
        if splash { return 4 }
        switch engine.state {
        case .playing: return engine.versus?.tense == true || engine.feverT > 0 ? 3 : 2
        case .countdown: return 1
        default: return 0
        }
    }

    private func drainEvents() {
        guard !engine.events.isEmpty else { return }
        let events = engine.events
        engine.events.removeAll(keepingCapacity: true)
        for e in events {
            switch e {
            case let .burst(x, y, color, count, radius): fx.burst(x, y, color, count, radius)
            case let .popup(x, y, text, color, size): fx.popup(x, y, text, color, size)
            case let .ring(x, y, color): fx.ring(x, y, color)
            case let .shake(mag, dur): fx.shake(mag, dur)
            case let .flash(color): fx.flash(color)
            case let .tone(freq, dur, vol, wave, end, delay): synth.tone(freq, dur, vol, wave, end: end, delay: delay)
            case let .haptic(h): haptics.play(h)
            case .perkOffer: break
            case .started:
                fx.clear()
                fx.palette = GameData.theme(engine.themeID).colors
                synth.restartBar()
                summary = nil
                dropClip()
                if profile.data.clips && !engine.mode.isVersus { clips.start(stage: stageSize) }
            case let .ended(s):
                summary = s
                fx.palette = theme.colors
                if s.played { gameCenter.submit(s.score, mode: s.mode) }
                if s.played && s.score > 0 && s.canShare && clips.recording {
                    clipBusy = true
                    clips.keep { [weak self] url in
                        self?.clip = url
                        self?.clipBusy = false
                    }
                } else {
                    clips.cancel()
                }
                save()
            }
        }
    }

    private func refreshHUD() {
        var h = HUD()
        h.score = engine.score
        h.mult = engine.mult
        h.sparks = profile.data.sparks
        let inRound = engine.state != .menu
        let showing = inRound ? engine.mode : mode
        if showing.isVersus { // Race and Duel keep their own numbers
            let v = engine.versus, race = showing == .race
            let target = VersusGame.target(showing)
            if let v = v {
                h.score = v.sides[0].score
                h.mult = v.sides.count > 1 ? 1 : v.sides[0].mult
                if v.sides.count > 1 { h.scoreText = "\(v.sides[0].score)–\(v.sides[1].score)" }
            } else { h.score = 0; h.mult = 1 }
            h.thirdLabel = race ? "Wins" : "Goal"
            h.third = race ? "\(profile.data.race.wins)" : grouped(target)
            h.timeLabel = race ? "Place" : "Time"
            h.time = race ? (v.map { VersusGame.places[min(3, $0.place - 1)] } ?? "–") : "\(Int(v?.t ?? 0))s"
            h.feverText = "\(race ? "RACE" : "FIRST") TO \(grouped(target))"
            h.feverFill = v.map { g in clamp(Double(g.sides.map { $0.score }.max() ?? 0) / Double(target), 0, 1) } ?? 0
            if h != hud { hud = h }
            return
        }
        if inRound, let lv = engine.level {
            h.thirdLabel = "Goal"
            h.third = "\(min(engine.storyValue, lv.t[2]))/\(lv.t[0])"
        } else {
            h.third = grouped(max(profile.best(inRound ? engine.mode : mode), inRound ? engine.score : 0))
        }
        let shown = inRound ? engine.mode : mode
        if shown == .survival {
            h.timeLabel = "Lives"
            let lives = inRound ? max(0, engine.lives) : 3, maxLives = inRound ? engine.maxLives : 3
            h.time = String(repeating: "♥", count: lives) + String(repeating: "♡", count: max(0, maxLives - lives))
            h.timeLow = inRound && lives <= 1
        } else {
            let secs = inRound ? engine.timeLeft : (GameData.modes[shown]?.time ?? 0)
            h.time = "\(max(0, Int(secs.rounded(.up))))s"
            h.timeLow = engine.state == .playing && engine.timeLeft <= 5
        }
        if engine.feverT > 0 {
            h.feverOn = true
            h.feverText = "FEVER ×2 · \(Int(engine.feverT.rounded(.up)))s"
            h.feverFill = clamp(engine.feverT / engine.feverDur, 0, 1)
        } else {
            h.slow = engine.slowT > 0
            h.feverText = h.slow ? "FEVER \(Int(engine.fever.rounded()))% · ❄ \(Int(engine.slowT.rounded(.up)))s" : "FEVER \(Int(engine.fever.rounded()))%"
            h.feverFill = engine.fever / 100
        }
        if h != hud { hud = h }
    }

    // MARK: Things the player does

    /// `fold` is the strip an open iPhone Duo's fold takes out of the stage, in the stage view's own points.
    func setStage(_ size: CGSize, fold: CGRect? = nil) {
        stageSize = size
        stageScale = clamp(Double(min(size.width, size.height)) / 560, 1, 1.7) // bigger screens get bigger orbs, not just more room
        engine.width = Double(size.width) / stageScale
        engine.height = Double(size.height) / stageScale
        var strip = fold
        if fakeFold == "v" { strip = CGRect(x: size.width / 2 - 12, y: 0, width: 24, height: size.height) }
        else if fakeFold == "h" { strip = CGRect(x: 0, y: size.height / 2 - 12, width: size.width, height: 24) }
        let k = stageScale
        engine.fold = strip.map { StageRect(x: Double($0.minX) / k, y: Double($0.minY) / k, w: Double($0.width) / k, h: Double($0.height) / k) }
        var insets = EdgeInsets()
        if let live = engine.liveFold {
            let side = Fold.mainSide(live, in: StageRect(x: 0, y: 0, w: engine.width, h: engine.height))
            insets = EdgeInsets(top: side.y * k, leading: side.x * k, bottom: (engine.height - side.y - side.h) * k, trailing: (engine.width - side.x - side.w) * k)
        }
        if insets != page { page = insets }
    }

    // MARK: Clips and Game Center

    private func dropClip() {
        clips.cancel()
        if let old = clip { try? FileManager.default.removeItem(at: old.deletingLastPathComponent()) }
        clip = nil
        clipBusy = false
    }

    func toggleClips() {
        profile.data.clips.toggle()
        if !profile.data.clips { clips.cancel(); clipBusy = false }
        save()
    }
    var clipsLabel: String { profile.data.clips ? "Round clips: On" : "Round clips: Off" }

    /// Signed in: send up what this device already has, so badges and bests earned before count.
    private func signedIn(_ on: Bool) {
        if online != on { online = on }
        guard on else { return }
        gameCenter.earn(profile.data.badges, banner: false)
        for m in GameData.boardModes { gameCenter.submit(profile.best(m), mode: m) }
    }

    func showWorldBoard(_ m: ModeID) {
        if !gameCenter.showBoard(m) { say("Sign in to Game Center in Settings to see world rankings.") }
    }

    func showAchievements() {
        if !gameCenter.showAchievements() { say("Sign in to Game Center in Settings to see achievements.") }
    }

    func touch(_ p: CGPoint) {
        engine.tap(x: Double(p.x) / stageScale, y: Double(p.y) / stageScale)
    }

    func dismissSplash() {
        guard splash else { return }
        splash = false
        synth.restartBar()
        haptics.play(.tap)
        if let reward = profile.claimLogin() {
            toasts.append("Day \(profile.data.loginDay) reward: +\(reward) ⚡")
            if profile.isWeekend() { toasts.append("Weekend: every round pays double ⚡") }
        }
        if shot == nil, !profile.data.taught { startTutorial() }
    }

    // MARK: The tutorial

    func startTutorial() {
        guard state == .menu else { return }
        tutor.model = self
        tutor.begin()
        tutorial = true
    }

    /// Closes the practice round. Finishing it the first time pays a small welcome.
    func endTutorial() {
        tutorial = false
        fx.clear()
        guard !profile.data.taught else { return }
        profile.data.taught = true
        if tutor.done {
            profile.data.sparks += Tutorial.reward
            toasts.append("Practice done: +\(Tutorial.reward) ⚡")
        }
        save()
    }

    func pick(_ m: ModeID) {
        mode = m
        profile.data.mode = m
        engine.challenge = nil
        summary = nil
        save()
    }

    func start() { engine.start(mode: mode) }
    func startDaily() { engine.challenge = nil; engine.start(mode: .daily) }
    func startStory(_ i: Int) {
        guard profile.levelOpen(i) else { return }
        engine.challenge = nil
        engine.start(mode: .story, storyIndex: i)
    }

    /// Starts the round a friend's code describes. Returns false if the code does not read.
    func playCode(_ text: String) -> Bool {
        guard let c = ChallengeCode.read(text) else { return false }
        mode = c.mode
        engine.challenge = c
        engine.start(mode: c.mode)
        return true
    }

    func togglePause() { engine.togglePause(); paused = engine.paused }
    func quit() { engine.endRound(); drainEvents(); state = engine.state; paused = false }
    func takePerk(_ id: String) { if engine.takePerk(id) { state = engine.state } }

    func cycleSound() {
        profile.data.audio = (profile.data.audio + 1) % 3
        applySettings()
        save()
    }
    var soundLabel: String { ["Sound: On", "Sound: No music", "Sound: Off"][profile.data.audio] }

    func toggleHaptics() {
        profile.data.haptics.toggle()
        applySettings()
        haptics.play(.pop)
        save()
    }

    func rename(_ name: String) {
        let trimmed = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(14))
        profile.data.name = trimmed.isEmpty ? "Player 1" : trimmed
        save()
    }

    func say(_ text: String) { toasts.append(text) }

    func shareCaption(_ s: RoundSummary) -> String {
        s.code.isEmpty ? "I scored \(grouped(s.score)) in Poppie (\(s.label))." : "I scored \(grouped(s.score)) in Poppie. Beat me with code \(s.code)"
    }
}

/// CADisplayLink keeps its target alive, so it gets this small object rather than the model itself.
private final class LinkTarget: NSObject {
    let body: (CFTimeInterval) -> Void
    init(_ body: @escaping (CFTimeInterval) -> Void) { self.body = body }
    @objc func tick(_ link: CADisplayLink) { body(link.timestamp) }
}
