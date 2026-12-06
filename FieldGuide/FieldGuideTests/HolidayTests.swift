import CoreGraphics
import Foundation
import Testing
import UIKit
@testable import FieldGuide

@MainActor
struct HolidayTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    private func date(_ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: 12))!
    }

    @Test func thereIsAPromptForEveryDayOfDecember() {
        #expect(Holiday.prompts.count == 31)
        #expect(Set(Holiday.prompts).count == 31)
        #expect(Holiday.prompt(on: date(12, 1), calendar: calendar) == Holiday.prompts[0])
        #expect(Holiday.prompt(on: date(12, 31), calendar: calendar) == Holiday.prompts[30])
        #expect(Holiday.prompt(on: date(12, 21), calendar: calendar)?.contains("longest night") == true)
    }

    @Test func promptsOnlyShowInDecember() {
        #expect(Holiday.prompt(on: date(11, 30), calendar: calendar) == nil)
        #expect(Holiday.prompt(on: date(1, 1), calendar: calendar) == nil)
    }

    @Test func theSeasonRunsFromMidNovemberToTwelfthNight() {
        #expect(!Holiday.isSeason(date(11, 14), calendar: calendar))
        #expect(Holiday.isSeason(date(11, 15), calendar: calendar))
        #expect(Holiday.isSeason(date(12, 25), calendar: calendar))
        #expect(Holiday.isSeason(date(1, 6), calendar: calendar))
        #expect(!Holiday.isSeason(date(1, 7), calendar: calendar))
        #expect(!Holiday.isSeason(date(7, 4), calendar: calendar))
    }

    @Test func cardsOnlyStartWithAGreetingInTheSeason() {
        #expect(!Holiday.cardMessage(on: date(12, 10), calendar: calendar).isEmpty)
        #expect(Holiday.cardMessage(on: date(6, 10), calendar: calendar).isEmpty)
    }

    @Test func holidayStickersAndTapesDraw() {
        for emoji in Holiday.stickers {
            #expect(PageItemArt.image(for: .sticker(emoji)) != nil)
        }
        for index in PageItemArt.holidayTapes {
            #expect(PageItemArt.tapes.indices.contains(index))
            #expect(PageItemArt.image(for: .tape(index)) != nil)
        }
    }

    @Test func theFirstSixTapesKeepTheirPlaces() {
        // Pages store tape by index, so the 1.0 tapes must never move.
        #expect(PageItemArt.tapes.prefix(6).map(\.name) == ["Kraft", "Sage", "Rose", "Sky", "Mustard", "Ink"])
    }

    @Test func cardPDFIsAFrontAndABackAtFiveBySeven() throws {
        let page = ExportPage(title: "Pine", fieldDate: .now, locationName: "", tags: [],
                              drawing: DrawingPersistenceTests.sampleDrawing(), paperStyle: .blank)
        let data = ExportService.cardPDF(page, message: "Happy holidays", signature: "Sam")
        let provider = try #require(CGDataProvider(data: data as CFData))
        let document = try #require(CGPDFDocument(provider))
        #expect(document.numberOfPages == 2)
        let box = try #require(document.page(at: 1)?.getBoxRect(.mediaBox))
        #expect(box.size == CGSize(width: 360, height: 504))
    }

    @Test func cardPictureShowsBothSides() throws {
        let page = ExportPage(title: "Pine", fieldDate: .now, locationName: "", tags: [],
                              drawing: DrawingPersistenceTests.sampleDrawing(), paperStyle: .blank)
        let data = ExportService.cardPNG(page, message: "", signature: "", scale: 1)
        let image = try #require(UIImage(data: data))
        #expect(image.size.width * image.scale == ExportService.cardSpreadSize.width)
        #expect(image.size.height * image.scale == ExportService.cardSpreadSize.height)
    }
}
