import CoreGraphics
import Foundation
import IOSurface
import QuartzCore

struct CampaignResult: Identifiable, Sendable {
    let campaign: String
    var total = FrameStats(), script = FrameStats(), drawing = FrameStats()
    var id: String { campaign }
}

/// A finished picture on its way to the screen. Nothing draws on it again until two newer ones have been shown.
struct Picture: @unchecked Sendable { let surface: IOSurface }

/// Draws frame after frame, off the main thread, and times them.
actor TrialRun {
    static let campaigns = ["regular", "drumstick", "mistletoe"]
    private let engine: GameEngine
    private let player = CanvasPlayer()
    private let pages: [(surface: IOSurface, context: CGContext)]
    private var turn = 0
    private let clock = ContinuousClock()

    init() throws {
        guard let url = Bundle.main.url(forResource: "game-tv", withExtension: "js") else { throw GameEngineError(description: "game-tv.js is missing") }
        engine = try GameEngine(script: String(contentsOf: url, encoding: .utf8))
        pages = try (0..<3).map { _ in try Self.page() }
    }

    /// 1920x1080 pixels, whatever the TV is, in memory the screen can show without copying.
    private static func page() throws -> (IOSurface, CGContext) {
        let width = GameEngine.width, height = GameEngine.height
        guard let surface = IOSurface(properties: [.width: width, .height: height, .bytesPerElement: 4, .pixelFormat: 0x42475241]), // 'BGRA'
              let context = CGContext(data: surface.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: surface.bytesPerRow, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { throw GameEngineError(description: "no memory for the picture") }
        return (surface, context)
    }

    private func draw(_ frame: RecordedFrame, on page: (surface: IOSurface, context: CGContext)) throws {
        page.surface.lock(options: [], seed: nil)
        defer { page.surface.unlock(options: [], seed: nil) } // before the screen gets it
        try player.draw(frame, in: page.context)
        page.context.flush()
    }

    /// Runs one campaign until time is up or the task is cancelled.
    func run(_ campaign: String, for length: Duration, show: @MainActor @Sendable (Picture) -> Void) async throws -> CampaignResult {
        try engine.scene(campaign)
        _ = try engine.frame(ms: 0) // the first frame also lays out the text, which the rest reuse
        var result = CampaignResult(campaign: campaign)
        let began = clock.now
        while clock.now - began < length {
            try Task.checkCancellation()
            let start = clock.now
            let frame = try engine.frame(ms: (start - began) / .milliseconds(1))
            let scripted = clock.now
            let page = pages[turn]
            turn = (turn + 1) % pages.count
            try draw(frame, on: page)
            let drawn = clock.now
            await show(Picture(surface: page.surface))
            let shown = clock.now
            result.script.add(milliseconds: (scripted - start) / .milliseconds(1))
            result.drawing.add(milliseconds: (drawn - scripted) / .milliseconds(1))
            result.total.add(milliseconds: (shown - start) / .milliseconds(1))
            // No TV shows more than 60 a second, so a quick frame waits for the next one's turn.
            try await clock.sleep(until: start + .microseconds(16_667))
        }
        try Task.checkCancellation() // the time may have run out while the app was away
        return result
    }
}
