import SwiftUI
import UIKit

enum ExportKind: String, CaseIterable, Identifiable {
    case pagePNG
    case spreadPNG
    case notebookPDF

    var id: String { rawValue }

    var title: String {
        switch self {
        case .pagePNG: "Share Page as Image"
        case .spreadPNG: "Share Both Pages as Image"
        case .notebookPDF: "Share Notebook as PDF"
        }
    }

    var symbol: String {
        switch self {
        case .pagePNG: "photo"
        case .spreadPNG: "book.pages"
        case .notebookPDF: "doc.richtext"
        }
    }
}

/// A file ready for the share sheet.
struct SharedFile: Identifiable {
    let url: URL
    var id: URL { url }
}

extension AppModel {
    /// Renders an export to a temporary file. Defaults to the open page and its notebook.
    func exportFile(_ kind: ExportKind, page: Page? = nil) -> SharedFile? {
        guard let page = page ?? currentPage else { return nil }
        if page.id == currentPage?.id { canvas.flush() }

        let url: URL?
        switch kind {
        case .pagePNG:
            url = try? ExportService.temporaryFile(data: ExportService.pagePNG(snapshot(page)), name: page.title, fileExtension: "png")
        case .spreadPNG:
            url = try? ExportService.temporaryFile(data: ExportService.spreadPNG(snapshot(page)), name: "\(page.title) spread", fileExtension: "png")
        case .notebookPDF:
            let notebook = page.notebook
            let pages = (notebook?.orderedPages ?? [page]).map { snapshot($0) }
            let title = notebook?.title ?? page.title
            url = try? ExportService.temporaryFile(data: ExportService.notebookPDF(title: title, pages: pages), name: title, fileExtension: "pdf")
        }
        return url.map(SharedFile.init)
    }

    /// Renders `page` as a card, as a PDF to print or a picture to send.
    func cardFile(page: Page, message: String, signature: String, asPDF: Bool) -> SharedFile? {
        if page.id == currentPage?.id { canvas.flush() }
        let card = snapshot(page)
        let url = asPDF
            ? try? ExportService.temporaryFile(data: ExportService.cardPDF(card, message: message, signature: signature),
                                               name: "\(page.title) card", fileExtension: "pdf")
            : try? ExportService.temporaryFile(data: ExportService.cardPNG(card, message: message, signature: signature),
                                               name: "\(page.title) card", fileExtension: "png")
        return url.map(SharedFile.init)
    }

    /// The page as it stands, with the open page's unsaved strokes.
    func snapshot(_ page: Page) -> ExportPage {
        ExportPage(page: page, imageStore: imageStore, liveDrawing: page.id == currentPage?.id ? canvas.drawing : nil)
    }
}

/// `UIActivityViewController` for a rendered file.
struct ShareSheet: UIViewControllerRepresentable {
    let file: SharedFile

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [file.url], applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

/// Menu section with the three export options, and making a card.
struct ExportMenuItems: View {
    let model: AppModel
    var page: Page?
    @Binding var sharedFile: SharedFile?
    @Binding var cardPage: Page?

    var body: some View {
        Section("Share") {
            ForEach(ExportKind.allCases) { kind in
                Button(kind.title, systemImage: kind.symbol) {
                    sharedFile = model.exportFile(kind, page: page)
                }
            }
            Button("Make a Card", systemImage: "envelope") {
                cardPage = page ?? model.currentPage
            }
        }
    }
}

/// Turns a page into a 5×7 card: the sketch on the front, a message on the back.
struct CardSheet: View {
    let model: AppModel
    let page: Page

    @Environment(\.dismiss) private var dismiss
    @AppStorage("cardSignature") private var signature = ""
    @State private var message = Holiday.cardMessage()
    @State private var asPDF = true
    @State private var sharedFile: SharedFile?
    @State private var preview: UIImage?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if let preview {
                        Image(uiImage: preview)
                            .resizable()
                            .scaledToFit()
                            .frame(maxHeight: 240)
                            .frame(maxWidth: .infinity)
                            .accessibilityLabel("Card preview")
                    }
                }
                Section("Inside") {
                    TextField("Message", text: $message, axis: .vertical)
                        .lineLimit(2...6)
                    TextField("Signed", text: $signature)
                        .textContentType(.name)
                }
                Section {
                    Picker("Make", selection: $asPDF) {
                        Text("PDF to Print").tag(true)
                        Text("Picture to Send").tag(false)
                    }
                    .pickerStyle(.segmented)
                } footer: {
                    Text(asPDF ? "Two 5×7 pages: the front and the back." : "The front and back side by side.")
                }
            }
            .navigationTitle("Make a Card")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Share") {
                        sharedFile = model.cardFile(page: page, message: message, signature: signature, asPDF: asPDF)
                    }
                }
            }
            .task(id: message + "\n" + signature) {
                // Wait for a pause in typing before drawing the card again.
                if preview != nil { try? await Task.sleep(for: .milliseconds(300)) }
                guard !Task.isCancelled else { return }
                let card = model.snapshot(page)
                preview = UIImage(data: ExportService.cardPNG(card, message: message, signature: signature, scale: 1))
            }
            .sheet(item: $sharedFile) { file in
                ShareSheet(file: file)
                    .presentationDetents([.medium, .large])
            }
        }
    }
}
