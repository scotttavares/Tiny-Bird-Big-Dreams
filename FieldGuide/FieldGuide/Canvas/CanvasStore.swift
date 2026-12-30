import Observation
import PencilKit
import SwiftUI
import UIKit

/// Owns everything about the canvas that must survive layout changes: the drawing, its
/// undo history, the selected tool, zoom and scroll position. The `PKCanvasView` is a view
/// of this state; posture changes move and resize that view but never replace this object.
@MainActor
@Observable
final class CanvasStore {
    enum ToolKind: String, CaseIterable, Identifiable, Sendable {
        case pen, pencil, marker, chalk, eraser

        var id: String { rawValue }

        var title: String {
            switch self {
            case .pen: "Pen"
            case .pencil: "Pencil"
            case .marker: "Marker"
            case .chalk: "Chalk"
            case .eraser: "Eraser"
            }
        }

        var symbol: String {
            switch self {
            case .pen: "pencil.tip"
            case .pencil: "pencil"
            case .marker: "highlighter"
            case .chalk: "scribble.variable"
            case .eraser: "eraser"
            }
        }

        var inkType: PKInkingTool.InkType? {
            switch self {
            case .pen: .pen
            case .pencil: .pencil
            case .marker: .marker
            // Crayon ink: grainy, dusty edges, like chalk on a board.
            case .chalk: .crayon
            case .eraser: nil
            }
        }
    }

    // MARK: Tool state

    var toolKind: ToolKind = .pen {
        didSet {
            applyTool()
            // Picking a tool means back to drawing.
            if isArranging { endArranging() }
        }
    }
    /// The selected ink. Starts on the first palette swatch.
    var inkColor: UIColor = InkSwatch.palette[0].uiColor {
        didSet { applyTool() }
    }
    /// Stroke width as a 0…1 fraction of the current ink's valid range.
    var widthFraction: Double = 0.25 {
        didSet { applyTool() }
    }
    var paperStyle: PaperStyle = .dotted {
        didSet {
            canvasView?.paperStyle = paperStyle
            if paperStyle != oldValue, !isLoading { onPaperStyleChange?(paperStyle) }
        }
    }
    var paperTint: PaperTint = .automatic {
        didSet {
            canvasView?.paperTint = paperTint
            if paperTint != oldValue, !isLoading { onPaperTintChange?(paperTint) }
        }
    }
    /// Tracing mode: the reference image shows at 30% under the canvas.
    var isTracing = false {
        didSet { canvasView?.updateTracing(image: referenceImage, visible: isTracing) }
    }
    var referenceImage: UIImage? {
        didSet { canvasView?.updateTracing(image: referenceImage, visible: isTracing) }
    }
    /// Stickers, photos and tape on the page, under the ink.
    var items: [PageItem] = [] {
        didSet {
            canvasView?.updateItems(items)
            revision += 1
        }
    }
    /// Arranging items: the page shows whole, and touches move items instead of drawing.
    private(set) var isArranging = false
    var selectedItemID: UUID?
    /// Read-only presentation (tent posture).
    var isReadOnly = false {
        didSet { canvasView?.isUserInteractionEnabled = !isReadOnly }
    }

    // MARK: Drawing state

    private(set) var drawing = PKDrawing()
    private(set) var canUndo = false
    private(set) var canRedo = false
    /// Bumped whenever the page's look changes, for live copies of it.
    private(set) var revision = 0
    /// A word saying what a finger shortcut just did, shown briefly over the page.
    private(set) var shortcutNote: String?
    /// True between a stroke's first touch and its end. Posture changes wait for it.
    private(set) var isDrawing = false
    /// The latest touches included a second finger, so they weren't a tap on the page edge.
    @ObservationIgnored var isMultiFingerTouch = false
    /// Changes that haven't been handed to `onPersist` yet.
    private(set) var hasUnsavedChanges = false
    private(set) var pageID: UUID?

    /// Zoom relative to "whole page fits", and the visible centre as a fraction of the page.
    /// Kept here so a new frame (posture change) can restore the same view of the page.
    /// Not observed: they change every scroll frame and only the canvas view reads them.
    @ObservationIgnored var zoomFactor: CGFloat = 1 {
        didSet {
            let zoomed = zoomFactor > 1.02
            if zoomed != isZoomed { isZoomed = zoomed }
        }
    }
    /// Zoomed in past the whole page. Observed, and only changes when crossing over.
    private(set) var isZoomed = false
    @ObservationIgnored var normalizedCenter = CGPoint(x: 0.5, y: 0.5)

    let undoManager = UndoManager()
    /// Earlier and undone versions of the drawing. `PKDrawing` shares its strokes, so these are cheap.
    @ObservationIgnored private var undoStack: [PKDrawing] = []
    @ObservationIgnored private var redoStack: [PKDrawing] = []
    @ObservationIgnored private var noteTask: Task<Void, Never>?
    private static let undoLimit = 100

    /// Called with the drawing to persist (debounced after strokes, immediately on `flush`).
    @ObservationIgnored var onPersist: ((UUID, PKDrawing) -> Void)?
    @ObservationIgnored var onPaperStyleChange: ((PaperStyle) -> Void)?
    @ObservationIgnored var onPaperTintChange: ((PaperTint) -> Void)?
    @ObservationIgnored var onItemsChange: (([PageItem]) -> Void)?
    /// A gesture on the canvas asked to turn the page by this many pages.
    @ObservationIgnored var onTurnPage: ((Int) -> Void)?
    @ObservationIgnored weak var canvasView: FieldCanvasView?

    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private var isLoading = false
    @ObservationIgnored private let autosaveDelay: Duration

    init(autosaveDelay: Duration = .milliseconds(600)) {
        self.autosaveDelay = autosaveDelay
    }

    // MARK: Loading pages

    /// Shows another page. Saves the current one first; resets undo and the view of the page.
    func load(pageID: UUID, drawingData: Data, paperStyle: PaperStyle, paperTint: PaperTint = .automatic,
              items: [PageItem] = [], referenceImage: UIImage?) {
        flush()
        isLoading = true
        defer { isLoading = false }

        self.pageID = pageID
        drawing = Self.decode(drawingData)
        revision += 1
        isArranging = false
        selectedItemID = nil
        self.items = items
        undoManager.removeAllActions()
        undoStack = []
        redoStack = []
        zoomFactor = 1
        normalizedCenter = CGPoint(x: 0.5, y: 0.5)
        self.paperStyle = paperStyle
        self.paperTint = paperTint
        self.referenceImage = referenceImage
        hasUnsavedChanges = false
        canvasView?.drawing = drawing
        canvasView?.restoreViewport()
        refreshUndoState()
    }

    // MARK: Canvas callbacks

    func attach(_ view: FieldCanvasView) {
        canvasView = view
        view.store = self
        if view.drawing != drawing {
            isLoading = true
            view.drawing = drawing
            isLoading = false
        }
        view.paperStyle = paperStyle
        view.paperTint = paperTint
        view.updateTracing(image: referenceImage, visible: isTracing)
        view.updateItems(items)
        view.isUserInteractionEnabled = !isReadOnly
        applyTool()
    }

    // MARK: Stickers and photos

    /// Puts `content` on top of the page, a little off centre and askew, and starts arranging it.
    /// Pass `point` to place it exactly (a drop).
    func add(_ content: PageItem.Content, width: CGFloat, tilt: Double = 0, at point: CGPoint? = nil) {
        let page = PageGeometry.size
        let item = PageItem(
            content: content,
            center: point ?? CGPoint(x: page.width / 2 + .random(in: -60...60), y: page.height / 2 + .random(in: -80...80)),
            width: width,
            rotation: tilt == 0 ? 0 : .random(in: -tilt...tilt),
            overInk: true,
            addedAt: .now
        )
        items.append(item)
        commitItems()
        beginArranging(selecting: item.id)
    }

    /// Resets the zoom so the whole page fits.
    func showWholePage() {
        zoomFactor = 1
        normalizedCenter = CGPoint(x: 0.5, y: 0.5)
        canvasView?.restoreViewport()
    }

    /// Moves the zoomed canvas to `point` (page coordinates).
    func centerView(on point: CGPoint) {
        let page = PageGeometry.size
        normalizedCenter = CGPoint(x: min(max(point.x / page.width, 0), 1), y: min(max(point.y / page.height, 0), 1))
        canvasView?.restoreViewport()
    }

    /// Sticks down a finished item, ready to be placed.
    func place(_ item: PageItem) {
        items.append(item)
        commitItems()
        beginArranging(selecting: item.id)
    }

    /// Shows the whole page so items can be moved where they'll stay.
    func beginArranging(selecting id: UUID? = nil) {
        showWholePage()
        selectedItemID = id
        isArranging = true
    }

    func endArranging() {
        isArranging = false
        selectedItemID = nil
    }

    /// The frontmost item at `point` (page coordinates).
    func item(at point: CGPoint) -> PageItem? {
        PageItem.stacked(items).last { $0.contains(point, size: PageItemArt.size(of: $0)) }
    }

    /// Live change while a gesture is under way; `commitItems` saves it.
    func update(_ item: PageItem) {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[index] = item
    }

    /// Where an item can move in the page's stack. The ink is one layer in it.
    enum StackMove {
        case front, forward, backward, back
    }

    /// Moves an item up or down the stack: past the next item, or across the ink.
    func move(_ id: UUID, _ move: StackMove) {
        var stack = layerStack
        guard let from = stack.firstIndex(where: { $0?.id == id }) else { return }
        let to = switch move {
        case .front: stack.count - 1
        case .forward: min(from + 1, stack.count - 1)
        case .backward: max(from - 1, 0)
        case .back: 0
        }
        guard to != from else { return }
        stack.insert(stack.remove(at: from), at: to)
        let ink = stack.firstIndex(where: { $0 == nil }) ?? 0
        items = stack.enumerated().compactMap { index, item -> PageItem? in
            guard var item else { return nil }
            item.overInk = index > ink
            return item
        }
        commitItems()
    }

    /// The page bottom to top, with `nil` standing for the ink.
    private var layerStack: [PageItem?] {
        var stack: [PageItem?] = items.filter { !$0.overInk }
        stack.append(nil)
        stack.append(contentsOf: items.filter(\.overInk).map { Optional($0) })
        return stack
    }

    /// Whether `move` would change anything for this item.
    func canMove(_ id: UUID, _ move: StackMove) -> Bool {
        let stack = layerStack
        guard let index = stack.firstIndex(where: { $0?.id == id }) else { return false }
        return switch move {
        case .front, .forward: index < stack.count - 1
        case .backward, .back: index > 0
        }
    }

    @discardableResult
    func removeItem(_ id: UUID) -> PageItem? {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return nil }
        let removed = items.remove(at: index)
        if selectedItemID == id { selectedItemID = nil }
        commitItems()
        return removed
    }

    func commitItems() {
        guard !isLoading else { return }
        onItemsChange?(items)
    }

    func drawingDidChange(_ newDrawing: PKDrawing) {
        guard !isLoading else { return }
        if newDrawing != drawing {
            undoStack.append(drawing)
            if undoStack.count > Self.undoLimit { undoStack.removeFirst() }
            redoStack = []
        }
        drawing = newDrawing
        revision += 1
        hasUnsavedChanges = true
        refreshUndoState()
        // Eraser and undo don't produce begin/end events; save them on the same debounce.
        if !isDrawing { scheduleSave() }
    }

    func strokeBegan() {
        isDrawing = true
        saveTask?.cancel()
    }

    func strokeEnded() {
        isDrawing = false
        scheduleSave()
    }

    // MARK: Undo

    @discardableResult
    func undo() -> Bool {
        guard let earlier = undoStack.popLast() else { return false }
        redoStack.append(drawing)
        restore(earlier)
        return true
    }

    @discardableResult
    func redo() -> Bool {
        guard let later = redoStack.popLast() else { return false }
        undoStack.append(drawing)
        restore(later)
        return true
    }

    /// Removes the last change for good: a mark left by a tap, which nobody meant to redo.
    func discardLastChange() {
        if undo() { redoStack.removeLast() }
        refreshUndoState()
    }

    /// Wipes the page's ink, as one step that can be undone.
    func clearDrawing() {
        guard !drawing.strokes.isEmpty else { return }
        undoStack.append(drawing)
        redoStack = []
        restore(PKDrawing())
    }

    private func restore(_ version: PKDrawing) {
        drawing = version
        revision += 1
        canvasView?.drawing = version
        hasUnsavedChanges = true
        refreshUndoState()
        scheduleSave()
    }

    func refreshUndoState() {
        canUndo = !undoStack.isEmpty
        canRedo = !redoStack.isEmpty
    }

    /// Shows `note` over the page for a moment.
    func announce(_ note: String, for seconds: Double = 1) {
        shortcutNote = note
        noteTask?.cancel()
        noteTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard let self, !Task.isCancelled else { return }
            self.shortcutNote = nil
        }
    }

    // MARK: Autosave

    private func scheduleSave() {
        saveTask?.cancel()
        let delay = autosaveDelay
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            self?.save()
        }
    }

    /// Persists immediately if anything changed. Called on page change and scene phase change.
    func flush() {
        saveTask?.cancel()
        saveTask = nil
        save()
    }

    private func save() {
        guard hasUnsavedChanges, let pageID else { return }
        hasUnsavedChanges = false
        onPersist?(pageID, drawing)
    }

    // MARK: Tools

    var currentTool: PKTool {
        guard let inkType = toolKind.inkType else {
            return PKEraserTool(.vector)
        }
        return PKInkingTool(inkType, color: inkColor, width: Self.width(for: inkType, fraction: widthFraction))
    }

    static func width(for inkType: PKInkingTool.InkType, fraction: Double) -> CGFloat {
        let range = inkType.validWidthRange
        let clamped = min(max(fraction, 0), 1)
        return range.lowerBound + (range.upperBound - range.lowerBound) * CGFloat(clamped)
    }

    private func applyTool() {
        canvasView?.tool = currentTool
    }

    // MARK: Persistence helpers

    static func encode(_ drawing: PKDrawing) -> Data {
        drawing.strokes.isEmpty ? Data() : drawing.dataRepresentation()
    }

    static func decode(_ data: Data) -> PKDrawing {
        guard !data.isEmpty, let drawing = try? PKDrawing(data: data) else { return PKDrawing() }
        return drawing
    }
}
