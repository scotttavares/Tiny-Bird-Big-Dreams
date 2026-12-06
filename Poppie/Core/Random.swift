import Foundation

/// Small seeded generator (mulberry32). The same seed always deals the same round,
/// which is what makes the Daily and challenge codes fair.
struct SeededRandom {
    private var a: UInt32
    init(seed: UInt32) { a = seed }

    mutating func next() -> Double {
        a = a &+ 0x6D2B79F5
        var t = (a ^ (a >> 15)) &* (1 | a)
        t = (t &+ ((t ^ (t >> 7)) &* (61 | t))) ^ t
        return Double(t ^ (t >> 14)) / 4294967296.0
    }
}

/// FNV-1a over the string's UTF-16 units.
func hashString(_ s: String) -> UInt32 {
    var h: UInt32 = 2166136261
    for u in s.utf16 { h ^= UInt32(u); h = h &* 16777619 }
    return h
}

/// A challenge is a round someone else already played: same mode, same orbs, their score to beat.
struct Challenge: Equatable {
    var mode: ModeID
    var seed: UInt32
    var target: Int
}

enum ChallengeCode {
    private static let letters: [(Character, ModeID)] = [("C", .chill), ("A", .arcade), ("I", .insane), ("S", .survival)]

    static func supports(_ mode: ModeID) -> Bool { letters.contains { $0.1 == mode } }

    static func make(mode: ModeID, seed: UInt32, score: Int) -> String {
        guard let letter = letters.first(where: { $0.1 == mode })?.0 else { return "" }
        return "\(letter)\(String(seed, radix: 36))-\(String(max(0, score), radix: 36))".uppercased()
    }

    static func read(_ text: String) -> Challenge? {
        let s = text.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard let first = s.first, let mode = letters.first(where: { $0.0 == first })?.1 else { return nil }
        let parts = s.dropFirst().split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 2, (1...7).contains(parts[0].count), (1...6).contains(parts[1].count) else { return nil }
        let ok: (Substring) -> Bool = { $0.allSatisfy { $0.isASCII && ($0.isNumber || $0.isLetter) } }
        guard ok(parts[0]), ok(parts[1]), let seed = UInt64(parts[0], radix: 36), let target = Int(parts[1], radix: 36), seed <= 0xffff_ffff else { return nil }
        return Challenge(mode: mode, seed: UInt32(seed), target: target)
    }
}
