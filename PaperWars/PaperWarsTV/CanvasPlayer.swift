import CoreGraphics
import CoreText
import Foundation

/// One frame as the game's script recorded it. The format is described in paper-war/tv/recorder.js.
struct RecordedFrame: Sendable {
    let commands: [Double]
    let strings: [String]
}

enum CanvasError: Error, Equatable {
    case unknownCode(Int)
    case cutShort
    case badString(Int)
    case badColour(String)
}

/// Draws a recorded frame with Core Graphics, following the web canvas's rules.
struct CanvasPlayer {
    private let colours = ColourCache()

    static func makeContext(width: Int, height: Int) -> CGContext? {
        CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    }

    static func measure(_ text: String, font: String) -> Double { Lettering.shared.line(text, font: font).width }

    func draw(_ frame: RecordedFrame, in context: CGContext) throws {
        context.saveGState()
        var pen = Pen(context: context, colours: colours, strings: frame.strings)
        defer { pen.finish(); context.restoreGState() }
        // A canvas counts y downwards.
        context.translateBy(x: 0, y: CGFloat(context.height))
        context.scaleBy(x: 1, y: -1)
        pen.start()
        try frame.commands.withUnsafeBufferPointer { try pen.play($0) }
    }
}

private final class ColourCache {
    private var known: [String: CGColor] = [:]
    private let space = CGColorSpace(name: CGColorSpace.sRGB)!

    func colour(_ text: String) throws -> CGColor {
        if let colour = known[text] { return colour }
        guard let parts = Self.parse(text), let colour = CGColor(colorSpace: space, components: parts) else { throw CanvasError.badColour(text) }
        known[text] = colour
        return colour
    }

    /// #rgb, #rrggbb, #rrggbbaa, rgb() and rgba(): everything the game uses.
    private static func parse(_ text: String) -> [CGFloat]? {
        if text.hasPrefix("#") {
            var digits = String(text.dropFirst())
            if digits.count == 3 { digits = digits.map { "\($0)\($0)" }.joined() }
            if digits.count == 6 { digits += "ff" }
            guard digits.count == 8, let value = UInt32(digits, radix: 16) else { return nil }
            return [24, 16, 8, 0].map { CGFloat((value >> $0) & 255) / 255 }
        }
        guard text.hasPrefix("rgb"), let open = text.firstIndex(of: "("), text.hasSuffix(")") else { return nil }
        let values = text[text.index(after: open)...].dropLast().split(separator: ",").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
        guard values.count == 3 || values.count == 4 else { return nil }
        return values.prefix(3).map { CGFloat(min(255, max(0, $0)) / 255) } + [CGFloat(values.count == 4 ? min(1, max(0, values[3])) : 1)]
    }
}

/// Fonts and laid-out lines, kept because a battle writes the same few words every frame.
/// Used by the drawing and by the script's measureText, hence the lock.
private final class Lettering: @unchecked Sendable {
    static let shared = Lettering()
    struct Line { let line: CTLine; let width: Double }
    private struct Key: Hashable { let text: String; let font: String }
    private let lock = NSLock()
    private var fonts: [String: CTFont] = [:]
    private var lines: [Key: Line] = [:]
    private let files: [String: CTFontDescriptor]

    private init() {
        var found: [String: CTFontDescriptor] = [:]
        for (family, file) in [("Caveat", "Caveat-Bold"), ("Patrick Hand", "PatrickHand-Regular")] {
            guard let url = Bundle.main.url(forResource: file, withExtension: "ttf"),
                  let list = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor], let first = list.first else { continue }
            found[family] = first
        }
        files = found
    }

    func line(_ text: String, font: String) -> Line {
        lock.lock()
        defer { lock.unlock() }
        let key = Key(text: text, font: font)
        if let line = lines[key] { return line }
        // Core Text finds letters the font doesn't have in the system's fonts by itself.
        let attributes = [kCTFontAttributeName: self.font(font), kCTForegroundColorFromContextAttributeName: kCFBooleanTrue!] as [CFString: Any]
        let line = CTLineCreateWithAttributedString(CFAttributedStringCreate(nil, text as CFString, attributes as CFDictionary)!)
        let made = Line(line: line, width: CTLineGetTypographicBounds(line, nil, nil, nil))
        if lines.count > 1000 { lines.removeAll() }
        lines[key] = made
        return made
    }

    /// `[700 ]<size>px "<name>"`
    private func font(_ text: String) -> CTFont {
        if let font = fonts[text] { return font }
        let words = text.split(separator: " ")
        let size = words.first { $0.hasSuffix("px") }.flatMap { Double($0.dropLast(2)) } ?? 10
        let name = text.split(separator: "\"").dropFirst().first.map(String.init) ?? ""
        let font: CTFont
        if let file = files[name] {
            font = CTFontCreateWithFontDescriptor(file, size, nil)
        } else {
            font = CTFontCreateUIFontForLanguage(.system, size, nil) ?? CTFontCreateWithName("Helvetica" as CFString, size, nil)
        }
        fonts[text] = font
        return font
    }
}

private struct Pen {
    let context: CGContext
    let colours: ColourCache
    let strings: [String]

    /// What the script can change that a Core Graphics state doesn't hold for us.
    private struct State {
        var transform = CGAffineTransform.identity // from the script's units to the page's
        var fill: CGColor
        var stroke: CGColor
        var font = "10px sans-serif"
        var align = "start"
    }
    private var state: State
    private var stack: [State] = []
    private var path = CGMutablePath()
    private var pathTransform = CGAffineTransform.identity // the one `path` is written in

    init(context: CGContext, colours: ColourCache, strings: [String]) {
        self.context = context
        self.colours = colours
        self.strings = strings
        let black = CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1)
        state = State(fill: black, stroke: black)
    }

    /// A new canvas's settings.
    func start() {
        context.setFillColor(state.fill)
        context.setStrokeColor(state.stroke)
        context.setLineWidth(1)
        context.setLineCap(.butt)
        context.setLineJoin(.miter)
        context.setMiterLimit(10)
        context.setAlpha(1)
        context.setLineDash(phase: 0, lengths: [])
    }

    /// Undoes any save the frame left open.
    func finish() { for _ in stack { context.restoreGState() } }

    private static let argumentCounts = [0, 0, 0, 0, 0, 2, 2, 6, 8, 4, 6, 4, 5, 0, 0, 0, 4, 4, 4, 3, 2, 1, 2, 6, 0, 1, 1, 1, 1, 1, 1, 1, 1]

    mutating func play(_ all: UnsafeBufferPointer<Double>) throws {
        var at = 0
        while at < all.count {
            guard let code = Int(exactly: all[at]) else { throw CanvasError.cutShort }
            guard Self.argumentCounts.indices.contains(code), code > 0 else { throw CanvasError.unknownCode(code) }
            at += 1
            var count = Self.argumentCounts[code]
            if code == 24 { // setLineDash carries its own length
                guard at < all.count, let listed = Int(exactly: all[at]), listed >= 0 else { throw CanvasError.cutShort }
                count = listed
                at += 1
            }
            guard count <= all.count - at else { throw CanvasError.cutShort }
            try run(code, UnsafeBufferPointer(rebasing: all[at..<(at + count)]))
            at += count
        }
    }

    private func string(_ value: Double) throws -> String {
        guard let index = Int(exactly: value), strings.indices.contains(index) else { throw CanvasError.badString(Int(exactly: value) ?? -1) }
        return strings[index]
    }

    // swiftlint:disable:next cyclomatic_complexity
    private mutating func run(_ code: Int, _ a: UnsafeBufferPointer<Double>) throws {
        switch code {
        case 1:
            stack.append(state)
            context.saveGState()
        case 2:
            if let last = stack.popLast() { state = last; context.restoreGState() }
        case 3:
            path = CGMutablePath()
            pathTransform = state.transform
        case 4: if !path.isEmpty { path.closeSubpath() }
        case 5: keepPathInPlace(); path.move(to: CGPoint(x: a[0], y: a[1]))
        case 6: line(to: CGPoint(x: a[0], y: a[1]))
        case 7: arc(CGAffineTransform(translationX: a[0], y: a[1]).scaledBy(x: a[2], y: a[2]), a[3], a[4], a[5] != 0)
        case 8: arc(CGAffineTransform(translationX: a[0], y: a[1]).rotated(by: a[4]).scaledBy(x: a[2], y: a[3]), a[5], a[6], a[7] != 0)
        case 9:
            begin(at: CGPoint(x: a[0], y: a[1]))
            path.addQuadCurve(to: CGPoint(x: a[2], y: a[3]), control: CGPoint(x: a[0], y: a[1]))
        case 10:
            begin(at: CGPoint(x: a[0], y: a[1]))
            path.addCurve(to: CGPoint(x: a[4], y: a[5]), control1: CGPoint(x: a[0], y: a[1]), control2: CGPoint(x: a[2], y: a[3]))
        case 11: keepPathInPlace(); path.addRect(rect(a))
        case 12:
            keepPathInPlace()
            let r = max(0, min(a[4], min(abs(a[2]), abs(a[3])) / 2))
            path.addRoundedRect(in: rect(a), cornerWidth: r, cornerHeight: r)
        case 13: keepPathInPlace(); context.addPath(path); context.fillPath()
        case 14: keepPathInPlace(); context.addPath(path); context.strokePath()
        case 15: keepPathInPlace(); context.addPath(path); context.clip()
        case 16: context.fill([rect(a)])
        case 17: context.stroke(rect(a))
        case 18: context.clear(rect(a))
        case 19: write(try string(a[0]), x: a[1], y: a[2])
        case 20: move(CGAffineTransform(translationX: a[0], y: a[1]))
        case 21: move(CGAffineTransform(rotationAngle: a[0]))
        case 22: move(CGAffineTransform(scaleX: a[0], y: a[1]))
        case 23:
            let new = CGAffineTransform(a: a[0], b: a[1], c: a[2], d: a[3], tx: a[4], ty: a[5])
            context.concatenate(new.concatenating(state.transform.inverted()))
            state.transform = new
        case 24: if a.allSatisfy({ $0 >= 0 }) { context.setLineDash(phase: 0, lengths: a.map { CGFloat($0) }) }
        case 25: state.fill = try colours.colour(string(a[0])); context.setFillColor(state.fill)
        case 26: state.stroke = try colours.colour(string(a[0])); context.setStrokeColor(state.stroke)
        case 27: context.setLineWidth(a[0])
        case 28:
            switch try string(a[0]) { case "round": context.setLineCap(.round); case "square": context.setLineCap(.square); default: context.setLineCap(.butt) }
        case 29:
            switch try string(a[0]) { case "round": context.setLineJoin(.round); case "bevel": context.setLineJoin(.bevel); default: context.setLineJoin(.miter) }
        case 30: context.setAlpha(a[0])
        case 31: state.font = try string(a[0])
        case 32: state.align = try string(a[0])
        default: throw CanvasError.unknownCode(code)
        }
    }

    private func rect(_ a: UnsafeBufferPointer<Double>) -> CGRect { CGRect(x: a[0], y: a[1], width: a[2], height: a[3]) }

    private mutating func move(_ change: CGAffineTransform) {
        state.transform = change.concatenating(state.transform)
        context.concatenate(change)
    }

    /// A canvas path stays where it was made even if the page is moved before it is drawn, so rewrite it in today's units.
    private mutating func keepPathInPlace() {
        guard pathTransform != state.transform else { return }
        if !path.isEmpty {
            var change = pathTransform.concatenating(state.transform.inverted())
            path = path.mutableCopy(using: &change) ?? CGMutablePath()
        }
        pathTransform = state.transform
    }

    /// The first point of a line or curve starts the path if nothing has yet.
    private mutating func begin(at point: CGPoint) {
        keepPathInPlace()
        if path.isEmpty { path.move(to: point) }
    }

    private mutating func line(to point: CGPoint) {
        keepPathInPlace()
        if path.isEmpty { path.move(to: point) } else { path.addLine(to: point) }
    }

    /// A unit circle's arc, placed by `place`. Going round once or more is a whole circle, as on a canvas.
    private mutating func arc(_ place: CGAffineTransform, _ from: Double, _ to: Double, _ backwards: Bool) {
        keepPathInPlace()
        let turn = 2 * Double.pi, wanted = backwards ? from - to : to - from
        var sweep = wanted >= turn ? turn : wanted.truncatingRemainder(dividingBy: turn)
        if sweep < 0 { sweep += turn }
        path.addRelativeArc(center: .zero, radius: 1, startAngle: from, delta: backwards ? -sweep : sweep, transform: place)
    }

    private func write(_ text: String, x: Double, y: Double) {
        let line = Lettering.shared.line(text, font: state.font)
        let shift = switch state.align { case "center": line.width / 2; case "right", "end": line.width; default: 0.0 }
        // The page is upside down for Core Text, so its letters are turned back over.
        context.textMatrix = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: x - shift, ty: y)
        CTLineDraw(line.line, context)
    }
}
