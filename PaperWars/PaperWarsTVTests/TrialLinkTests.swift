import Network
import XCTest
@testable import PaperWarsTV

final class TrialLinkTests: XCTestCase {
    func testRoundTrip() async throws {
        let host = TrialHost(room: RoomCode.random())
        try await host.start()
        let port = await host.port
        let guest = TrialGuest()
        try await guest.join(port: XCTUnwrap(port))
        let report = await guest.ping(count: 100)
        XCTAssertEqual(report.sent, 100)
        XCTAssertEqual(report.received, 100)
        XCTAssertLessThan(report.p95, 100)
        XCTAssertGreaterThan(report.median, 0)
        XCTAssertTrue(report.passes)
        await guest.leave()
        await host.stop()
    }

    func testRoomCodeLetters() {
        for _ in 0..<1000 {
            let code = RoomCode.random()
            XCTAssertEqual(code.count, 4)
            XCTAssertTrue(code.allSatisfy { "ABCDEFGHJKLMNPQRSTUVWXYZ".contains($0) }, code)
        }
    }

    func testFindsTheTVByItsRoom() async throws {
        let room = RoomCode.random(), host = TrialHost(room: room)
        try await host.start()
        let guest = TrialGuest()
        let time = try await guest.join(room: room, timeout: .seconds(20))
        XCTAssertEqual(time.room, room)
        let report = await guest.ping(count: 5)
        XCTAssertEqual(report.received, 5)
        await guest.leave()
        await host.stop()
    }

    func testWrongRoomNotFound() async throws {
        let host = TrialHost(room: "ABCD")
        try await host.start()
        do {
            _ = try await TrialGuest().join(room: "ZZZZ", timeout: .seconds(2))
            XCTFail("joined a room that isn't there")
        } catch { XCTAssertEqual(error as? TrialLinkError, .notFound) }
        await host.stop()
    }

    func testLostPingsFailTheRun() async throws {
        let host = TrialHost(room: RoomCode.random(), stopAfter: 50)
        try await host.start()
        let port = await host.port
        let guest = TrialGuest()
        try await guest.join(port: XCTUnwrap(port))
        let clock = ContinuousClock(), began = clock.now
        let report = await guest.ping(count: 100)
        XCTAssertEqual(report.sent, 100, "pings that never went out count as lost")
        XCTAssertLessThanOrEqual(report.received, 51)
        XCTAssertGreaterThan(report.received, 0)
        XCTAssertFalse(report.passes)
        XCTAssertLessThan(clock.now - began, .seconds(5))
        await host.stop()
    }

    func testReportReachesTheTV() async throws {
        let host = TrialHost(room: RoomCode.random())
        try await host.start()
        let port = await host.port
        let guest = TrialGuest()
        try await guest.join(port: XCTUnwrap(port))
        let report = await guest.ping(count: 3)
        try await guest.send(report)
        await guest.leave()
        var events = host.events.makeAsyncIterator()
        for expected in [TrialHost.Event.joined, .report(report), .left] {
            let seen = await events.next()
            XCTAssertEqual(seen, expected)
        }
        await host.stop()
    }

    /// Bytes leaving the phone don't mean the TV got them: only the TV's answer does.
    func testUnconfirmedReportThrows() async throws {
        let silent = try NWListener(using: .tcp), ready = expectation(description: "listening")
        silent.newConnectionHandler = { $0.start(queue: .global()) }
        silent.stateUpdateHandler = { if case .ready = $0 { ready.fulfill() } }
        silent.start(queue: .global())
        await fulfillment(of: [ready], timeout: 5)
        let guest = TrialGuest()
        try await guest.join(port: XCTUnwrap(silent.port?.rawValue))
        do {
            try await guest.send(PingReport(sent: 1, received: 1, median: 1, p95: 1))
            XCTFail("nobody confirmed that report")
        } catch { XCTAssertEqual(error as? TrialLinkError, .dropped) }
        await guest.leave()
        silent.cancel()
    }

    /// A phone that sleeps between two pings and wakes with its connection intact must not catch up in a burst and pass.
    func testSleepingPhoneFailsTheRun() async throws {
        let host = TrialHost(room: RoomCode.random())
        try await host.start()
        let port = await host.port
        let guest = TrialGuest()
        try await guest.join(port: XCTUnwrap(port))
        async let running = guest.ping(count: 40)
        try await Task.sleep(for: .milliseconds(300))
        await guest.fallAsleep()
        let report = await running
        XCTAssertEqual(report.sent, 40)
        XCTAssertLessThan(report.received, 40)
        XCTAssertFalse(report.passes)
        await guest.leave()
        await host.stop()
    }

    func testTheTVNeverKeepsAnOldResult() {
        let good = PingReport(sent: 1, received: 1, median: 1, p95: 1)
        XCTAssertEqual(PhoneState.done(good).after(.joined), .testing)
        XCTAssertEqual(PhoneState.testing.after(.left), .left)
        XCTAssertEqual(PhoneState.testing.after(.report(good)), .done(good))
        XCTAssertEqual(PhoneState.done(good).after(.left), .done(good), "it leaves once it has reported")
        XCTAssertEqual(PhoneState.waiting.after(.left), .waiting)
    }
}

private extension TrialGuest {
    /// Holds the whole guest still, as iOS does to a locked phone's app.
    func fallAsleep() { usleep(1_600_000) }
}
