import XCTest
@testable import PaperWars

@MainActor
final class TrialPhoneScreenTests: XCTestCase {
    func testDeniedShowsSettingsHelp() {
        XCTAssertTrue(TrialPhoneScreen.message(for: .denied).contains("Settings > Privacy & Security > Local Network"))
    }

    func testEveryProblemHasItsOwnWords() {
        XCTAssertEqual(Set([TrialLinkError.denied, .notFound, .dropped, .interrupted].map(TrialPhoneScreen.message(for:))).count, 4)
    }
}
