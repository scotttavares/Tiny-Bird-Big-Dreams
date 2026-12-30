import SwiftUI
import Testing
import UIKit
@testable import FieldGuide

@MainActor
@Suite("Covers")
struct CoverThemeTests {
    @Test func newNotebooksCycleThroughCovers() {
        #expect(NotebookTheme.next(after: 0) == .peaks)
        #expect(NotebookTheme.next(after: 1) == .tide)
        #expect(NotebookTheme.next(after: NotebookTheme.newCovers.count) == .peaks)
        #expect(Set(NotebookTheme.newCovers) == Set(NotebookTheme.allCases.filter { $0.look != .classic }))
        #expect(Set(NotebookTheme.newCovers).count == NotebookTheme.newCovers.count)
    }

    /// Saved in notebooks and synced between devices, so they can never change.
    @Test func savedNamesAreStable() {
        #expect(NotebookTheme.allCases.map(\.rawValue) == [
            "journal", "pines", "kraft", "olive", "weather", "supply", "trail",
            "peaks", "compass", "swallow", "monogram", "tide", "sundown", "openRoad", "blocks",
            "butterfly", "toadstool", "trout", "fern",
        ])
    }

    @Test func everyLookHasCovers() {
        #expect(NotebookLook.allCases.map(\.covers.count) == [4, 4, 4, 7])
    }

    @Test(arguments: NotebookTheme.allCases)
    func coversDrawAtEveryShape(theme: NotebookTheme) {
        for title in ["", "🐦", "Spring Walk", "An extraordinarily long title for a rather small field notebook"] {
            for size in [CGSize(width: 120, height: 180), CGSize(width: 390, height: 780), CGSize(width: 600, height: 420)] {
                let cover = NotebookCoverArt(title: title, theme: theme, seed: "test", bottomInset: size.height > 500 ? 108 : 0)
                let image = ImageRenderer(content: cover.frame(width: size.width, height: size.height)).uiImage
                #expect(image?.size == size)
            }
        }
    }

    @Test func monogramFallsBackToAStar() {
        #expect(LookCoverPainter.monogram(for: "spring walk") == "S")
        #expect(LookCoverPainter.monogram(for: "  2027 trips") == "2")
        #expect(LookCoverPainter.monogram(for: "🐦") == "✦")
        #expect(LookCoverPainter.monogram(for: "") == "✦")
    }

    @Test func titlesStandOutFromTheirCovers() {
        for theme in NotebookTheme.newCovers {
            // Tide's title is on the sand, not the sky.
            let behind: UInt32 = theme == .tide ? 0xF0E6CF : theme.boardHex
            #expect(ContrastTests.contrast(UIColor(hex: theme.coverInkHex), UIColor(hex: behind)) >= 3, "\(theme.name)")
        }
    }

    /// The page behind the folded cover once pushed the whole screen off its edges.
    @Test func pagePictureNeverChangesTheLayout() {
        let page = Page(title: "Wide")
        page.thumbnailData = UIGraphicsImageRenderer(size: CGSize(width: 400, height: 100)).image { _ in }.pngData()
        let host = UIHostingController(rootView: PageThumbnail(page: page))
        let room = CGSize(width: 300, height: 500)
        #expect(host.sizeThatFits(in: room) == room)
    }
}

@Suite("SVG paths")
struct SVGPathTests {
    @Test func readsAbsoluteAndRelativeLines() {
        #expect(SVGPath.path("M10 20L30 40H50V60").boundingRect == CGRect(x: 10, y: 20, width: 40, height: 40))
        #expect(SVGPath.path("M10 20l20 20h20v20z").boundingRect == CGRect(x: 10, y: 20, width: 40, height: 40))
    }

    @Test func splitsNumbersWithoutSpaces() {
        #expect(SVGPath.path("M10-5L20,5l-.5.5").currentPoint == CGPoint(x: 19.5, y: 5.5))
    }

    @Test func mirrorsSmoothCurves() {
        #expect(SVGPath.path("M0 0q5 -7 10 0t10 0").currentPoint == CGPoint(x: 20, y: 0))
        #expect(SVGPath.path("M0 0q5 -7 10 0t10 0").boundingRect.maxY > 3)
    }

    @Test func stopsAtBadInput() {
        #expect(SVGPath.path("").isEmpty)
        #expect(SVGPath.path("M10").isEmpty)
        #expect(SVGPath.path("M0 0L10 10 A 5 5").currentPoint == CGPoint(x: 10, y: 10))
        #expect(SVGPath.path("M0 0L10 0Z 5 5").currentPoint == .zero)
    }
}
