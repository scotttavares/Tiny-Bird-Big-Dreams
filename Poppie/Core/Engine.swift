import Foundation

final class Orb {
    let id: Int
    var kind: OrbKind
    var bossType: BossType?
    var child = false
    var x: Double, y: Double, vx: Double, vy: Double
    var maxR: Double, minR: Double
    var ttl: Double, life: Double
    var color: String
    var age: Double
    var hp = 0
    /// Shrunk by a rival in Race and Duel; 1 everywhere else.
    var scale = 1.0
    var group: Int?

    init(id: Int, kind: OrbKind, x: Double, y: Double, vx: Double = 0, vy: Double = 0, maxR: Double, minR: Double, ttl: Double, color: String, age: Double = 0) {
        self.id = id; self.kind = kind; self.x = x; self.y = y; self.vx = vx; self.vy = vy
        self.maxR = maxR; self.minR = minR; self.ttl = ttl; self.life = ttl; self.color = color; self.age = age
    }

    /// A Flipper starts spiked, then turns safe, and keeps switching.
    var flipDanger: Bool { Int(age / 0.75) % 2 == 0 }

    /// Counts toward the "one orb on stage, three in Fever" rule.
    var isCore: Bool { kind != .boss && kind != .mini && kind != .fuse && kind != .decoy }

    var radius: Double {
        let g = min(1, age / 0.16), k = g - 1
        let pop = g < 1 ? max(0.2, 1 + 2.7 * k * k * k + 1.7 * k * k) : 1 // ease-out-back pop-in
        return (minR + (maxR - minR) * clamp(life / ttl, 0, 1)) * pop * scale
    }
}

struct Trap {
    var type: TrapKind
    var x: Double, y: Double
    var maxR = 27.0, minR = 8.0
    var ttl: Double, life: Double
    var age = 0.0
    var radius: Double { minR + (maxR - minR) * (life / ttl) }
}

struct Pickup {
    var item: BonusItem
    var x: Double, y: Double, vx: Double, vy: Double
    var ttl = 3.5, life = 3.5, age = 0.0
}

struct Showcase {
    var item: BonusItem
    var desc: String
    var x: Double, y: Double
    var t = 0.0, dur = 1.5
}

struct InkBlot { var x: Double, y: Double, r: Double, a: Double }

enum GameState { case menu, countdown, playing, perk }
enum Mood: String { case idle, happy, sad, ouch, wow, fever }
enum Wave { case sine, triangle, square, sawtooth }
enum Haptic { case tap, pop, bullseye, crack, bad, big, prize }

/// Things the rules want shown, played or felt. The app drains these every frame.
enum GameEvent {
    case burst(x: Double, y: Double, color: String, count: Int, radius: Double)
    case popup(x: Double, y: Double, text: String, color: String, size: Double)
    case ring(x: Double, y: Double, color: String)
    case shake(Double, Double)
    case flash(String)
    case tone(freq: Double, dur: Double, vol: Double, wave: Wave, end: Double?, delay: Double)
    case haptic(Haptic)
    case perkOffer
    case started
    case ended(RoundSummary)
}

struct RoundSummary {
    var played = false
    var mode = ModeID.arcade
    var label = ""
    var score = 0, hits = 0, accuracy = 0, bestStreak = 0, bullseyes = 0
    var sparks = 0
    var title = ""
    var desc = ""
    var record = false
    var cleared = false
    var stars = 0
    var storyIndex: Int? = nil
    var code = ""
    var challengeWon: Bool? = nil
    /// False for a Duel, which has two players and so no single set of pops, accuracy and sparks to show.
    var showStats = true
    /// False for Race and Duel: there is no score card or code to send.
    var canShare = true
}

/// One player's round: spawning, scoring, traps, bosses, Fever, perks and the story goals.
final class GameEngine {
    let profile: Profile
    var events: [GameEvent] = []

    var width = 390.0 { didSet { versus?.fold = liveFold; versus?.layout(width: width, height: height) } }
    var height = 600.0 { didSet { versus?.fold = liveFold; versus?.layout(width: width, height: height) } }
    /// The strip an open iPhone Duo's fold takes out of the stage, in stage units. Set it after the size.
    var fold: StageRect? { didSet { versus?.fold = liveFold } }
    /// The fold, when it really splits this stage into two sides worth playing on.
    var liveFold: StageRect? { Fold.usable(fold, width: width, height: height) }
    /// The Race or Duel in progress, if that is what this round is.
    private(set) var versus: VersusGame?
    private(set) var state = GameState.menu
    var paused = false
    private(set) var mode = ModeID.arcade
    private(set) var cfg = GameData.modes[.arcade]!
    private(set) var level: LevelDef?
    private(set) var storyIndex = 0
    private(set) var twist: TwistID?
    var challenge: Challenge?
    private(set) var roundSeed: UInt32 = 0
    private var rng = SeededRandom(seed: 1)

    private(set) var score = 0, streak = 0, bestStreak = 0, mult = 1, hits = 0, clicks = 0, bullseyes = 0, bullRun = 0
    private var golds = 0
    private var extraTime = 0.0
    private(set) var elapsed = 0.0
    private var timeline: [Int] = []
    private(set) var stats = RoundReport()
    private(set) var perks: [String: Int] = [:]
    private(set) var maxLives = 3, lives = 3
    private(set) var feverDur = 5.0, fever = 0.0, feverT = 0.0, slowT = 0.0
    private var nextPerkAt = 15, nextBossAt = 30, bossDone = false, lastTickSec = -1
    private(set) var perkPicks: [PerkDef] = []
    private var perkLock = 0.0
    private(set) var timeLeft = 0.0
    private(set) var countdown = 0.0, cdStep = 0.5
    private(set) var startBest = 0
    private var roundsPlayed = 0

    private(set) var orbs: [Orb] = []
    private(set) var trap: Trap?
    private(set) var pickup: Pickup?
    private(set) var showcase: Showcase?
    private var holdT = 0.0
    private(set) var inkT = 0.0
    private(set) var inkBlots: [InkBlot] = []
    private var seen = Set<String>()
    private var groups: [Int: Int] = [:]
    private var nextID = 1
    private(set) var mood = Mood.idle
    private var moodT = 0.0
    private(set) var lastSummary: RoundSummary?

    init(profile: Profile) { self.profile = profile }

    // MARK: Small helpers

    private func rnd() -> Double { rng.next() }
    private func emit(_ e: GameEvent) { events.append(e) }
    private func tone(_ f: Double, _ dur: Double, _ vol: Double, _ wave: Wave = .sine, _ end: Double? = nil, delay: Double = 0) { emit(.tone(freq: f, dur: dur, vol: vol, wave: wave, end: end, delay: delay)) }
    private func fanfare(_ notes: [Double]) { for (i, f) in notes.enumerated() { tone(f, 0.22, 0.18, .triangle, nil, delay: Double(i) * 0.09) } }
    private func popup(_ x: Double, _ y: Double, _ text: String, _ color: String, _ size: Double = 17) { emit(.popup(x: clamp(x, 50, max(50, width - 50)), y: max(26, y), text: text, color: color, size: size)) }
    private func burst(_ x: Double, _ y: Double, _ color: String, _ count: Int, _ r: Double = 26) { emit(.burst(x: x, y: y, color: color, count: count, radius: r)) }
    private func shake(_ mag: Double, _ dur: Double) { emit(.shake(mag, dur)) }
    private func flash(_ color: String) { emit(.flash(color)) }
    private func setMood(_ m: Mood, _ dur: Double) { mood = m; moodT = dur }
    private func perk(_ id: String) -> Int { perks[id] ?? 0 }
    private func hint(_ key: String, _ x: Double, _ y: Double, _ text: String, _ color: String) {
        if seen.insert(key).inserted { popup(x, y, text, color, 15) }
    }
    private func newID() -> Int { nextID += 1; return nextID }
    /// The look this round is played in: a story level borrows its world's theme.
    var themeID: String { level != nil ? GameData.worlds[storyIndex / 6].theme : profile.data.theme }
    private var isXmas: Bool { themeID == "christmas" }
    var accuracy: Int { clicks > 0 ? Int((Double(hits) / Double(clicks) * 100).rounded()) : 0 }

    func report() -> RoundReport {
        var r = stats
        r.mode = mode; r.score = score; r.pops = hits; r.acc = accuracy; r.streak = bestStreak; r.bull = bullseyes
        return r
    }
    /// Progress toward the current story level's goal.
    var storyValue: Int { level.map { report().value($0.goal) } ?? 0 }
    var storyStarsNow: Int { level.map { lv in lv.t.filter { storyValue >= $0 }.count } ?? 0 }
    var bullseyeScale: Double { 1 + 0.4 * Double(perk("eye")) }
    var heldPerks: [String] {
        GameData.perks.filter { !$0.tag.isEmpty && perk($0.id) > 0 }.map { perk($0.id) > 1 ? "\($0.tag) ×\(perk($0.id))" : $0.tag }
    }

    /// The score your best run had at this moment, for the "ahead / behind" marker.
    func paceTarget() -> Double? {
        guard startBest > 0, mode != .story, challenge == nil else { return nil }
        guard let arr = profile.pace(mode), !arr.isEmpty else {
            return cfg.time > 0 ? Double(startBest) * min(1, elapsed / cfg.time) : nil
        }
        let k = Int(elapsed)
        if k >= arr.count { return Double(arr[arr.count - 1]) }
        let prev = k > 0 ? Double(arr[k - 1]) : 0
        return prev + (Double(arr[k]) - prev) * (elapsed - Double(k))
    }

    // MARK: Round flow

    func start(mode m: ModeID, storyIndex i: Int = 0) {
        mode = m
        storyIndex = i
        resetRound()
        versus = mode.isVersus ? VersusGame(kind: mode, playerName: profile.data.name, accent: GameData.theme(themeID).accent, colors: GameData.theme(themeID).colors,
                                            rating: profile.data.race.rating, width: width, height: height, fold: liveFold, emit: { [unowned self] e in self.events.append(e) }) : nil
        startBest = mode == .story || mode.isVersus ? 0 : profile.best(mode)
        paused = false
        state = .countdown
        cdStep = roundsPlayed > 0 ? 0.3 : 0.5 // replays get going faster
        countdown = cdStep * 3
        tone(440, 0.1, 0.18, .triangle)
        emit(.started)
    }

    private func resetRound() {
        score = 0; golds = 0; extraTime = 0; hits = 0; clicks = 0; bullseyes = 0; bullRun = 0; bestStreak = 0
        setStreak(0)
        level = mode == .story ? GameData.levels[storyIndex] : nil
        cfg = GameData.modes[mode]!
        if let lv = level { cfg.time = lv.time; cfg.radius = lv.radius; cfg.ttl = lv.ttl; cfg.speed = lv.speed }
        timeLeft = cfg.time; lives = 3; maxLives = 3
        fever = 0; feverT = 0; slowT = 0; feverDur = 5; bossDone = false; lastTickSec = -1
        orbs = []; trap = nil; pickup = nil; showcase = nil; holdT = 0
        seen = []; inkT = 0; inkBlots = []; groups = [:]
        elapsed = 0; timeline = []; stats = RoundReport(); perks = [:]; nextPerkAt = 15; perkPicks = []
        twist = mode == .daily ? profile.dailyTwist() : level?.twist
        nextBossAt = level?.boss != nil ? 3 : twist == .bossrush ? 10 : 30
        if let c = challenge, c.mode != mode { challenge = nil }
        roundSeed = challenge?.seed ?? UInt32.random(in: 0...UInt32.max)
        // The Daily deals everyone the same orbs; any other round can be replayed from its seed.
        rng = SeededRandom(seed: mode == .daily ? hashString(profile.todayKey()) : roundSeed)
        mood = .idle; moodT = 0
        events.removeAll()
    }

    func togglePause() {
        guard state == .countdown || state == .playing else { return }
        paused.toggle()
    }

    /// Advances the round. `dt` is seconds since the last call.
    func tick(_ dt: Double) {
        guard !paused else { return }
        switch state {
        case .countdown:
            let before = Int((countdown / cdStep).rounded(.up))
            countdown -= dt
            if countdown <= 0 {
                state = .playing
                tone(880, 0.22, 0.22, .triangle, 1320)
                if let v = versus { v.start() } else { syncOrbs() }
            } else if Int((countdown / cdStep).rounded(.up)) != before {
                tone(440, 0.1, 0.18, .triangle)
            }
        case .playing:
            if let v = versus {
                v.update(dt)
                if v.finished { endVersus(quit: false) }
            } else if holdT > 0 { holdT -= dt } else { update(dt) }
        case .perk:
            perkLock -= dt
        case .menu:
            break
        }
        if var s = showcase { s.t += dt; showcase = s.t >= s.dur ? nil : s }
        if moodT > 0 { moodT -= dt; if moodT <= 0 { mood = .idle } }
    }

    /// Ends the round now. From the pause menu this is "quit"; a countdown that is abandoned does not count as played.
    func endRound() {
        guard state != .menu else { return }
        if versus != nil { endVersus(quit: true); return }
        let played = state == .playing || state == .perk
        state = .menu
        paused = false
        for o in orbs { burst(o.x, o.y, o.color, 8) }
        orbs = []; trap = nil; pickup = nil
        fever = 0; feverT = 0; slowT = 0

        var s = RoundSummary()
        s.played = played; s.mode = mode
        s.score = score; s.hits = hits; s.accuracy = accuracy; s.bestStreak = bestStreak; s.bullseyes = bullseyes
        let name = cfg.label
        s.label = mode == .story ? "Story \(GameData.levelName(storyIndex))" : name
        let earned = score > 0 ? max(5, score / 50) * (profile.isWeekend() ? 2 : 1) : 0
        let record = played && mode != .story && score > startBest
        var rank = 0, nextUp = 0, bonus = 0

        if played {
            timeline.append(score)
            if hits >= 10 && accuracy >= 90 { profile.unlockBadge("sharpshooter") }
            profile.data.sparks += earned
            profile.data.games += 1
            profile.data.pops += hits
            if profile.data.pops >= 500 { profile.unlockBadge("centurion") }
            if record { profile.setBest(mode, score, pace: Array(timeline.prefix(900))) }
            if score > 0 && mode != .story {
                let entry = BoardEntry(name: profile.data.name, score: score, accuracy: accuracy, streak: bestStreak, t: profile.now())
                var list = profile.board(mode)
                // Insert below equal scores, so an earlier run keeps its place.
                let at = list.firstIndex { $0.score < score } ?? list.count
                list.insert(entry, at: at)
                list = Array(list.prefix(10))
                profile.setBoard(mode, list)
                rank = at < list.count ? at + 1 : 0
                if rank > 1 { nextUp = list[rank - 2].score - score + 1 }
            }
            bonus += profile.scoreMissions(report())
            if mode == .daily { bonus += profile.bumpStreak() }
            roundsPlayed += 1
        }
        s.sparks = played ? earned + bonus : 0
        s.record = record

        let place = rank > 0 ? "You placed #\(rank) on the \(name) board. " : ""
        let gap = startBest - score
        if record {
            s.title = "New \(name) record: \(grouped(score))"
            s.desc = startBest > 0 ? "\(place)That beats your old best by \(grouped(score - startBest))." : "\(place)That is the score to beat."
        } else if startBest > 0 {
            s.title = Double(gap) <= max(30, Double(startBest) * 0.15) ? "So close: \(grouped(score))" : "Score: \(grouped(score))"
            s.desc = "\(place)\(gap == 0 ? "That ties your best" : "\(grouped(gap)) short of your best of \(grouped(startBest))")." + (nextUp > 0 && nextUp < gap ? " \(grouped(nextUp)) more would have taken #\(rank - 1)." : "")
        } else {
            s.title = "Score: \(grouped(score))"
            s.desc = score > 0 ? place.trimmingCharacters(in: .whitespaces) : "Pop an orb to put a score on the board."
        }
        if mode == .story { storyResult(played: played, into: &s) }
        if played && score > 0 && ChallengeCode.supports(mode) { s.code = ChallengeCode.make(mode: mode, seed: roundSeed, score: score) }
        if let c = challenge, played {
            let won = score > c.target
            s.challengeWon = won
            s.title = won ? "Challenge won: \(grouped(score))" : "Challenge lost: \(grouped(score))"
            s.desc = won ? "You beat their \(grouped(c.target)) by \(grouped(score - c.target)). Send your code back."
                         : "\(grouped(c.target - score + 1)) more would have beaten their \(grouped(c.target)). Play again for another go at the same orbs."
        }
        if played { profile.persist() }
        if record || s.cleared { fanfare([523, 659, 784, 1047, 1319]); flash("#facc15") } else if played { tone(330, 0.3, 0.2, .triangle, 165) }
        mood = !played ? .idle : (record || s.cleared || s.challengeWon == true) ? .happy : mode == .story ? .sad : .idle
        moodT = 0
        lastSummary = s
        emit(.ended(s))
    }

    /// Ends a Race or Duel. Leaving from the pause menu abandons it: nothing is paid and nothing is counted.
    private func endVersus(quit: Bool) {
        guard let v = versus else { return }
        let ran = state == .playing && !quit
        versus = nil
        state = .menu
        paused = false
        for sd in v.sides { for o in sd.orbs { let p = sd.flip ? v.mirror(sd, o.x, o.y) : (o.x, o.y); burst(p.0, p.1, o.color, 8) } }

        let a = v.sides[0]
        var s = RoundSummary()
        s.played = ran; s.mode = v.kind; s.label = cfg.label
        s.score = a.score; s.hits = a.hits; s.accuracy = a.accuracy; s.bestStreak = a.best; s.bullseyes = a.bull
        s.canShare = false
        var won = false
        if v.kind == .race {
            let order = v.ranking()
            let place = v.place
            won = ran && place == 1
            if ran {
                let earned = [30, 15, 8, 4][place - 1]
                profile.data.sparks += earned
                profile.data.race.races += 1
                // Rivals learn your pace: half of the new rating comes from how fast you actually scored, then a nudge for where you placed.
                let paceRating = (Double(a.score) / max(5, v.t) * 0.85 - 26) / 40
                profile.data.race.rating = clamp(profile.data.race.rating * 0.5 + paceRating * 0.5 + [0.06, 0, -0.1, -0.18][place - 1], 0, 2.5)
                if won {
                    profile.data.race.wins += 1
                    if profile.data.race.wins >= 3 { profile.unlockBadge("champion") }
                }
                profile.data.games += 1
                profile.data.pops += a.hits
                if profile.data.pops >= 500 { profile.unlockBadge("centurion") }
                var r = RoundReport()
                r.mode = .race; r.score = a.score; r.pops = a.hits; r.acc = a.accuracy; r.streak = a.best; r.bull = a.bull
                r.raceWin = won ? 1 : 0; r.zaps = a.sent
                s.sparks = earned + profile.scoreMissions(r)
            }
            s.title = !ran ? "Race abandoned" : won ? "You won the race!" : "\(VersusGame.places[place - 1]) place"
            s.desc = order.enumerated().map { i, q in
                "\(i + 1). \(q === a ? "You" : q.name) " + (q.finishT.map { String(format: "%.1fs", $0) } ?? "\(Int(q.points.rounded())) pts")
            }.joined(separator: " · ")
        } else {
            let b = v.sides[1]
            won = ran
            s.showStats = false
            if ran {
                profile.data.games += 1
                profile.data.pops += a.hits + b.hits
            }
            s.title = ran ? "\(v.duelWinner.name) wins!" : "Duel ended"
            s.desc = "Player 1 \(a.score), Player 2 \(b.score)." + (ran ? " Best of three?" : "")
        }
        if ran { roundsPlayed += 1; profile.persist() }
        if won { fanfare([523, 659, 784, 1047, 1319]); flash("#facc15") } else if ran { tone(330, 0.3, 0.2, .triangle, 165) }
        mood = .idle; moodT = 0
        lastSummary = s
        emit(.ended(s))
    }

    private func storyResult(played: Bool, into s: inout RoundSummary) {
        guard let lv = level else { return }
        let v = storyValue
        let st = played ? lv.t.filter { v >= $0 }.count : 0
        let before = profile.stars(storyIndex)
        var line = ""
        if st > before {
            profile.setStars(storyIndex, st)
            let gain = (st - before) * 5
            profile.data.sparks += gain
            s.sparks += gain
            line = " +\(gain) ⚡ for new stars."
            if before == 0 && storyIndex % 6 == 5 { // world finished
                let w = GameData.worlds[storyIndex / 6]
                if !profile.data.themes.contains(w.theme) {
                    profile.data.themes.append(w.theme)
                    profile.onToast("World cleared! Theme won: \(GameData.theme(w.theme).label)")
                } else {
                    profile.data.sparks += 30
                    profile.onToast("World cleared! +30 ⚡")
                }
            }
        }
        let stars = String(repeating: "★", count: st) + String(repeating: "☆", count: 3 - st)
        s.stars = st; s.cleared = st > 0; s.storyIndex = storyIndex
        if st > 0 {
            s.title = "\(GameData.levelName(storyIndex)) cleared \(stars)"
            s.desc = "\(lv.title): \(grouped(v)) \(lv.goal.unit).\(line)" + (st < 3 ? " Three stars needs \(grouped(lv.t[2]))." : "") + (storyIndex == GameData.levels.count - 1 ? " That was the Spark Thief. Every spark is home." : "")
        } else {
            s.title = "\(GameData.levelName(storyIndex)) · not yet"
            s.desc = "\(GameData.goalText(lv, star: 0)). You got \(grouped(v))." + (lv.goal == .clean && stats.bombs > 0 ? " A trap got you, so the run did not count." : "")
        }
    }

    // MARK: Spawning

    private func freeSpot(_ pad: Double) -> (x: Double, y: Double) {
        let all = StageRect(x: 0, y: 0, w: width, h: height), f = liveFold
        var best = Fold.clear(x: width / 2, y: height / 2, pad: pad, fold: f, in: all), bestD = -Double.infinity
        for _ in 0..<12 {
            let p = Fold.clear(x: pad + rnd() * max(10, width - pad * 2), y: pad + rnd() * max(10, height - pad * 2), pad: pad, fold: f, in: all)
            let x = p.x, y = p.y
            var d = Double.infinity
            for o in orbs { d = min(d, hypot(x - o.x, y - o.y) - o.maxR) }
            if let b = trap { d = min(d, hypot(x - b.x, y - b.y) - b.maxR) }
            if d > bestD { bestD = d; best = (x, y) }
            if d > 70 { break }
        }
        return best
    }

    private var difficulty: Double { 1 + min(0.95, Double(hits) * 0.042) }

    private func makeOrb() -> Orb {
        let roll = rnd()
        var kind = OrbKind.normal
        let goldChance = 0.13 / (1 + Double(golds) * 0.35) // each gold makes the next one rarer, so a round cannot be stretched forever
        if hits >= 3 && roll < goldChance { kind = .gold }
        else if hits >= 4 && roll >= 0.13 && roll < 0.23 { kind = .ice }
        else if hits >= 6 && roll >= 0.23 && roll < 0.33 { kind = .split }
        else if twist == .splitstorm && roll >= 0.33 && roll < 0.62 { kind = .split }
        else if hits >= 10 && roll >= 0.62 && roll < 0.71 { kind = .flip }
        if let lv = level { // a story level only deals the orbs it is about
            if kind != .normal && !lv.kinds.contains(kind) { kind = .normal }
            if let f = lv.feature, kind == .normal, hits >= 1, rnd() < 0.32 { kind = f }
        }
        let special = kind != .normal
        var maxR = special ? 31 : max(28, cfg.radius - Double(hits / 10))
        if twist == .tiny { maxR *= 0.7 }
        let pos = freeSpot(maxR + 14)
        let palette = GameData.theme(themeID).colors
        let pick = palette[min(palette.count - 1, Int(rnd() * Double(palette.count)))]
        let color = kind == .gold ? "#facc15" : kind == .ice ? "#67e8f9" : kind == .split ? "#a78bfa" : pick
        var vx = 0.0, vy = 0.0
        if hits >= 8 || twist == .movers {
            let a = rnd() * .pi * 2
            let sp = cfg.speed + min(40, Double(hits) * 1.5) + (twist == .movers ? 35 : 0)
            vx = cos(a) * sp; vy = sin(a) * sp
        }
        var ttl = (cfg.ttl / difficulty) * (special ? 0.9 : 1) * (1 + 0.14 * Double(perk("slow")))
        if kind == .flip {
            ttl = max(2.6, ttl * 1.4)
            hint("flip", pos.x, pos.y - 52, "FLIPPER · wait for green", "#4ade80")
        }
        return Orb(id: newID(), kind: kind, x: pos.x, y: pos.y, vx: vx, vy: vy, maxR: maxR, minR: twist == .tiny ? 9 : 12, ttl: ttl, color: color)
    }

    private func spawnBoss() {
        let bt: BossType
        switch level?.boss {
        case .some(.all): bt = BossType.allCases[1 + stats.boss % 3]
        case .some(.one(let t)): bt = t
        case .none: bt = rnd() < 0.4 ? .classic : BossType.allCases[1 + min(2, Int(rnd() * 3))]
        }
        let sp = cfg.speed * 0.9
        func add(_ kind: OrbKind) {
            let pos = freeSpot(60), a = rnd() * .pi * 2
            let o = Orb(id: newID(), kind: kind, x: pos.x, y: pos.y, vx: cos(a) * sp, vy: sin(a) * sp, maxR: 46, minR: 16, ttl: 7, color: "#d946ef")
            o.bossType = bt; o.hp = 3
            orbs.append(o)
        }
        add(.boss)
        if bt == .decoy { add(.decoy); add(.decoy) }
        shake(5, 0.25)
        popup(width / 2, 54, isXmas && bt == .classic ? "A GIFT IS ARRIVING!" : bt.call, "#e879f9", 20)
        tone(180, 0.35, 0.2, .sawtooth, 360)
    }

    /// The two bombs circling a guarded Boss.
    func guards(of o: Orb) -> [(x: Double, y: Double)] {
        let r = o.radius
        return [0.0, 1.0].map { k in
            let a = o.age * 2.3 + k * .pi
            return (o.x + cos(a) * (r + 24), o.y + sin(a) * (r + 24))
        }
    }

    private func spawnMinis(_ o: Orb) {
        let gid = newID()
        groups[gid] = 0
        let base = rnd() * .pi * 2
        for i in 0..<3 {
            let a = base + Double(i) * .pi * 2 / 3
            let m = Orb(id: newID(), kind: .mini, x: o.x + cos(a) * 14, y: o.y + sin(a) * 14, vx: cos(a) * 95, vy: sin(a) * 95, maxR: 21, minR: 10, ttl: 1.9, color: "#c4b5fd", age: 0.1)
            m.group = gid
            orbs.append(m)
        }
    }

    private func syncOrbs() {
        let want = feverT > 0 ? 3 : 1
        var have = orbs.filter { $0.isCore }.count
        while have < want { orbs.append(makeOrb()); have += 1 }
        var i = orbs.count - 1
        while i >= 0 && have > want {
            if orbs[i].isCore { burst(orbs[i].x, orbs[i].y, orbs[i].color, 6); orbs.remove(at: i); have -= 1 }
            i -= 1
        }
        let mines = twist == .minefield
        let trapChance = mines ? 0.9 : level != nil ? (level!.traps.isEmpty ? 0 : 0.45) : cfg.bomb
        if trap == nil && trapChance > 0 && hits >= (mines || level != nil ? 1 : 4) && rnd() < trapChance {
            let pos = freeSpot(42)
            let ttl = mines ? 2.4 : 1.7
            let pool = level.flatMap { $0.traps.isEmpty ? nil : $0.traps } ?? TrapKind.allCases.filter { mines || hits >= $0.from }
            let type = pool[min(pool.count - 1, Int(rnd() * Double(pool.count)))]
            trap = Trap(type: type, x: pos.x, y: pos.y, ttl: ttl, life: ttl)
            hint(type.rawValue, pos.x, pos.y - 44, type.hint, type.ring)
        }
        // A lit Fuse is the opposite of a trap: tap it in time or it blows.
        let fuseOn = level != nil ? (level!.fuse && hits >= 2) : hits >= 7
        if fuseOn && feverT <= 0 && !orbs.contains(where: { $0.kind == .fuse }) && rnd() < (level != nil ? 0.3 : 0.1) {
            let pos = freeSpot(44)
            orbs.append(Orb(id: newID(), kind: .fuse, x: pos.x, y: pos.y, maxR: 30, minR: 18, ttl: 2.8, color: "#f97316"))
            hint("fuse", pos.x, pos.y - 50, "FUSE · tap to defuse!", "#fb923c")
            tone(660, 0.08, 0.14, .square, 880)
        }
    }

    // MARK: Rules

    /// Adds seconds to the clock. A story level only hands out eight extra seconds in total,
    /// so a level full of gold orbs still ends. Returns false when nothing was added.
    private func addTime(_ seconds: Double) -> Bool {
        if level != nil {
            guard extraTime < 8 else { return false }
            extraTime += seconds
        }
        timeLeft += seconds
        return true
    }

    private func setStreak(_ n: Int) {
        streak = n
        if streak > bestStreak { bestStreak = streak }
        mult = min(5, 1 + streak / 3)
    }

    private func loseStreak(_ x: Double, _ y: Double, _ label: String) {
        if streak > 0 || label != "MISS" {
            if label == "BOOM!" { tone(150, 0.26, 0.28, .sawtooth, 50) } else { tone(220, 0.14, 0.18, .triangle, 110) }
            popup(x, y, streak >= 6 ? "\(label) · streak lost" : label, "#f87171")
        }
        setStreak(0)
        bullRun = 0
        setMood(label == "MISS" || label == "TOO SLOW" || label == "ESCAPED" ? .sad : .ouch, 1)
        if feverT <= 0 { fever = max(0, fever - 10) }
    }

    private func loseLife() {
        guard mode == .survival else { return }
        lives -= 1
        flash("#ef4444")
        emit(.haptic(.bad))
        if lives <= 0 { endRound() }
    }

    private func startFever() {
        fever = 0
        feverDur = 5 + 2 * Double(perk("fever"))
        feverT = feverDur
        stats.fever += 1
        profile.unlockBadge("fever_rush")
        shake(6, 0.3)
        flash("#facc15")
        popup(width / 2, height / 2, "FEVER! ×2 · 3 ORBS", "#facc15", 24)
        fanfare([523, 659, 784, 1047])
        emit(.haptic(.big))
    }

    func bonusDescription(_ item: BonusItem) -> String {
        switch item.id {
        case "star": return "+300 points"
        case "clock": return mode == .survival ? (lives < maxLives ? "+1 life" : "Full health: +150 points") : (level != nil && extraTime >= 8 ? "Clock is full: +150 points" : "+5 seconds")
        case "fever": return "Instant Fever"
        case "frost": return "Slow motion for 6 seconds"
        case "shield": return "Blocks your next bomb"
        default: return "+15 Sparks"
        }
    }

    /// A cracked Boss drops its prize onto the stage. It only counts if you tap it before its ring runs out.
    private func dropBonus(_ o: Orb) {
        let item = GameData.bonusItems.randomElement()!
        let a = Double.random(in: 0..<(.pi * 2))
        pickup = Pickup(item: item, x: o.x, y: o.y, vx: cos(a) * 60, vy: sin(a) * 60)
        tone(988, 0.2, 0.18, .sine, 1568)
    }

    private func captureBonus() {
        guard let o = pickup else { return }
        let item = o.item
        pickup = nil
        let desc = bonusDescription(item) // read before the effect changes lives
        switch item.id {
        case "star": score += 300
        case "clock":
            if mode != .survival { if !addTime(5) { score += 150 } } else if lives < maxLives { lives += 1 } else { score += 150 }
        case "fever": if feverT > 0 { feverT += 3 } else { startFever() }
        case "frost": slowT = 6 + 2 * Double(perk("frost"))
        case "shield": perks["shield"] = min(3, perk("shield") + 1)
        default: profile.data.sparks += 15
        }
        showcase = Showcase(item: item, desc: desc, x: o.x, y: o.y)
        burst(o.x, o.y, item.color, 20)
        emit(.haptic(.prize))
        holdT = 0.6 // the round waits while you look at your prize
        fanfare([784, 988, 1175, 1568])
    }

    private func popOrb(_ o: Orb, dist: Double) {
        let r = o.radius
        hits += 1
        setStreak(streak + 1)
        if streak >= 10 { profile.unlockBadge("combo_master") }

        if o.kind == .boss && o.hp > 1 {
            o.hp -= 1
            o.maxR -= 4
            shake(4, 0.15)
            tone(360 + Double(3 - o.hp) * 140, 0.16, 0.25, .triangle, 900)
            burst(o.x, o.y, "#f0abfc", 10)
            popup(o.x, o.y - r - 6, "CRACK! \(o.hp) left", "#f0abfc")
            emit(.haptic(.crack))
            return
        }

        orbs.removeAll { $0 === o }
        let bull = o.kind != .boss && dist <= max(5, r * 0.36 * bullseyeScale)
        if bull { bullseyes += 1; bullRun += 1; if bullRun >= 5 { profile.unlockBadge("dead_centre") } } else { bullRun = 0 }

        let base: Double
        switch o.kind {
        case .normal: base = 10
        case .gold, .flip: base = 30
        case .ice, .split: base = 20
        case .mini: base = 15
        case .boss: base = 250
        case .fuse: base = 40
        case .decoy: base = 0
        case .power: base = 20
        }
        let feverMul = feverT > 0 ? 2 : 1
        let pts = Int((base * (bull ? 1.5 : 1) * Double(mult) * Double(feverMul) * (1 + 0.2 * Double(perk("greed")))).rounded())
        score += pts

        if feverT <= 0 {
            let gain = (o.kind == .boss ? 40.0 : o.kind == .mini ? 8 : 20) + (bull ? 5 : 0)
            fever = min(100, fever + gain * (twist == .feverish ? 2 : 1))
            if fever >= 100 { startFever() }
        }

        var text = "+\(pts)"
        var color = mult > 1 ? "#fbbf24" : "#f8fafc"
        if bull { text = "BULLSEYE +\(pts)" }
        if o.kind == .boss && o.bossType == .splitter && !o.child { // cracks into two smaller bosses
            for dir in [-1.0, 1.0] {
                let c = Orb(id: newID(), kind: .boss, x: clamp(o.x + dir * 30, 40, width - 40), y: o.y, vx: dir * 80, vy: Double.random(in: -40...40), maxR: 32, minR: 14, ttl: 5, color: "#e879f9")
                c.bossType = .splitter; c.child = true; c.hp = 1
                orbs.append(c)
            }
            shake(8, 0.3); flash("#e879f9")
            text = "SPLIT IN TWO! +\(pts)"; color = "#e879f9"
        } else if o.kind == .boss && orbs.contains(where: { $0.kind == .boss }) {
            text = "ONE MORE! +\(pts)"; color = "#e879f9"; shake(6, 0.25)
        } else if o.kind == .boss {
            for d in orbs where d.kind == .decoy { burst(d.x, d.y, "#a21caf", 10) }
            orbs.removeAll { $0.kind == .decoy }
            profile.unlockBadge("boss_slayer")
            stats.boss += 1
            dropBonus(o)
            shake(10, 0.4); flash("#e879f9")
            text = isXmas ? "GIFT OPENED +\(pts)" : "BOSS JACKPOT +\(pts)"; color = "#e879f9"
            fanfare([392, 523, 659, 784, 1047])
        } else if o.kind == .gold {
            if mode != .survival { golds += 1 }
            stats.gold += 1
            if mode == .survival {
                if lives < maxLives { lives += 1; text += " · +1 life" } else { score += 50; text = "+\(pts + 50) · full health bonus" }
            } else if addTime(2) { text += " · +2s" }
            color = "#facc15"; shake(4, 0.18)
        } else if o.kind == .ice {
            slowT = 4 + 2 * Double(perk("frost")); stats.ice += 1; text += " · SLOW-MO"; color = "#67e8f9"; flash("#67e8f9")
        } else if o.kind == .fuse {
            stats.fuse += 1
            text = "DEFUSED +\(pts)"; color = "#fb923c"; shake(3, 0.14)
        } else if o.kind == .flip {
            stats.flip += 1
            text = "GOOD TIMING +\(pts)"; color = "#4ade80"
        } else if o.kind == .split {
            spawnMinis(o); text += " · SPLIT!"; color = "#c4b5fd"
        } else if o.kind == .mini {
            color = "#c4b5fd"
            if let g = o.group {
                groups[g, default: 0] += 1
                if groups[g] == 3 {
                    score += 50 * feverMul
                    profile.unlockBadge("clean_sweep")
                    stats.sweep += 1
                    popup(o.x, o.y - 34, "CLEAN SWEEP +\(50 * feverMul)", "#c4b5fd", 19)
                }
            }
        } else if mult >= 4 || feverT > 0 {
            shake(2.5, 0.12)
        }
        if feverT > 0 && o.kind == .normal { color = "#facc15" }

        // The pop gets higher as the streak grows.
        let pitch = 460 + min(Double(streak) * 25, 450)
        if o.kind == .ice { tone(pitch, 0.16, 0.25, .triangle, pitch * 0.6) }
        else if o.kind == .gold || o.kind == .boss || feverT > 0 { tone(pitch, 0.16, 0.25, .triangle, pitch * 2.1) }
        else { tone(pitch, 0.14, 0.26, .sine, pitch * 1.6) }
        if bull { tone(pitch * 2, 0.12, 0.12, .sine, pitch * 3, delay: 0.04) }
        emit(.haptic(o.kind == .boss ? .big : bull ? .bullseye : .pop))
        setMood(bull || o.kind == .boss ? .wow : .happy, bull ? 0.7 : 0.45)
        burst(o.x, o.y, o.color, o.kind == .boss ? 30 : (bull || o.kind != .normal || feverT > 0) ? 18 : 12, r)
        popup(o.x, o.y - r - 4, mult > 1 && !bull && o.kind == .normal ? "\(text) (x\(mult))" : text, color, bull ? 19 : 17)

        if score >= 100 { profile.unlockBadge("first_spark") }
        if mode == .insane && score >= 800 { profile.unlockBadge("insane_legend") }
        if mode == .survival && hits >= 40 { profile.unlockBadge("survivor") }
        syncOrbs()
    }

    private func milestones() {
        guard state == .playing else { return }
        if (mode == .survival || twist == .bossrush || level?.boss != nil) && hits >= nextBossAt {
            nextBossAt += level?.boss != nil ? 6 : twist == .bossrush ? 10 : 30
            if !orbs.contains(where: { $0.kind == .boss }) { spawnBoss() }
        }
        if mode == .survival && hits >= nextPerkAt { nextPerkAt += 15; offerPerks() }
    }

    private func offerPerks() {
        var pool = GameData.perks.filter { perk($0.id) < $0.max }
        perkPicks = []
        while perkPicks.count < 2 && !pool.isEmpty { perkPicks.append(pool.remove(at: Int.random(in: 0..<pool.count))) }
        guard !perkPicks.isEmpty else { return }
        state = .perk
        perkLock = 0.55 // you were tapping fast a moment ago: ignore stray taps
        fanfare([659, 784, 988])
        emit(.perkOffer)
    }

    /// Text under a perk card: what level this pick would bring it to.
    func perkNote(_ p: PerkDef) -> String {
        p.id == "shield" ? "Holding \(perk("shield")) now" : "Level \(perk(p.id) + 1) of \(p.max)"
    }

    @discardableResult
    func takePerk(_ id: String) -> Bool {
        guard state == .perk, perkLock <= 0, let def = perkPicks.first(where: { $0.id == id }) else { return false }
        perks[id] = perk(id) + 1
        stats.perks += 1
        if id == "heart" { maxLives += 1; lives += 1 }
        state = .playing
        for o in orbs { o.life = min(o.ttl, o.life + 0.7) } // time to get your finger back
        if var b = trap { b.life = min(b.ttl, b.life + 0.3); trap = b }
        popup(width / 2, height / 2, def.label.uppercased(), "#4ade80", 22)
        tone(660, 0.2, 0.2, .triangle, 1320)
        return true
    }

    private func hitTrap() {
        guard let b = trap else { return }
        if perk("shield") > 0 {
            perks["shield"] = perk("shield") - 1
            burst(b.x, b.y, "#4ade80", 14)
            popup(b.x, b.y - 14, "SHIELDED", "#4ade80")
            tone(520, 0.18, 0.2, .triangle, 780)
            trap = nil
            return
        }
        stats.bombs += 1
        trap = nil
        burst(b.x, b.y, b.type.ring, 20)
        emit(.haptic(.bad))
        switch b.type {
        case .poison:
            shake(6, 0.3); flash("#4ade80")
            loseStreak(b.x, b.y - 14, "POISONED!")
            fever = 0
            if feverT > 0 { feverT = 0; syncOrbs() }
            popup(b.x, b.y + 22, "Fever drained", "#86efac", 14)
        case .ink:
            shake(6, 0.3)
            loseStreak(b.x, b.y - 14, "SPLAT!")
            inkT = 3.5
            inkBlots = (0..<7).map { _ in InkBlot(x: .random(in: 0...width), y: .random(in: 0...height), r: .random(in: 44...84), a: .random(in: 0...6.28)) }
        case .thief:
            let take = min(score, max(50, Int((Double(score) * 0.1).rounded())))
            shake(6, 0.3); flash("#c084fc")
            score -= take
            loseStreak(b.x, b.y - 14, "ROBBED!")
            popup(b.x, b.y + 22, "−\(take) points", "#d8b4fe", 14)
        case .bomb:
            shake(9, 0.35); flash("#ef4444")
            score = max(0, score - 30)
            if mode != .survival { timeLeft = max(1, timeLeft - 2) }
            loseStreak(b.x, b.y - 14, "BOOM!")
            popup(b.x, b.y + 22, mode == .survival ? "−30 · −1 life" : "−30 · −2s", "#fca5a5", 14)
            loseLife()
        }
    }

    /// Tapped a Flipper while it was red, a decoy Boss, or a Boss guard.
    private func hitSpikes(x: Double, y: Double, orb: Orb?, word: String = "SPIKED!", why: String = "too early") {
        if let o = orb { orbs.removeAll { $0 === o } }
        if perk("shield") > 0 {
            perks["shield"] = perk("shield") - 1
            burst(x, y, "#4ade80", 14); popup(x, y - 14, "SHIELDED", "#4ade80"); tone(520, 0.18, 0.2, .triangle, 780)
        } else {
            stats.bombs += 1
            shake(7, 0.3); flash("#ef4444"); emit(.haptic(.bad))
            burst(x, y, "#ef4444", 18)
            score = max(0, score - 20)
            loseStreak(x, y - 14, word)
            popup(x, y + 22, "−20 · \(why)", "#fca5a5", 14)
        }
        if orb != nil { syncOrbs() }
    }

    /// A touch on the stage, in stage coordinates.
    func tap(x: Double, y: Double) {
        guard state == .playing, !paused else { return }
        emit(.ring(x: x, y: y, color: "#ffffff")) // every touch leaves a ripple
        if let v = versus { v.tap(x: x, y: y); return }
        if let p = pickup, hypot(x - p.x, y - p.y) <= 44 { captureBonus(); return } // grabbing a prize is not a pop: no tap or streak change
        clicks += 1
        var target: Orb?, best = Double.infinity
        for o in orbs {
            let d = hypot(x - o.x, y - o.y)
            if d <= o.radius + (o.kind == .mini ? 11 : 8) && d < best { best = d; target = o }
        }
        if let b = trap {
            let d = hypot(x - b.x, y - b.y)
            if d <= b.radius + 3 && d < best { hitTrap(); return }
        }
        for o in orbs where o.kind == .boss && o.bossType == .guarded {
            for g in guards(of: o) where hypot(x - g.x, y - g.y) <= 15 {
                hitSpikes(x: g.x, y: g.y, orb: nil, word: "ZAPPED!", why: "that was a guard")
                return
            }
        }
        if let t = target, t.kind == .decoy { hitSpikes(x: t.x, y: t.y, orb: t, word: "DECOY!", why: "a fake Boss") }
        else if let t = target, t.kind == .flip, t.flipDanger { hitSpikes(x: t.x, y: t.y, orb: t) }
        else if let t = target { popOrb(t, dist: best); milestones() }
        else { emit(.ring(x: x, y: y, color: "#f87171")); loseStreak(x, y - 10, "MISS") }
    }

    // MARK: The clock

    private func update(_ dt: Double) {
        let g = slowT > 0 ? 0.45 : 1.0
        if slowT > 0 { slowT = max(0, slowT - dt) }
        elapsed += dt
        if elapsed >= Double(timeline.count + 1) && timeline.count < 900 { timeline.append(score) } // score at each whole second, for the pace marker

        if mode != .survival {
            if let lv = level { timeLeft = min(timeLeft, lv.time) } // story levels cannot bank more time than they start with
            timeLeft -= dt
            let sec = Int(timeLeft.rounded(.up))
            if sec != lastTickSec {
                lastTickSec = sec
                if sec <= 3 && sec > 0 { tone(880, 0.08, 0.14, .square) }
            }
            if timeLeft <= 5 && !bossDone && twist != .bossrush && level == nil { bossDone = true; spawnBoss() }
            if timeLeft <= 0 {
                if pickup != nil { timeLeft = 0.01 } // the buzzer waits while a prize is still up for grabs
                else { timeLeft = 0; endRound(); return }
            }
        }

        if feverT > 0 {
            feverT -= dt
            if feverT <= 0 { feverT = 0; syncOrbs() }
        }

        for o in orbs { // a snapshot: the list changes as orbs run out
            guard orbs.contains(where: { $0 === o }) else { continue }
            o.age += dt
            o.x += o.vx * dt * g
            o.y += o.vy * dt * g
            let pad = o.maxR * 0.6 + 12
            if o.x < pad { o.x = pad; o.vx = abs(o.vx) } else if o.x > width - pad { o.x = width - pad; o.vx = -abs(o.vx) }
            if o.y < pad { o.y = pad; o.vy = abs(o.vy) } else if o.y > height - pad { o.y = height - pad; o.vy = -abs(o.vy) }
            if o.vx != 0 || o.vy != 0 { Fold.bounce(o, pad: pad, fold: liveFold) }
            if o.kind == .flip { o.color = o.flipDanger ? "#ef4444" : "#22c55e" }
            if feverT <= 0 || o.kind == .mini || o.kind == .fuse { o.life -= dt * g }
            guard o.life <= 0 else { continue }
            orbs.removeAll { $0 === o }
            if o.kind == .fuse {
                shake(11, 0.4); flash("#f97316"); emit(.haptic(.bad))
                burst(o.x, o.y, "#f97316", 30, 40)
                score = max(0, score - 40)
                if mode != .survival { timeLeft = max(1, timeLeft - 3) }
                loseStreak(o.x, o.y - 14, "KABOOM!")
                popup(o.x, o.y + 22, mode == .survival ? "−40 · −1 life" : "−40 · −3s", "#fdba74", 14)
                loseLife()
                if state != .playing { return }
            }
            if o.isCore {
                loseStreak(o.x, o.y, mode == .survival ? "ESCAPED" : "TOO SLOW")
                loseLife()
                if state != .playing { return }
                syncOrbs()
            }
        }
        if var b = trap {
            b.age += dt
            b.life -= dt * g
            trap = b.life <= 0 ? nil : b
        }
        if inkT > 0 { inkT = max(0, inkT - dt) }
        if var k = pickup {
            k.age += dt; k.life -= dt * g
            k.x += k.vx * dt * g; k.y += k.vy * dt * g
            if k.x < 50 { k.x = 50; k.vx = abs(k.vx) } else if k.x > width - 50 { k.x = width - 50; k.vx = -abs(k.vx) }
            if k.y < 60 { k.y = 60; k.vy = abs(k.vy) } else if k.y > height - 60 { k.y = height - 60; k.vy = -abs(k.vy) }
            if k.life <= 0 {
                popup(k.x, k.y, "\(k.item.name) got away", "#94a3b8")
                tone(300, 0.2, 0.14, .triangle, 150)
                pickup = nil
            } else { pickup = k }
        }
    }
}
