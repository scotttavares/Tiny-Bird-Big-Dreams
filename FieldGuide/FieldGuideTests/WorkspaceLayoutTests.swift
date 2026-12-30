import CoreGraphics
import Testing
@testable import FieldGuide

@Suite("WorkspaceLayout")
struct WorkspaceLayoutTests {
    private let size = CGSize(width: 1000, height: 820)

    @Test func bookKeepsEverythingOffTheHinge() {
        let inputs = PostureInputs(activeDivision: CGRect(x: 494, y: 0, width: 12, height: 820), containerSize: size)
        let hinge = PostureMapper.hingeRect(for: .book, inputs: inputs)
        let frames = WorkspaceLayout.frames(posture: .book, size: size, hinge: hinge, headerHeight: 52, toolHeight: 60)

        #expect(frames.header.maxX <= hinge.minX)
        #expect(frames.reference.maxX <= hinge.minX)
        #expect(frames.canvas.minX >= hinge.maxX)
        #expect(frames.tools.minX >= hinge.maxX)
        #expect(frames.canvas.maxY <= frames.tools.minY)
        #expect(frames.tools.maxY <= size.height)
        #expect(frames.showsReference && frames.showsGutter)
    }

    @Test func laptopPutsReferenceAboveAndCanvasBelow() {
        let inputs = PostureInputs(activeDivision: CGRect(x: 0, y: 404, width: 1000, height: 12), containerSize: size)
        let hinge = PostureMapper.hingeRect(for: .laptop, inputs: inputs)
        let frames = WorkspaceLayout.frames(posture: .laptop, size: size, hinge: hinge, headerHeight: 52, toolHeight: 60)

        #expect(frames.reference.maxY <= hinge.minY)
        #expect(frames.header.maxY <= hinge.minY)
        #expect(frames.canvas.minY >= hinge.maxY)
        #expect(frames.tools.minY >= frames.canvas.maxY)
        #expect(frames.tools.maxY <= size.height)
    }

    @Test func closedIsSinglePageWithTools() {
        let phone = CGSize(width: 390, height: 780)
        let frames = WorkspaceLayout.frames(posture: .closed, size: phone, hinge: .null, headerHeight: 52, toolHeight: 60)
        #expect(!frames.showsReference)
        #expect(frames.showsTools)
        #expect(frames.canvas.width > phone.width * 0.9)
        #expect(frames.canvas.minY >= frames.header.maxY)
        #expect(frames.canvas.maxY <= frames.tools.minY)
    }

    @Test func tentHidesToolsAndEnlargesCanvas() {
        let frames = WorkspaceLayout.frames(posture: .tent, size: size, hinge: .null, headerHeight: 52, toolHeight: 60)
        #expect(!frames.showsTools)
        #expect(frames.tools.minY >= size.height)
        #expect(frames.canvas.height > size.height * 0.8)
    }

    @Test(arguments: Posture.allCases)
    func framesAreNeverNegative(posture: Posture) {
        let tiny = CGSize(width: 40, height: 40)
        let frames = WorkspaceLayout.frames(posture: posture, size: tiny, hinge: CGRect(x: 20, y: 0, width: 24, height: 40),
                                            headerHeight: 52, toolHeight: 60)
        for rect in [frames.header, frames.reference, frames.canvas, frames.tools] {
            #expect(rect.width >= 0)
            #expect(rect.height >= 0)
        }
    }

    @Test(arguments: [TitlePlacement.above, .below], [CGSize(width: 1000, height: 820), CGSize(width: 1366, height: 1024), CGSize(width: 820, height: 1180), CGSize(width: 700, height: 360)])
    func openBookPlacesTitleAndPages(placement: TitlePlacement, size: CGSize) {
        let hinge = CGRect(x: size.width / 2 - 12, y: 0, width: 24, height: size.height)
        let frames = WorkspaceLayout.frames(posture: .book, size: size, hinge: hinge, headerHeight: 52, toolHeight: 60, title: placement, titleHeight: 54)
        #expect(frames.leftSheet.maxX <= hinge.minX)
        #expect(frames.page.minX >= hinge.maxX)
        #expect(frames.leftSheet.minX >= 0 && frames.page.maxX <= size.width)
        #expect(frames.page.maxY <= frames.tools.minY && frames.leftSheet.maxY <= frames.header.minY)
        #expect(frames.leftSheet.contains(frames.reference))
        #expect(frames.canvas.minY >= 0 && frames.canvas.maxY <= frames.page.maxY + 0.01)
        guard frames.showsTitle else { return }
        #expect(!frames.title.intersects(frames.reference) && !frames.title.intersects(frames.canvas))
        #expect(!frames.title.intersects(hinge))
    }

    @Test(arguments: [TitlePlacement.above, .below], [CGSize(width: 390, height: 780), CGSize(width: 440, height: 560), CGSize(width: 780, height: 390)])
    func closedTitleOnlyUsesSpareRoom(placement: TitlePlacement, size: CGSize) {
        func frames(titleHeight: CGFloat) -> WorkspaceFrames {
            WorkspaceLayout.frames(posture: .closed, size: size, hinge: .null, headerHeight: 52, toolHeight: 60, title: placement, titleHeight: titleHeight)
        }
        let titled = frames(titleHeight: 54)
        // The drawing is as big as it would be without a title.
        let drawing = WorkspaceLayout.pageRect(in: titled.canvas), untitled = WorkspaceLayout.pageRect(in: frames(titleHeight: 0).canvas)
        #expect(abs(drawing.width - untitled.width) < 0.01)
        #expect(titled.page.minY >= titled.header.maxY && titled.page.maxY <= titled.tools.minY)
        guard titled.showsTitle else { return }
        #expect(!titled.title.insetBy(dx: 0, dy: 0.01).intersects(titled.canvas))
    }
}
