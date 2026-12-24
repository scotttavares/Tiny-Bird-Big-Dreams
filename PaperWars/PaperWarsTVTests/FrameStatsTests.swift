import XCTest
@testable import PaperWarsTV

final class FrameStatsTests: XCTestCase {
    func testVerdictUsesSlowFrames() {
        var stats = FrameStats()
        for i in 0..<100 { stats.add(milliseconds: i % 10 == 9 ? 80 : 10) }
        XCTAssertGreaterThan(stats.fps, 30)
        XCTAssertEqual(stats.p95, 80)
        XCTAssertFalse(stats.passes)
    }

    func testPassMark() {
        var stats = FrameStats()
        for _ in 0..<100 { stats.add(milliseconds: 33.3) }
        XCTAssertTrue(stats.passes)
        for _ in 0..<10 { stats.add(milliseconds: 33.4) }
        XCTAssertFalse(stats.passes)
    }

    func testNothingMeasuredIsNotAPass() {
        XCTAssertFalse(FrameStats().passes)
        XCTAssertEqual(FrameStats().fps, 0)
    }
}
