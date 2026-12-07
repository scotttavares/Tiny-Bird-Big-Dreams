import XCTest
#if canImport(PoppieCore)
@testable import PoppieCore
#else
@testable import Poppie
#endif

final class CoreTests: XCTestCase {
    private func makeProfile(day: String = "2026-12-05", yesterday: String = "2026-12-04") -> Profile {
        let p = Profile()
        p.todayKey = { day }
        p.yesterdayKey = { yesterday }
        p.isWeekend = { false }
        p.now = { 1000 }
        return p
    }

    /// Plays a round the way a careful player would: tap the nearest safe orb, grab prizes, take the first perk.
    @discardableResult
    private func play(_ e: GameEngine, mode: ModeID, story: Int = 0, maxSeconds: Double = 120, everyTicks: Int = 9) -> RoundSummary? {
        e.start(mode: mode, storyIndex: story)
        var t = 0.0, n = 0
        while e.state != .menu && t < maxSeconds {
            e.tick(1.0 / 60)
            t += 1.0 / 60; n += 1
            if e.state == .perk, let p = e.perkPicks.first { e.takePerk(p.id) }
            if e.state == .playing && n % everyTicks == 0 {
                if let p = e.pickup { e.tap(x: p.x, y: p.y) }
                else if let o = e.orbs.first(where: { $0.kind != .decoy && !($0.kind == .flip && $0.flipDanger) && $0.age > 0.2 }) {
                    let blocked = e.orbs.contains { b in b.kind == .boss && b.bossType == .guarded && e.guards(of: b).contains { hypot($0.x - o.x, $0.y - o.y) <= 16 } }
                    if !blocked { e.tap(x: o.x, y: o.y) }
                }
            }
            e.events.removeAll(keepingCapacity: true)
        }
        if e.state != .menu { e.endRound() }
        return e.lastSummary
    }

    func testSeededRandomMatchesTheWebGame() {
        var r = SeededRandom(seed: 123456789)
        XCTAssertEqual(r.next(), JS.a[0], accuracy: 1e-12)
        XCTAssertEqual(r.next(), JS.a[1], accuracy: 1e-12)
        XCTAssertEqual(r.next(), JS.a[2], accuracy: 1e-12)
        var r2 = SeededRandom(seed: 4000000000)
        XCTAssertEqual(r2.next(), JS.b[0], accuracy: 1e-12)
        XCTAssertEqual(r2.next(), JS.b[1], accuracy: 1e-12)
        XCTAssertEqual(hashString("poppie-2026-12-05"), JS.h1)
        XCTAssertEqual(hashString("2026-12-05"), JS.h2)
    }

    func testChallengeCodesRoundTrip() {
        let code = ChallengeCode.make(mode: .arcade, seed: 4_000_000_000, score: 1290)
        XCTAssertEqual(ChallengeCode.read(code), Challenge(mode: .arcade, seed: 4_000_000_000, target: 1290))
        XCTAssertEqual(ChallengeCode.read("  a1b8nie0-zu "), Challenge(mode: .arcade, seed: UInt32("1B8NIE0", radix: 36)!, target: Int("ZU", radix: 36)!))
        XCTAssertNil(ChallengeCode.read("nonsense"))
        XCTAssertNil(ChallengeCode.read("X123-45"))
        XCTAssertNil(ChallengeCode.read("AZZZZZZZ-1")) // seed past 32 bits
        XCTAssertEqual(ChallengeCode.make(mode: .story, seed: 1, score: 1), "")
    }

    func testGrouping() {
        XCTAssertEqual(grouped(0), "0"); XCTAssertEqual(grouped(999), "999"); XCTAssertEqual(grouped(1000), "1,000"); XCTAssertEqual(grouped(1234567), "1,234,567")
    }

    func testEveryModePlaysToTheEnd() {
        for mode in [ModeID.chill, .arcade, .insane, .daily] {
            let e = GameEngine(profile: makeProfile())
            let s = play(e, mode: mode)
            XCTAssertEqual(e.state, .menu, "\(mode)")
            XCTAssertNotNil(s)
            XCTAssertTrue(s!.played)
            XCTAssertGreaterThan(s!.score, 0, "\(mode)")
            XCTAssertGreaterThan(s!.sparks, 0, "\(mode)")
            XCTAssertEqual(e.profile.best(mode), s!.score)
            XCTAssertEqual(e.profile.board(mode).count, 1)
        }
    }

    func testTimedRoundCannotRunForever() {
        // Gold orbs and clock prizes add time; a round must still end.
        let e = GameEngine(profile: makeProfile())
        play(e, mode: .arcade, maxSeconds: 600, everyTicks: 4)
        XCTAssertLessThan(e.elapsed, 200)
    }

    func testSurvivalEndsWhenLivesRunOut() {
        let e = GameEngine(profile: makeProfile())
        e.start(mode: .survival)
        var t = 0.0
        while e.state != .menu && t < 60 { e.tick(1.0 / 60); t += 1.0 / 60 } // never tap: every orb escapes
        XCTAssertEqual(e.state, .menu)
        XCTAssertEqual(e.lives, 0)
        XCTAssertLessThan(t, 30)
    }

    func testSurvivalOffersPerksAndBosses() {
        let e = GameEngine(profile: makeProfile())
        play(e, mode: .survival, maxSeconds: 90, everyTicks: 6)
        XCTAssertGreaterThanOrEqual(e.hits, 30)
        XCTAssertGreaterThan(e.stats.perks, 0)
        XCTAssertGreaterThan(e.stats.boss, 0)
    }

    func testSameSeedDealsTheSameRound() {
        func firstOrbs(_ seed: UInt32) -> [String] {
            let e = GameEngine(profile: makeProfile())
            e.challenge = Challenge(mode: .arcade, seed: seed, target: 100)
            e.start(mode: .arcade)
            var out: [String] = []
            for _ in 0..<600 {
                e.tick(1.0 / 60)
                if let o = e.orbs.first, o.age > 0.3 { out.append("\(o.kind.rawValue)@\(Int(o.x)),\(Int(o.y))"); e.tap(x: o.x, y: o.y) }
                if out.count == 8 { break }
            }
            return out
        }
        XCTAssertEqual(firstOrbs(42), firstOrbs(42))
        XCTAssertNotEqual(firstOrbs(42), firstOrbs(43))
    }

    func testChallengeResult() {
        let e = GameEngine(profile: makeProfile())
        e.challenge = Challenge(mode: .arcade, seed: 7, target: 5)
        let s = play(e, mode: .arcade)!
        XCTAssertEqual(s.challengeWon, true)
        XCTAssertTrue(s.title.hasPrefix("Challenge won"))
        XCTAssertFalse(s.code.isEmpty)
    }

    func testEveryStoryLevelRunsAndEnds() {
        for i in 0..<GameData.levels.count {
            let e = GameEngine(profile: makeProfile())
            let s = play(e, mode: .story, story: i, maxSeconds: 90)
            XCTAssertEqual(e.state, .menu, "level \(i)")
            XCTAssertLessThanOrEqual(e.elapsed, GameData.levels[i].time + 16, "level \(i) ran long") // eight bonus seconds at most, plus pauses for prizes
            XCTAssertEqual(s?.storyIndex, i)
            XCTAssertEqual(e.profile.board(.story).count, 0)
        }
    }

    func testStoryStarsUnlockTheNextLevelAndPaySparks() {
        let p = makeProfile()
        XCTAssertTrue(p.levelOpen(0)); XCTAssertFalse(p.levelOpen(1))
        let e = GameEngine(profile: p)
        let before = p.data.sparks
        let s = play(e, mode: .story, story: 0)!
        XCTAssertGreaterThan(s.stars, 0, "a steady player should clear level 1-1")
        XCTAssertEqual(p.stars(0), s.stars)
        XCTAssertTrue(p.levelOpen(1))
        XCTAssertGreaterThanOrEqual(p.data.sparks - before, s.stars * 5)
        XCTAssertEqual(p.nextLevel(), 1)
    }

    func testFinishingAWorldWinsItsTheme() {
        let p = makeProfile()
        for i in 0..<5 { p.setStars(i, 1) }
        p.setStars(6, 1); p.setStars(7, 1); p.setStars(8, 1); p.setStars(9, 1); p.setStars(10, 1)
        XCTAssertFalse(p.data.themes.contains("sunset"))
        var toasts: [String] = []
        p.onToast = { toasts.append($0) }
        let e = GameEngine(profile: p)
        var cleared = false
        for _ in 0..<6 where !cleared { cleared = play(e, mode: .story, story: 11, maxSeconds: 90)?.cleared ?? false }
        XCTAssertTrue(cleared, "The Twins should be beatable")
        XCTAssertTrue(p.data.themes.contains("sunset"))
        XCTAssertTrue(toasts.contains { $0.contains("World cleared") })
    }

    func testMissionsPayOnceAndRefill() {
        let p = makeProfile()
        p.data.missions = [MissionState(id: "pops150", p: 140), MissionState(id: "gold3", p: 0), MissionState(id: "ice5", p: 4)]
        var r = RoundReport(); r.pops = 20; r.gold = 1; r.ice = 0
        let before = p.data.sparks
        XCTAssertEqual(p.scoreMissions(r), 20)
        XCTAssertEqual(p.data.sparks, before + 20)
        XCTAssertEqual(p.data.missions.count, 3)
        XCTAssertFalse(p.data.missions.contains { $0.id == "pops150" })
        XCTAssertEqual(p.data.missions.first { $0.id == "gold3" }?.p, 1)
        XCTAssertEqual(p.data.missions.first { $0.id == "ice5" }?.p, 4)
    }

    func testLoginRewardAndDailyStreak() {
        var day = "2026-12-05", yest = "2026-12-04"
        let p = Profile()
        p.todayKey = { day }; p.yesterdayKey = { yest }
        XCTAssertEqual(p.claimLogin(), 5)
        XCTAssertNil(p.claimLogin())
        XCTAssertEqual(p.bumpStreak(), 10)
        XCTAssertEqual(p.bumpStreak(), 0)
        yest = day; day = "2026-12-06"
        XCTAssertEqual(p.claimLogin(), 5)
        XCTAssertEqual(p.data.loginDay, 2)
        XCTAssertEqual(p.bumpStreak(), 15)
        XCTAssertEqual(p.dayStreak(), 2)
        yest = "2026-12-09"; day = "2026-12-10" // missed days start over
        XCTAssertEqual(p.claimLogin(), 5)
        XCTAssertEqual(p.data.loginDay, 1)
        XCTAssertEqual(p.bumpStreak(), 10)
    }

    func testShopBuysOnceAndRefusesWhenShort() {
        let p = makeProfile()
        XCTAssertFalse(p.choose(.outfit, "crown"))
        p.data.sparks = 100
        XCTAssertTrue(p.choose(.outfit, "crown"))
        XCTAssertEqual(p.data.sparks, 10)
        XCTAssertTrue(p.choose(.outfit, "none"))
        XCTAssertTrue(p.choose(.outfit, "crown"))
        XCTAssertEqual(p.data.sparks, 10)
        XCTAssertFalse(p.chooseTheme("inferno"))
        XCTAssertTrue(p.chooseTheme("christmas"))
    }

    func testSaveSurvivesARoundTripAndOldSaves() throws {
        let p = makeProfile()
        let e = GameEngine(profile: p)
        play(e, mode: .arcade)
        let bytes = try JSONEncoder().encode(p.data)
        XCTAssertEqual(try JSONDecoder().decode(SaveData.self, from: bytes), p.data)
        let old = try JSONDecoder().decode(SaveData.self, from: Data(#"{"name":"Sam","sparks":12}"#.utf8))
        XCTAssertEqual(old.name, "Sam"); XCTAssertEqual(old.sparks, 12); XCTAssertEqual(old.theme, "cyber")
        let fixed = Profile(data: old)
        XCTAssertEqual(fixed.data.missions.count, 3)
        XCTAssertEqual(fixed.equipped(.skin), "glass")
    }

    func testBadgeWinsItsTheme() {
        let p = makeProfile()
        p.unlockBadge("combo_master")
        XCTAssertTrue(p.data.themes.contains("sunset"))
        p.unlockBadge("combo_master")
        XCTAssertEqual(p.data.badges.filter { $0 == "combo_master" }.count, 1)
    }

    func testPauseStopsTheClock() {
        let e = GameEngine(profile: makeProfile())
        e.start(mode: .arcade)
        for _ in 0..<120 { e.tick(1.0 / 60) }
        let left = e.timeLeft
        e.togglePause()
        for _ in 0..<120 { e.tick(1.0 / 60) }
        XCTAssertEqual(e.timeLeft, left)
        e.tap(x: 10, y: 10)
        XCTAssertEqual(e.clicks, 0)
    }

    func testQuittingDuringTheCountdownDoesNotCount() {
        let p = makeProfile()
        let e = GameEngine(profile: p)
        e.start(mode: .arcade)
        e.tick(0.1)
        e.endRound()
        XCTAssertEqual(e.lastSummary?.played, false)
        XCTAssertEqual(p.data.games, 0)
    }

    // MARK: Race and Duel

    /// Runs a Race or Duel with Player 1 tapping the middle of their orb every few ticks.
    private func playVersus(_ e: GameEngine, mode: ModeID, maxSeconds: Double = 300) {
        e.start(mode: mode)
        var t = 0.0, n = 0
        while e.state != .menu && t < maxSeconds {
            e.tick(1.0 / 60)
            t += 1.0 / 60; n += 1
            if e.state == .playing && n % 9 == 0, let o = e.versus?.sides[0].orbs.first { e.tap(x: o.x, y: o.y) }
            e.events.removeAll(keepingCapacity: true)
        }
    }

    func testRaceRunsToAPlaceAndPays() {
        let p = makeProfile()
        let e = GameEngine(profile: p)
        playVersus(e, mode: .race)
        XCTAssertEqual(e.state, .menu)
        XCTAssertNil(e.versus)
        let s = e.lastSummary
        XCTAssertEqual(s?.mode, .race)
        XCTAssertEqual(s?.played, true)
        XCTAssertEqual(s?.canShare, false)
        XCTAssertGreaterThanOrEqual(s?.sparks ?? 0, 4)
        XCTAssertGreaterThanOrEqual(p.data.sparks, 4)
        XCTAssertEqual(p.data.race.races, 1)
        XCTAssertEqual(p.data.games, 1)
        XCTAssertEqual(p.best(.race), 0)
        XCTAssertEqual(p.board(.race).count, 0)
        XCTAssertEqual(s?.desc.components(separatedBy: " · ").count, 4)
        if s?.title == "You won the race!" { XCTAssertEqual(p.data.race.wins, 1) } else { XCTAssertEqual(p.data.race.wins, 0) }
    }

    func testLeavingARaceCountsForNothing() {
        let p = makeProfile()
        let e = GameEngine(profile: p)
        e.start(mode: .race)
        for _ in 0..<240 { e.tick(1.0 / 60) }
        XCTAssertEqual(e.state, .playing)
        e.endRound()
        XCTAssertEqual(e.lastSummary?.title, "Race abandoned")
        XCTAssertEqual(e.lastSummary?.played, false)
        XCTAssertEqual(p.data.race.races, 0)
        XCTAssertEqual(p.data.sparks, 0)
        XCTAssertEqual(p.data.games, 0)
    }

    func testDuelGoesToTheSideThatScores() {
        let p = makeProfile()
        let e = GameEngine(profile: p)
        e.width = 390; e.height = 600
        playVersus(e, mode: .duel)
        let s = e.lastSummary
        XCTAssertEqual(s?.title, "Player 1 wins!")
        XCTAssertEqual(s?.showStats, false)
        XCTAssertEqual(s?.sparks, 0)
        XCTAssertEqual(p.data.sparks, 0) // a Duel pays nothing and moves no mission
        XCTAssertEqual(p.data.games, 1)
        XCTAssertGreaterThanOrEqual(s?.score ?? 0, 1500)
    }

    func testDuelHalvesFaceEachOtherOnATallStage() {
        let e = GameEngine(profile: makeProfile())
        e.width = 390; e.height = 600
        e.start(mode: .duel)
        while e.state != .playing { e.tick(1.0 / 60) }
        guard let v = e.versus else { return XCTFail("no duel") }
        let a = v.sides[0], b = v.sides[1]
        XCTAssertEqual(a.rect, StageRect(x: 0, y: 300, w: 390, h: 300))
        XCTAssertEqual(b.rect, StageRect(x: 0, y: 0, w: 390, h: 300))
        XCTAssertTrue(b.flip)
        // Player 2 sees their half upside down, so their orb is touched at the mirrored spot.
        guard let o = b.orbs.first else { return XCTFail("no orb") }
        let at = v.mirror(b, o.x, o.y)
        e.tap(x: at.0, y: at.1)
        XCTAssertEqual(b.hits, 1)
        XCTAssertEqual(a.hits, 0)
        XCTAssertEqual(a.clicks, 0)
        // A wide stage puts the players side by side, both the right way up.
        e.width = 800; e.height = 400
        XCTAssertEqual(a.rect, StageRect(x: 0, y: 0, w: 400, h: 400))
        XCTAssertEqual(b.rect, StageRect(x: 400, y: 0, w: 400, h: 400))
        XCTAssertFalse(b.flip)
    }

    func testShieldsAndAttacks() {
        var rng = SeededRandom(seed: 7)
        let v = VersusGame(kind: .duel, playerName: "A", accent: "#38bdf8", colors: ["#38bdf8"], rating: 0.1, width: 390, height: 600,
                           random: { rng.next() }, emit: { _ in })
        let a = v.sides[0], b = v.sides[1]
        b.shield = 1
        XCTAssertFalse(v.attack(b, .freeze, from: a.name))
        XCTAssertEqual(b.shield, 0)
        XCTAssertEqual(b.freezeT, 0)
        XCTAssertTrue(v.attack(b, .freeze, from: a.name))
        XCTAssertEqual(b.freezeT, 1.4)
        XCTAssertTrue(v.attack(b, .bomb, from: a.name))
        XCTAssertNotNil(b.bomb)
        XCTAssertTrue(v.attack(b, .bomb, from: a.name)) // a second bomb turns into ink
        XCTAssertEqual(b.inkT, 4.5)
        XCTAssertEqual(b.ink.count, 6)
        v.power(a, .shield); v.power(a, .shield); v.power(a, .shield)
        XCTAssertEqual(a.shield, 2)
        v.power(a, .shrink)
        XCTAssertEqual(a.sent, 1)
        XCTAssertEqual(b.shrinkT, 5)
        // A tie goes to Player 1; otherwise the higher score wins.
        XCTAssertTrue(v.duelWinner === a)
        b.score = 10
        XCTAssertTrue(v.duelWinner === b)
    }

    func testRaceStandingsPutFinishersFirst() {
        var rng = SeededRandom(seed: 3)
        let v = VersusGame(kind: .race, playerName: "A", accent: "#38bdf8", colors: ["#38bdf8"], rating: 0.1, width: 390, height: 600,
                           random: { rng.next() }, emit: { _ in })
        XCTAssertEqual(v.bots.count, 3)
        XCTAssertEqual(v.sides[0].rect, StageRect(x: 0, y: 92, w: 390, h: 508))
        v.bots[0].score = 500; v.bots[1].score = 2900; v.bots[2].score = 100
        v.sides[0].score = 300
        XCTAssertEqual(v.place, 3)
        v.bots[2].finishT = 20 // crossing the line beats any score still running
        XCTAssertTrue(v.ranking()[0] === v.bots[2])
        XCTAssertEqual(v.place, 4)
        // Stealing takes from the rival just ahead, and a shield eats it.
        v.bots[0].shield = 1
        v.power(v.sides[0], .steal)
        XCTAssertEqual(v.bots[0].shield, 0)
        XCTAssertEqual(v.sides[0].score, 300)
        v.power(v.sides[0], .steal)
        XCTAssertEqual(v.sides[0].score, 450)
        XCTAssertEqual(v.bots[0].score, 350)
    }

    func testOlderSavesGainRaceProgress() throws {
        var old = SaveData()
        old.mode = .duel
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(old)) as! [String: Any]
        json.removeValue(forKey: "race")
        let back = try JSONDecoder().decode(SaveData.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertEqual(back.race, RaceState())
        XCTAssertEqual(Profile(data: back).data.mode, .duel)
    }

    // MARK: The iPhone Duo's fold

    func testAFoldOnlyCountsWhenBothSidesArePlayable() {
        XCTAssertNil(Fold.usable(nil, width: 400, height: 800))
        XCTAssertNil(Fold.usable(StageRect(x: 0, y: 40, w: 400, h: 24), width: 400, height: 800), "a fold up in the corner leaves no top side")
        let across = Fold.usable(StageRect(x: -20, y: 388, w: 440, h: 24), width: 400, height: 800)
        XCTAssertEqual(across, StageRect(x: 0, y: 388, w: 400, h: 24))
        XCTAssertEqual(across?.runsAcross, true)
        let down = Fold.usable(StageRect(x: 388, y: -10, w: 24, h: 900), width: 800, height: 500)
        XCTAssertEqual(down, StageRect(x: 388, y: 0, w: 24, h: 500))
        XCTAssertEqual(down?.runsAcross, false)
    }

    func testThingsAreMovedOffTheFold() {
        let all = StageRect(x: 0, y: 0, w: 400, h: 800), fold = StageRect(x: 0, y: 388, w: 400, h: 24)
        let up = Fold.clear(x: 100, y: 380, pad: 40, fold: fold, in: all)
        XCTAssertEqual(up.y, 348, accuracy: 0.001)
        let down = Fold.clear(x: 100, y: 410, pad: 40, fold: fold, in: all)
        XCTAssertEqual(down.y, 452, accuracy: 0.001)
        let far = Fold.clear(x: 100, y: 100, pad: 40, fold: fold, in: all)
        XCTAssertEqual(far.y, 100)
        XCTAssertEqual(Fold.clear(x: 100, y: 400, pad: 40, fold: nil, in: all).y, 400)
        let main = Fold.mainSide(StageRect(x: 0, y: 300, w: 400, h: 24), in: all)
        XCTAssertEqual(main, StageRect(x: 0, y: 324, w: 400, h: 476), "menus go on the bigger side")
    }

    func testOrbsNeverSpawnOnTheFold() {
        let profile = makeProfile()
        let engine = GameEngine(profile: profile)
        engine.width = 400; engine.height = 800
        engine.fold = StageRect(x: 0, y: 388, w: 400, h: 24)
        engine.start(mode: .arcade)
        for _ in 0..<600 {
            engine.tick(0.02)
            for o in engine.orbs where o.kind == .normal {
                XCTAssertFalse(o.y + o.radius * 0.5 > 388 && o.y - o.radius * 0.5 < 412, "an orb is sitting on the fold at y \(o.y)")
            }
            if let o = engine.orbs.first(where: { $0.kind == .normal }) { engine.tap(x: o.x, y: o.y) }
        }
    }

    func testADuelGivesEachPlayerOneSideOfTheFold() {
        let across = VersusGame(kind: .duel, playerName: "A", accent: "#38bdf8", colors: ["#38bdf8"], rating: 0.1, width: 400, height: 800,
                                fold: StageRect(x: 0, y: 388, w: 400, h: 24), emit: { _ in })
        XCTAssertEqual(across.sides[1].rect, StageRect(x: 0, y: 0, w: 400, h: 388))
        XCTAssertEqual(across.sides[0].rect, StageRect(x: 0, y: 412, w: 400, h: 388))
        XCTAssertTrue(across.sides[1].flip)
        let down = VersusGame(kind: .duel, playerName: "A", accent: "#38bdf8", colors: ["#38bdf8"], rating: 0.1, width: 800, height: 500,
                              fold: StageRect(x: 388, y: 0, w: 24, h: 500), emit: { _ in })
        XCTAssertEqual(down.sides[0].rect, StageRect(x: 0, y: 0, w: 388, h: 500))
        XCTAssertEqual(down.sides[1].rect, StageRect(x: 412, y: 0, w: 388, h: 500))
        XCTAssertFalse(down.sides[1].flip)
    }

    func testOlderSavesGetClipsTurnedOn() throws {
        let old = try JSONDecoder().decode(SaveData.self, from: Data(#"{"name":"Ada","sparks":12}"#.utf8))
        XCTAssertTrue(old.clips)
        XCTAssertEqual(old.name, "Ada")
    }

    func testEveryBadgeIsReportedOnce() {
        let profile = makeProfile()
        var told: [String] = []
        profile.onBadge = { told.append($0) }
        profile.unlockBadge("first_spark")
        profile.unlockBadge("first_spark")
        XCTAssertEqual(told, ["first_spark"])
    }
}
