import SwiftUI

/// A drawing tool standing in Heirloom's tray, point up. Drawn on a 24 × 160 area: long enough
/// that the end of the barrel is always below the edge of the screen.
struct PenArt: View {
    let kind: CanvasStore.ToolKind
    let ink: Color

    static let length: CGFloat = 160

    var body: some View {
        Canvas { context, size in
            let scale = min(size.width / 24, size.height / Self.length)
            context.translateBy(x: (size.width - 24 * scale) / 2, y: 0)
            context.scaleBy(x: scale, y: scale)
            switch kind {
            case .pen:
                fill(context, "M12 0L16.500 12L15 18H9L7.500 12Z", 0xD9B765)
                context.stroke(SVGPath.path("M12 3V12"), with: .color(Color(hex: 0x5C4321)), lineWidth: 0.8)
                barrel(context, top: 18, 0x1D1D20)
                band(context, y: 24, 0xD9B765)
            case .pencil:
                fill(context, "M12 2L18 18H6Z", 0xE8CFA0)
                context.fill(SVGPath.path("M12 2L14.250 8H9.750Z"), with: .color(ink))
                barrel(context, top: 18, 0x3D6B4C)
                context.fill(Path(CGRect(x: 10, y: 18, width: 4, height: Self.length - 18)), with: .color(.white.opacity(0.16)))
            case .marker:
                context.fill(SVGPath.path("M8.500 10L15.500 4V16H8.500Z"), with: .color(ink))
                barrel(context, top: 15, 0xF2EBDB)
                band(context, y: 24, 0xC98F2A)
                band(context, y: 27, 0xC98F2A)
            case .chalk:
                context.fill(Path(roundedRect: CGRect(x: 7, y: 8, width: 10, height: 30), cornerRadius: 3), with: .color(ink))
                context.fill(Path(CGRect(x: 6, y: 26, width: 12, height: Self.length - 26)), with: .color(Color(hex: 0xE7DCC3)))
                context.fill(Path(CGRect(x: 6, y: 30, width: 12, height: 3)), with: .color(Color(hex: 0x7F2A22)))
            case .eraser:
                context.fill(Path(roundedRect: CGRect(x: 5, y: 10, width: 14, height: 30), cornerRadius: 4), with: .color(Color(hex: 0xDE8F88)))
                context.fill(Path(CGRect(x: 5, y: 26, width: 14, height: Self.length - 26)), with: .color(Color(hex: 0xF2EBDB)))
                context.fill(Path(CGRect(x: 5, y: 31, width: 14, height: 3)), with: .color(Color(hex: 0x3D5C78)))
            }
            // Round the tool with light.
            context.blendMode = .sourceAtop
            context.fill(Path(CGRect(x: 4, y: 0, width: 16, height: Self.length)), with: .linearGradient(
                Gradient(colors: [.white.opacity(0.22), .clear, .black.opacity(0.28)]),
                startPoint: CGPoint(x: 5, y: 0), endPoint: CGPoint(x: 19, y: 0)))
        }
        .accessibilityHidden(true)
    }

    private func fill(_ context: GraphicsContext, _ outline: String, _ hex: UInt32) {
        context.fill(SVGPath.path(outline), with: .color(Color(hex: hex)))
    }

    private func barrel(_ context: GraphicsContext, top: CGFloat, _ hex: UInt32) {
        context.fill(Path(CGRect(x: 6, y: top, width: 12, height: Self.length - top)), with: .color(Color(hex: hex)))
    }

    private func band(_ context: GraphicsContext, y: CGFloat, _ hex: UInt32) {
        context.fill(Path(CGRect(x: 6, y: y, width: 12, height: 1.8)), with: .color(Color(hex: hex)))
    }
}

/// A line in the current ink and width: the tool button on the Studio and Naturalist bars.
struct StrokePreview: View {
    let kind: CanvasStore.ToolKind
    let width: Double
    let color: Color

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: kind.symbol)
                .font(.title3)
            SquiggleLine()
                .stroke(color, style: StrokeStyle(lineWidth: 1.5 + 4.5 * width, lineCap: .round,
                                                  dash: kind == .eraser ? [1, 5 + 4.5 * width] : []))
                .frame(width: 28, height: 16)
        }
    }
}

private struct SquiggleLine: Shape {
    nonisolated func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addCurve(to: CGPoint(x: rect.midX, y: rect.midY),
                      control1: CGPoint(x: rect.minX + rect.width * 0.2, y: rect.minY - 6), control2: CGPoint(x: rect.minX + rect.width * 0.3, y: rect.maxY + 6))
        path.addCurve(to: CGPoint(x: rect.maxX, y: rect.minY + 2),
                      control1: CGPoint(x: rect.minX + rect.width * 0.68, y: rect.minY - 6), control2: CGPoint(x: rect.minX + rect.width * 0.75, y: rect.maxY + 4))
        return path
    }
}
