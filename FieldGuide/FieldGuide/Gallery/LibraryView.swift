import SwiftData
import SwiftUI

/// Notebooks → gallery. Presented as a sheet from the workspace so the canvas stays alive.
struct LibraryView: View {
    let model: AppModel
    /// Opens on the shelf instead of the open notebook's pages.
    var startsOnShelf = false

    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Notebook.updatedAt, order: .reverse) private var notebooks: [Notebook]
    @State private var path: [UUID] = []
    @State private var renaming: Notebook?
    @State private var renameText = ""
    @State private var isCreating = false
    @State private var newTitle = ""
    @State private var choosingCover: Notebook?
    @State private var deleting: Notebook?
    @State private var isShowingAppIcons = false
    @State private var isShowingLock = false
    @Environment(AppLock.self) private var appLock

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 140, maximum: 220), spacing: 24, alignment: .top)], spacing: 28) {
                    ForEach(notebooks) { notebook in
                        ShelfTile(notebook: notebook, number: number(of: notebook), isCurrent: notebook.id == model.currentNotebook?.id) {
                            notebookActions(notebook)
                        }
                    }
                }
                .padding(24)
            }
            .background(Theme.chrome)
            .navigationTitle("Notebooks")
            .navigationDestination(for: UUID.self) { id in
                if let notebook = notebooks.first(where: { $0.id == id }) {
                    GalleryView(model: model, notebook: notebook) { dismiss() }
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
                ToolbarItem(placement: .secondaryAction) {
                    Button("App Icon", systemImage: "app.badge") { isShowingAppIcons = true }
                }
                ToolbarItem(placement: .secondaryAction) {
                    Button("Privacy Lock", systemImage: AppLock.methodSymbol) { isShowingLock = true }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("New Notebook", systemImage: "plus") {
                        newTitle = ""
                        isCreating = true
                    }
                }
            }
            .alert("New Notebook", isPresented: $isCreating) {
                TextField("Title", text: $newTitle)
                Button("Cancel", role: .cancel) {}
                Button("Create") {
                    let title = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                    let notebook = model.createNotebook(title: title.isEmpty ? "Untitled Notebook" : title)
                    path = [notebook.id]
                    // A new notebook starts by picking how it looks.
                    choosingCover = notebook
                }
            }
            .confirmationDialog("Delete “\(deleting?.title ?? "")”?", isPresented: deleteBinding, titleVisibility: .visible) {
                Button("Delete Notebook", role: .destructive) {
                    if let deleting { model.delete(deleting) }
                    deleting = nil
                }
            } message: {
                Text("Its pages are deleted from all your devices. You can’t undo this.")
            }
            .sheet(item: $choosingCover) { notebook in
                CoverPickerSheet(model: model, notebook: notebook)
            }
            .sheet(isPresented: $isShowingAppIcons) {
                AppIconPickerSheet()
            }
            .sheet(isPresented: $isShowingLock) {
                AppLockSheet(lock: appLock)
            }
            .alert("Rename Notebook", isPresented: renameBinding) {
                TextField("Title", text: $renameText)
                Button("Cancel", role: .cancel) { renaming = nil }
                Button("Rename") {
                    if let renaming { model.rename(renaming, to: renameText) }
                    renaming = nil
                }
            }
        }
        .onAppear {
            if !startsOnShelf, let current = model.currentNotebook, path.isEmpty {
                path = [current.id]
            }
        }
    }

    private var renameBinding: Binding<Bool> {
        Binding { renaming != nil } set: { if !$0 { renaming = nil } }
    }

    private var deleteBinding: Binding<Bool> {
        Binding { deleting != nil } set: { if !$0 { deleting = nil } }
    }

    /// The notebook's number, oldest first, as printed on its cover.
    private func number(of notebook: Notebook) -> Int {
        notebooks.count { $0.createdAt < notebook.createdAt } + 1
    }

    @ViewBuilder
    private func notebookActions(_ notebook: Notebook) -> some View {
        Button("Change Cover", systemImage: "paintpalette") { choosingCover = notebook }
        Button("Rename", systemImage: "pencil") { startRename(notebook) }
        Button("Delete", systemImage: "trash", role: .destructive) { deleting = notebook }
    }

    private func startRename(_ notebook: Notebook) {
        renameText = notebook.title
        renaming = notebook
    }
}

/// A notebook on the shelf: its cover, opening its pages, with its name and a menu underneath.
private struct ShelfTile<Actions: View>: View {
    let notebook: Notebook
    let number: Int
    let isCurrent: Bool
    @ViewBuilder let actions: Actions

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            NavigationLink(value: notebook.id) {
                NotebookCoverArt(title: notebook.title, theme: notebook.theme, seed: notebook.id.uuidString, number: number)
                    .bookShape(aspect: NotebookCoverArt.shelfAspect)
                    .overlay(alignment: .topTrailing) {
                        if isCurrent {
                            Image(systemName: "bookmark.fill")
                                .font(.title2)
                                .foregroundStyle(notebook.theme.accent)
                                .shadow(color: .black.opacity(0.35), radius: 1, y: 1)
                                .padding(.trailing, 12)
                                .offset(y: -5)
                                .accessibilityHidden(true)
                        }
                    }
            }
            .buttonStyle(.plain)
            .contextMenu { actions }
            .accessibilityLabel(isCurrent ? "\(notebook.title), open now" : notebook.title)
            .accessibilityHint("Shows its pages.")

            HStack(alignment: .top, spacing: 0) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(notebook.title)
                        .font(.system(.headline, design: .serif))
                        .lineLimit(2)
                    Text(notebook.allPages.count == 1 ? "1 page" : "\(notebook.allPages.count) pages")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .foregroundStyle(Theme.inkText)
                Spacer(minLength: 0)
                Menu {
                    actions
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Theme.inkText)
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .offset(x: 10, y: -10)
                .accessibilityLabel("More for \(notebook.title)")
            }
        }
    }
}

extension View {
    /// Trims a cover to a book: square at the spine, rounded at the open edge, resting on the desk.
    func bookShape(aspect: CGFloat) -> some View {
        aspectRatio(aspect, contentMode: .fit)
            .clipShape(UnevenRoundedRectangle(topLeadingRadius: 3, bottomLeadingRadius: 3, bottomTrailingRadius: 10, topTrailingRadius: 10))
            .shadow(color: .black.opacity(0.18), radius: 1, x: 1, y: 1)
            .shadow(color: .black.opacity(0.28), radius: 9, x: 2, y: 8)
    }
}

/// Chooses a notebook's cover: every design, drawn with the notebook's own title.
struct CoverPickerSheet: View {
    let model: AppModel
    let notebook: Notebook

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 34) {
                    ForEach(NotebookLook.allCases) { look in
                        VStack(alignment: .leading, spacing: 16) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(look.name)
                                    .font(.system(.title2, design: .serif, weight: .semibold))
                                    .accessibilityAddTraits(.isHeader)
                                Text(look.subtitle)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                            .foregroundStyle(Theme.inkText)
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 120, maximum: 180), spacing: 22)], spacing: 24) {
                                ForEach(look.covers) { theme in
                                    coverOption(theme)
                                }
                            }
                        }
                    }
                }
                .padding(24)
            }
            .background(Theme.chrome)
            .navigationTitle("Choose a Cover")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func coverOption(_ theme: NotebookTheme) -> some View {
        let isSelected = notebook.theme == theme
        return Button {
            model.setTheme(theme, for: notebook)
        } label: {
            VStack(spacing: 8) {
                NotebookCoverArt(title: notebook.title, theme: theme, seed: notebook.id.uuidString)
                    .bookShape(aspect: NotebookCoverArt.shelfAspect)
                    .overlay {
                        UnevenRoundedRectangle(topLeadingRadius: 3, bottomLeadingRadius: 3, bottomTrailingRadius: 14, topTrailingRadius: 14)
                            .strokeBorder(Color.accentColor, lineWidth: isSelected ? 3 : 0)
                            .padding(-5)
                    }
                Label(theme.name, systemImage: isSelected ? "checkmark.circle.fill" : "circle")
                    .labelStyle(.titleAndIcon)
                    .font(.subheadline.weight(isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? Color.accentColor : Theme.inkText)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(theme.name) cover")
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .sensoryFeedback(.selection, trigger: isSelected)
    }
}

/// Grid of page thumbnails, searchable by title and tag.
struct GalleryView: View {
    let model: AppModel
    let notebook: Notebook
    let onOpen: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var search = ""
    @State private var infoPage: Page?
    @State private var sharedFile: SharedFile?
    @State private var cardPage: Page?
    @ScaledMetric(relativeTo: .body) private var tileWidth: CGFloat = 150

    private var pages: [Page] {
        notebook.orderedPages.filter { $0.matches(search: search) }
    }

    private var allTags: [String] {
        Array(Set(notebook.allPages.flatMap(\.tags))).sorted()
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if !allTags.isEmpty {
                    TagCloud(tags: allTags, onSelect: { tag in search = "#\(tag)" })
                        .padding(.horizontal)
                }
                if pages.isEmpty {
                    ContentUnavailableView.search(text: search)
                        .padding(.top, 40)
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: tileWidth), spacing: 16)], spacing: 20) {
                        ForEach(pages) { page in
                            Button {
                                model.open(page)
                                onOpen()
                            } label: {
                                GalleryTile(page: page, isCurrent: page.id == model.currentPage?.id)
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button("Page Info", systemImage: "info.circle") { infoPage = page }
                                ExportMenuItems(model: model, page: page, sharedFile: $sharedFile, cardPage: $cardPage)
                                Button("Delete Page", systemImage: "trash", role: .destructive) { model.delete(page) }
                            }
                        }
                    }
                    .padding(.horizontal)
                }
            }
            .padding(.vertical)
        }
        .background(Theme.chrome)
        // Say what this screen is (the notebook's pages) and where the back button goes.
        .navigationTitle("Pages")
        .navigationSubtitle(notebook.title)
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden()
        .searchable(text: $search, prompt: "Search titles and #tags")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button {
                    dismiss()
                } label: {
                    Label("Notebooks", systemImage: "chevron.backward")
                        .labelStyle(.titleAndIcon)
                }
                .accessibilityLabel("Back to Notebooks")
            }
            ToolbarItem(placement: .primaryAction) {
                Button("New Page", systemImage: "square.and.pencil") {
                    model.newPage(in: notebook)
                    onOpen()
                }
            }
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
    }
}

private struct GalleryTile: View {
    let page: Page
    let isCurrent: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            PageThumbnail(page: page)
                .aspectRatio(PageGeometry.size.width / PageGeometry.size.height, contentMode: .fit)
                .overlay {
                    if isCurrent {
                        RoundedRectangle(cornerRadius: 4)
                            .strokeBorder(Color.accentColor, lineWidth: 3)
                    }
                }
                .shadow(color: .black.opacity(0.1), radius: 3, y: 1)
            Text(page.title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.inkText)
                .lineLimit(2)
            Text(page.fieldDate.formatted(date: .abbreviated, time: .omitted))
                .font(.caption)
                .foregroundStyle(.secondary)
            if !page.tags.isEmpty {
                Text(page.tags.map { "#\($0)" }.joined(separator: " "))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityHint(isCurrent ? "Currently open" : "Opens this page")
    }
}
