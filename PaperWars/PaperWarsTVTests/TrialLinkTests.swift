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
        var reports = host.reports.makeAsyncIterator()
        let seen = await reports.next()
        XCTAssertEqual(seen, report)
        await guest.leave()
        await host.stop()
    }
}
