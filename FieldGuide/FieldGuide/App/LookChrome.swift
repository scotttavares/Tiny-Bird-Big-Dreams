import SwiftUI
import UIKit

/// The desk a notebook lies on, to the edges of the screen.
struct DeskSurface: View {
    let look: NotebookLook

    var body: some View {
        look.desk.color
            .overlay {
                if look == .heirloom || look == .naturalist {
                    TextureFill(image: MaterialTexture.grain, opacity: 0.3)
                }
            }
    }
}

struct TextureFill: View {
    let image: UIImage
    let opacity: Double

    var body: some View {
        Image(uiImage: image)
            .resizable(resizingMode: .tile)
            .opacity(opacity)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// Everything lying on the desk under the panes: the sheets of paper and Heirloom's pen tray.
struct DeskLayer: View {
    let look: NotebookLook
    let store: CanvasStore
    let frames: WorkspaceFrames
    let size: CGSize
    let safeArea: EdgeInsets
    let ribbon: Color
    /// A closed notebook lies on the bare desk.
    let isBookOpen: Bool

    var body: some View {
        ZStack(alignment: .topLeading) {
            if look == .heirloom, frames.showsTools {
                tray
                    .opacity(isBookOpen ? 1 : 0)
                    .animation(.easeOut(duration: 0.3), value: isBookOpen)
            }
            if frames.showsReference {
                sheet(Theme.paper, stacksRight: false)
                    .placed(in: frames.leftSheet, visible: true)
            }
            if look == .heirloom, frames.showsTools {
                RibbonTail()
                    .fill(ribbon)
                    .shadow(color: .black.opacity(0.25), radius: 1, x: 1, y: 1)
                    .frame(width: 13, height: 34)
                    .offset(x: frames.page.maxX - 52, y: frames.page.maxY - 12)
                    .opacity(isBookOpen ? 1 : 0)
                    .animation(.easeOut(duration: 0.3), value: isBookOpen)
            }
            sheet(PagePaper.color(for: store.paperTint), stacksRight: true)
                .placed(in: frames.page, visible: true)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func sheet(_ paper: Color, stacksRight: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 5)
        let step: CGFloat = stacksRight ? 2.5 : -2.5
        return ZStack {
            if look == .heirloom {
                // The rest of the book underneath.
                shape.fill(paper).overlay { shape.fill(.black.opacity(0.13)) }.offset(x: 2 * step, y: 5)
                shape.fill(paper).overlay { shape.fill(.black.opacity(0.06)) }.offset(x: step, y: 2.5)
            }
            shape.fill(paper)
        }
        .compositingGroup()
        .shadow(color: .black.opacity(look == .heirloom ? 0.28 : 0.14), radius: look == .heirloom ? 10 : 8, y: 5)
    }

    /// Wood along the bottom of the screen, with a brass edge.
    private var tray: some View {
        let top = frames.tools.minY - 2
        return look.toolBar.color
            .overlay { TextureFill(image: MaterialTexture.grain, opacity: 0.55) }
            .overlay(alignment: .top) {
                VStack(spacing: 0) {
                    look.barLine.color.frame(height: 1)
                    LinearGradient(colors: [.black.opacity(0.35), .clear], startPoint: .top, endPoint: .bottom).frame(height: 12)
                }
            }
            .frame(width: size.width + safeArea.leading + safeArea.trailing, height: max(size.height - top + safeArea.bottom, 0))
            .offset(x: -safeArea.leading, y: top)
    }
}

private struct RibbonTail: Shape {
    nonisolated func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addLines([CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.maxY),
                       CGPoint(x: rect.midX, y: rect.maxY - 6), CGPoint(x: rect.minX, y: rect.maxY)])
        path.closeSubpath()
        return path
    }
}

/// The colour of the open page's paper, for the parts of the sheet around the drawing.
enum PagePaper {
    @MainActor
    static func color(for tint: PaperTint) -> Color {
        Color(uiColor: .dynamic(light: tint.paperColor(for: UITraitCollection(userInterfaceStyle: .light)),
                                dark: tint.paperColor(for: UITraitCollection(userInterfaceStyle: .dark))))
    }

    /// The appearance text on this paper should use.
    static func colorScheme(for tint: PaperTint, device: ColorScheme) -> ColorScheme {
        switch tint.appearance {
        case .dark: .dark
        case .light: .light
        default: device
        }
    }
}

/// Drawn over the sheets, never touched and never exported: the shadow of the spine, and
/// Naturalist's double-ruled frame.
struct PageDecor: View {
    let look: NotebookLook
    let store: CanvasStore
    let frames: WorkspaceFrames
    let isBook: Bool

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack(alignment: .topLeading) {
            if isBook {
                spineShadow(towardLeading: false)
                    .placed(in: CGRect(x: frames.leftSheet.maxX - 44, y: frames.leftSheet.minY, width: 44, height: frames.leftSheet.height), visible: true)
                spineShadow(towardLeading: true)
                    .placed(in: CGRect(x: frames.page.minX, y: frames.page.minY, width: 44, height: frames.page.height), visible: true)
            }
            if look == .naturalist {
                if frames.showsReference {
                    PlateFrame(isDark: colorScheme == .dark)
                        .placed(in: frames.leftSheet, visible: true)
                }
                // Zoomed in, the frame isn't where the edge of the page is.
                PlateFrame(isDark: PagePaper.colorScheme(for: store.paperTint, device: colorScheme) == .dark)
                    .placed(in: frames.page, visible: !store.isZoomed)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func spineShadow(towardLeading: Bool) -> some View {
        LinearGradient(colors: [.black.opacity(look == .heirloom ? 0.2 : 0.1), .black.opacity(0.03), .clear],
                       startPoint: towardLeading ? .leading : .trailing, endPoint: towardLeading ? .trailing : .leading)
    }
}

private struct PlateFrame: View {
    let isDark: Bool

    var body: some View {
        let line = Color(hex: isDark ? 0xC7B88F : 0x8B7A57)
        ZStack {
            Rectangle().strokeBorder(line.opacity(0.55), lineWidth: 1).padding(6)
            Rectangle().strokeBorder(line.opacity(0.32), lineWidth: 1).padding(9)
        }
    }
}

/// The open page's title on its sheet. Tap it to edit; swipe down on it to close the notebook.
struct PageTitle: View {
    let model: AppModel
    let look: NotebookLook
    /// The appearance of the paper it's printed on.
    let paperScheme: ColorScheme
    let onCloseNotebook: () -> Void

    /// Room under a caption for Naturalist's ruled frame.
    static let captionInset: CGFloat = 12

    @State private var infoPage: Page?

    var body: some View {
        // The title sits on the left sheet or on the page itself; only the page's paper can be tinted.
        let isCaption = look.titlePlacement == .below
        ZStack {
            VStack(alignment: isCaption ? .center : .leading, spacing: 1) {
                Text(model.currentPage?.title ?? "Field Guide")
                    .font(.system(isCaption ? .title3 : .title2, design: .serif, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if let detail {
                    Text(detail)
                        .font(look == .heirloom ? .system(.footnote, design: .serif).italic()
                              : look == .naturalist ? .system(.footnote, design: .serif) : .footnote)
                        .opacity(0.72)
                        .lineLimit(1)
                }
            }
            .foregroundStyle(Theme.inkText)
            .padding(.horizontal, 18)
            // Clear of the frame around the plate.
            .padding(.bottom, isCaption ? PageTitle.captionInset : 0)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: isCaption ? .center : .leading)
            .contentShape(.rect)
        }
        .environment(\.colorScheme, paperScheme)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits([.isHeader, .isButton])
        .accessibilityHint("Edits the title, place, date and tags.")
        .accessibilityAction { infoPage = model.currentPage }
        // A tap and a swipe, never both: a button would also fire at the end of a short swipe.
        .onTapGesture { infoPage = model.currentPage }
        .gesture(
            DragGesture(minimumDistance: 20).onEnded { value in
                guard value.translation.height > 40, value.translation.height > abs(value.translation.width) else { return }
                onCloseNotebook()
            }
        )
        .sheet(item: $infoPage) { page in
            PageInfoSheet(model: model, page: page)
        }
    }

    private var detail: String? {
        guard let page = model.currentPage else { return nil }
        let date = page.fieldDate.formatted(.dateTime.day().month(.wide))
        let place = page.locationName.isEmpty ? date : "\(page.locationName), \(date)"
        if look == .naturalist, let number = model.pageNumber(of: page) { return "Plate \(number.index). \(place)" }
        return place
    }
}

extension View {
    /// A floating bar in the notebook's look. Heirloom's bars are the tray itself.
    @ViewBuilder
    func lookBar(_ look: NotebookLook, fill: NotebookLook.Shade) -> some View {
        if look == .heirloom {
            self
        } else {
            background {
                Capsule()
                    .fill(fill.color)
                    .shadow(color: .black.opacity(0.18), radius: 8, y: 4)
            }
            .overlay {
                if fill.light != 0x1F1F1D {
                    Capsule().strokeBorder(look.barLine.color, lineWidth: 0.8).allowsHitTesting(false)
                }
            }
        }
    }
}
