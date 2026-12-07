import SwiftUI

extension Color {
    /// "#38bdf8" or "#fff".
    init(hex: String, alpha: Double = 1) {
        let (r, g, b) = rgb(hex)
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }
}

func rgb(_ hex: String) -> (Double, Double, Double) {
    var h = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
    if h.count == 3 { h = h.map { "\($0)\($0)" }.joined() }
    let n = UInt32(h, radix: 16) ?? 0xffffff
    return (Double((n >> 16) & 255) / 255, Double((n >> 8) & 255) / 255, Double(n & 255) / 255)
}

/// Blend a hex color toward white (to: 1) or black (to: 0).
func tint(_ hex: String, to: Double, _ k: Double, alpha: Double = 1) -> Color {
    let (r, g, b) = rgb(hex)
    return Color(.sRGB, red: r + (to - r) * k, green: g + (to - g) * k, blue: b + (to - b) * k, opacity: alpha)
}

func rounded(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font { .system(size: size, weight: weight, design: .rounded) }

extension CGPoint {
    init(_ x: Double, _ y: Double) { self.init(x: x, y: y) }
}

func circle(_ x: Double, _ y: Double, _ r: Double) -> Path {
    Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
}

func ellipse(_ x: Double, _ y: Double, _ rx: Double, _ ry: Double) -> Path {
    Path(ellipseIn: CGRect(x: x - rx, y: y - ry, width: rx * 2, height: ry * 2))
}

/// An arc drawn the way the eye expects on screen: angles grow clockwise from three o'clock.
func arc(_ x: Double, _ y: Double, _ r: Double, _ a0: Double, _ a1: Double) -> Path {
    Path { p in p.addArc(center: CGPoint(x, y), radius: r, startAngle: .radians(a0), endAngle: .radians(a1), clockwise: false) }
}

func line(_ points: [(Double, Double)], closed: Bool = false) -> Path {
    Path { p in
        for (i, pt) in points.enumerated() {
            if i == 0 { p.move(to: CGPoint(pt.0, pt.1)) } else { p.addLine(to: CGPoint(pt.0, pt.1)) }
        }
        if closed { p.closeSubpath() }
    }
}

/// A repeatable pseudo-random number in 0..<1 for scenery, so it does not flicker from frame to frame.
func sr(_ i: Double) -> Double {
    let v = sin(i * 127.1 + 311.7) * 43758.5453
    return v - floor(v)
}

/// A color from 0–255 channels, as the web game writes them.
func rgba(_ r: Double, _ g: Double, _ b: Double, _ a: Double = 1) -> Color {
    Color(.sRGB, red: r / 255, green: g / 255, blue: b / 255, opacity: a)
}

func box(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> Path { Path(CGRect(x: x, y: y, width: w, height: h)) }

/// A remainder that is never negative.
func wrap(_ v: Double, _ m: Double) -> Double { let r = v.truncatingRemainder(dividingBy: m); return r < 0 ? r + m : r }
