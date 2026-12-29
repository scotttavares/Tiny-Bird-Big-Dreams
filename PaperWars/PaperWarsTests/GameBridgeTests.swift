import Foundation
import GameKit
import Testing
@testable import PaperWars

/// The order GameKit callbacks reached the main actor in.
@MainActor final class HopLog {
    var order: [Int] = []
}

/// The page asks for Apple's rating question after a win: `{rate: true}`, and nothing else counts.
struct RatingRequestTests {
    @Test func onlyRateTrueAsks() {
        #expect(GameBridge.asksForRating(["rate": true]))
        #expect(!GameBridge.asksForRating(["rate": false]))
        #expect(!GameBridge.asksForRating(["store": "buy"]))
        #expect(!GameBridge.asksForRating("rate"))
        #expect(GameBridge.Save(["rate": true]) == nil)
    }
}

/// Game Center bridge (two-phone multiplayer, Task 5): what the page asks for and what it's told.
struct GameCenterBridgeTests {
    @Test func testParsesGcOps() {
        #expect(GameBridge.GameCenterOp(["type": "gc", "op": "auth"]) == .auth)
        #expect(GameBridge.GameCenterOp(["type": "gc", "op": "host", "maxPlayers": 4]) == .host(maxPlayers: 4))
        #expect(GameBridge.GameCenterOp(["type": "gc", "op": "host"]) == .host(maxPlayers: 4))
        #expect(GameBridge.GameCenterOp(["type": "gc", "op": "host", "maxPlayers": 16]) == .host(maxPlayers: 4))
        #expect(GameBridge.GameCenterOp(["type": "gc", "op": "host", "maxPlayers": 1]) == .host(maxPlayers: 2))
        #expect(GameBridge.GameCenterOp(["type": "gc", "op": "invite"]) == .invite)
        #expect(GameBridge.GameCenterOp(["type": "gc", "op": "leave"]) == .leave)
        #expect(GameBridge.GameCenterOp(["type": "gc", "op": "log"]) == .log)
        #expect(GameBridge.GameCenterOp(["type": "gc", "op": "note", "text": "start sent"]) == .note("start sent"))
        #expect(GameBridge.GameCenterOp(["type": "gc", "op": "note", "text": String(repeating: "x", count: 400)]) == .note(String(repeating: "x", count: 300)))
        #expect(GameBridge.GameCenterOp(["type": "gc", "op": "note"]) == nil)
        #expect(GameBridge.GameCenterOp(["type": "gc", "op": "note", "text": ""]) == nil)
        let data = "{\"v\":1,\"t\":\"hello\"}"
        #expect(GameBridge.GameCenterOp(["type": "gc", "op": "send", "to": ["G:2", "G:3"], "data": data]) == .send(to: ["G:2", "G:3"], data: data))
        // a send must name its recipients and carry the page's JSON string unchanged
        #expect(GameBridge.GameCenterOp(["type": "gc", "op": "send", "to": [String](), "data": data]) == nil)
        #expect(GameBridge.GameCenterOp(["type": "gc", "op": "send", "data": data]) == nil)
        #expect(GameBridge.GameCenterOp(["type": "gc", "op": "send", "to": ["G:2", 7] as [Any], "data": data]) == nil)
        #expect(GameBridge.GameCenterOp(["type": "gc", "op": "send", "to": ["G:2"], "data": ["t": "hello"]]) == nil)
        // other messages aren't Game Center's, and Game Center's aren't anyone else's
        #expect(GameBridge.GameCenterOp(["type": "gc", "op": "steal"]) == nil)
        #expect(GameBridge.GameCenterOp(["op": "auth"]) == nil)
        #expect(GameBridge.GameCenterOp(["store": "buy"]) == nil)
        #expect(GameBridge.GameCenterOp(["key": "paperWarsInk", "value": "x"]) == nil)
        #expect(GameBridge.GameCenterOp("nonsense") == nil)
        #expect(GameBridge.Save(["type": "gc", "op": "auth"]) == nil)
        #expect(GameBridge.StoreRequest(["type": "gc", "op": "auth"]) == nil)
    }

    @Test func testEventScriptEscapesJSON() throws {
        let data = "{\"t\":\"taunt\",\"line\":\"a\\\"b\u{2028}c</script>\"}"
        let script = GameBridge.gcEventScript(.message(from: "G:2'\"", data: data))
        #expect(script.hasPrefix("window.gcEvent && window.gcEvent({"))
        #expect(script.hasSuffix("});"))
        #expect(!script.contains("\u{2028}"))
        #expect(script.contains("\\u2028"))
        // what's between the parentheses is JSON that gives back exactly what was sent
        let start = try #require(script.range(of: "gcEvent(", options: .backwards)).upperBound
        let end = try #require(script.range(of: ");", options: .backwards)).lowerBound
        let parsed = try #require(try JSONSerialization.jsonObject(with: Data(script[start..<end].utf8)) as? [String: Any])
        #expect(parsed["event"] as? String == "message")
        #expect(parsed["from"] as? String == "G:2'\"")
        #expect(parsed["data"] as? String == data)

        let people = GameBridge.gcEventScript(.people([.init(gamePlayerID: "G:2", alias: "Sam \"The Tank\"")]))
        #expect(people.contains("\"players\":[{\"alias\":\"Sam \\\"The Tank\\\"\",\"gamePlayerID\":\"G:2\"}]"))
        #expect(GameBridge.gcEventScript(.auth(ok: false, gamePlayerID: nil, reason: "notSignedIn"))
            == "window.gcEvent && window.gcEvent({\"event\":\"auth\",\"ok\":false,\"reason\":\"notSignedIn\"});")
        #expect(GameBridge.gcEventScript(.auth(ok: true, gamePlayerID: "G:1", reason: nil)).contains("{\"event\":\"auth\",\"gamePlayerID\":\"G:1\",\"ok\":true}"))
        #expect(GameBridge.gcEventScript(.left("G:2")).contains("\"event\":\"left\""))
        #expect(GameBridge.gcEventScript(.back("G:2")).contains("\"id\":\"G:2\""))
    }

    @Test func testSendRejectsUnknownRecipients() {
        var roster = GameCenterRoster()
        roster.me = "G:1"
        _ = roster.connected(.init(gamePlayerID: "G:2", alias: "B"))
        _ = roster.connected(.init(gamePlayerID: "G:3", alias: "C"))
        #expect(roster.recipients(["G:2"]) == ["G:2"])
        #expect(roster.recipients(["G:3", "G:2", "G:3"]) == ["G:3", "G:2"])
        // strangers, this phone's own player and anyone who has left are never sent to
        #expect(roster.recipients(["G:9"]).isEmpty)
        #expect(roster.recipients(["G:1", "G:9", "G:2"]) == ["G:2"])
        _ = roster.disconnected("G:3")
        #expect(roster.recipients(["G:3"]).isEmpty)
        roster.reset()
        #expect(roster.recipients(["G:2"]).isEmpty)
    }

    @Test func testRosterEventsForDropsAndReturns() {
        var roster = GameCenterRoster()
        roster.me = "G:1"
        let b = GameBridge.GameCenterPerson(gamePlayerID: "G:2", alias: "B")
        #expect(roster.connected(.init(gamePlayerID: "G:1", alias: "Me")).isEmpty) // never lists this phone's player
        #expect(roster.connected(b) == [.people([b])])
        #expect(roster.connected(b).isEmpty) // already here
        #expect(roster.disconnected("G:2") == [.left("G:2"), .people([])])
        #expect(roster.disconnected("G:2").isEmpty)
        #expect(roster.connected(b) == [.back("G:2"), .people([b])]) // the same player back in the match
    }

    // User, 2026-11-23: after Go AWOL a new invite hung on "Connecting" because the phone left behind kept the old match.
    // The match is let go once nobody else is in it, so Invite friends starts a fresh one.
    @Test func testRosterIsEmptyOnlyWhenEveryoneElseHasLeft() {
        var roster = GameCenterRoster()
        roster.me = "G:1"
        #expect(roster.isEmpty)
        _ = roster.connected(.init(gamePlayerID: "G:1", alias: "Me")) // this phone's own player doesn't count
        #expect(roster.isEmpty)
        _ = roster.connected(.init(gamePlayerID: "G:2", alias: "B"))
        _ = roster.connected(.init(gamePlayerID: "G:3", alias: "C"))
        #expect(!roster.isEmpty)
        _ = roster.disconnected("G:2")
        #expect(!roster.isEmpty) // C is still here: keep the match (a spectator or a 3-4 person lobby)
        _ = roster.disconnected("G:3")
        #expect(roster.isEmpty)
        // an empty match is treated as no match: Invite friends starts a new one instead of adding to the dead one
        #expect(GameCenterMatchmaking.plan(for: .host(maxPlayers: 4), hasMatch: !roster.isEmpty) == .start(maxPlayers: 4))
    }

    @Test func testInviteWithoutMatchDoesNothing() {
        // invite only adds people to a running match: it can never start one (only host can, after the Full Arsenal check)
        #expect(GameCenterMatchmaking.plan(for: .invite, hasMatch: false) == .ignore)
        #expect(GameCenterMatchmaking.plan(for: .invite, hasMatch: true) == .addPeople)
        #expect(GameCenterMatchmaking.plan(for: .host(maxPlayers: 4), hasMatch: false) == .start(maxPlayers: 4))
        #expect(GameCenterMatchmaking.plan(for: .host(maxPlayers: 3), hasMatch: true) == .addPeople)
        #expect(GameCenterMatchmaking.plan(for: .auth, hasMatch: false) == .ignore)
        #expect(GameCenterMatchmaking.plan(for: .leave, hasMatch: true) == .ignore)
    }

    @Test func testMatchmakerEventScript() {
        #expect(GameBridge.gcEventScript(.matchmaker(ok: false, reason: "cancelled"))
            == "window.gcEvent && window.gcEvent({\"event\":\"matchmaker\",\"ok\":false,\"reason\":\"cancelled\"});")
        #expect(GameBridge.gcEventScript(.matchmaker(ok: false, reason: nil))
            == "window.gcEvent && window.gcEvent({\"event\":\"matchmaker\",\"ok\":false});")
        let odd = GameBridge.gcEventScript(.matchmaker(ok: false, reason: "a\"b\u{2029}"))
        #expect(odd.contains("\"reason\":\"a\\\"b\\u2029\""))
        #expect(!odd.contains("\u{2029}"))
    }

    @Test func testSignOutMidMatchLeavesIt() {
        // signed out (or restricted) with a match running: leave it, so the others hear `left` instead of a frozen battle,
        // and tell the page so it leaves the battle
        #expect(GameCenterSignIn.changed(signedIn: false, hasMatch: true)
            == GameCenterSignIn(dropMatch: true, events: [.matchmaker(ok: false, reason: "signed-out")]))
        #expect(GameCenterSignIn.changed(signedIn: false, hasMatch: false) == GameCenterSignIn(dropMatch: false, events: []))
        #expect(GameCenterSignIn.changed(signedIn: true, hasMatch: true) == GameCenterSignIn(dropMatch: false, events: []))
    }

    @Test @MainActor func testGameKitCallbacksReachTheMainActorInOrder() async throws {
        // GameKit calls back on its own threads; each callback must reach the main actor in the order it was made
        let log = HopLog()
        await Task.detached {
            for i in 0..<500 { GameCenterHop.toMain { log.order.append(i) } }
        }.value
        for _ in 0..<300 where log.order.count < 500 { try await Task.sleep(for: .milliseconds(10)) }
        #expect(log.order == Array(0..<500))
    }

    @Test func testAuthFailureReasons() {
        #expect(GameCenter.reason(for: nil) == "notSignedIn")
        #expect(GameCenter.reason(for: GKError(.cancelled)) == "notSignedIn")
        #expect(GameCenter.reason(for: GKError(.notAuthenticated)) == "notSignedIn")
        #expect(GameCenter.reason(for: GKError(.parentalControlsBlocked)) == "restricted")
        #expect(GameCenter.reason(for: GKError(.underage)) == "restricted")
        #expect(GameCenter.reason(for: GKError(.communicationsFailure)) == "offline")
        #expect(GameCenter.reason(for: GKError(.gameUnrecognized)) == "unavailable")
    }
}
