import Foundation

/// Frame times. The verdict uses the slow end, because an average can hide a stutter.
struct FrameStats: Sendable {
    static let passMark = 33.3 // milliseconds: 30 frames a second
    private var times: [Double] = []

    mutating func add(milliseconds: Double) { times.append(milliseconds) }

    var count: Int { times.count }
    var p95: Double { percentile(times, 0.95) }
    var fps: Double { times.isEmpty ? 0 : 1000 * Double(times.count) / times.reduce(0, +) }
    var passes: Bool { !times.isEmpty && p95 <= Self.passMark }
}
