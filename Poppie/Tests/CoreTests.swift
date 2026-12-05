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
}
