import SwiftUI
import UIKit

/// How a notebook is made: its cover material, and the desk, pages and tools it opens onto.
/// A notebook's cover decides its look, so there is nothing extra to save.
enum NotebookLook: String, CaseIterable, Identifiable, Sendable {
    case heirloom
    case studio
    case naturalist
    /// The covers from before 1.2. They open like Studio, on the original cream desk.
    case classic

    var id: String { rawValue }

    var name: String {
        switch self {
        case .heirloom: "Heirloom"
        case .studio: "Studio"
        case .naturalist: "Naturalist"
        case .classic: "Classics"
        }
    }

    var subtitle: String {
        switch self {
        case .heirloom: "Cloth and gold, with pens in a wooden tray"
        case .studio: "Bold color and a clear, quiet page"
        case .naturalist: "Painted plates and framed pages"
        case .classic: "The original field notebooks"
        }
    }

    var covers: [NotebookTheme] { NotebookTheme.allCases.filter { $0.look == self } }

    /// Naturalist pages are captioned underneath, like a plate in a book.
    var titlePlacement: TitlePlacement { self == .naturalist ? .below : .above }

    /// Heirloom's tray is full of pens, so undo stays on the corner of the page.
    var floatsUndo: Bool { self == .heirloom }

    // MARK: Colours

    /// A colour with a light and a dark version.
    struct Shade: Sendable {
        let light: UInt32
        let dark: UInt32

        var uiColor: UIColor {
            .dynamic(light: UIColor(hex: light), dark: UIColor(hex: dark))
        }

        var color: Color { Color(uiColor: uiColor) }
    }

    var desk: Shade {
        switch self {
        case .heirloom: Shade(light: 0xD9CCB4, dark: 0x1F1913)
        case .studio: Shade(light: 0xEBE9E4, dark: 0x17171A)
        case .naturalist: Shade(light: 0xE2D3B2, dark: 0x211C14)
        case .classic: Shade(light: 0xEFE9DB, dark: 0x22262D)
        }
    }

    /// The bar with the notebook buttons, and what's drawn on it.
    var bar: Shade {
        switch self {
        case .heirloom: Shade(light: 0x3A2D20, dark: 0x2E2318)
        case .studio, .classic: Shade(light: 0xFFFFFF, dark: 0x2B2B2F)
        case .naturalist: Shade(light: 0xFBF6E9, dark: 0x2F2A1F)
        }
    }

    var barInk: Shade {
        switch self {
        case .heirloom: Shade(light: 0xE9D9B4, dark: 0xE9D9B4)
        case .studio, .classic: Shade(light: 0x1F1F1D, dark: 0xF2F0EA)
        case .naturalist: Shade(light: 0x3A2C1C, dark: 0xEFE3C8)
        }
    }

    /// The bar with the drawing tools.
    var toolBar: Shade {
        switch self {
        case .heirloom, .naturalist: bar
        case .studio, .classic: Shade(light: 0x1F1F1D, dark: 0x3A3A3F)
        }
    }

    var toolInk: Shade {
        switch self {
        case .heirloom, .naturalist: barInk
        case .studio, .classic: Shade(light: 0xFFFFFF, dark: 0xFFFFFF)
        }
    }

    /// Selected buttons on the page and the desk.
    var accent: Shade {
        switch self {
        case .heirloom: Shade(light: 0x5C4321, dark: 0xE0C07A)
        case .studio, .classic: Shade(light: 0x1F1F1D, dark: 0xF2F0EA)
        case .naturalist: Shade(light: 0x6B3527, dark: 0xD9A679)
        }
    }

    var onAccent: Shade {
        switch self {
        case .heirloom: Shade(light: 0xFBF6EA, dark: 0x2A1F12)
        case .studio, .classic: Shade(light: 0xFFFFFF, dark: 0x1F1F1D)
        case .naturalist: Shade(light: 0xFBF6E9, dark: 0x211C14)
        }
    }

    /// A hairline round light bars.
    var barLine: Shade {
        switch self {
        case .naturalist: Shade(light: 0xB9A67F, dark: 0x6B5F45)
        case .heirloom: Shade(light: 0x8B7048, dark: 0x8B7048)
        case .studio, .classic: Shade(light: 0xDEDBD3, dark: 0x3D3D42)
        }
    }
}

/// Where a page's title goes when there's room for it beside the drawing.
enum TitlePlacement: Sendable {
    case above
    case below
}

extension EnvironmentValues {
    @Entry var notebookLook: NotebookLook = .classic
}

extension UIColor {
    /// Made outside any actor: SwiftUI may resolve colours off the main thread.
    nonisolated static func dynamic(light: UIColor, dark: UIColor) -> UIColor {
        UIColor { $0.userInterfaceStyle == .dark ? dark : light }
    }

    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

/// Small material tiles, made once and repeated, so texture costs nothing while drawing.
enum MaterialTexture {
    /// Woven book cloth.
    static let cloth = tile { x, y, random in
        let weave = (x / 2 + y / 2) % 2 == 0 ? 0.16 : -0.10
        return weave + random.range(-0.10, 0.10)
    }

    /// Paper, board and wood grain.
    static let grain = tile { _, _, random in random.range(-0.16, 0.16) }

    /// `shade` returns -1 (black) to 1 (white); 0 is clear.
    private static func tile(_ shade: (Int, Int, inout SeededRandom) -> Double) -> UIImage {
        let side = 128
        var random = SeededRandom(seed: 7)
        var bytes = [UInt8](repeating: 0, count: side * side * 4)
        for y in 0..<side {
            for x in 0..<side {
                let value = shade(x, y, &random)
                let alpha = UInt8(min(abs(value), 1) * 255)
                let level = value > 0 ? alpha : 0
                let index = (y * side + x) * 4
                bytes[index] = level
                bytes[index + 1] = level
                bytes[index + 2] = level
                bytes[index + 3] = alpha
            }
        }
        guard let provider = CGDataProvider(data: Data(bytes) as CFData),
              let image = CGImage(width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: side * 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                                  provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        else { return UIImage() }
        return UIImage(cgImage: image, scale: 2, orientation: .up)
    }
}
