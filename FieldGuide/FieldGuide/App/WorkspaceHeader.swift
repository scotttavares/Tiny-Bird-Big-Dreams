import SwiftUI

/// Title bar for the current page. Lives on the left page in book posture and on the top
/// half in laptop posture, so it never crosses the hinge.
///
/// - Closed: quick capture. Last-page peek, camera shortcut and a one-tap new page.
/// - Tent: the page title and a large "Return to draw" prompt.
/// - Book/laptop: page navigation and the full menu.
struct WorkspaceHeader: View {
    let model: AppModel
    let postureProvider: any PostureProvider
    let posture: Posture
    let look: NotebookLook
    /// The page has room for its own title, so the bar leaves it out.
    let titleIsOnPage: Bool
    let onReturnToDraw: () -> Void
    let onCloseNotebook: () -> Void
    let onStage: (TentStage) -> Void

    @ScaledMetric(relativeTo: .body) private var scaledButton: CGFloat = 44
    /// Grows with the text size, up to what still fits half of the open phone.
    private var buttonSize: CGFloat { min(scaledButton, 60) }
    @State private var isShowingCamera = false
    @State private var isShowingReference = false
    @State private var isShowingGestures = false
    @State private var isShowingLibrary = false
    @State private var isShowingAppIcons = false
    @State private var isShowingLock = false
    @Environment(AppLock.self) private var appLock
    @State private var infoPage: Page?
    @State private var sharedFile: SharedFile?
    @State private var cardPage: Page?
    @State private var replayPage: ExportPage?

    var body: some View {
        Group {
            switch posture {
            case .tent:
                tentBar
            case .closed:
                closedBar
            case .book:
                bookBar
            case .laptop:
                openBar
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(posture == .book ? look.barInk.color : Theme.inkText)
        .simultaneousGesture(closeSwipe)
        .sheet(isPresented: $isShowingGestures) {
            GestureGuide()
        }
        .sheet(isPresented: $isShowingLibrary) {
            LibraryView(model: model)
        }
        .sheet(isPresented: $isShowingAppIcons) {
            AppIconPickerSheet()
        }
        .sheet(isPresented: $isShowingLock) {
            AppLockSheet(lock: appLock)
        }
        .sheet(item: $infoPage) { page in
            PageInfoSheet(model: model, page: page)
        }
        .sheet(item: $sharedFile) { file in
            ShareSheet(file: file)
                .presentationDetents([.medium, .large])
        }
        .sheet(item: $cardPage) { page in
            CardSheet(model: model, page: page)
        }
        .sheet(isPresented: Binding { replayPage != nil } set: { if !$0 { replayPage = nil } }) {
            if let replayPage { ReplayView(page: replayPage) }
        }
        .fullScreenCover(isPresented: $isShowingCamera) {
            CameraCaptureView { image in
                model.setReference(image: image.downscaled(maxDimension: 2400), kind: .camera)
                // Folded, there's no reference page to show it on, so show it under the sketch.
                model.canvas.isTracing = true
            }
        }
        .fullScreenCover(isPresented: $isShowingReference) {
            ExpandedReferenceView(model: model)
        }
    }

    // MARK: Bars

    /// Under the left page of the open book: a small bar as wide as its buttons.
    @ViewBuilder
    private var bookBar: some View {
        if titleIsOnPage {
            ViewThatFits(in: .horizontal) {
                bookButtons(isCompact: false)
                bookButtons(isCompact: true)
                ScrollView(.horizontal, showsIndicators: false) { bookButtons(isCompact: true) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            // The title shortens to fit.
            bookButtons(isCompact: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// Compact leaves out what's also in the More menu, or a swipe away.
    private func bookButtons(isCompact: Bool) -> some View {
        HStack(spacing: 0) {
            libraryButton
            pageTurnButton(offset: -1)
            if titleIsOnPage {
                if let page = model.currentPage, let number = model.pageNumber(of: page) {
                    Text("\(number.index) of \(number.count)")
                        .font(.subheadline.monospacedDigit())
                        .lineLimit(1)
                        .fixedSize()
                        .accessibilityLabel("Page \(number.index) of \(number.count)")
                }
            } else {
                titleBlock
            }
            pageTurnButton(offset: 1)
            if !isCompact {
                Button {
                    model.newPage()
                } label: {
                    Image(systemName: "plus")
                        .font(.title3)
                        .frame(width: buttonSize, height: buttonSize)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("New page")
            }
            gesturesButton
            moreMenu
        }
        .padding(.horizontal, look == .heirloom ? 0 : 6)
        .frame(maxHeight: .infinity)
        .lookBar(look, fill: look.bar)
    }

    private var openBar: some View {
        HStack(spacing: 4) {
            libraryButton
            pageTurnButton(offset: -1)
            titleBlock
            Spacer(minLength: 4)
            pageTurnButton(offset: 1)
            gesturesButton
            moreMenu
        }
    }

    private var closedBar: some View {
        HStack(spacing: 4) {
            libraryButton
            lastPagePeek
            if !titleIsOnPage { titleBlock }
            Spacer(minLength: 4)
            referencePeek
            Button {
                isShowingCamera = true
            } label: {
                Image(systemName: "camera")
                    .font(.title3)
                    .frame(width: buttonSize, height: buttonSize)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Capture reference photo")
            Button {
                model.newPage()
            } label: {
                Image(systemName: "square.and.pencil")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(look.onAccent.color)
                    .frame(width: buttonSize, height: buttonSize)
                    .background(look.accent.color, in: .circle)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("New page")
            gesturesButton
            moreMenu
        }
    }

    private var tentBar: some View {
        ViewThatFits(in: .horizontal) {
            tentBar(returnTitle: "Return to draw")
            tentBar(returnTitle: "Draw")
        }
    }

    private func tentBar(returnTitle: LocalizedStringKey) -> some View {
        HStack(spacing: 12) {
            titleText
                .padding(.leading, 8)
            Spacer(minLength: 8)
            Button("Show Both Sides", systemImage: "rectangle.split.1x2") { onStage(.show) }
                .labelStyle(.iconOnly)
                .buttonStyle(.bordered)
            Button("Drawing Game", systemImage: "gamecontroller") { onStage(.game) }
                .labelStyle(.iconOnly)
                .buttonStyle(.bordered)
            Button(action: onReturnToDraw) {
                Label(returnTitle, systemImage: "pencil.tip.crop.circle")
                    .font(.headline)
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, 14)
                    .frame(minHeight: buttonSize)
                    .foregroundStyle(look.onAccent.color)
            }
            .buttonStyle(.borderedProminent)
            .tint(look.accent.color)
            .accessibilityLabel("Return to draw")
            .accessibilityHint("Leaves presentation mode so you can keep sketching.")
        }
    }

    // MARK: Pieces

    /// Swipe down on the bar to close the notebook.
    private var closeSwipe: some Gesture {
        DragGesture(minimumDistance: 20)
            .onEnded { value in
                guard posture != .tent, value.translation.height > 40,
                      value.translation.height > abs(value.translation.width) else { return }
                onCloseNotebook()
            }
    }

    private func showReplay() {
        guard let page = model.currentPage else { return }
        model.canvas.flush()
        replayPage = ExportPage(page: page, imageStore: model.imageStore, liveDrawing: model.canvas.drawing)
    }

    private var gesturesButton: some View {
        Button {
            isShowingGestures = true
        } label: {
            Image(systemName: "info.circle")
                .font(.title3)
                .frame(width: buttonSize, height: buttonSize)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Gestures")
    }

    private var libraryButton: some View {
        Button {
            isShowingLibrary = true
        } label: {
            Image(systemName: "books.vertical")
                .font(.title3)
                .frame(width: buttonSize, height: buttonSize)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Notebooks and gallery")
    }

    private var titleBlock: some View {
        Button {
            infoPage = model.currentPage
        } label: {
            titleText
        }
        .buttonStyle(.plain)
        .accessibilityHint("Edits the title, place, date and tags.")
    }

    private var titleText: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(model.currentPage?.title ?? "Field Guide")
                .font(.system(.headline, design: .serif))
                .lineLimit(1)
            if let subtitle {
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private var subtitle: String? {
        guard let page = model.currentPage else { return nil }
        var parts: [String] = []
        if posture == .tent {
            parts.append(page.fieldDate.formatted(date: .abbreviated, time: .omitted))
            if !page.locationName.isEmpty { parts.append(page.locationName) }
        } else {
            if let notebook = model.currentNotebook { parts.append(notebook.title) }
            if let number = model.pageNumber(of: page) { parts.append("\(number.index) of \(number.count)") }
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    @ViewBuilder
    private var lastPagePeek: some View {
        if let previous = model.previousPage {
            Button {
                model.turnPage(by: -1)
            } label: {
                PageThumbnail(page: previous)
                    .frame(width: buttonSize * 0.75, height: buttonSize)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Previous page: \(previous.title)")
        }
    }

    /// Folded, the reference page is hidden: the photo shows here instead.
    /// Tap to view it full screen; press and hold for tracing, retake and remove.
    @ViewBuilder
    private var referencePeek: some View {
        if let image = model.canvas.referenceImage, model.currentPage?.reference?.kind != .notes {
            Menu {
                Button("View Photo", systemImage: "arrow.up.left.and.arrow.down.right") { isShowingReference = true }
                Toggle("Trace Over It", systemImage: "square.on.square",
                       isOn: Binding { model.canvas.isTracing } set: { model.canvas.isTracing = $0 })
                Button("Retake", systemImage: "camera") { isShowingCamera = true }
                Divider()
                Button("Remove Photo", systemImage: "trash", role: .destructive) { model.removeReference() }
            } label: {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: buttonSize * 0.8, height: buttonSize)
                    .clipShape(.rect(cornerRadius: 6))
                    .overlay {
                        RoundedRectangle(cornerRadius: 6)
                            .strokeBorder(model.canvas.isTracing ? Color.accentColor : Theme.rule, lineWidth: model.canvas.isTracing ? 2 : 0.5)
                    }
            } primaryAction: {
                isShowingReference = true
            }
            .accessibilityLabel("Reference photo")
            .accessibilityHint("Opens the photo. Press and hold for tracing and more.")
        }
    }

    private func pageTurnButton(offset: Int) -> some View {
        Button {
            model.turnPage(by: offset)
        } label: {
            Image(systemName: offset < 0 ? "chevron.left" : "chevron.right")
                .font(.body.weight(.semibold))
                .frame(width: buttonSize, height: buttonSize)
        }
        .buttonStyle(.plain)
        .disabled(offset < 0 ? model.previousPage == nil : model.nextPage == nil)
        .accessibilityLabel(offset < 0 ? "Previous page" : "Next page")
    }

    private var moreMenu: some View {
        Menu {
            Button("New Page", systemImage: "plus") { model.newPage() }
            Button("Page Info", systemImage: "doc.text") { infoPage = model.currentPage }
            Button("Close Notebook", systemImage: "book.closed") { onCloseNotebook() }
            Menu("Paper", systemImage: "doc.plaintext") {
                Picker("Paper Color", selection: Binding { model.canvas.paperTint } set: { model.canvas.paperTint = $0 }) {
                    ForEach(PaperTint.allCases) { tint in
                        Text(tint.title).tag(tint)
                    }
                }
                Picker("Pattern", selection: Binding { model.canvas.paperStyle } set: { model.canvas.paperStyle = $0 }) {
                    ForEach(PaperStyle.allCases) { style in
                        Label(style.title, systemImage: style.symbol).tag(style)
                    }
                }
            }
            Button("Replay Sketch", systemImage: "play.square") { showReplay() }
            Button("Show Sketch", systemImage: "triangle") { postureProvider.override = .tent }
            ExportMenuItems(model: model, sharedFile: $sharedFile, cardPage: $cardPage)
            Button("App Icon", systemImage: "app.badge") { isShowingAppIcons = true }
            Button("Privacy Lock", systemImage: AppLock.methodSymbol) { isShowingLock = true }
            Section("Layout") {
                Button {
                    postureProvider.override = nil
                } label: {
                    Label("Automatic", systemImage: postureProvider.override == nil ? "checkmark" : "rectangle.split.2x1")
                }
                ForEach(Posture.allCases) { option in
                    Button {
                        postureProvider.override = option
                    } label: {
                        Label(option.title, systemImage: postureProvider.override == option ? "checkmark" : option.symbol)
                    }
                }
            }
        } label: {
            Image(systemName: "ellipsis.circle")
                .font(.title3)
                .frame(width: buttonSize, height: buttonSize)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("More")
    }
}

/// A page's gallery thumbnail on paper.
struct PageThumbnail: View {
    let page: Page

    var body: some View {
        // The picture is an overlay, so filling the space never pushes the layout around it.
        Theme.paper
            .overlay {
                if let data = page.thumbnailData, let image = UIImage(data: data) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                }
            }
        .clipShape(.rect(cornerRadius: 4))
        .overlay {
            RoundedRectangle(cornerRadius: 4)
                .strokeBorder(Theme.rule, lineWidth: 0.5)
        }
        .accessibilityHidden(true)
    }
}
