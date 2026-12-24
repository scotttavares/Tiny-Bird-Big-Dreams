import CoreGraphics
import ImageIO
import UIKit
import XCTest
@testable import PaperWarsTV

private struct Fixture: Decodable { let commands: [Double]; let strings: [String] }

final class CanvasPlayerTests: XCTestCase {
    private let campaigns = ["regular", "drumstick", "mistletoe"]

    private func resource(_ name: String, _ type: String) throws -> URL {
        try XCTUnwrap(Bundle(for: Self.self).url(forResource: name, withExtension: type), "\(name).\(type) is missing")
    }

    private func page(_ width: Int, _ height: Int) throws -> CGContext {
        try XCTUnwrap(CanvasPlayer.makeContext(width: width, height: height))
    }

    private func bytes(_ context: CGContext) throws -> [UInt8] {
        let start = try XCTUnwrap(context.data)
        return Array(UnsafeRawBufferPointer(start: start, count: context.bytesPerRow * context.height))
    }

    private func attach(_ context: CGContext, _ name: String) throws {
        let picture = XCTAttachment(image: UIImage(cgImage: try XCTUnwrap(context.makeImage())))
        picture.name = name
        picture.lifetime = .keepAlways
        add(picture)
    }

    /// Draws text once on a clear page and says how much of the page has ink on it.
    private func ink(_ text: String, font: String = "40px \"Patrick Hand\"") throws -> Int {
        let context = try page(100, 100)
        // font = strings[0]; fillText(strings[1], 20, 60)
        try CanvasPlayer().draw(RecordedFrame(commands: [31, 0, 19, 1, 20, 60], strings: [font, text]), in: context)
        return try bytes(context).reduce(0) { $0 + ($1 > 0 ? 1 : 0) }
    }

    func testMatchesChrome() throws {
        for campaign in campaigns {
            let fixture = try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: resource("\(campaign)-900", "json")))
            let ours = try page(1920, 1080), chrome = try page(1920, 1080)
            try CanvasPlayer().draw(RecordedFrame(commands: fixture.commands, strings: fixture.strings), in: ours)
            let source = try XCTUnwrap(CGImageSourceCreateWithURL(resource("\(campaign)-900", "png") as CFURL, nil))
            chrome.draw(try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil)), in: CGRect(x: 0, y: 0, width: 1920, height: 1080))
            try attach(ours, "\(campaign) on Apple TV")
            try attach(chrome, "\(campaign) in Chrome")
            let a = try bytes(ours), b = try bytes(chrome)
            XCTAssertEqual(a.count, b.count)
            var sums = [0, 0, 0, 0]
            for i in 0..<min(a.count, b.count) { sums[i % 4] += abs(Int(a[i]) - Int(b[i])) }
            for (channel, sum) in sums.enumerated() {
                let mean = Double(sum) / Double(1920 * 1080)
                print("\(campaign) channel \(channel): mean difference \(mean)")
                XCTAssertLessThan(mean, 6, "\(campaign), channel \(channel)")
            }
        }
    }

    func testFallbackGlyphs() throws {
        for letter in ["♥", "★", "é"] { XCTAssertGreaterThan(try ink(letter), 50, letter) }
        XCTAssertEqual(try ink(" "), 0)
    }

    func testUsesTheGamesFonts() {
        // The same words are different widths in the two fonts, and neither falls back to the system font.
        let widths = ["40px \"Patrick Hand\"", "700 40px \"Caveat\"", "40px \"No Such Font\""].map { CanvasPlayer.measure("Sgt. Soggy Pancake", font: $0) }
        XCTAssertEqual(Set(widths).count, 3)
        XCTAssertEqual(CanvasPlayer.measure("ab", font: "80px \"Patrick Hand\""), CanvasPlayer.measure("ab", font: "40px \"Patrick Hand\"") * 2, accuracy: 0.5)
    }

    func testTextIsTheRightWayUp() throws {
        // An underscore sits at the bottom of its line: just below y = 60, and nowhere near the top.
        let context = try page(100, 100)
        try CanvasPlayer().draw(RecordedFrame(commands: [31, 0, 19, 1, 20, 60], strings: ["40px \"Patrick Hand\"", "_"]), in: context)
        let data = try bytes(context), row = context.bytesPerRow
        let inked = (0..<100).filter { y in data[(y * row)..<((y + 1) * row)].contains { $0 > 0 } }
        XCTAssertGreaterThan(try XCTUnwrap(inked.min()), 55)
        XCTAssertLessThan(try XCTUnwrap(inked.max()), 85)
    }

    func testUnbalancedRestoreIsHarmless() throws {
        let context = try page(20, 20)
        try CanvasPlayer().draw(RecordedFrame(commands: [2, 2, 1], strings: []), in: context)
        XCTAssertFalse(try bytes(context).contains { $0 > 0 })
        // ...and the page still works, the right way up: fillRect(0, 0, 20, 1) fills the top row only.
        try CanvasPlayer().draw(RecordedFrame(commands: [16, 0, 0, 20, 1], strings: []), in: context)
        let data = try bytes(context)
        XCTAssertEqual(data[3], 255)
        XCTAssertEqual(data[context.bytesPerRow + 3], 0)
    }

    func testUnknownCodeThrows() throws {
        let context = try page(10, 10)
        XCTAssertThrowsError(try CanvasPlayer().draw(RecordedFrame(commands: [99], strings: []), in: context)) {
            XCTAssertEqual($0 as? CanvasError, .unknownCode(99))
        }
    }

    func testCutShortFrameThrows() throws {
        let context = try page(10, 10)
        for commands in [[16.0, 1, 2], [24, 5, 1], [24, -1], [24], [25, 7], [25, -1], [.nan]] {
            XCTAssertThrowsError(try CanvasPlayer().draw(RecordedFrame(commands: commands, strings: ["#fff"]), in: context), "\(commands)")
        }
    }

    func testColours() throws {
        for (text, expected) in [("#f00", [255, 0, 0, 255]), ("#00ff00", [0, 255, 0, 255]), ("#0000ffff", [0, 0, 255, 255]), ("rgb(255, 255, 0)", [255, 255, 0, 255]), ("rgba(255,0,0,.5)", [128, 0, 0, 128])] {
            let context = try page(4, 4)
            try CanvasPlayer().draw(RecordedFrame(commands: [25, 0, 16, 0, 0, 4, 4], strings: [text]), in: context)
            let data = try bytes(context)
            for i in 0..<4 { XCTAssertEqual(Double(data[i]), Double(expected[i]), accuracy: 1, text) }
        }
        let context = try page(4, 4)
        XCTAssertThrowsError(try CanvasPlayer().draw(RecordedFrame(commands: [25, 0], strings: ["mauve-ish"]), in: context))
    }

    func testPathStaysPutWhenThePageMoves() throws {
        // rect(0, 0, 4, 4), then translate(10, 0), then fill: a canvas fills where the path was made.
        let context = try page(20, 20)
        try CanvasPlayer().draw(RecordedFrame(commands: [3, 11, 0, 0, 4, 4, 20, 10, 0, 13], strings: []), in: context)
        let data = try bytes(context)
        XCTAssertEqual(data[1 * context.bytesPerRow + 1 * 4 + 3], 255)
        XCTAssertEqual(data[1 * context.bytesPerRow + 11 * 4 + 3], 0)
    }
}

final class GameEngineTests: XCTestCase {
    func testEngineSurfacesScriptErrors() {
        XCTAssertThrowsError(try GameEngine(script: "throw Error('x')")) { XCTAssertTrue("\($0)".contains("x"), "\($0)") }
    }

    func testEngineDrawsEveryCampaign() throws {
        let script = try String(contentsOf: XCTUnwrap(Bundle.main.url(forResource: "game-tv", withExtension: "js")), encoding: .utf8)
        let engine = try GameEngine(script: script)
        let context = try XCTUnwrap(CanvasPlayer.makeContext(width: 1920, height: 1080)), player = CanvasPlayer()
        for campaign in ["regular", "drumstick", "mistletoe"] {
            try engine.scene(campaign)
            for ms in stride(from: 0.0, to: 8000, by: 500) {
                let frame = try engine.frame(ms: ms)
                XCTAssertGreaterThan(frame.commands.count, 6000, "\(campaign) at \(ms)")
                try player.draw(frame, in: context)
            }
            // The TV runs the same scene the PC recorded: as many numbers, and all but the bubble's text widths the same.
            let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "\(campaign)-900", withExtension: "json"))
            let recorded = try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url)), ours = try engine.frame(ms: 900)
            XCTAssertEqual(ours.commands.count, recorded.commands.count, campaign)
            // Texts are numbered as they first appear, so after other frames the same text can have another number.
            func text(_ number: Double, _ strings: [String]) -> String? { Int(exactly: number).flatMap { strings.indices.contains($0) ? strings[$0] : nil } }
            let different = zip(ours.commands, recorded.commands).filter { mine, theirs in
                guard abs(mine - theirs) > 0.001 else { return false }
                guard let words = text(mine, ours.strings) else { return true }
                return words != text(theirs, recorded.strings)
            }
            XCTAssertLessThan(different.count, 60, campaign)
        }
        XCTAssertThrowsError(try engine.scene("easter")) { XCTAssertTrue("\($0)".contains("easter"), "\($0)") }
        XCTAssertNoThrow(try engine.scene("regular"), "one mistake must not spoil the next call")
    }
}
