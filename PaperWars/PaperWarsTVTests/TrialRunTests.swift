import IOSurface
import XCTest
@testable import PaperWarsTV

/// The code that takes the measurement, as the screen uses it.
final class TrialRunTests: XCTestCase {
    @MainActor private final class Seen { var pictures: [Picture] = [] }

    @MainActor
    func testMeasuresThePicturesItShows() async throws {
        let run = try TrialRun(), seen = Seen()
        let result = try await run.run("mistletoe", for: .seconds(1)) { seen.pictures.append($0) }
        XCTAssertEqual(seen.pictures.count, result.total.count)
        XCTAssertGreaterThan(result.total.count, 0)
        XCTAssertGreaterThan(result.script.p95, 0)
        XCTAssertGreaterThan(result.drawing.p95, 0)
        XCTAssertGreaterThanOrEqual(result.total.p95, max(result.script.p95, result.drawing.p95))
        let surface = try XCTUnwrap(seen.pictures.last).surface
        surface.lock(options: .readOnly, seed: nil)
        defer { surface.unlock(options: .readOnly, seed: nil) }
        let bytes = UnsafeRawBufferPointer(start: surface.baseAddress, count: surface.bytesPerRow * GameEngine.height)
        let paper = stride(from: 0, to: bytes.count, by: 4).reduce(0) { $0 + (bytes[$1] > 200 ? 1 : 0) }
        XCTAssertGreaterThan(paper, GameEngine.width * GameEngine.height / 3, "the picture is blank")
    }

    @MainActor
    func testAStoppedRunGivesNoResult() async throws {
        let run = try TrialRun()
        let task = Task { try await run.run("regular", for: .seconds(30)) { _ in } }
        try await Task.sleep(for: .milliseconds(200))
        task.cancel()
        do {
            _ = try await task.value
            XCTFail("a stopped run must not count")
        } catch { XCTAssertTrue(error is CancellationError, "\(error)") }
    }
}
