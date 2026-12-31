import SwiftUI
import UIKit

/// Drawing tools, in the notebook's look. Heirloom stands its pens in a tray; the others keep one
/// small bar whose tool button opens every tool with its ink and size.
struct ToolStrip: View {
    @Bindable var store: CanvasStore
    let look: NotebookLook
    /// Opens the stickers and photos sheet.
    var onStickers: () -> Void = {}

    @State private var customColor: Color = .black
    @State private var openPanel: Panel?
    @ScaledMetric(relativeTo: .body) private var scaledButton: CGFloat = 44
    /// Grows with the text size, up to what still fits half of the open phone.
    private var buttonSize: CGFloat { min(scaledButton, 60) }

    private enum Panel: Equatable {
        case tools
        case ink
        /// One of Heirloom's pens.
        case tuning(CanvasStore.ToolKind)
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            strip(swatchCount: look == .heirloom ? 5 : 0)
            strip(swatchCount: 0)
            if look == .heirloom {
                strip(swatchCount: 0, penWidth: buttonSize * 0.86)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                strip(swatchCount: 0)
            }
            // Raised pens may stick out of the top, but nothing slides sideways onto the fold.
            .scrollClipDisabled()
            .clipShape(Rectangle().scale(x: 1, y: 3))
        }
        .frame(maxWidth: .infinity)
        .sensoryFeedback(.selection, trigger: store.toolKind)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Drawing tools")
    }

    private func strip(swatchCount: Int, penWidth: CGFloat? = nil) -> some View {
        HStack(spacing: 0) {
            if look == .heirloom {
                pens(width: penWidth ?? buttonSize)
            } else {
                undoButtons
                toolButton
            }
            if swatchCount > 0 {
                HStack(spacing: 0) { swatches(InkSwatch.palette.prefix(swatchCount), ring: look.toolInk.color) }
                    .padding(.leading, 8)
            }
            inkButton
            stickersButton
            PaperStylePicker(store: store)
            if store.referenceImage != nil {
                TracingToggle(store: store)
            }
        }
        .padding(.horizontal, look == .heirloom ? 0 : 8)
        .frame(maxHeight: .infinity)
        .foregroundStyle(look.toolInk.color)
        .lookBar(look, fill: look.toolBar)
        .padding(.vertical, look == .heirloom ? 0 : 3)
    }

    // MARK: Pieces

    private func isOpen(_ panel: Panel) -> Binding<Bool> {
        Binding { openPanel == panel } set: { if !$0, openPanel == panel { openPanel = nil } }
    }

    private var undoButtons: some View {
        HStack(spacing: 0) {
            barButton("Undo", "arrow.uturn.backward", enabled: store.canUndo && !store.isArranging) { store.undo() }
            barButton("Redo", "arrow.uturn.forward", enabled: store.canRedo && !store.isArranging) { store.redo() }
        }
    }

    private func barButton(_ title: String, _ symbol: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.body.weight(.medium))
                .frame(width: buttonSize, height: buttonSize)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.4)
        .accessibilityLabel(title)
    }

    private var toolButton: some View {
        Button {
            openPanel = .tools
        } label: {
            StrokePreview(kind: store.toolKind, width: store.widthFraction, color: look.toolInk.color)
                .padding(.horizontal, 8)
                .frame(minHeight: buttonSize)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .simultaneousGesture(LongPressGesture(minimumDuration: 0.4).onEnded { _ in openPanel = .tools })
        .popover(isPresented: isOpen(.tools)) { toolsPanel }
        .accessibilityLabel("Tool")
        .accessibilityValue(store.toolKind.title)
        .accessibilityHint("Shows every tool, with ink and size.")
    }

    private var inkButton: some View {
        Button {
            openPanel = .ink
        } label: {
            Circle()
                .fill(Color(uiColor: store.inkColor))
                .overlay { Circle().strokeBorder(look == .heirloom ? Color(hex: 0xC9A052) : look.toolInk.color, lineWidth: 2) }
                .frame(width: 28, height: 28)
                .frame(width: buttonSize, height: buttonSize)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .popover(isPresented: isOpen(.ink)) { panel("Ink") { inkGrid; sizeRow } }
        .accessibilityLabel("Ink color")
        .accessibilityValue(InkSwatch.palette.first { store.inkColor.isApproximately($0.uiColor) }?.name ?? "Custom")
    }

    private var stickersButton: some View {
        Button(action: onStickers) {
            Image(systemName: store.isArranging ? "face.smiling.inverse" : "face.smiling")
                .font(.title3)
                .frame(width: buttonSize, height: buttonSize)
                .foregroundStyle(store.isArranging ? look.toolBar.color : look.toolInk.color)
                .background(store.isArranging ? look.toolInk.color : .clear, in: .circle)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Stickers and photos")
    }

    /// Heirloom: tap a pen to pick it up, and tap it again (or hold it) for its ink and size.
    private func pens(width: CGFloat) -> some View {
        ForEach(CanvasStore.ToolKind.allCases) { kind in
            let isSelected = store.toolKind == kind && !store.isArranging
            Button {
                if isSelected, kind != .eraser { openPanel = .tuning(kind) } else { store.toolKind = kind }
            } label: {
                PenArt(kind: kind, ink: Color(uiColor: store.inkColor))
                    .frame(width: 26, height: 26 / 24 * PenArt.length)
                    .offset(y: isSelected ? -16 : 4)
                    .animation(.snappy(duration: 0.2), value: isSelected)
                    .frame(width: width, height: buttonSize + 12, alignment: .top)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .simultaneousGesture(
                LongPressGesture(minimumDuration: 0.4).onEnded { _ in
                    store.toolKind = kind
                    if kind != .eraser { openPanel = .tuning(kind) }
                }
            )
            .popover(isPresented: isOpen(.tuning(kind))) { panel(kind.title) { inkGrid; sizeRow } }
            .accessibilityLabel(kind.title)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
        }
    }

    // MARK: Panels

    private var toolsPanel: some View {
        panel("Tools") {
            HStack(spacing: 4) {
                ForEach(CanvasStore.ToolKind.allCases) { kind in
                    let isSelected = store.toolKind == kind
                    Button {
                        store.toolKind = kind
                    } label: {
                        VStack(spacing: 3) {
                            Image(systemName: kind.symbol)
                                .font(.title3)
                                .frame(height: 26)
                            Text(kind.title)
                                .font(.caption2)
                                .lineLimit(1)
                                .minimumScaleFactor(0.5)
                        }
                        .frame(width: buttonSize * 1.08, height: buttonSize * 1.25)
                        .foregroundStyle(isSelected ? look.onAccent.color : Theme.inkText)
                        .background(isSelected ? look.accent.color : .clear, in: .rect(cornerRadius: 12))
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(kind.title)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            inkGrid
            sizeRow
        }
    }

    private func panel<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        let stack = VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.system(.headline, design: .serif))
            content()
        }
        .padding(16)
        return ViewThatFits(in: .vertical) {
            stack
            ScrollView { stack }
        }
        .foregroundStyle(Theme.inkText)
        .presentationCompactAdaptation(.popover)
    }

    private var inkGrid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(buttonSize), spacing: 4), count: 5), alignment: .leading, spacing: 4) {
            swatches(InkSwatch.palette[...], ring: Theme.inkText)
            ColorPicker("Custom ink", selection: customColorBinding, supportsOpacity: false)
                .labelsHidden()
                .frame(width: buttonSize, height: buttonSize)
                .accessibilityLabel("Custom ink color")
        }
        .fixedSize()
    }

    private func swatches(_ inks: ArraySlice<InkSwatch>, ring: Color) -> some View {
        ForEach(inks) { swatch in
            let isSelected = store.inkColor.isApproximately(swatch.uiColor)
            Button {
                store.inkColor = swatch.uiColor
                if store.toolKind == .eraser { store.toolKind = .pen }
            } label: {
                Circle()
                    .fill(swatch.color)
                    .overlay { Circle().strokeBorder(.white.opacity(0.25), lineWidth: 1) }
                    .frame(width: 26, height: 26)
                    .overlay {
                        Circle()
                            .strokeBorder(ring, lineWidth: isSelected ? 2.5 : 0)
                            .padding(-5)
                    }
                    .frame(width: buttonSize, height: buttonSize)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(swatch.name) ink")
            .accessibilityAddTraits(isSelected ? .isSelected : [])
        }
    }

    private var sizeRow: some View {
        HStack(spacing: 8) {
            Circle().frame(width: 4, height: 4)
            Slider(value: $store.widthFraction, in: 0...1)
                .tint(look.accent.color)
                .accessibilityLabel("Stroke width")
                .accessibilityValue("\(Int(store.widthFraction * 100)) percent")
            Circle().frame(width: 12, height: 12)
        }
        .frame(width: buttonSize * 5 + 16)
    }

    private var customColorBinding: Binding<Color> {
        Binding {
            customColor
        } set: { newValue in
            customColor = newValue
            store.inkColor = UIColor(newValue)
            if store.toolKind == .eraser { store.toolKind = .pen }
        }
    }
}

/// Undo and redo, floating in the corner of the page.
struct PageUndoButtons: View {
    let store: CanvasStore

    @ScaledMetric(relativeTo: .body) private var buttonSize: CGFloat = 40

    var body: some View {
        HStack(spacing: 0) {
            button("Undo", "arrow.uturn.backward", enabled: store.canUndo && !store.isArranging) { store.undo() }
            button("Redo", "arrow.uturn.forward", enabled: store.canRedo && !store.isArranging) { store.redo() }
        }
        .padding(.horizontal, 4)
        .background(Theme.paper.opacity(0.85), in: .capsule)
        .overlay { Capsule().strokeBorder(Theme.rule, lineWidth: 0.7).allowsHitTesting(false) }
        .foregroundStyle(Theme.inkText)
    }

    private func button(_ title: String, _ icon: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.body.weight(.medium))
                .frame(width: buttonSize, height: buttonSize)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.35)
        .accessibilityLabel(title)
    }
}

struct PaperStylePicker: View {
    @Bindable var store: CanvasStore
    @Environment(\.notebookLook) private var look
    @ScaledMetric(relativeTo: .body) private var buttonSize: CGFloat = 44

    var body: some View {
        Menu {
            Picker("Pattern", selection: $store.paperStyle) {
                ForEach(PaperStyle.allCases) { style in
                    Label(style.title, systemImage: style.symbol).tag(style)
                }
            }
            Picker("Paper Color", selection: $store.paperTint) {
                ForEach(PaperTint.allCases) { tint in
                    Label {
                        Text(tint.title)
                    } icon: {
                        Image(uiImage: Self.swatch(for: tint))
                    }
                    .tag(tint)
                }
            }
        } label: {
            Image(systemName: store.paperStyle.symbol)
                .font(.title3)
                .frame(width: buttonSize, height: buttonSize)
                .foregroundStyle(look.toolInk.color)
        }
        .accessibilityLabel("Paper")
        .accessibilityValue("\(store.paperStyle.title), \(store.paperTint.title)")
    }

    /// A small round chip of the paper colour for the menu (menus drop SwiftUI tints, so it's an image).
    private static func swatch(for tint: PaperTint) -> UIImage {
        let size = CGSize(width: 22, height: 22)
        let image = UIGraphicsImageRenderer(size: size).image { context in
            let rect = CGRect(origin: .zero, size: size).insetBy(dx: 1.5, dy: 1.5)
            if tint == .automatic {
                // Half light, half dark: it follows the device.
                let light = PaperTint.cream.paperColor(for: UITraitCollection(userInterfaceStyle: .light))
                let dark = PaperTint.night.paperColor(for: UITraitCollection(userInterfaceStyle: .dark))
                light.setFill()
                UIBezierPath(ovalIn: rect).fill()
                context.cgContext.saveGState()
                UIBezierPath(ovalIn: rect).addClip()
                dark.setFill()
                UIRectFill(CGRect(x: rect.midX, y: 0, width: size.width, height: size.height))
                context.cgContext.restoreGState()
            } else {
                tint.paperColor(for: UITraitCollection(userInterfaceStyle: tint.appearance)).setFill()
                UIBezierPath(ovalIn: rect).fill()
            }
            UIColor(white: 0.5, alpha: 0.6).setStroke()
            let ring = UIBezierPath(ovalIn: rect)
            ring.lineWidth = 1
            ring.stroke()
        }
        return image.withRenderingMode(.alwaysOriginal)
    }
}

struct TracingToggle: View {
    @Bindable var store: CanvasStore
    @Environment(\.notebookLook) private var look
    @ScaledMetric(relativeTo: .body) private var buttonSize: CGFloat = 44

    var body: some View {
        Button {
            store.isTracing.toggle()
        } label: {
            Image(systemName: store.isTracing ? "square.on.square.fill" : "square.on.square")
                .font(.title3)
                .frame(width: buttonSize, height: buttonSize)
                .foregroundStyle(store.isTracing ? look.toolBar.color : look.toolInk.color)
                .background(store.isTracing ? look.toolInk.color : .clear, in: .circle)
        }
        .buttonStyle(.plain)
        .disabled(store.referenceImage == nil)
        .accessibilityLabel("Tracing mode")
        .accessibilityValue(store.isTracing ? "On" : "Off")
        .accessibilityHint("Shows the reference photo faintly under the canvas.")
        .sensoryFeedback(.selection, trigger: store.isTracing)
    }
}

extension UIColor {
    /// Compares sRGB components; used to highlight the selected swatch.
    func isApproximately(_ other: UIColor, tolerance: CGFloat = 0.01) -> Bool {
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        guard getRed(&r1, green: &g1, blue: &b1, alpha: &a1),
              other.getRed(&r2, green: &g2, blue: &b2, alpha: &a2) else { return false }
        return abs(r1 - r2) < tolerance && abs(g1 - g2) < tolerance && abs(b1 - b2) < tolerance
    }
}
