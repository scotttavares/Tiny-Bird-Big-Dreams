import PencilKit
import SwiftData
import SwiftUI
import UIKit

/// Sample notebook for screenshots and first-run previews (`-FGSeedDemo`).
@MainActor
enum DemoContent {
    static func seed(into context: ModelContext, imageStore: ImageStore) {
        let existing = (try? context.fetchCount(FetchDescriptor<Notebook>())) ?? 0
        guard existing == 0 else { return }

        let notebook = Notebook(title: "Spring Walk", createdAt: .now.addingTimeInterval(-86_400 * 3))
        // `-FGDemoCover tide` picks the cover, and with it the look.
        notebook.theme = UserDefaults.standard.string(forKey: "FGDemoCover").flatMap(NotebookTheme.init(rawValue:)) ?? .peaks
        context.insert(notebook)

        let swallow = notebook.addPage(now: .now.addingTimeInterval(-86_400 * 2))
        swallow.title = "Barn swallow"
        swallow.locationName = "Mill Creek Trail"
        swallow.tags = ["bird", "summer"]
        swallow.paperStyle = .dotted
        swallow.drawingData = CanvasStore.encode(swallowSketch())
        if let path = try? imageStore.save(specimenPhoto()) {
            let asset = ReferenceAsset(kind: .library, relativeImagePath: path)
            context.insert(asset)
            swallow.reference = asset
        }
        swallow.thumbnailData = PageRenderer.thumbnailData(drawing: swallowSketch(), paperStyle: .dotted)

        let wren = notebook.addPage(now: .now.addingTimeInterval(-86_400))
        wren.title = "Wren song notes"
        wren.locationName = "Orchard hedge"
        wren.tags = ["bird", "song"]
        wren.paperStyle = .lined
        let notes = ReferenceAsset(kind: .notes, notes: """
        Carolina wren, 7:40 am
        • Loud "teakettle-teakettle" from the hedge
        • Cocked tail, pale eyebrow stripe
        • Answered by a second bird to the east
        """)
        context.insert(notes)
        wren.reference = notes
        wren.drawingData = CanvasStore.encode(birdSketch())
        wren.thumbnailData = PageRenderer.thumbnailData(drawing: birdSketch(), paperStyle: .lined)

        let blank = notebook.addPage(now: .now)
        blank.title = "Grid study"
        blank.paperStyle = .grid
        blank.tags = ["practice"]

        // Open on the illustrated swallow page: bootstrap reopens the most recently edited page.
        swallow.updatedAt = .now.addingTimeInterval(1)
        notebook.updatedAt = .now.addingTimeInterval(1)

        // A few more for the shelf.
        let shelf: [(String, NotebookTheme)] = [
            ("Harbor", .tide), ("Meadow", .butterfly), ("Night Sky", .compass), ("Desert Trip", .sundown), ("Woodland", .toadstool),
        ]
        for (index, entry) in shelf.enumerated() {
            let date = Date.now.addingTimeInterval(-86_400 * Double(index + 4))
            let other = Notebook(title: entry.0, createdAt: date)
            other.theme = entry.1
            context.insert(other)
            other.addPage(now: date)
            other.updatedAt = date
        }

        try? context.save()
    }

    // MARK: Generated content

    private static func stroke(_ points: [CGPoint], color: UIColor, width: CGFloat, ink: PKInkingTool.InkType = .pen) -> PKStroke {
        let strokePoints = points.enumerated().map { index, point in
            PKStrokePoint(
                location: point,
                timeOffset: TimeInterval(index) * 0.01,
                size: CGSize(width: width, height: width),
                opacity: 1,
                force: 1,
                azimuth: 0,
                altitude: .pi / 2
            )
        }
        let path = PKStrokePath(controlPoints: strokePoints, creationDate: .now)
        return PKStroke(ink: PKInk(ink, color: color), path: path)
    }

    /// The swallow from the covers, drawn as a hatched pen study.
    static func swallowSketch() -> PKDrawing {
        let blue = UIColor(hex: 0x2B4A6F), rust = UIColor(hex: 0x9A4426), dark = UIColor(hex: 0x23262B)
        let toPage = CGAffineTransform(translationX: 50, y: 210).scaledBy(x: 7, y: 7)
        let outline = SVGPath.path(CoverArtwork.swallow).applying(toPage)
        var strokes: [PKStroke] = []

        // Hatching, clipped to the bird: rust at the throat, close blue lines over the wings.
        func hatch(slope: CGFloat, spacing: CGFloat, color: (CGPoint) -> UIColor?) {
            for offset in stride(from: CGFloat(-900), to: 1_900, by: spacing) {
                var run: [CGPoint] = []
                var runColor: UIColor?
                func finish() {
                    if run.count > 2, let runColor { strokes.append(stroke(run, color: runColor, width: 2.2)) }
                    run = []
                }
                for x in stride(from: CGFloat(40), through: 760, by: 6) {
                    let point = CGPoint(x: x, y: offset + slope * x)
                    let next = outline.contains(point) ? color(point) : nil
                    if next != runColor { finish(); runColor = next }
                    if next != nil { run.append(point) }
                }
                finish()
            }
        }
        func isThroat(_ point: CGPoint) -> Bool { point.x > 520 && point.y > 455 && point.y < 545 }
        hatch(slope: 0.8, spacing: 13) { isThroat($0) ? rust : blue }
        hatch(slope: -0.5, spacing: 17) { !isThroat($0) && $0.y < 520 ? blue : nil }

        for text in [CoverArtwork.swallow, CoverArtwork.swallowThroat, CoverArtwork.swallowFeathers] {
            for line in polylines(SVGPath.path(text).applying(toPage)) { strokes.append(stroke(line, color: dark, width: 4)) }
        }
        let eye = CGPoint(x: 77, y: 34.5).applying(toPage)
        strokes.append(stroke([eye, CGPoint(x: eye.x + 2, y: eye.y + 1), CGPoint(x: eye.x + 1, y: eye.y + 2)], color: .black, width: 12))
        return PKDrawing(strokes: strokes)
    }

    /// The lines of a path as closely spaced points.
    private static func polylines(_ path: Path) -> [[CGPoint]] {
        var lines: [[CGPoint]] = []
        func add(_ point: CGPoint) {
            guard var line = lines.popLast(), let last = line.last else { return }
            let steps = max(Int(hypot(point.x - last.x, point.y - last.y) / 8), 1)
            for step in 1...steps {
                let t = CGFloat(step) / CGFloat(steps)
                line.append(CGPoint(x: last.x + (point.x - last.x) * t, y: last.y + (point.y - last.y) * t))
            }
            lines.append(line)
        }
        Path(path.cgPath.flattened(threshold: 0.5)).forEach { element in
            switch element {
            case .move(let to): lines.append([to])
            case .line(let to), .quadCurve(let to, _), .curve(let to, _, _): add(to)
            case .closeSubpath: if let first = lines.last?.first { add(first) }
            }
        }
        return lines.filter { $0.count > 1 }
    }

    static func birdSketch() -> PKDrawing {
        let ink = InkSwatch.palette[0].uiColor
        let rust = InkSwatch.palette[3].uiColor
        var strokes: [PKStroke] = []
        // Body.
        strokes.append(stroke(stride(from: CGFloat(0), through: 2 * .pi, by: 0.08).map { a in
            CGPoint(x: 400 + 190 * cos(a), y: 560 + 120 * sin(a))
        }, color: ink, width: 4, ink: .pencil))
        // Head.
        strokes.append(stroke(stride(from: CGFloat(0), through: 2 * .pi, by: 0.1).map { a in
            CGPoint(x: 590 + 75 * cos(a), y: 430 + 70 * sin(a))
        }, color: ink, width: 4, ink: .pencil))
        // Beak.
        strokes.append(stroke([CGPoint(x: 660, y: 420), CGPoint(x: 730, y: 432), CGPoint(x: 662, y: 446)], color: ink, width: 3))
        // Cocked tail.
        strokes.append(stroke([CGPoint(x: 230, y: 540), CGPoint(x: 150, y: 380), CGPoint(x: 190, y: 360), CGPoint(x: 260, y: 510)], color: rust, width: 4))
        // Eye stripe.
        strokes.append(stroke(stride(from: CGFloat(0), through: 1.0, by: 0.1).map { t in
            CGPoint(x: 545 + 90 * t, y: 405 - 12 * sin(t * .pi))
        }, color: rust, width: 3))
        return PKDrawing(strokes: strokes)
    }

    /// A procedural "photo" so screenshots have a reference image without bundled assets.
    static func specimenPhoto() -> UIImage {
        let size = CGSize(width: 900, height: 1200)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            let cg = context.cgContext
            let sky = [UIColor(hex: 0x7FA6B8).cgColor, UIColor(hex: 0xE9D9B0).cgColor, UIColor(hex: 0xF0B987).cgColor] as CFArray
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: sky, locations: [0, 0.6, 1]) {
                cg.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: 820), options: .drawsAfterEndLocation)
            }
            cg.setFillColor(UIColor(hex: 0xFFF3D0).cgColor)
            cg.fillEllipse(in: CGRect(x: 600, y: 520, width: 120, height: 120))
            // Hills, paler the further away they are.
            for (index, hex) in [UInt32(0x9DB0A8), 0x77938A, 0x55756B, 0x3A5A4B, 0x24402F].enumerated() {
                let base = 700 + CGFloat(index) * 95, height = 70 - CGFloat(index) * 8
                cg.move(to: CGPoint(x: 0, y: size.height))
                for x in stride(from: CGFloat(0), through: size.width, by: 10) {
                    let phase = CGFloat(index) * 1.9
                    cg.addLine(to: CGPoint(x: x, y: base - height * sin(x / 210 + phase) - height * 0.4 * sin(x / 83 + phase * 2)))
                }
                cg.addLine(to: CGPoint(x: size.width, y: size.height))
                cg.closePath()
                cg.setFillColor(UIColor(hex: hex).cgColor)
                cg.fillPath()
            }
            let swallow = SVGPath.path(CoverArtwork.swallow)
            cg.setFillColor(UIColor(hex: 0x22303D).cgColor)
            for (x, y, scale) in [(CGFloat(220), CGFloat(180), CGFloat(3.6)), (620, 330, 1.3), (130, 520, 0.9)] {
                cg.addPath(swallow.applying(CGAffineTransform(translationX: x, y: y).scaledBy(x: scale, y: scale)).cgPath)
                cg.fillPath()
            }
        }
    }
}
