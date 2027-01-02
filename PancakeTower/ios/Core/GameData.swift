import Foundation
import CoreGraphics

// The fixed content of the game: modes, friends to feed, shop shelves and the
// local scoreboard. No UIKit or SpriteKit here, so all of it can be unit tested.

enum GameMode: String, CaseIterable, Identifiable, Codable {
    case story, rush, precision, zen

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .story: return "📖"
        case .rush: return "⚡"
        case .precision: return "🎯"
        case .zen: return "☁️"
        }
    }

    var title: String {
        switch self {
        case .story: return "Story Mode"
        case .rush: return "Rush 45s"
        case .precision: return "Precision"
        case .zen: return "Zen Freeplay"
        }
    }

    var blurb: String {
        switch self {
        case .story: return "Serve all 6 animal tales!"
        case .rush: return "Fast timer, big bonus!"
        case .precision: return "Tight wobble, 2x combos!"
        case .zen: return "No falls, cozy stacking!"
        }
    }
}

struct StoryCustomer: Identifiable, Equatable {
    let id: String
    let emoji: String
    let name: String
    let title: String
    let story: String
    let beats: [String]
    let target: Int
    let bonus: Int
    let spriteName: String

    static let all: [StoryCustomer] = [
        StoryCustomer(
            id: "ch1", emoji: "🐰", name: "Bunny", title: "1. The Morning Garden Hop",
            story: "Mochi Bunny hopped through morning clover and heard your griddle sizzle!",
            beats: [
                "🌱 “Good morning! My paws are chilly—got anything warm?”",
                "🍓 “Ooh, the strawberries smell like the sunny patch!”",
                "🎉 “Best breakfast ever! I’ll tell Bear about your kitchen!”",
            ],
            target: 5, bonus: 3, spriteName: "cust_bunny"),
        StoryCustomer(
            id: "ch2", emoji: "🐻", name: "Bear", title: "2. The Honey Tree Trail",
            story: "Maple Bear followed a ribbon of sweet golden syrup straight from Honey Woods.",
            beats: [
                "🍯 “My tummy rumbled so loud it woke the squirrels!”",
                "✨ “Make it nice and wobbly—just like a honey jar!”",
                "🎉 “Yum! Pip Chick is flying over next—get ready!”",
            ],
            target: 9, bonus: 5, spriteName: "cust_bear"),
        StoryCustomer(
            id: "ch3", emoji: "🐤", name: "Chick", title: "3. The Sunrise Rooftop Picnic",
            story: "Pip Chick invited the whole chirpy flock for fluffy sky-high pancake bites.",
            beats: [
                "🌤️ “Chirp chirp! We need enough pancakes for every tiny beak!”",
                "🥞 “Higher, higher! We can see the bakery roof from up here!”",
                "🎉 “You saved our picnic! Butter Kitty heard the cheers!”",
            ],
            target: 14, bonus: 7, spriteName: "cust_chick"),
        StoryCustomer(
            id: "ch4", emoji: "🐱", name: "Kitty", title: "4. The Cozy Window Cafe",
            story: "Butter Kitty just opened a cozy window cafe and wants a showstopper stack!",
            beats: [
                "☕ “Meow! My first morning rush—let’s dazzle the street!”",
                "💛 “Whoa, steady those paws! Everyone is watching!”",
                "🎉 “Purr-fect! Wait—is that a hungry baby dragon?!”",
            ],
            target: 20, bonus: 10, spriteName: "cust_kitty"),
        StoryCustomer(
            id: "ch5", emoji: "🐉", name: "Dragon", title: "5. The Toasty Ember Feast",
            story: "A tiny dragon sneezes golden sparkles and dreams of extra-toasty stacks.",
            beats: [
                "🔥 “Rawr! Just a gentle puff of warmth for extra fluff!”",
                "⭐ “So close to a castle-sized stack—don’t tip!”",
                "🎉 “Legendary feast! Time for the Starlight Party!”",
            ],
            target: 27, bonus: 14, spriteName: "cust_bunny"),
        StoryCustomer(
            id: "ch6", emoji: "🦄", name: "Uni", title: "6. The Cloud Kingdom Party",
            story: "Starlight Uni invited the whole sky kingdom for the grand royal breakfast.",
            beats: [
                "🌈 “Welcome, Master Chef! Stack right up into the clouds!”",
                "💫 “The stars are dancing around your golden tower!”",
                "👑 “You completed the Great Breakfast Journey! Royal Chef!”",
            ],
            target: 35, bonus: 20, spriteName: "cust_kitty"),
    ]
}

/// The order being cooked right now: a story friend, or an endless royal order after the last one.
struct Order: Equatable {
    let id: String?
    let emoji: String
    let name: String
    let target: Int
    let bonus: Int
    let spriteName: String
}

struct PancakeFlavor: Identifiable, Equatable {
    let id: String
    let name: String
    let cost: Int
    let spriteName: String

    static let all: [PancakeFlavor] = [
        PancakeFlavor(id: "classic", name: "Buttermilk", cost: 0, spriteName: "pancake"),
        PancakeFlavor(id: "strawberry", name: "Strawberry", cost: 25, spriteName: "pancake_strawberry"),
        PancakeFlavor(id: "matcha", name: "Matcha", cost: 45, spriteName: "pancake_matcha"),
        PancakeFlavor(id: "blueberry", name: "Blueberry", cost: 70, spriteName: "pancake_blueberry"),
        PancakeFlavor(id: "unicorn", name: "Golden", cost: 110, spriteName: "pancake_unicorn"),
    ]

    static func spriteName(for id: String) -> String {
        all.first(where: { $0.id == id })?.spriteName ?? "pancake"
    }
}

struct DecorItem: Identifiable, Equatable {
    let id: String
    let emoji: String
    let name: String
    let blurb: String
    let cost: Int

    static let all: [DecorItem] = [
        DecorItem(id: "balloons", emoji: "🎈", name: "Balloons", blurb: "Pastel balloons", cost: 40),
        DecorItem(id: "lights", emoji: "💡", name: "Fairy Lights", blurb: "Cozy glowing cord", cost: 65),
        DecorItem(id: "bunting", emoji: "🎏", name: "Party Flags", blurb: "Rainbow bunting", cost: 90),
        DecorItem(id: "sparkles", emoji: "✨", name: "Star Shimmer", blurb: "Floating star dust", cost: 130),
    ]
}

enum PowerUpKind: String, CaseIterable, Identifiable {
    case honey, cushion, magnet
    var id: String { rawValue }
}

struct PowerUp: Identifiable, Equatable {
    let kind: PowerUpKind
    let emoji: String
    let name: String
    let blurb: String
    let cost: Int

    var id: String { kind.rawValue }

    static let all: [PowerUp] = [
        PowerUp(kind: .honey, emoji: "🍯", name: "Honey Glue", blurb: "Steadies wobble!", cost: 20),
        PowerUp(kind: .cushion, emoji: "🛡️", name: "Soft Cushion", blurb: "Saves 1 miss!", cost: 35),
        PowerUp(kind: .magnet, emoji: "⭐", name: "2x Star Boost", blurb: "Double stars run!", cost: 50),
    ]
}

/// A surprise pancake that turns up on every sixth drop.
enum SpecialKind: Equatable {
    case golden, honey
}

struct BoardRow: Identifiable, Equatable {
    let name: String
    let score: Int
    let avatar: String
    let isMe: Bool

    var id: String { (isMe ? "me-" : "friend-") + name }
}

enum Board {
    /// The story friends and the heights they stack to.
    static let friends: [BoardRow] = [
        BoardRow(name: "StarlightUni", score: 34, avatar: "🦄", isMe: false),
        BoardRow(name: "TinyDragon", score: 26, avatar: "🐉", isMe: false),
        BoardRow(name: "ButterCat", score: 19, avatar: "🐱", isMe: false),
        BoardRow(name: "PipChick", score: 14, avatar: "🐤", isMe: false),
        BoardRow(name: "MapleBear", score: 9, avatar: "🐻", isMe: false),
        BoardRow(name: "MochiBunny", score: 6, avatar: "🐰", isMe: false),
    ]

    /// The friends plus the player, tallest stack first. On a tie the player sits below the friend.
    static func rows(playerName: String, best: Int) -> [BoardRow] {
        let me = BoardRow(name: cleanName(playerName), score: max(0, best), avatar: "⭐", isMe: true)
        var all = friends
        all.append(me)
        let indexed = all.enumerated().sorted { a, b in
            if a.element.score != b.element.score { return a.element.score > b.element.score }
            return a.offset < b.offset
        }
        return Array(indexed.map { $0.element }.prefix(10))
    }

    /// Trimmed, at most 16 characters, never empty.
    static func cleanName(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let short = String(trimmed.prefix(16))
        return short.isEmpty ? "You" : short
    }
}
