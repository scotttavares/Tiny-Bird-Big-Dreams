import Foundation

struct BoardEntry: Codable, Equatable {
    var name: String
    var score: Int
    var accuracy: Int
    var streak: Int
    var t: Double
}

struct MissionState: Codable, Equatable { var id: String; var p: Int }

/// How the player has done in Rival Races. The rating sets how fast the rivals run next time.
struct RaceState: Codable, Equatable {
    var rating = 0.1
    var wins = 0
    var races = 0
}

struct DailyState: Codable, Equatable {
    var date: String
    var best = 0
    var board: [BoardEntry] = []
    var pace: [Int]? = nil
}

/// Everything the game remembers between launches.
struct SaveData: Codable, Equatable {
    var name = "Player 1"
    var sparks = 0
    var themes = ["cyber", "christmas"]
    var badges: [String] = []
    var theme = "cyber"
    var mode = ModeID.arcade
    var audio = 0                      // 0 everything, 1 no music, 2 silent
    var haptics = true
    var best: [String: Int] = [:]
    var boards: [String: [BoardEntry]] = [:]
    var pace: [String: [Int]] = [:]
    var missions: [MissionState] = []
    var daily: DailyState? = nil
    var streakCount = 0
    var streakLast = ""
    var games = 0
    var pops = 0
    var stars: [Int] = []
    var own: [String: [String]] = [:]
    var eq: [String: String] = [:]
    var loginLast = ""
    var loginDay = 0
    var race = RaceState()
    /// Record each round as a short video for sharing.
    var clips = true
    /// The first-play tutorial has been shown (finished or skipped).
    var taught = false

    init() {}

    // A save written by an older build may lack newer fields: read what is there and default the rest.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func get<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> T { ((try? c.decodeIfPresent(T.self, forKey: key)) ?? nil) ?? fallback }
        let d = SaveData()
        name = get(.name, d.name); sparks = get(.sparks, d.sparks); themes = get(.themes, d.themes); badges = get(.badges, d.badges)
        theme = get(.theme, d.theme); mode = get(.mode, d.mode); audio = get(.audio, d.audio); haptics = get(.haptics, d.haptics)
        best = get(.best, d.best); boards = get(.boards, d.boards); pace = get(.pace, d.pace); missions = get(.missions, d.missions)
        daily = (try? c.decodeIfPresent(DailyState.self, forKey: .daily)) ?? nil
        streakCount = get(.streakCount, 0); streakLast = get(.streakLast, ""); games = get(.games, 0); pops = get(.pops, 0)
        stars = get(.stars, d.stars); own = get(.own, d.own); eq = get(.eq, d.eq); loginLast = get(.loginLast, ""); loginDay = get(.loginDay, 0)
        race = get(.race, d.race); clips = get(.clips, d.clips); taught = get(.taught, d.taught)
    }
}

/// The player's progress plus the rules for changing it. The app supplies the clock and the storage.
final class Profile {
    var data: SaveData
    var todayKey: () -> String = { Profile.dateKey(Date()) }
    var yesterdayKey: () -> String = { Profile.dateKey(Date().addingTimeInterval(-86400)) }
    var isWeekend: () -> Bool = { Calendar.current.isDateInWeekend(Date()) }
    var now: () -> Double = { Date().timeIntervalSince1970 }
    var onToast: (String) -> Void = { _ in }
    var onChange: () -> Void = {}
    /// Called once when a badge is first earned, so the app can pass it on to Game Center.
    var onBadge: (String) -> Void = { _ in }
    /// Missions finished by the round that just ended, so they are not dealt straight back.
    private(set) var justDone: [String] = []

    init(data: SaveData = SaveData()) {
        self.data = data
        normalize()
    }

    static func dateKey(_ d: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    func persist() { onChange() }

    func normalize() {
        let themeIDs = GameData.themes.map { $0.id }
        data.themes = unique(["cyber", "christmas"] + data.themes).filter { themeIDs.contains($0) }
        data.badges = unique(data.badges).filter { id in GameData.badges.contains { $0.id == id } }
        data.sparks = max(0, data.sparks)
        if !GameData.pickerModes.contains(data.mode) && !data.mode.isVersus { data.mode = .arcade }
        data.race.rating = data.race.rating.isFinite ? clamp(data.race.rating, 0, 2.5) : 0.1
        for kind in ItemKind.allCases {
            let ids = GameData.items[kind]!.map { $0.id }
            data.own[kind.rawValue] = unique([ids[0]] + (data.own[kind.rawValue] ?? [])).filter { ids.contains($0) }
            if !(data.own[kind.rawValue]!.contains(data.eq[kind.rawValue] ?? "")) { data.eq[kind.rawValue] = ids[0] }
        }
        if !data.themes.contains(data.theme) { data.theme = "cyber" }
        if ![0, 1, 2].contains(data.audio) { data.audio = 0 }
        data.missions = Array(data.missions.filter { m in GameData.missions.contains { $0.id == m.id } }.prefix(3))
        fillMissions()
    }

    private func unique(_ list: [String]) -> [String] {
        var seen = Set<String>()
        return list.filter { seen.insert($0).inserted }
    }

    // MARK: Equipped looks

    func equipped(_ kind: ItemKind) -> String { data.eq[kind.rawValue] ?? GameData.items[kind]![0].id }
    func owns(_ kind: ItemKind, _ id: String) -> Bool { data.own[kind.rawValue]?.contains(id) ?? false }

    /// Buys the item if needed and affordable, then wears it. Returns false when it costs more than the player has.
    @discardableResult
    func choose(_ kind: ItemKind, _ id: String) -> Bool {
        guard let item = GameData.items[kind]!.first(where: { $0.id == id }) else { return false }
        if !owns(kind, id) {
            guard data.sparks >= item.cost else { return false }
            data.sparks -= item.cost
            data.own[kind.rawValue, default: []].append(id)
        }
        data.eq[kind.rawValue] = id
        persist()
        return true
    }

    @discardableResult
    func chooseTheme(_ id: String) -> Bool {
        guard let t = GameData.themes.first(where: { $0.id == id }) else { return false }
        if !data.themes.contains(id) {
            guard data.sparks >= t.cost else { return false }
            data.sparks -= t.cost
            data.themes.append(id)
        }
        data.theme = id
        persist()
        return true
    }

    // MARK: Daily, bests and boards

    func daily() -> DailyState {
        let t = todayKey()
        if data.daily?.date != t { data.daily = DailyState(date: t) }
        return data.daily!
    }
    func dailyTwist() -> TwistID {
        let all = TwistID.allCases
        return all[Int(hashString("poppie-\(todayKey())") % UInt32(all.count))]
    }
    func best(_ m: ModeID) -> Int { m == .daily ? daily().best : data.best[m.rawValue] ?? 0 }
    func setBest(_ m: ModeID, _ v: Int, pace: [Int]) {
        if m == .daily { _ = daily(); data.daily!.best = v; data.daily!.pace = pace } else { data.best[m.rawValue] = v; data.pace[m.rawValue] = pace }
    }
    func pace(_ m: ModeID) -> [Int]? { m == .daily ? daily().pace : data.pace[m.rawValue] }
    func board(_ m: ModeID) -> [BoardEntry] { m == .daily ? daily().board : data.boards[m.rawValue] ?? [] }
    func setBoard(_ m: ModeID, _ list: [BoardEntry]) {
        if m == .daily { _ = daily(); data.daily!.board = list } else { data.boards[m.rawValue] = list }
    }
    func dayStreak() -> Int { data.streakLast == todayKey() || data.streakLast == yesterdayKey() ? data.streakCount : 0 }

    /// Counts today's Daily toward the streak. Returns the sparks paid, or 0 if today was already counted.
    func bumpStreak() -> Int {
        if data.streakLast == todayKey() { return 0 }
        data.streakCount = data.streakLast == yesterdayKey() ? data.streakCount + 1 : 1
        data.streakLast = todayKey()
        let bonus = min(50, 10 + 5 * (data.streakCount - 1))
        data.sparks += bonus
        onToast("Daily played, day \(data.streakCount): +\(bonus) ⚡")
        return bonus
    }

    /// The come-back-tomorrow reward. Returns the sparks paid, or nil if today's was already claimed.
    func claimLogin() -> Int? {
        let t = todayKey()
        if data.loginLast == t { return nil }
        data.loginDay = data.loginLast == yesterdayKey() ? data.loginDay % 7 + 1 : 1
        data.loginLast = t
        let reward = GameData.loginRewards[data.loginDay - 1]
        data.sparks += reward
        persist()
        return reward
    }

    // MARK: Missions

    func fillMissions() {
        while data.missions.count < 3 {
            let pool = GameData.missions.filter { m in !data.missions.contains { $0.id == m.id } && !justDone.contains(m.id) }
            guard let pick = pool.randomElement() else { break }
            data.missions.append(MissionState(id: pick.id, p: 0))
        }
    }

    /// Adds a finished round to the three active missions. Returns the sparks they paid out.
    func scoreMissions(_ r: RoundReport) -> Int {
        justDone = []
        var total = 0
        var kept: [MissionState] = []
        for var m in data.missions {
            guard let def = GameData.missions.first(where: { $0.id == m.id }) else { continue }
            let v = def.val(r)
            m.p = min(def.goal, def.round ? v : m.p + v)
            if m.p < def.goal { kept.append(m); continue }
            total += def.reward
            data.sparks += def.reward
            justDone.append(def.id)
            onToast("Mission done: +\(def.reward) ⚡")
        }
        data.missions = kept
        fillMissions()
        return total
    }

    // MARK: Badges and story

    func unlockBadge(_ id: String) {
        guard !data.badges.contains(id), let info = GameData.badges.first(where: { $0.id == id }) else { return }
        data.badges.append(id)
        onToast("Badge earned: \(info.label)")
        onBadge(id)
        if let won = GameData.themes.first(where: { $0.badge == id }), !data.themes.contains(won.id) {
            data.themes.append(won.id)
            onToast("Theme won: \(won.label)")
        }
        persist()
    }

    func stars(_ i: Int) -> Int { i >= 0 && i < data.stars.count ? data.stars[i] : 0 }
    func levelOpen(_ i: Int) -> Bool { i == 0 || stars(i - 1) > 0 }
    func totalStars() -> Int { (0..<GameData.levels.count).reduce(0) { $0 + stars($1) } }
    func setStars(_ i: Int, _ n: Int) {
        while data.stars.count <= i { data.stars.append(0) }
        data.stars[i] = n
    }
    /// The first level still short of a star, which is where "Continue" goes.
    func nextLevel() -> Int { (0..<GameData.levels.count).first { stars($0) == 0 } ?? GameData.levels.count - 1 }
}
