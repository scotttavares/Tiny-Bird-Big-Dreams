import Foundation
import CoreGraphics

/// How close the stack is to tipping, and where it would break.
struct Stability: Equatable {
    /// Worst joint's overhang as a share of what it can carry; 1 or more means it tips.
    var worstRatio: CGFloat = 0
    /// Index of the first pancake above the weakest joint.
    var pivotIdx: Int = 0
    /// -1 leaning left, +1 leaning right, 0 when there is nothing to judge.
    var leanDir: CGFloat = 0
    /// `worstRatio` with a sign, clamped to ±1.2.
    var signedRatio: CGFloat = 0
    /// Centre of mass of everything above the bottom pancake, relative to the plate centre.
    var com: CGFloat = 0
}

enum Landing: Equatable {
    case miss, nice, perfect
}

/// The numbers the game plays by. Distances are in points, speeds in points per 1/60 s.
enum Rules {
    static let pancakeHeight: CGFloat = 34
    static let baseWidth: CGFloat = 186
    static let minWidth: CGFloat = 152
    /// How far each pancake sits above the one below.
    static let layerStep: CGFloat = 22
    static let rushSeconds = 45
    static let landingTolerance: CGFloat = 0.34
    static let perfectWindow: CGFloat = 15
    /// How much of a landing's sideways miss the new pancake keeps.
    static let offsetCarry: CGFloat = 0.92
    /// A perfect landing settles closer to the middle.
    static let perfectCarry: CGFloat = 0.5
    /// Share of a pancake's width that the weight above it may hang over before it tips.
    /// Just under the landing tolerance, so one landed pancake alone rarely tips the stack.
    static let jointLimit: CGFloat = 0.30

    static func carry(perfect: Bool) -> CGFloat {
        perfect ? perfectCarry : offsetCarry
    }

    // MARK: Balance

    /// Every pancake has to hold up the centre of mass of all the pancakes above it.
    static func stability(offsets: [CGFloat], widths: [CGFloat]) -> Stability {
        let n = offsets.count
        guard n > 1, widths.count == n else { return Stability() }

        var result = Stability()
        var total: CGFloat = 0
        for i in 1..<n { total += offsets[i] }
        result.com = total / CGFloat(n - 1)

        for k in 0..<(n - 1) {
            var sum: CGFloat = 0
            var count = 0
            for j in (k + 1)..<n {
                sum += offsets[j]
                count += 1
            }
            let diff = sum / CGFloat(count) - offsets[k]
            // The safe overhang shrinks gently as more weight rests on this joint.
            let weightFactor = max(0.72, 1 - CGFloat(count) * 0.03)
            let safeLimit = widths[k] * jointLimit * weightFactor
            let ratio = abs(diff) / safeLimit
            if ratio > result.worstRatio {
                result.worstRatio = ratio
                result.pivotIdx = k + 1
                result.leanDir = diff >= 0 ? 1 : -1
                result.signedRatio = max(-1.2, min(1.2, diff / safeLimit))
            }
        }
        return result
    }

    /// The ratio at which the stack tips over. Zen never tips.
    static func toppleThreshold(_ mode: GameMode) -> CGFloat {
        mode == .precision ? 0.78 : 1.0
    }

    static func topples(_ stability: Stability, layers: Int, mode: GameMode) -> Bool {
        guard mode != .zen, layers >= 2 else { return false }
        return stability.worstRatio >= toppleThreshold(mode)
    }

    /// In Precision a pancake that lands hanging too far over the edge tips the stack
    /// straight away. The other modes leave it to the balance of the whole stack.
    static func overhangs(dx: CGFloat, topWidth: CGFloat, mode: GameMode) -> Bool {
        guard mode == .precision else { return false }
        return abs(dx) > topWidth * 0.21
    }

    // MARK: Landing

    static func landing(dx: CGFloat, topWidth: CGFloat) -> Landing {
        if abs(dx) > topWidth * landingTolerance { return .miss }
        return abs(dx) < perfectWindow ? .perfect : .nice
    }

    static func perfectText(combo: Int) -> String {
        combo >= 3 ? "SUPER x\(combo)!" : "PERFECT!"
    }

    // MARK: Growth

    /// Pancakes get a little narrower as the stack grows. `layers` counts the starter pancake.
    static func nextWidth(layers: Int) -> CGFloat {
        max(minWidth, baseWidth - min(18, CGFloat(max(0, layers - 1)) * 0.6))
    }

    /// Every sixth pancake handed to the spatula is a surprise one.
    static func isSpecialDrop(_ dropsMade: Int) -> Bool {
        dropsMade > 1 && dropsMade % 6 == 0
    }

    /// Level goes up every five pancakes placed.
    static func level(placed: Int) -> Int {
        1 + max(0, placed) / 5
    }

    static func spatulaSpeed(level: Int) -> CGFloat {
        min(5.2, 2.2 + CGFloat(max(1, level) - 1) * 0.42)
    }

    /// How far the view scrolls once the stack passes five layers.
    static func cameraOffset(layers: Int) -> CGFloat {
        max(0, CGFloat(layers - 5) * layerStep)
    }

    static func rushBonus(placed: Int) -> Int {
        max(0, placed) / 5
    }

    // MARK: Orders

    /// The six story friends in turn, then royal orders that grow by ten each time.
    static func order(at index: Int) -> Order {
        let all = StoryCustomer.all
        if index >= 0 && index < all.count {
            let c = all[index]
            return Order(id: c.id, emoji: c.emoji, name: c.name, target: c.target, bonus: c.bonus, spriteName: c.spriteName)
        }
        let extra = max(0, index - all.count) + 1
        return Order(id: nil, emoji: "👑", name: "Royal", target: 35 + extra * 10, bonus: 60, spriteName: "cust_bunny")
    }
}

enum ShopResult: Equatable {
    case bought, equipped, alreadyOwned, tooPoor
}

/// Everything that is kept between launches, with the shop's buying rules.
struct SaveData: Codable, Equatable {
    var best = 0
    var stars = 0
    var muted = false
    var unlockedFlavors: [String] = ["classic"]
    var activeFlavor = "classic"
    var unlockedDecor: [String] = []
    var honeyCount = 0
    var cushionCount = 0
    var magnetNext = false
    var storyCleared: [String] = []
    var playerName = "You"

    /// Owned flavours are put on; others are bought (and put on) when the stars are there.
    mutating func chooseFlavor(_ flavor: PancakeFlavor) -> ShopResult {
        if unlockedFlavors.contains(flavor.id) {
            activeFlavor = flavor.id
            return .equipped
        }
        guard stars >= flavor.cost else { return .tooPoor }
        stars -= flavor.cost
        unlockedFlavors.append(flavor.id)
        activeFlavor = flavor.id
        return .bought
    }

    mutating func buyDecor(_ item: DecorItem) -> ShopResult {
        if unlockedDecor.contains(item.id) { return .alreadyOwned }
        guard stars >= item.cost else { return .tooPoor }
        stars -= item.cost
        unlockedDecor.append(item.id)
        return .bought
    }

    /// Honey and cushions pile up; the star boost is one at a time.
    mutating func buyPowerUp(_ item: PowerUp) -> ShopResult {
        guard stars >= item.cost else { return .tooPoor }
        if item.kind == .magnet && magnetNext { return .alreadyOwned }
        stars -= item.cost
        switch item.kind {
        case .honey: honeyCount += 1
        case .cushion: cushionCount += 1
        case .magnet: magnetNext = true
        }
        return .bought
    }

    func ownedLabel(_ item: PowerUp) -> String {
        switch item.kind {
        case .honey: return "Owned: \(honeyCount)"
        case .cushion: return "Owned: \(cushionCount)"
        case .magnet: return magnetNext ? "Active!" : "Ready"
        }
    }

    mutating func markCleared(_ id: String) {
        if !storyCleared.contains(id) { storyCleared.append(id) }
    }
}
