import CoreGraphics
import Foundation
import SwiftUI

/// Reads the path syntax SVG drawings use (M L H V C Q T Z, absolute and relative), so cover art
/// can be kept as compact outlines. Reading stops at anything it doesn't know.
enum SVGPath {
    static func path(_ text: String) -> Path {
        var path = Path()
        var reader = Reader(text)
        var command: Character = "M"
        var current = CGPoint.zero, start = CGPoint.zero, control: CGPoint?

        while !reader.isAtEnd {
            if let next = reader.command() { command = next }
            let relative = command.isLowercase
            let origin = relative ? current : .zero
            func point() -> CGPoint? {
                guard let x = reader.number(), let y = reader.number() else { return nil }
                return CGPoint(x: origin.x + x, y: origin.y + y)
            }
            var nextControl: CGPoint?
            switch command.uppercased() {
            case "M":
                guard let to = point() else { return path }
                path.move(to: to)
                current = to
                start = to
                command = relative ? "l" : "L"
            case "L":
                guard let to = point() else { return path }
                path.addLine(to: to)
                current = to
            case "H":
                guard let x = reader.number() else { return path }
                current.x = origin.x + x
                path.addLine(to: current)
            case "V":
                guard let y = reader.number() else { return path }
                current.y = origin.y + y
                path.addLine(to: current)
            case "C":
                guard let a = point(), let b = point(), let to = point() else { return path }
                path.addCurve(to: to, control1: a, control2: b)
                current = to
            case "Q":
                guard let a = point(), let to = point() else { return path }
                path.addQuadCurve(to: to, control: a)
                current = to
                nextControl = a
            case "T":
                guard let to = point() else { return path }
                let a = control.map { CGPoint(x: 2 * current.x - $0.x, y: 2 * current.y - $0.y) } ?? current
                path.addQuadCurve(to: to, control: a)
                current = to
                nextControl = a
            case "Z":
                path.closeSubpath()
                current = start
                // Only another command can follow.
                guard reader.isAtCommand || reader.isAtEnd else { return path }
            default:
                return path
            }
            control = nextControl
        }
        return path
    }

    private struct Reader {
        private let characters: [Character]
        private var index = 0

        init(_ text: String) {
            characters = Array(text)
            skipSeparators()
        }

        var isAtEnd: Bool { index >= characters.count }
        var isAtCommand: Bool { !isAtEnd && characters[index].isLetter }

        mutating func command() -> Character? {
            guard isAtCommand else { return nil }
            defer { index += 1; skipSeparators() }
            return characters[index]
        }

        mutating func number() -> CGFloat? {
            var text = ""
            var hasPoint = false
            while !isAtEnd {
                let character = characters[index]
                if character == "-" {
                    guard text.isEmpty else { break }
                } else if character == "." {
                    guard !hasPoint else { break }
                    hasPoint = true
                } else if !character.isNumber {
                    break
                }
                text.append(character)
                index += 1
            }
            skipSeparators()
            return Double(text).map { CGFloat($0) }
        }

        private mutating func skipSeparators() {
            while !isAtEnd, characters[index].isWhitespace || characters[index] == "," { index += 1 }
        }
    }
}
