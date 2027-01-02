import XCTest
@testable import PancakeTower

final class CoreTests: XCTestCase {

    // MARK: Balance

    func testStraightStackIsStable() {
        let st = Rules.stability(offsets: [0, 0, 0, 0], widths: [186, 186, 186, 186])
        XCTAssertEqual(st.worstRatio, 0, accuracy: 0.0001)
        XCTAssertEqual(st.com, 0, accuracy: 0.0001)
        XCTAssertFalse(Rules.topples(st, layers: 4, mode: .story))
    }

    func testSingleLayerHasNothingToJudge() {
        XCTAssertEqual(Rules.stability(offsets: [0], widths: [186]), Stability())
    }

    func testOneOverhangingPancakeRatio() {
        // One pancake 30 pt right of the base: limit is 186 * 0.30 * (1 - 0.03).
        let st = Rules.stability(offsets: [0, 30], widths: [186, 186])
        let limit: CGFloat = 186 * 0.30 * 0.97
        XCTAssertEqual(st.worstRatio, 30 / limit, accuracy: 0.0001)
        XCTAssertEqual(st.pivotIdx, 1)
        XCTAssertEqual(st.leanDir, 1)
        XCTAssertEqual(st.com, 30, accuracy: 0.0001)
    }

    func testLeanDirectionIsSigned() {
        let st = Rules.stability(offsets: [0, -20, -40], widths: [186, 186, 186])
        XCTAssertEqual(st.leanDir, -1)
        XCTAssertLessThan(st.signedRatio, 0)
    }

    func testWeakestJointIsFound() {
        // The top pancake hangs far over the one below it; the lower joints are fine.
        let st = Rules.stability(offsets: [0, 0, 0, 40], widths: [186, 186, 186, 186])
        XCTAssertEqual(st.pivotIdx, 3)
    }

    func testToppleThresholds() {
        let limit: CGFloat = 186 * 0.30 * 0.97
        let near = Rules.stability(offsets: [0, limit * 0.8], widths: [186, 186])
        XCTAssertFalse(Rules.topples(near, layers: 2, mode: .story))
        XCTAssertTrue(Rules.topples(near, layers: 2, mode: .precision))
        XCTAssertFalse(Rules.topples(near, layers: 2, mode: .zen))

        let over = Rules.stability(offsets: [0, limit * 1.05], widths: [186, 186])
        XCTAssertTrue(Rules.topples(over, layers: 2, mode: .story))
        XCTAssertTrue(Rules.topples(over, layers: 2, mode: .rush))
        XCTAssertFalse(Rules.topples(over, layers: 2, mode: .zen))
    }

    func testOverhangRule() {
        XCTAssertFalse(Rules.overhangs(dx: 62, topWidth: 186, mode: .story))   // only Precision has the rule
        XCTAssertFalse(Rules.overhangs(dx: 30, topWidth: 186, mode: .precision))
        XCTAssertTrue(Rules.overhangs(dx: -45, topWidth: 186, mode: .precision)) // 0.21 * 186 = 39.1
        XCTAssertFalse(Rules.overhangs(dx: 90, topWidth: 186, mode: .zen))
    }

    // MARK: Landing

    func testLandingTolerance() {
        // 0.34 * 186 = 63.24
        XCTAssertEqual(Rules.landing(dx: 63, topWidth: 186), .nice)
        XCTAssertEqual(Rules.landing(dx: -63, topWidth: 186), .nice)
        XCTAssertEqual(Rules.landing(dx: 64, topWidth: 186), .miss)
        XCTAssertEqual(Rules.landing(dx: -64, topWidth: 186), .miss)
    }

    func testPerfectWindow() {
        XCTAssertEqual(Rules.landing(dx: 0, topWidth: 186), .perfect)
        XCTAssertEqual(Rules.landing(dx: 14.9, topWidth: 186), .perfect)
        XCTAssertEqual(Rules.landing(dx: -14.9, topWidth: 186), .perfect)
        XCTAssertEqual(Rules.landing(dx: 15, topWidth: 186), .nice)
    }

    func testPerfectText() {
        XCTAssertEqual(Rules.perfectText(combo: 2), "PERFECT!")
        XCTAssertEqual(Rules.perfectText(combo: 3), "SUPER x3!")
    }

    // MARK: Growth

    func testLevelAndSpatulaSpeed() {
        XCTAssertEqual(Rules.level(placed: 0), 1)
        XCTAssertEqual(Rules.level(placed: 4), 1)
        XCTAssertEqual(Rules.level(placed: 5), 2)
        XCTAssertEqual(Rules.level(placed: 14), 3)
        XCTAssertEqual(Rules.spatulaSpeed(level: 1), 2.2, accuracy: 0.0001)
        XCTAssertEqual(Rules.spatulaSpeed(level: 2), 2.62, accuracy: 0.0001)
        XCTAssertEqual(Rules.spatulaSpeed(level: 50), 5.2, accuracy: 0.0001)
    }

    func testPancakesNarrowWithHeight() {
        XCTAssertEqual(Rules.nextWidth(layers: 1), 186, accuracy: 0.0001)
        XCTAssertEqual(Rules.nextWidth(layers: 11), 180, accuracy: 0.0001)
        XCTAssertEqual(Rules.nextWidth(layers: 200), 168, accuracy: 0.0001)
        XCTAssertGreaterThanOrEqual(Rules.nextWidth(layers: 200), Rules.minWidth)
    }

    func testSpecialEverySixthDrop() {
        XCTAssertFalse(Rules.isSpecialDrop(1))
        XCTAssertFalse(Rules.isSpecialDrop(5))
        XCTAssertTrue(Rules.isSpecialDrop(6))
        XCTAssertTrue(Rules.isSpecialDrop(12))
    }

    func testCameraAndRushBonus() {
        XCTAssertEqual(Rules.cameraOffset(layers: 5), 0, accuracy: 0.0001)
        XCTAssertEqual(Rules.cameraOffset(layers: 8), 66, accuracy: 0.0001)
        XCTAssertEqual(Rules.rushBonus(placed: 4), 0)
        XCTAssertEqual(Rules.rushBonus(placed: 17), 3)
    }

    // MARK: Orders

    func testStoryOrders() {
        XCTAssertEqual(StoryCustomer.all.map { $0.target }, [5, 9, 14, 20, 27, 35])
        XCTAssertEqual(StoryCustomer.all.map { $0.bonus }, [3, 5, 7, 10, 14, 20])
        XCTAssertEqual(Rules.order(at: 0).name, "Bunny")
        XCTAssertEqual(Rules.order(at: 5).id, "ch6")
    }

    func testRoyalOrdersAfterTheStory() {
        let first = Rules.order(at: 6)
        XCTAssertNil(first.id)
        XCTAssertEqual(first.name, "Royal")
        XCTAssertEqual(first.target, 45)
        XCTAssertEqual(first.bonus, 60)
        XCTAssertEqual(Rules.order(at: 8).target, 65)
    }

    // MARK: Shop

    func testFlavorPurchase() {
        var save = SaveData()
        let strawberry = PancakeFlavor.all[1]
        XCTAssertEqual(save.chooseFlavor(strawberry), .tooPoor)
        XCTAssertEqual(save.activeFlavor, "classic")

        save.stars = 30
        XCTAssertEqual(save.chooseFlavor(strawberry), .bought)
        XCTAssertEqual(save.stars, 5)
        XCTAssertEqual(save.activeFlavor, "strawberry")

        XCTAssertEqual(save.chooseFlavor(PancakeFlavor.all[0]), .equipped)
        XCTAssertEqual(save.activeFlavor, "classic")
        XCTAssertEqual(save.chooseFlavor(strawberry), .equipped)
        XCTAssertEqual(save.stars, 5)
    }

    func testDecorPurchase() {
        var save = SaveData()
        let balloons = DecorItem.all[0]
        XCTAssertEqual(save.buyDecor(balloons), .tooPoor)
        save.stars = 100
        XCTAssertEqual(save.buyDecor(balloons), .bought)
        XCTAssertEqual(save.stars, 60)
        XCTAssertEqual(save.buyDecor(balloons), .alreadyOwned)
        XCTAssertEqual(save.stars, 60)
    }

    func testPowerUpPurchase() {
        var save = SaveData()
        save.stars = 200
        let honey = PowerUp.all[0], cushion = PowerUp.all[1], boost = PowerUp.all[2]
        XCTAssertEqual(save.buyPowerUp(honey), .bought)
        XCTAssertEqual(save.buyPowerUp(honey), .bought)
        XCTAssertEqual(save.honeyCount, 2)
        XCTAssertEqual(save.buyPowerUp(cushion), .bought)
        XCTAssertEqual(save.cushionCount, 1)
        XCTAssertEqual(save.buyPowerUp(boost), .bought)
        XCTAssertTrue(save.magnetNext)
        XCTAssertEqual(save.buyPowerUp(boost), .alreadyOwned)
        XCTAssertEqual(save.stars, 200 - 20 - 20 - 35 - 50)

        save.stars = 10
        XCTAssertEqual(save.buyPowerUp(honey), .tooPoor)
    }

    func testSaveRoundTrip() throws {
        var save = SaveData()
        save.stars = 12
        save.best = 9
        save.markCleared("ch1")
        save.markCleared("ch1")
        XCTAssertEqual(save.storyCleared, ["ch1"])
        let data = try JSONEncoder().encode(save)
        XCTAssertEqual(try JSONDecoder().decode(SaveData.self, from: data), save)
    }

    // MARK: Scoreboard

    func testBoardPlacesThePlayer() {
        let rows = Board.rows(playerName: "  Pip  ", best: 20)
        XCTAssertEqual(rows.count, 7)
        XCTAssertEqual(rows[0].name, "StarlightUni")
        XCTAssertEqual(rows[2].name, "Pip")
        XCTAssertTrue(rows[2].isMe)
        XCTAssertEqual(Board.rows(playerName: "", best: 0).last?.name, "You")
        XCTAssertEqual(Board.cleanName("ABCDEFGHIJKLMNOPQRSTUVWXYZ").count, 16)
    }
}
