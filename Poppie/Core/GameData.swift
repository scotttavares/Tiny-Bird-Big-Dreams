import Foundation

// The fixed content of the game: modes, story levels, perks, missions, themes, badges and prizes.

enum ModeID: String, Codable, CaseIterable {
    case chill, arcade, insane, survival, daily, story, race, duel

    /// Race and Duel run on their own small rule set (see Versus.swift).
    var isVersus: Bool { self == .race || self == .duel }
}

struct ModeConfig {
    var label: String
    var time: Double      // 0 means no clock
    var radius: Double
    var ttl: Double
    var bomb: Double      // chance of a trap each time the stage refills
    var speed: Double
    var blurb: String
}

enum OrbKind: String, Codable {
    case normal, gold, ice, split, mini, boss, fuse, flip, decoy
    case power      // the orange ? orb in Race and Duel
}

enum TrapKind: String, Codable, CaseIterable {
    case bomb, poison, ink, thief

    var from: Int { switch self { case .bomb: return 4; case .poison: return 8; case .ink: return 12; case .thief: return 16 } }
    var body: String { switch self { case .bomb: return "#991b1b"; case .poison: return "#166534"; case .ink: return "#1e293b"; case .thief: return "#6b21a8" } }
    var ring: String { switch self { case .bomb: return "#ef4444"; case .poison: return "#4ade80"; case .ink: return "#94a3b8"; case .thief: return "#c084fc" } }
    var icon: String { switch self { case .bomb: return "✕"; case .poison: return "☠"; case .ink: return "✺"; case .thief: return "$" } }
    var ink: String { switch self { case .bomb: return "#fee2e2"; case .poison: return "#dcfce7"; case .ink: return "#e2e8f0"; case .thief: return "#f3e8ff" } }
    var hint: String {
        switch self {
        case .bomb: return "BOMB · do not tap"
        case .poison: return "POISON · drains your Fever"
        case .ink: return "INK · blots the stage"
        case .thief: return "THIEF · steals your points"
        }
    }
}

enum BossType: String, CaseIterable {
    case classic, splitter, decoy, guarded

    var call: String {
        switch self {
        case .classic: return "BOSS ORB INCOMING!"
        case .splitter: return "TWIN BOSS · it splits!"
        case .decoy: return "WHICH ONE IS REAL?"
        case .guarded: return "GUARDED BOSS · mind the bombs"
        }
    }
}

enum BossRule { case one(BossType), all }

enum TwistID: String, CaseIterable {
    case movers, minefield, tiny, feverish, bossrush, splitstorm

    var label: String {
        switch self {
        case .movers: return "On the Move"
        case .minefield: return "Minefield"
        case .tiny: return "Tiny Orbs"
        case .feverish: return "Fever Pitch"
        case .bossrush: return "Boss Rush"
        case .splitstorm: return "Split Storm"
        }
    }
    var desc: String {
        switch self {
        case .movers: return "Every orb moves from the first pop, and faster than usual."
        case .minefield: return "There is almost always a bomb on screen, and it lingers."
        case .tiny: return "Every orb is 30% smaller."
        case .feverish: return "The Fever bar fills twice as fast."
        case .bossrush: return "A Boss orb arrives every 10 pops."
        case .splitstorm: return "Splitters are everywhere."
        }
    }
}

enum GoalKind: String {
    case score, clean, bull, streak, gold, ice, sweep, fuse, flip, acc, boss

    var unit: String {
        switch self {
        case .score, .clean: return "points"
        case .bull: return "bullseyes"
        case .streak: return "pops in a row"
        case .gold: return "gold orbs"
        case .ice: return "ice orbs"
        case .sweep: return "clean sweeps"
        case .fuse: return "fuses defused"
        case .flip: return "Flippers on green"
        case .acc: return "% accuracy"
        case .boss: return "bosses beaten"
        }
    }
    var note: String? {
        switch self {
        case .clean: return "without touching a trap"
        case .acc: return "with at least 15 pops"
        default: return nil
        }
    }
}

/// What a finished (or running) round looks like to goals and missions.
struct RoundReport {
    var mode: ModeID = .arcade
    var score = 0, pops = 0, acc = 0, streak = 0, bull = 0
    var gold = 0, ice = 0, boss = 0, fever = 0, sweep = 0, bombs = 0, perks = 0, fuse = 0, flip = 0
    var raceWin = 0, zaps = 0

    func value(_ goal: GoalKind) -> Int {
        switch goal {
        case .score: return score
        case .clean: return bombs > 0 ? 0 : score
        case .bull: return bull
        case .streak: return streak
        case .gold: return gold
        case .ice: return ice
        case .sweep: return sweep
        case .fuse: return fuse
        case .flip: return flip
        case .acc: return pops >= 15 ? acc : 0
        case .boss: return boss
        }
    }
}

struct LevelDef {
    var title: String
    var goal: GoalKind
    var t: [Int]            // targets for one, two and three stars
    var time: Double
    var kinds: [OrbKind] = []
    var traps: [TrapKind] = []
    var feature: OrbKind? = nil
    var fuse = false
    var boss: BossRule? = nil
    var twist: TwistID? = nil
    var radius: Double = 38
    var ttl: Double = 2.2
    var speed: Double = 70
    var tip: String = ""
}

struct WorldDef { var name: String; var theme: String; var intro: String }

struct PerkDef { var id: String; var label: String; var tag: String; var desc: String; var max: Int }

struct MissionDef {
    var id: String
    var text: String
    var goal: Int
    var reward: Int
    var round: Bool        // true: must be met inside one round; false: adds up across rounds
    var val: (RoundReport) -> Int
}

struct ThemeDef {
    var id: String; var label: String; var cost: Int; var win: String; var badge: String?; var colors: [String]; var accent: String; var bg: [String]
    /// The stage itself: the color at its center, then at its edges.
    var stage: [String]
}

struct BadgeDef { var id: String; var label: String; var desc: String }

struct BonusItem { var id: String; var icon: String; var name: String; var color: String }

struct ShopItem { var id: String; var label: String; var cost: Int }

enum ItemKind: String, CaseIterable, Codable {
    case outfit, skin, pop
    var title: String { switch self { case .outfit: return "Poppie"; case .skin: return "Orbs"; case .pop: return "Pops" } }
}

enum GameData {
    static let modes: [ModeID: ModeConfig] = [
        .chill: ModeConfig(label: "Chill", time: 25, radius: 42, ttl: 2.8, bomb: 0, speed: 50, blurb: "25 seconds, big slow orbs, no bombs. A warm-up."),
        .arcade: ModeConfig(label: "Arcade", time: 20, radius: 38, ttl: 2.1, bomb: 0.35, speed: 75, blurb: "20 seconds. Bombs appear and orbs start moving as you heat up."),
        .insane: ModeConfig(label: "Insane", time: 15, radius: 33, ttl: 1.5, bomb: 0.55, speed: 105, blurb: "15 seconds, small fast orbs, bombs everywhere."),
        .survival: ModeConfig(label: "Survival", time: 0, radius: 38, ttl: 2.4, bomb: 0.4, speed: 70, blurb: "No clock. Three lives: lose one for every orb that escapes or bomb you hit. Pick a perk every 15 pops."),
        .daily: ModeConfig(label: "Daily", time: 30, radius: 38, ttl: 2.1, bomb: 0.35, speed: 75, blurb: ""),
        .story: ModeConfig(label: "Story", time: 20, radius: 38, ttl: 2.1, bomb: 0, speed: 75, blurb: ""),
        .race: ModeConfig(label: "Race", time: 0, radius: 38, ttl: 2.1, bomb: 0.25, speed: 75, blurb: "First to 3,000 points against three rivals. Pop the orange ? orbs for power-ups, and watch out for theirs."),
        .duel: ModeConfig(label: "Duel", time: 0, radius: 32, ttl: 2.1, bomb: 0.25, speed: 70, blurb: "Two players, one screen, first to 1,500. Each of you takes half. Pop ? orbs to ink, shrink, freeze or bomb the other side.")
    ]
    /// Race and Duel, offered on their own row under the main picker.
    static let versusModes: [ModeID] = [.race, .duel]
    /// The modes offered on the main picker.
    static let pickerModes: [ModeID] = [.chill, .arcade, .insane, .survival]
    /// Modes that keep a local leaderboard.
    static let boardModes: [ModeID] = [.chill, .arcade, .insane, .survival, .daily]

    static let items: [ItemKind: [ShopItem]] = [
        .outfit: [ShopItem(id: "none", label: "Just Poppie", cost: 0), ShopItem(id: "cap", label: "Ball Cap", cost: 20), ShopItem(id: "shades", label: "Shades", cost: 30),
                  ShopItem(id: "headphones", label: "Headphones", cost: 40), ShopItem(id: "wizard", label: "Wizard Hat", cost: 60), ShopItem(id: "crown", label: "Crown", cost: 90), ShopItem(id: "halo", label: "Halo", cost: 120)],
        .skin: [ShopItem(id: "glass", label: "Glass", cost: 0), ShopItem(id: "bubble", label: "Bubble", cost: 30), ShopItem(id: "candy", label: "Candy", cost: 50),
                ShopItem(id: "planet", label: "Planet", cost: 50), ShopItem(id: "gem", label: "Gem", cost: 80)],
        .pop: [ShopItem(id: "sparks", label: "Sparks", cost: 0), ShopItem(id: "confetti", label: "Confetti", cost: 40), ShopItem(id: "hearts", label: "Hearts", cost: 40), ShopItem(id: "fireworks", label: "Fireworks", cost: 70)]
    ]

    static let worlds: [WorldDef] = [
        WorldDef(name: "Neon City", theme: "cyber", intro: "A thief has scattered Poppie’s sparks across Neon City. Time to pop them back."),
        WorldDef(name: "Sunset Dunes", theme: "sunset", intro: "The trail leads into the dunes, where the orbs come with tricks."),
        WorldDef(name: "The Code", theme: "matrix", intro: "Inside the machine nothing is quite what it looks like."),
        WorldDef(name: "Grid Run", theme: "synthwave", intro: "The thief is fast. On the grid, so is everything else."),
        WorldDef(name: "The Core", theme: "inferno", intro: "The last sparks are down here, and the Spark Thief is waiting.")
    ]

    static let levels: [LevelDef] = [
        LevelDef(title: "First Pops", goal: .score, t: [150, 300, 450], time: 20, radius: 42, ttl: 2.6, tip: "Tap each orb before its ring runs out."),
        LevelDef(title: "Dead Center", goal: .bull, t: [4, 7, 10], time: 20, radius: 42, ttl: 2.6, tip: "Hit the white center for a bullseye."),
        LevelDef(title: "Keep It Going", goal: .streak, t: [8, 14, 20], time: 20, tip: "A miss or an escaped orb breaks your streak."),
        LevelDef(title: "Golden Seconds", goal: .gold, t: [2, 3, 5], time: 20, kinds: [.gold], feature: .gold, tip: "Gold orbs add two seconds."),
        LevelDef(title: "Do Not Touch", goal: .clean, t: [250, 450, 650], time: 25, traps: [.bomb], tip: "Red bombs cost points and time. Leave them alone."),
        LevelDef(title: "The Gatekeeper", goal: .boss, t: [1, 2, 3], time: 30, kinds: [.gold], boss: .one(.classic), tip: "A Boss takes three hits. Then tap its prize."),

        LevelDef(title: "Cold Snap", goal: .ice, t: [2, 3, 5], time: 22, kinds: [.ice], feature: .ice, tip: "Ice orbs slow everything down."),
        LevelDef(title: "Three for One", goal: .sweep, t: [1, 2, 3], time: 25, kinds: [.split], feature: .split, tip: "Pop a Splitter, then all three of its minis."),
        LevelDef(title: "Short Fuse", goal: .fuse, t: [2, 4, 6], time: 25, kinds: [.gold], fuse: true, tip: "A lit Fuse must be tapped before it blows."),
        LevelDef(title: "Fever Dream", goal: .score, t: [500, 800, 1100], time: 25, kinds: [.gold, .ice], twist: .feverish, tip: "The Fever bar fills twice as fast here."),
        LevelDef(title: "Poison Garden", goal: .clean, t: [400, 650, 900], time: 25, kinds: [.gold, .ice], traps: [.bomb, .poison], tip: "Green poison drains your Fever."),
        LevelDef(title: "The Twins", goal: .boss, t: [1, 2, 3], time: 35, kinds: [.gold, .ice], boss: .one(.splitter), tip: "This Boss splits in two when it cracks."),

        LevelDef(title: "Wait for Green", goal: .flip, t: [3, 5, 7], time: 25, kinds: [.flip], feature: .flip, tip: "Flippers are only safe while they are green."),
        LevelDef(title: "Pinpoint", goal: .bull, t: [5, 8, 12], time: 22, kinds: [.gold], twist: .tiny, tip: "Every orb is smaller in here."),
        LevelDef(title: "Blackout", goal: .clean, t: [450, 700, 950], time: 25, kinds: [.gold, .ice, .split], traps: [.ink, .bomb], tip: "Ink traps blot out the stage."),
        LevelDef(title: "Moving Targets", goal: .streak, t: [10, 16, 24], time: 22, kinds: [.gold], twist: .movers, ttl: 2.4, tip: "Everything moves from the first pop."),
        LevelDef(title: "Clean Code", goal: .acc, t: [80, 90, 96], time: 20, kinds: [.gold, .ice], traps: [.bomb], tip: "Every stray tap counts against you."),
        LevelDef(title: "The Impostors", goal: .boss, t: [1, 2, 3], time: 35, kinds: [.gold, .ice], boss: .one(.decoy), tip: "Only the Boss with the solid ring is real."),

        LevelDef(title: "Pickpocket", goal: .clean, t: [500, 800, 1100], time: 25, kinds: [.gold, .ice, .split], traps: [.thief, .bomb], tip: "A Thief takes a tenth of your score."),
        LevelDef(title: "Hot Hands", goal: .score, t: [700, 1000, 1300], time: 25, kinds: [.flip, .gold], feature: .flip, fuse: true, tip: "Fuses want speed. Flippers want patience."),
        LevelDef(title: "Overdrive", goal: .score, t: [500, 750, 1000], time: 18, kinds: [.gold, .ice], traps: [.bomb], radius: 33, ttl: 1.6, speed: 105, tip: "Small, fast and short."),
        LevelDef(title: "Minefield", goal: .streak, t: [10, 16, 22], time: 25, kinds: [.gold], twist: .minefield, tip: "There is nearly always a trap on screen."),
        LevelDef(title: "Split Storm", goal: .sweep, t: [2, 3, 5], time: 25, kinds: [.split, .gold], twist: .splitstorm, tip: "Splitters everywhere. Sweep them all."),
        LevelDef(title: "The Warden", goal: .boss, t: [1, 2, 3], time: 35, kinds: [.gold, .ice], boss: .one(.guarded), tip: "Bombs circle this Boss. Time your taps."),

        LevelDef(title: "Into the Fire", goal: .score, t: [900, 1300, 1700], time: 25, kinds: [.gold, .ice, .split, .flip], traps: [.bomb, .poison], fuse: true, ttl: 1.9, tip: "Everything you have learned, at once."),
        LevelDef(title: "Needle Work", goal: .bull, t: [10, 14, 18], time: 25, kinds: [.gold, .ice], traps: [.bomb], twist: .tiny, ttl: 2, tip: "Tiny orbs, and traps between them."),
        LevelDef(title: "Bomb Squad", goal: .fuse, t: [5, 7, 9], time: 30, kinds: [.gold], traps: [.bomb, .ink], fuse: true, ttl: 2, tip: "Defuse the Fuses. Ignore the bombs."),
        LevelDef(title: "Unbroken", goal: .streak, t: [20, 30, 40], time: 30, kinds: [.gold, .ice], twist: .minefield, ttl: 2, tip: "One slip ends the chain."),
        LevelDef(title: "Untouchable", goal: .clean, t: [900, 1300, 1700], time: 28, kinds: [.gold, .ice, .split, .flip], traps: [.bomb, .poison, .ink, .thief], fuse: true, ttl: 1.9, tip: "Every trap in the game. Touch none."),
        LevelDef(title: "The Spark Thief", goal: .boss, t: [2, 3, 4], time: 45, kinds: [.gold, .ice], traps: [.bomb], boss: .all, ttl: 2, tip: "The Thief uses every Boss trick in turn.")
    ]

    static func levelName(_ i: Int) -> String { "\(i / 6 + 1)-\(i % 6 + 1)" }

    static func goalText(_ lv: LevelDef, star: Int) -> String {
        let base = lv.goal == .acc ? "Reach \(lv.t[star])\(lv.goal.unit)" : "Get \(grouped(lv.t[star])) \(lv.goal.unit)"
        if let note = lv.goal.note { return "\(base) \(note)" }
        return base
    }

    static let perks: [PerkDef] = [
        PerkDef(id: "fever", label: "Long Fever", tag: "Fever+", desc: "Fever lasts 2 seconds longer", max: 3),
        PerkDef(id: "shield", label: "Bomb Shield", tag: "Shield", desc: "Absorbs your next bomb hit", max: 3),
        PerkDef(id: "eye", label: "Wide Eye", tag: "Eye", desc: "The bullseye zone is 40% bigger", max: 2),
        PerkDef(id: "slow", label: "Slow Fuse", tag: "Fuse", desc: "Orbs take 14% longer to shrink", max: 3),
        PerkDef(id: "greed", label: "Jackpot", tag: "Jackpot", desc: "Every pop is worth 20% more", max: 3),
        PerkDef(id: "frost", label: "Deep Freeze", tag: "Freeze", desc: "Slow motion lasts 2 seconds longer", max: 2),
        PerkDef(id: "heart", label: "Extra Heart", tag: "", desc: "One more life, already filled", max: 2)
    ]

    static let missions: [MissionDef] = [
        MissionDef(id: "gold3", text: "Pop 3 gold orbs in one round", goal: 3, reward: 15, round: true) { $0.gold },
        MissionDef(id: "bull12", text: "Land 12 bullseyes in one round", goal: 12, reward: 15, round: true) { $0.bull },
        MissionDef(id: "streak15", text: "Reach a 15 pop streak", goal: 15, reward: 15, round: true) { $0.streak },
        MissionDef(id: "acc85", text: "Finish a timed round at 85%+ accuracy with 15+ pops", goal: 1, reward: 20, round: true) { $0.mode != .survival && $0.pops >= 15 && $0.acc >= 85 ? 1 : 0 },
        MissionDef(id: "nobomb", text: "Finish Arcade or Insane with 15+ pops and no bomb hit", goal: 1, reward: 20, round: true) { ($0.mode == .arcade || $0.mode == .insane) && $0.pops >= 15 && $0.bombs == 0 ? 1 : 0 },
        MissionDef(id: "arcade1200", text: "Score 1,200 in one Arcade round", goal: 1200, reward: 20, round: true) { $0.mode == .arcade ? $0.score : 0 },
        MissionDef(id: "insane600", text: "Score 600 in one Insane round", goal: 600, reward: 25, round: true) { $0.mode == .insane ? $0.score : 0 },
        MissionDef(id: "chill1000", text: "Score 1,000 in one Chill round", goal: 1000, reward: 15, round: true) { $0.mode == .chill ? $0.score : 0 },
        MissionDef(id: "surv40", text: "Pop 40 orbs in one Survival run", goal: 40, reward: 20, round: true) { $0.mode == .survival ? $0.pops : 0 },
        MissionDef(id: "perk3", text: "Take 3 perks in one Survival run", goal: 3, reward: 20, round: true) { $0.perks },
        MissionDef(id: "boss2", text: "Crack 2 Boss orbs", goal: 2, reward: 15, round: false) { $0.boss },
        MissionDef(id: "racewin", text: "Win a Rival Race", goal: 1, reward: 20, round: false) { $0.raceWin },
        MissionDef(id: "zap3", text: "Hit rivals with 3 power-ups in Race", goal: 3, reward: 15, round: false) { $0.zaps },
        MissionDef(id: "fever3", text: "Trigger Fever 3 times", goal: 3, reward: 15, round: false) { $0.fever },
        MissionDef(id: "pops150", text: "Pop 150 orbs", goal: 150, reward: 20, round: false) { $0.pops },
        MissionDef(id: "ice5", text: "Pop 5 ice orbs", goal: 5, reward: 10, round: false) { $0.ice },
        MissionDef(id: "sweep2", text: "Clean-sweep 2 Splitters", goal: 2, reward: 15, round: false) { $0.sweep },
        MissionDef(id: "daily1", text: "Play a Daily Challenge round", goal: 1, reward: 15, round: false) { $0.mode == .daily ? 1 : 0 }
    ]

    static let themes: [ThemeDef] = [
        ThemeDef(id: "cyber", label: "Cyber", cost: 0, win: "Starter theme", badge: nil, colors: ["#38bdf8", "#f472b6", "#34d399", "#a78bfa"], accent: "#38bdf8", bg: ["#0b1020", "#131a33"], stage: ["#131c31", "#090d16"]),
        ThemeDef(id: "christmas", label: "Christmas", cost: 0, win: "Free holiday theme", badge: nil, colors: ["#ef4444", "#22c55e", "#facc15", "#f8fafc"], accent: "#ef4444", bg: ["#0b1a14", "#1a0f14"], stage: ["#102e20", "#05110b"]),
        ThemeDef(id: "sunset", label: "Sunset", cost: 25, win: "Win: Combo Master", badge: "combo_master", colors: ["#fb7185", "#fb923c", "#facc15", "#e879f9"], accent: "#fb923c", bg: ["#2a1030", "#40182a"], stage: ["#2d1424", "#12080f"]),
        ThemeDef(id: "matrix", label: "Matrix", cost: 40, win: "Win: Fever Rush", badge: "fever_rush", colors: ["#22c55e", "#4ade80", "#10b981", "#a3e635"], accent: "#22c55e", bg: ["#020805", "#04140a"], stage: ["#0d2115", "#040a06"]),
        ThemeDef(id: "synthwave", label: "Synthwave", cost: 55, win: "Win: Boss Slayer", badge: "boss_slayer", colors: ["#e879f9", "#c084fc", "#22d3ee", "#f472b6"], accent: "#e879f9", bg: ["#140a2e", "#2a0f40"], stage: ["#251147", "#0d051a"]),
        ThemeDef(id: "solar", label: "Solar Gold", cost: 75, win: "Win: Sharpshooter", badge: "sharpshooter", colors: ["#facc15", "#fbbf24", "#f59e0b", "#fef08a"], accent: "#facc15", bg: ["#1a1206", "#2a1c08"], stage: ["#2b210d", "#0f0c05"]),
        ThemeDef(id: "inferno", label: "Inferno", cost: 95, win: "Win: Insane Legend", badge: "insane_legend", colors: ["#fb7185", "#ef4444", "#f97316", "#fde047"], accent: "#f97316", bg: ["#1a0606", "#2e0c08"], stage: ["#331010", "#120505"])
    ]
    static func theme(_ id: String) -> ThemeDef { themes.first { $0.id == id } ?? themes[0] }

    static let badges: [BadgeDef] = [
        BadgeDef(id: "first_spark", label: "First Spark", desc: "Score 100+ in a round"),
        BadgeDef(id: "combo_master", label: "Combo Master", desc: "Reach a 10 pop streak"),
        BadgeDef(id: "fever_rush", label: "Fever Rush", desc: "Trigger Fever"),
        BadgeDef(id: "boss_slayer", label: "Boss Slayer", desc: "Crack a Boss orb"),
        BadgeDef(id: "sharpshooter", label: "Sharpshooter", desc: "Finish with 90%+ accuracy (10+ pops)"),
        BadgeDef(id: "insane_legend", label: "Insane Legend", desc: "Score 800+ in Insane"),
        BadgeDef(id: "dead_centre", label: "Dead Center", desc: "Land 5 bullseyes in a row"),
        BadgeDef(id: "clean_sweep", label: "Clean Sweep", desc: "Pop all 3 orbs from one Splitter"),
        BadgeDef(id: "survivor", label: "Survivor", desc: "Pop 40 orbs in one Survival run"),
        BadgeDef(id: "centurion", label: "Centurion", desc: "Pop 500 orbs across all rounds"),
        BadgeDef(id: "champion", label: "Champion", desc: "Win 3 Rival Races")
    ]

    static let bonusItems: [BonusItem] = [
        BonusItem(id: "star", icon: "⭐", name: "Gold Star", color: "#facc15"),
        BonusItem(id: "clock", icon: "⏰", name: "Spare Time", color: "#34d399"),
        BonusItem(id: "fever", icon: "🔥", name: "Fever Flask", color: "#fb923c"),
        BonusItem(id: "frost", icon: "❄️", name: "Snow Globe", color: "#67e8f9"),
        BonusItem(id: "shield", icon: "🛡️", name: "Bomb Shield", color: "#4ade80"),
        BonusItem(id: "sparks", icon: "⚡", name: "Spark Pouch", color: "#fde047")
    ]

    static let loginRewards = [5, 5, 10, 10, 15, 20, 40]
}

/// 12345 → "12,345". Written by hand so it reads the same on every platform and locale.
func grouped(_ n: Int) -> String {
    let digits = String(abs(n))
    var out = ""
    for (i, ch) in digits.enumerated() {
        if i > 0 && (digits.count - i) % 3 == 0 { out.append(",") }
        out.append(ch)
    }
    return n < 0 ? "-" + out : out
}

func clamp(_ v: Double, _ a: Double, _ b: Double) -> Double { max(a, min(b, v)) }
