import SwiftUI

/// The notebook's cover, shown on the outer screen while the phone is folded shut. Tap it or swipe
/// it to the left and it swings open on its spine to the page underneath.
struct CoverScreen: View {
    let model: AppModel
    let onOpen: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var swing: Double = 0
    @State private var isShowingLibrary = ProcessInfo.processInfo.arguments.contains("-FGShowShelf")
    @State private var isChoosingCover = ProcessInfo.processInfo.arguments.contains("-FGShowCovers")

    var body: some View {
        let notebook = model.currentNotebook
        ZStack(alignment: .bottom) {
            if let page = model.currentPage {
                // The page you were on, peeking out from under the cover.
                PageThumbnail(page: page)
                    .padding(.vertical, 10)
                    .shadow(color: .black.opacity(0.2), radius: 3)
            }
            NotebookCoverArt(
                title: notebook?.title ?? "Field Notes",
                theme: notebook?.theme ?? .journal,
                seed: notebook?.id.uuidString ?? "cover",
                number: model.notebookNumber,
                bottomInset: Self.controlsHeight
            )
            .clipShape(UnevenRoundedRectangle(topLeadingRadius: 8, bottomLeadingRadius: 8, bottomTrailingRadius: 24, topTrailingRadius: 24))
            .shadow(color: .black.opacity(0.3), radius: 8, x: 3, y: 4)
            .padding(.trailing, 14)

            VStack(spacing: 14) {
                Text("Tap to open")
                    .font(.system(.footnote, design: .serif).italic())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 5)
                    .background(.black.opacity(0.42), in: .capsule)
                    .accessibilityHidden(true)
                controls(hasNotebook: notebook != nil)
            }
            .padding(.trailing, 14)
            .padding(.bottom, 20)
        }
        .rotation3DEffect(.degrees(swing), axis: (x: 0, y: 1, z: 0), anchor: .leading, perspective: 0.6)
        .opacity(1 - abs(swing) / 140)
        .contentShape(.rect)
        .onTapGesture { open() }
        .gesture(
            DragGesture(minimumDistance: 12)
                .onChanged { value in
                    guard !reduceMotion else { return }
                    swing = max(-100, min(0, value.translation.width / 3))
                }
                .onEnded { value in
                    if value.translation.width < -60 || value.predictedEndTranslation.width < -160 {
                        open()
                    } else {
                        withAnimation(.smooth(duration: 0.25)) { swing = 0 }
                    }
                }
        )
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: "Open notebook") { open() }
        .sheet(isPresented: $isShowingLibrary) {
            LibraryView(model: model, startsOnShelf: true)
        }
        .sheet(isPresented: $isChoosingCover) {
            if let notebook = model.currentNotebook {
                CoverPickerSheet(model: model, notebook: notebook)
            }
        }
        .sensoryFeedback(.impact(flexibility: .soft), trigger: swing == -100)
    }

    /// The strip at the bottom of the cover the buttons cover, which the artwork keeps clear.
    private static let controlsHeight: CGFloat = 108

    private func controls(hasNotebook: Bool) -> some View {
        HStack(spacing: 10) {
            Button("New page", systemImage: "plus") {
                model.newPage()
                open()
            }
            Button("Notebooks", systemImage: "books.vertical") { isShowingLibrary = true }
            if hasNotebook {
                Button("Change Cover", systemImage: "paintpalette") { isChoosingCover = true }
                    .labelStyle(.iconOnly)
            }
        }
        .buttonStyle(CoverButtonStyle())
        .lineLimit(1)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func open() {
        if reduceMotion {
            onOpen()
            return
        }
        withAnimation(.easeIn(duration: 0.45)) {
            swing = -100
        } completion: {
            onOpen()
            swing = 0
        }
    }
}

private struct CoverButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .frame(minHeight: 44)
            .background(.black.opacity(configuration.isPressed ? 0.75 : 0.55), in: .capsule)
            .overlay { Capsule().strokeBorder(.white.opacity(0.22), lineWidth: 0.7) }
            .contentShape(.capsule)
    }
}
