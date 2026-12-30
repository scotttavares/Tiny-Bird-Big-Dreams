import SwiftUI

/// A notebook's cover design. Each is modelled on a real field notebook: the board colour,
/// the ink printed on it, and the type style of the title.
enum NotebookTheme: String, CaseIterable, Identifiable, Sendable {
    case journal
    case pines
    case kraft
    case olive
    case weather
    case supply
    case trail
    // 1.2. The raw values are saved in notebooks and synced: add new covers at the end, never rename.
    case peaks
    case compass
    case swallow
    case monogram
    case tide
    case sundown
    case openRoad
    case blocks
    case butterfly
    case toadstool
    case trout
    case fern

    var look: NotebookLook {
        switch self {
        case .journal, .pines, .kraft, .olive, .weather, .supply, .trail: .classic
        case .peaks, .compass, .swallow, .monogram: .heirloom
        case .tide, .sundown, .openRoad, .blocks: .studio
        case .butterfly, .toadstool, .trout, .fern: .naturalist
        }
    }

    var id: String { rawValue }

    var name: String {
        switch self {
        case .journal: "Field Journal"
        case .pines: "Wild Pines"
        case .kraft: "Kraft Memo"
        case .olive: "Olive Drab"
        case .weather: "All Weather"
        case .supply: "Supply Co."
        case .trail: "Trailhead"
        case .peaks: "Peaks"
        case .compass: "Compass"
        case .swallow: "Swallow"
        case .monogram: "Monogram"
        case .tide: "Tide"
        case .sundown: "Sundown"
        case .openRoad: "Open Road"
        case .blocks: "Blocks"
        case .butterfly: "Butterfly"
        case .toadstool: "Toadstool"
        case .trout: "Trout"
        case .fern: "Fern"
        }
    }

    /// The small print under the title.
    var subtitle: String {
        switch self {
        case .journal: "Sketches · Notes · Specimens"
        case .pines: "The official field guide to flora, fauna and adventure"
        case .kraft: "Pocket sketchbook · Graph paper · Durable materials"
        case .olive: "Field sketch book · Made by hand"
        case .weather: "Write in the rain"
        case .supply: "Tiny Bird Supply Co."
        case .trail: "Documenting your journey"
        default: look.subtitle
        }
    }

    var board: Color { Color(hex: boardHex) }
    var coverInk: Color { Color(hex: coverInkHex) }
    /// Secondary lines on the cover (contours, borders).
    var line: Color { Color(hex: lineHex) }

    /// The satin ribbon and other accents that match the cover.
    var accent: Color { Color(hex: accentHex) }

    var boardHex: UInt32 {
        switch self {
        case .journal: 0xC9A46A
        case .pines: 0x2B3A6E
        case .kraft: 0xD4A243
        case .olive: 0x5C7033
        case .weather: 0xA5C189
        case .supply: 0x6A7860
        case .trail: 0x373E2E
        case .peaks: 0x1F3D30
        case .compass: 0x1F2F4A
        case .swallow: 0x5B1F26
        case .monogram: 0x4A2F1E
        case .tide: 0x1F4E66
        case .sundown: 0xE0653A
        case .openRoad: 0xEFC66B
        case .blocks: 0xECE4D3
        case .butterfly: 0xDCC79C
        case .toadstool: 0xC9D0B4
        case .trout: 0xBCCBCB
        case .fern: 0xE0CFAE
        }
    }

    var coverInkHex: UInt32 {
        switch self {
        case .journal: 0x24402C
        case .pines: 0xEF8F3C
        case .kraft: 0x1C1914
        case .olive: 0xECE8D6
        case .weather: 0x2C3824
        case .supply: 0x1B2018
        case .trail: 0xC1802A
        case .peaks: 0xE3C27A
        case .compass: 0xE3C27A
        case .swallow: 0xE3C27A
        case .monogram: 0xE3C27A
        case .tide: 0x1F4E66
        case .sundown: 0xFFF6DC
        case .openRoad: 0x4A2F14
        case .blocks: 0x26334D
        case .butterfly: 0x3A2C1C
        case .toadstool: 0x3A2C1C
        case .trout: 0x3A2C1C
        case .fern: 0x3A2C1C
        }
    }

    var lineHex: UInt32 {
        switch self {
        case .journal: 0xA8834C
        case .pines: 0x141C3C
        case .kraft: 0xA77B26
        case .olive: 0x3E4D21
        case .weather: 0x7D9866
        case .supply: 0x4D5945
        case .trail: 0x8A8252
        case .peaks: 0xC9A052
        case .compass: 0xC9A052
        case .swallow: 0xC9A052
        case .monogram: 0xC9A052
        case .tide: 0x86B6B4
        case .sundown: 0x6D2740
        case .openRoad: 0x33432F
        case .blocks: 0xD4573A
        case .butterfly: 0x6B3527
        case .toadstool: 0x6B3527
        case .trout: 0x6B3527
        case .fern: 0x6B3527
        }
    }

    var accentHex: UInt32 {
        switch self {
        case .journal: 0x3A2A1A
        case .pines: 0xB3332B
        case .kraft: 0x28407A
        case .olive: 0x7F2A22
        case .weather: 0xC98F2A
        case .supply: 0x2C4A33
        case .trail: 0xC1802A
        case .peaks: 0x8E2F2A
        case .compass: 0xB08A3C
        case .swallow: 0xD8B25C
        case .monogram: 0x7F2A22
        case .tide: 0xF0B45A
        case .sundown: 0x6D2740
        case .openRoad: 0x33432F
        case .blocks: 0xD4573A
        case .butterfly: 0xB5562A
        case .toadstool: 0xA93A28
        case .trout: 0x4F7F78
        case .fern: 0x4F6F3A
        }
    }

    /// Wire-bound designs have rings across the top instead of a stapled spine.
    var isSpiralBound: Bool { self == .weather || self == .supply }

    /// Stapled pamphlets show staples through a scored fold; the cloth-bound journal doesn't.
    var hasStapledSpine: Bool { look == .classic && !isSpiralBound && self != .journal }

    /// The title type: book serif, rounded and heavy, wide grotesque, stencil-like mono, or condensed.
    func titleFont(size: CGFloat) -> Font {
        switch self {
        case .journal: .system(size: size, weight: .bold, design: .serif)
        case .pines, .trail: .system(size: size, weight: .black, design: .rounded)
        case .kraft: .system(size: size, weight: .heavy).width(.expanded)
        case .olive, .weather: .system(size: size, weight: .bold, design: .monospaced)
        case .supply: .system(size: size, weight: .bold).width(.condensed)
        default: .system(size: size, weight: look == .naturalist ? .semibold : .medium, design: .serif)
        }
    }

    /// The order new notebooks take their covers in, so neighbours on the shelf differ.
    static let newCovers: [NotebookTheme] = [
        .peaks, .tide, .butterfly, .compass, .sundown, .toadstool, .swallow, .openRoad, .trout, .monogram, .blocks, .fern,
    ]

    /// A new notebook gets the next design in turn so the shelf stays varied.
    static func next(after count: Int) -> NotebookTheme {
        newCovers[count % newCovers.count]
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}

/// A small deterministic generator, so each notebook's cover wear stays where it is.
struct SeededRandom: RandomNumberGenerator, Sendable {
    private var state: UInt64

    init(seed: UInt64) { state = seed &+ 0x9E37_79B9_7F4A_7C15 }

    init(string: String) {
        var hash: UInt64 = 1_469_598_103_934_665_603
        for byte in string.utf8 { hash = (hash ^ UInt64(byte)) &* 1_099_511_628_211 }
        self.init(seed: hash)
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    mutating func unit() -> Double { Double(next() >> 11) / Double(1 << 53) }

    mutating func range(_ low: Double, _ high: Double) -> Double { low + unit() * (high - low) }
}
