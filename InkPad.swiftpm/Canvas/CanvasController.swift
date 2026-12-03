import PencilKit
import SwiftUI

/// Registers a change that can be undone and redone.
///
/// Foundation's undo manager calls a registered closure only when undoing, so
/// the closure puts its inverse on the stack when it runs, and the inverse
/// puts the original back; the pair keeps alternating. `target` is the
/// long-lived object the change belongs to (the canvas, in practice): an
/// object made just for the call is freed together with its operation and
/// crashes the undo manager.
func registerUndoStep(on manager: UndoManager, target: NSObject, undo: @escaping () -> Void, redo: @escaping () -> Void) {
    manager.registerUndo(withTarget: target) { _ in
        undo()
        registerUndoStep(on: manager, target: target, undo: redo, redo: undo)
    }
}

/// Lets SwiftUI controls drive the UIKit canvas: tools, undo/redo, the
/// ruler, page navigation, text boxes and images.
@MainActor
final class CanvasController: NSObject, ObservableObject {
    enum Selection: Equatable {
        case text
        case image
        case sticky
        case comment
    }

    @Published private(set) var canUndo = false
    @Published private(set) var canRedo = false
    @Published private(set) var currentPage = 0
    @Published private(set) var pageCount = 1
    /// The part of the current page now on screen, as a fraction of the page (0...1).
    @Published private(set) var viewportOnPage: CGRect = .zero
    @Published private(set) var selection: Selection?
    /// Bumped after formatting changes so the toolbar re-reads the text state.
    @Published private(set) var formattingRevision = 0
    /// The direction the pages run in this open note, fixed while it is
    /// open (Settings › Scrolling Direction applies to the notes opened
    /// next).
    let axis: ScrollAxis = ScrollAxis.current
    @Published var isRulerActive = false {
        didSet { host?.canvas.isRulerActive = isRulerActive }
    }

    /// Called after every change to ink, text boxes or images.
    var onEdit: (() -> Void)?
    /// Called when ink from the open recording is tapped, with when it was written.
    var onInkTapped: ((Date) -> Void)?
    /// A touch began on this canvas (split workspace: this side is active).
    var onTouchBegan: (() -> Void)?
    /// A touch began, and whether it was Pencil (for auto-hiding chrome).
    var onPencilTouch: ((Bool) -> Void)?
    /// Something was dropped here that needs the editor (a picture to
    /// store, a note to open beside, a page to copy in).
    var onDrop: ((CanvasDrop, CGPoint) -> Void)?
    /// Lasso › Send to the Note Beside.
    var onSendAcross: ((PKDrawing) -> Void)? {
        didSet { host?.lasso.onSendAcross = onSendAcross }
    }
    /// Lasso › Save as Sticker: the selected ink.
    var onSaveSticker: ((PKDrawing) -> Void)?
    /// Lasso › Transform Sketch: selected ink as a rotatable preview.
    var onTransformSketch: ((PKDrawing) -> Void)? {
        didSet { host?.lasso.onTransformSketch = onTransformSketch }
    }
    /// A sticky note was tapped: open it.
    var onStickyTapped: ((UUID, StickyNote) -> Void)?
    var onCommentTapped: ((UUID, NoteComment) -> Void)?
    var onAddComment: ((CGPoint) -> Void)?
    /// A gesture's action the note editor handles (toolbar, reading mode,
    /// ⌘K, sticky notes).
    var onEditorAction: ((GestureAction) -> Void)?
    /// Lasso › Think: the selected writing as text, and where it is.
    var onThink: ((String, CGRect, String) -> Void)?
    /// Lasso › Remind Me: the selected writing as text.
    var onRemind: ((String) -> Void)?
    /// Lasso › Text from Area: a picture of the area and where it is.
    var onReadArea: ((UIImage, CGRect) -> Void)?
    /// Lasso › Send to Notebook: a picture of the area, and where it is.
    var onSendToNotebook: ((UIImage, CGRect) -> Void)? {
        didSet {
            guard onSendToNotebook != nil else {
                host?.lasso.onSendArea = nil
                return
            }
            host?.lasso.onSendArea = { [weak self] image, rect in self?.onSendToNotebook?(image, rect) }
        }
    }

    private weak var host: NoteCanvasHostView?
    weak var palette: ToolPalette?
    // Kept when the canvas goes away, so a final save still has the content.
    private var lastDrawing: PKDrawing?
    private var lastElements: [PageElement]?
    /// The drawing when the current touch began, to undo a snap.
    private var drawingAtTouch: PKDrawing?
    /// Set when a touch ends; the next added stroke is the one just drawn.
    private var expectsNewStroke = false
    private var isReplacingStroke = false
    /// Neon: set while a halo is inserted, so the change cannot loop, and
    /// when the stroke the last halo was made for was drawn.
    private var isAddingHalo = false
    private var neonHaloDate: Date?
    /// A touch is on the page right now (the eraser defers its bookkeeping
    /// until the touch lifts, so rubbing out feels immediate).
    private var isTouching = false
    /// The eraser removed ink during the current touch.
    private var didEraseDuringTouch = false
    /// The touch ended before PencilKit reported its erase.
    private var awaitsEraseAfterTouch = false
    /// Audio playback replay, kept so a new canvas view picks it up.
    private var replayInterval: DateInterval?
/// The drawing before the last refine, for revert support.
private var drawingBeforeRefine: PKDrawing?
/// Whether the review sheet is showing.
@State private var showingRefineReview = false
    private var replayNow = Date.distantPast
    /// The first stroke not yet leveled by Refine Handwriting.
    private var refineStart: Int?
    private var refineTask: Task<Void, Never>?
    /// Living Notes: the open note, and strokes not yet read for concepts.
    var livingNoteID: UUID?
    /// The note this canvas belongs to, and the firewall answer for it.
    /// Set by the editor so AI actions on selected text can be blocked.
    var aiNoteID: UUID?
    var mayUseAI: ((UUID, Bool) -> Bool)?
    /// Called with a concept key when a Living Notes bubble is tapped.
    var onConcept: ((String) -> Void)?
    private var livingStart: Int?
    private var livingTask: Task<Void, Never>?

    var drawing: PKDrawing? { host?.canvas.drawing ?? lastDrawing }
    var elements: [PageElement]? { host?.elementLayer.elements ?? lastElements }

    func attach(_ host: NoteCanvasHostView, palette: ToolPalette) {
        self.host = host
        self.palette = palette
        host.canvas.isRulerActive = isRulerActive
        host.canvas.undoManager?.levelsOfUndo = HandwritingSettingsStore.shared.undoLevels
        host.elementLayer.onChange = { [weak self] in self?.contentDidChange() }
        host.lasso.onChange = { [weak self] in self?.contentDidChange() }
        host.lasso.onThink = { [weak self] text, rect, mode in self?.onThink?(text, rect, mode) }
        host.lasso.onRemind = { [weak self] text in self?.onRemind?(text) }
        host.lasso.onMakeEditableText = { [weak self] box in self?.beginEditingTextBox(box) }
        host.lasso.onSaveSticker = { [weak self] drawing in self?.onSaveSticker?(drawing) }
        host.lasso.onTransformSketch = onTransformSketch
        host.lasso.onSendAcross = onSendAcross
        host.dropHandler.onDrop = { [weak self] drop, point in self?.receive(drop, at: point) }
        host.lasso.onReadArea = { [weak self] image, rect in self?.onReadArea?(image, rect) }
        if onSendToNotebook != nil {
            host.lasso.onSendArea = { [weak self] image, rect in self?.onSendToNotebook?(image, rect) }
        }
        // The canvas must start with the owner's pen already in hand and
        // with PencilKit's tap/selection gestures out of the way: a fresh
        // note otherwise takes its first strokes with the wrong tool and a
        // perceptible delay while PK decides whether the touch is a tap.
        applyTool()
        host.prepareForDrawing()
        host.canvas.becomeFirstResponder()
        host.elementLayer.onTextStateChange = { [weak self] in
            self?.formattingRevision += 1
        }
        host.elementLayer.onSelectionChange = { [weak self] view in
            self?.selection = Self.selection(of: view)
        }
        host.elementLayer.onStickyTap = { [weak self] view in
            self?.onStickyTapped?(view.id, view.note)
        }
        host.elementLayer.onCommentTap = { [weak self] view in
            self?.onCommentTapped?(view.id, view.comment)
        }
        host.lasso.onAddComment = { [weak self] point in self?.onAddComment?(point) }
        let holdTracker = StrokeHoldTracker()
        holdTracker.coordinateView = host.elementLayer
        holdTracker.onTouchBegan = { [weak self, weak host] in
            self?.onTouchBegan?()
            self?.drawingAtTouch = host?.canvas.drawing
            self?.refineTask?.cancel()
            self?.livingTask?.cancel()
            self?.expectsNewStroke = false
            self?.isTouching = true
            self?.didEraseDuringTouch = false
            self?.awaitsEraseAfterTouch = false
        }
        holdTracker.onPencilTouch = { [weak self] isPencil in self?.onPencilTouch?(isPencil) }
        holdTracker.onSample = { [weak host] points in
            host?.predictiveOverlay.update(points)
        }
        holdTracker.onHold = { [weak self] points in
            self?.snapHeldStroke(points)
        }
        holdTracker.onTouchEnded = { [weak self] in
            // PencilKit may add the stroke before or after this; handle both.
            guard let self else { return }
            self.isTouching = false
            host.predictiveOverlay.clear()
            self.expectsNewStroke = !self.evenOutNewStroke()
            self.straightenNewHighlight()
            self.sendNewHighlightUnderInk()
            // The eraser's deferred work: a highlighter-only erase puts the
            // pen ink back once the touch has lifted, and the note is saved.
            if self.palette?.tool == .eraser, self.palette?.eraseHighlighterOnly == true {
                self.restorePenInk()
            }
            self.eraseTouchEnded()
            self.host?.inkDidChange()
            self.refreshUndoState()
            self.onEdit?()
        }
        host.canvas.addGestureRecognizer(holdTracker)
        host.onInkTapped = { [weak self] date in self?.onInkTapped?(date) }
        host.onViewportChange = { [weak self] rect in self?.viewportDidChange(rect) }
        host.livingOverlay.onTap = { [weak self] key in self?.onConcept?(key) }
        if replayInterval != nil {
            host.setReplay(replayInterval, now: replayNow)
        }
        let pencilInteraction = UIPencilInteraction()
        pencilInteraction.delegate = self
        host.canvas.addInteraction(pencilInteraction)
        applyTool()
        DispatchQueue.main.async { [weak self] in
            self?.refreshUndoState()
        }
    }

    func detach(_ host: NoteCanvasHostView) {
        guard self.host === host else { return }
        lastDrawing = host.canvas.drawing
        lastElements = host.elementLayer.elements
        self.host = nil
    }

    func contentDidChange() {
        let finishedStroke = expectsNewStroke && !isReplacingStroke && evenOutNewStroke()
        if finishedStroke {
            expectsNewStroke = false
            addNeonHaloIfNeeded()
            straightenNewHighlight()
            sendNewHighlightUnderInk()
        }
        if palette?.tool == .eraser {
            if awaitsEraseAfterTouch {
                returnFromEraser()
            } else {
                didEraseDuringTouch = true
            }
            // Rubbing out must feel like the ink disappears under the pen.
            // Every extra pass rebuilds the whole drawing, so while the
            // eraser is still down only the cheap state refresh runs; the
            // rest happens once the touch lifts.
            if isTouching {
                refreshUndoState()
                return
            }
            if palette?.eraseHighlighterOnly == true {
                restorePenInk()
            }
        }
        host?.inkDidChange()
        refreshUndoState()
        onEdit?()
    }

    /// Neon: a soft, wider copy of the newest stroke underneath it, in the
    /// same colour. PencilKit has no stroke glow, so the halo is real ink:
    /// it exports, it zooms and it can be erased like the rest.
    private func addNeonHaloIfNeeded() {
        guard let host, let palette, !isReplacingStroke, palette.tool.isInking,
              palette.neonOn, palette.tool != .highlighter, !isAddingHalo,
              let last = host.canvas.drawing.strokes.last,
              last.path.creationDate != neonHaloDate
        else { return }
        let widths = last.path.map(\.size.width).sorted()
        guard let widest = widths.last, widest > 0 else { return }
        var points: [PKStrokePoint] = []
        points.reserveCapacity(last.path.count)
        for point in last.path {
            points.append(PKStrokePoint(
                location: point.location,
                timeOffset: point.timeOffset,
                size: CGSize(width: widest * 2.6, height: widest * 2.6),
                opacity: point.opacity * 0.16,
                force: point.force,
                azimuth: point.azimuth,
                altitude: point.altitude
            ))
        }
        let halo = PKStroke(
            ink: PKInk(last.ink.inkType, color: last.ink.color),
            path: PKStrokePath(controlPoints: points, creationDate: last.path.creationDate),
            transform: last.transform
        )
        isAddingHalo = true
        let before = host.canvas.drawing
        var drawing = before
        drawing.strokes.insert(halo, at: drawing.strokes.count - 1)
        host.canvas.drawing = drawing
        neonHaloDate = last.path.creationDate
        if let manager = host.canvas.undoManager {
            registerUndoStep(on: manager, target: host.canvas,
                undo: { [weak host] in host?.canvas.drawing = before },
                redo: { [weak host] in host?.canvas.drawing = drawing })
        }
        isAddingHalo = false
    }

    /// Reading Mode: the page can't be written on.
    @Published private(set) var isReading = false

    func setReading(_ reading: Bool) {
        guard reading != isReading else { return }
        isReading = reading
        applyTool()
    }

    func applyTool() {
        guard let host, let palette else { return }
        if isReading {
            host.setMode(.read)
            return
        }
        switch palette.tool {
        case .text: host.setMode(.text)
        case .lasso: host.setMode(.lasso)
        case .laser:
            host.laser.color = palette.style(for: .laser).selectedColor.uiColor
            host.laser.leavesTail = palette.laserLeavesTail
            host.setMode(.laser)
        default: host.setMode(.draw)
        }
        host.canvas.tool = palette.pkTool
    }

    // MARK: Eraser

    /// With "Highlighter Only" on, the eraser rubs out highlights and leaves
    /// every pen stroke as it was: the pen ink from before the touch is put
    /// back, under the remaining highlights.
    private func restorePenInk() {
        guard let palette, palette.eraseHighlighterOnly,
              let host = host, let before = drawingAtTouch
        else { return }
        let penInk = before.strokes.filter { !$0.isHighlighterInk }
        guard !penInk.isEmpty else { return }
        let drawing = host.canvas.drawing
        // Only work when some pen ink actually went missing.
        let penLeft = drawing.strokes.filter { !$0.isHighlighterInk }.count
        guard penLeft != penInk.count else { return }
        var restored = drawing
        let highlights = drawing.strokes.filter { $0.isHighlighterInk }
        restored.strokes = highlights + penInk
        isReplacingStroke = true
        host.canvas.drawing = restored
        isReplacingStroke = false
    }

    /// Notability's highlighter draws a straight, even line: on pencil lift
    /// the stroke is replaced by a line from where it started to where it
    /// ended, so a highlight follows the text and not the hand's wobble.
    private func straightenNewHighlight() {
        guard !isReplacingStroke,
              let host, let palette, palette.tool == .highlighter, palette.straightenHighlights,
              let stroke = host.canvas.drawing.strokes.last, stroke.isHighlighterInk
        else { return }
        let points = ShapeRecognizer.points(of: stroke)
        guard let first = points.first, let last = points.last else { return }
        let span = Math.distance(last.x - first.x, last.y - first.y)
        guard span > 10 else { return }
        // Already straight: nothing to do.
        guard ShapeRecognizer.straightnessDeviation(points) > 1 else { return }
        let width = palette.style(for: .highlighter).selectedWidth(for: .highlighter)
        let ink = PKInk(.monoline, color: stroke.ink.color)
        var clean = ShapeRecognizer.stroke(for: .polyline([first, last], closed: false), ink: ink, width: width)
        let controlPoints = Array(clean.path)
        clean.path = PKStrokePath(controlPoints: controlPoints, creationDate: stroke.path.creationDate)
        var drawing = host.canvas.drawing
        drawing.strokes[drawing.strokes.count - 1] = clean
        isReplacingStroke = true
        host.canvas.drawing = drawing
        isReplacingStroke = false
    }

    /// A highlight is drawn under the writing, as in Notability, so the
    /// letters it marks stay crisp.
    private func sendNewHighlightUnderInk() {
        guard !isReplacingStroke, let host, let palette, palette.tool == .highlighter else { return }
        let strokes = host.canvas.drawing.strokes
        guard let last = strokes.last, last.isHighlighterInk else { return }
        guard let firstPen = strokes.firstIndex(where: { !$0.isHighlighterInk }) else { return }
        guard firstPen < strokes.count - 1 else { return }
        var drawing = host.canvas.drawing
        drawing.strokes.removeLast()
        drawing.strokes.insert(last, at: firstPen)
        isReplacingStroke = true
        host.canvas.drawing = drawing
        isReplacingStroke = false
    }

    /// With "Back to Last Tool" on, returns to the previous tool once an erase
    /// is done. PencilKit may report the erase before or after the touch ends.
    private func eraseTouchEnded() {
        guard let palette, palette.tool == .eraser else { return }
        guard palette.returnsAfterErasing else { return }
        if didEraseDuringTouch {
            returnFromEraser()
        } else {
            awaitsEraseAfterTouch = true
            Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(300))
                self?.awaitsEraseAfterTouch = false
            }
        }
    }

    private func returnFromEraser() {
        didEraseDuringTouch = false
        awaitsEraseAfterTouch = false
        // Once PencilKit has finished with the touch.
        DispatchQueue.main.async { [weak self] in
            guard let self, let palette = self.palette, palette.tool == .eraser, palette.returnsAfterErasing else { return }
            palette.returnFromEraser()
            self.applyTool()
        }
    }

    // MARK: Undo

    func setUndoLevels(_ count: Int) {
        host?.canvas.undoManager?.levelsOfUndo = count
    }

    func undo() {
        host?.canvas.undoManager?.undo()
        refreshUndoState()
    }

    func redo() {
        host?.canvas.undoManager?.redo()
        refreshUndoState()
    }

    /// Publishes only real changes: every erase step and stroke calls this,
    /// and each publish re-renders the toolbar.
    func refreshUndoState() {
        let undo = host?.canvas.undoManager?.canUndo ?? false
        let redo = host?.canvas.undoManager?.canRedo ?? false
        if undo != canUndo { canUndo = undo }
        if redo != canRedo { canRedo = redo }
    }

    /// Called while the pencil rests at the end of a stroke: ends the stroke
    /// and puts a clean line or shape in its place, like Notability.
    private func snapHeldStroke(_ points: [CGPoint]) {
        guard let host, let palette, palette.snapsShapes, palette.tool.isInking,
              let before = drawingAtTouch, let tool = palette.pkTool as? PKInkingTool,
              let first = points.first, let last = points.last
        else { return }
        // Highlighting is silent, as in Notability: a highlight straightens
        // when the pen lifts (its own setting), so resting the pen does
        // nothing and no glow is drawn over the text.
        if palette.tool == .highlighter, palette.straightenHighlights { return }
        let shape: ShapeRecognizer.Shape
        if palette.tool == .highlighter {
            // Highlighting follows lines of text, so the highlighter always snaps straight.
            guard Math.distance(last.x - first.x, last.y - first.y) > 8 else { return }
            shape = .polyline([first, last], closed: false)
        } else {
            guard let recognized = ShapeRecognizer.recognize(points) else { return }
            shape = recognized
        }

        // Stop PencilKit's stroke; whether it keeps or drops it, ours replaces it.
        isReplacingStroke = true
        host.canvas.drawingGestureRecognizer.isEnabled = false
        host.canvas.drawingGestureRecognizer.isEnabled = true
        // Keep exactly the ink and width the writer just drew with: some
        // pens bake their colour, alpha or nib into the stroke itself, and
        // using the palette's ink instead made those shapes vanish.
        let drawn = host.canvas.drawing.strokes.last
        let ink: PKInk = drawn?.ink ?? tool.ink
        let drawnWidths = drawn?.path.map(\.size.width).sorted() ?? []
        let width = palette.tool.clampedWidth(
            drawnWidths.isEmpty ? tool.width : drawnWidths[drawnWidths.count / 2]
        )
        let opacity = drawn?.path.map(\.opacity).max() ?? 1
        DispatchQueue.main.async { [weak self, weak host] in
            guard let self, let host else { return }
            var snapped = before
            snapped.strokes.append(ShapeRecognizer.stroke(for: shape, ink: ink, width: width, opacity: opacity))
            host.canvas.drawing = snapped
            if let manager = host.canvas.undoManager {
                registerUndoStep(on: manager, target: host.canvas,
                    undo: { [weak host] in host?.canvas.drawing = before },
                    redo: { [weak host] in host?.canvas.drawing = snapped })
            }
            self.expectsNewStroke = false
            self.isReplacingStroke = false
            self.contentDidChange()
            self.sendNewHighlightUnderInk()
            // A light tap says the shape snapped. No glow box over the page:
            // it covered the shape the writer had just drawn.
            if self.palette?.tool != .highlighter {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            }
        }
    }

    /// With pressure turned off for the tool, gives the new stroke an even
    /// width. Returns `true` once the new stroke has been handled.
    @discardableResult
    private func evenOutNewStroke() -> Bool {
        guard let host, let palette, let before = drawingAtTouch,
              host.canvas.drawing.strokes.count == before.strokes.count + 1,
              let stroke = host.canvas.drawing.strokes.last
        else { return false }
        guard palette.tool.isInking else { return true }
        let settings = HandwritingSettingsStore.shared.settings
        let flattens = palette.style(for: palette.tool).ignoresPressure(for: palette.tool)
        let smooths = settings.smooths && palette.tool != .highlighter
        if palette.tool != .highlighter {
            noteStrokeForRefining(at: host.canvas.drawing.strokes.count - 1, settings: settings)
            noteStrokeForLiving(at: host.canvas.drawing.strokes.count - 1)
        }
        // Apple Notes quietly cleans simple shapes when the pencil lifts.
        // Do the same, but keep the original stroke time so audio replay and
        // the writing time-lapse still line up.
        if settings.notesLike,
           let tool = palette.pkTool as? PKInkingTool,
           let shape = ShapeRecognizer.recognize(ShapeRecognizer.points(of: stroke)) {
            var clean = ShapeRecognizer.stroke(
                for: shape, ink: tool.ink,
                width: palette.style(for: palette.tool).selectedWidth(for: palette.tool)
            )
            let points = Array(clean.path)
            clean.path = PKStrokePath(controlPoints: points, creationDate: stroke.path.creationDate)
            var shaped = host.canvas.drawing
            shaped.strokes[shaped.strokes.count - 1] = clean
            host.canvas.undoManager?.registerUndo(withTarget: host.canvas) { canvas in
                canvas.drawing = before
            }
            isReplacingStroke = true
            host.canvas.drawing = shaped
            if let manager = host.canvas.undoManager {
                registerUndoStep(on: manager, target: host.canvas,
                    undo: { [weak host] in host?.canvas.drawing = before },
                    redo: { [weak host] in host?.canvas.drawing = shaped })
            }
            isReplacingStroke = false
            return true
        }
        guard flattens || smooths || settings.notesLike else { return true }
        var replacement = stroke
        if flattens {
            replacement = ShapeRecognizer.withoutPressure(replacement, width: palette.style(for: palette.tool).selectedWidth(for: palette.tool))
        }
        if smooths || settings.notesLike {
            replacement = HandwritingRefiner.smooth(replacement, strength: settings.notesLike && !smooths ? 0.45 : settings.smoothStrength)
        }
        var even = host.canvas.drawing
        even.strokes[even.strokes.count - 1] = replacement
        isReplacingStroke = true
        host.canvas.drawing = even
        isReplacingStroke = false
        return true
    }

    // MARK: Refine Handwriting

    /// Remembers a new stroke, and levels its line once the writer pauses.
    private func noteStrokeForRefining(at index: Int, settings: HandwritingSettings) {
        guard settings.straightens || settings.evensSize else { return }
        if refineStart == nil || refineStart! > index { refineStart = index }
        refineTask?.cancel()
        refineTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(settings.pause))
            guard !Task.isCancelled else { return }
            self?.refinePendingLines()
        }
    }

    // MARK: Living Notes

    /// After a pause, reads the new writing and shows bubbles for concepts
    /// other notes also talk about.
    private func noteStrokeForLiving(at index: Int) {
        let living = LivingNotes.shared
        guard let noteID = livingNoteID, living.settings.isOn(for: noteID), living.settings.inkBubbles else { return }
        if livingStart == nil || livingStart! > index { livingStart = index }
        livingTask?.cancel()
        livingTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.8))
            guard !Task.isCancelled else { return }
            await self?.readForLiving(noteID: noteID)
        }
    }

    private func readForLiving(noteID: UUID) async {
        guard let host, let start = livingStart, start < host.canvas.drawing.strokes.count else { return }
        livingStart = nil
        let strokes = Array(host.canvas.drawing.strokes[start...])
        let bounds = strokes.reduce(CGRect.null) { $0.union($1.renderBounds) }
        let text = await Task.detached(priority: .utility) {
            MindSketchReader.readText(PKDrawing(strokes: strokes))
        }.value
        guard !text.isEmpty, !Task.isCancelled else { return }
        let concepts = LivingNotes.shared.knownConcepts(in: text, excluding: noteID).prefix(2)
        guard !concepts.isEmpty else { return }
        host.livingOverlay.show(concepts.map { ($0.key, $0.display, $0.otherNotes) }, at: CGPoint(x: bounds.maxX + 10, y: bounds.minY))
    }

    private func refinePendingLines() {
        guard let host, let start = refineStart else { return }
        refineStart = nil
        let drawing = host.canvas.drawing
        guard start < drawing.strokes.count else { return }
        
        // Save the drawing before refine for revert support
        drawingBeforeRefine = drawing
        
        let settings = HandwritingSettingsStore.shared.settings
        var strokes = drawing.strokes
        let fresh = Dictionary(uniqueKeysWithValues: (start..<strokes.count)
            .filter { strokes[$0].ink.inkType != .marker }
            .map { ($0, strokes[$0]) })
        var changed = false
        for line in HandwritingRefiner.lines(of: fresh) {
            let original = line.map { strokes[$0] }
            guard HandwritingRefiner.looksLikeWriting(original) else { continue }
            var refined = original
            if settings.straightens { refined = HandwritingRefiner.straighten(refined) }
            if settings.evensSize { refined = HandwritingRefiner.evenSize(refined) }
            for (index, (before, after)) in zip(line, zip(original, refined)) where before.transform != after.transform {
                strokes[index] = after
                changed = true
            }
        }
        guard changed else { return }
        var refined = drawing
        refined.strokes = strokes
        isReplacingStroke = true
        host.canvas.drawing = refined
        let restore = self.drawingBeforeRefine ?? drawing
        if let manager = host.canvas.undoManager {
            registerUndoStep(on: manager, target: host.canvas,
                undo: { [weak host] in host?.canvas.drawing = restore },
                redo: { [weak host] in host?.canvas.drawing = refined })
        }
        isReplacingStroke = false
        showingRefineReview = true
        contentDidChange()
    }

    // MARK: Audio replay

    /// Fades ink written during `recording` after `time` into it, until
    /// playback reaches it; `nil` shows all ink normally.
    func showReplay(of recording: AudioRecording?, at time: TimeInterval) {
        replayInterval = recording?.interval
        replayNow = recording.map { $0.startDate.addingTimeInterval(time) } ?? .distantPast
        host?.setReplay(replayInterval, now: replayNow)
    }

    // MARK: Pages

    func pageDidChange(current: Int, count: Int) {
        if current != currentPage { currentPage = current }
        if count != pageCount { pageCount = count }
    }

    /// Updates the viewport fraction of the current page; publishes only real changes.
    private func viewportDidChange(_ visible: CGRect) {
        guard let host, let rects = host.background?.layout.pageRects, rects.indices.contains(currentPage) else { return }
        let page = rects[currentPage]
        let clipped = visible.intersection(page)
        guard !clipped.isNull, page.width > 0, page.height > 0 else { return }
        let normalized = CGRect(
            x: (clipped.minX - page.minX) / page.width,
            y: (clipped.minY - page.minY) / page.height,
            width: clipped.width / page.width,
            height: clipped.height / page.height
        )
        let old = viewportOnPage
        if abs(old.minX - normalized.minX) < 0.005, abs(old.minY - normalized.minY) < 0.005,
           abs(old.width - normalized.width) < 0.005, abs(old.height - normalized.height) < 0.005 { return }
        viewportOnPage = normalized
    }

    func scrollToPage(_ index: Int) {
        host?.scrollToPage(index)
    }

    // MARK: Text boxes and images

    var selectedTextView: UITextView? {
        (host?.elementLayer.selected as? TextBoxView)?.textView
    }

    func formatText(_ change: (UITextView) -> Void) {
        guard let textView = selectedTextView else { return }
        change(textView)
        formattingRevision += 1
    }

    /// Shows the keyboard for the selected text box.
    func showKeyboard() {
        (host?.elementLayer.selected as? TextBoxView)?.showKeyboard()
        formattingRevision += 1
    }

    /// Switches text boxes between typing and writing with Apple Pencil.
    func toggleTextInputMode() {
        TextInputMode.toggle()
        if TextInputMode.current == .keyboard {
            (host?.elementLayer.selected as? TextBoxView)?.showKeyboard()
        }
        formattingRevision += 1
    }

    /// Rewrites the selected text box with the AI service: the selection
    /// when there is one, else the whole box. Nothing changes when the
    /// box is empty, the AI service is not set up, or the AI fails.
    func rewriteSelectedText(_ mode: AIRewriteMode) async {
        guard let box = host?.elementLayer.selected as? TextBoxView else { return }
        let textView = box.textView
        let full = textView.text ?? ""
        let fullRange = NSRange(location: 0, length: (full as NSString).length)
        let selection = textView.selectedRange
        let range = selection.length > 0 && NSMaxRange(selection) <= fullRange.length ? selection : fullRange
        let source = (full as NSString).substring(with: range).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !source.isEmpty else { return }
        if let problem = AISettings.shared.problem {
            CommandCenter.shared.say(trMessage(problem))
            return
        }
        guard let client = AISettings.shared.client() else {
            CommandCenter.shared.say(tr("Set up an AI service in Settings to use this."))
            return
        }
        if let noteID = aiNoteID, let allowed = mayUseAI, !allowed(noteID, client.kind.isOnDevice) {
            CommandCenter.shared.say(NoteTexts.firewallMessage(onDevice: client.kind.isOnDevice))
            return
        }
        let system = "You rewrite text. Return only the rewritten text, with no preamble, quotes, or explanation. Keep the original language unless asked to translate."
        do {
            let reply = try await client.complete(system: system, messages: [AIMessage(.user, mode.prompt(for: source))])
            let cleaned = reply.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cleaned.isEmpty else {
                CommandCenter.shared.say(tr("Couldn't rewrite the text."))
                return
            }
            // The text may have changed while the AI was working; replace
            // the selection when it is still valid, else the whole box.
            let currentLength = (textView.text ?? "").utf16.count
            let target = selection.length > 0 && NSMaxRange(selection) <= currentLength
                ? selection
                : NSRange(location: 0, length: currentLength)
            box.replaceText(in: target, with: cleaned)
            formattingRevision += 1
        } catch {
            CommandCenter.shared.say(trMessage(error.localizedDescription))
        }
    }

    func deleteSelectedElement() {
        host?.elementLayer.removeSelected()
    }

    // MARK: Element z-order and lock

    var selectedElementIsLocked: Bool { host?.elementLayer.isSelectedLocked ?? false }

    func bringSelectedElementForward() { host?.elementLayer.bringSelectedForward() }
    func sendSelectedElementBackward() { host?.elementLayer.sendSelectedBackward() }
    func bringSelectedElementToFront() { host?.elementLayer.bringSelectedToFront() }
    func sendSelectedElementToBack() { host?.elementLayer.sendSelectedToBack() }
    func toggleLockSelectedElement() {
        host?.elementLayer.toggleLockSelected()
        formattingRevision += 1
    }

    /// Moves ink and elements past `value` along the pages' direction by
    /// `delta` and removes what lies in `removing`, keeping content on its
    /// page when pages are inserted or deleted.
    func shiftContent(below value: CGFloat, by delta: CGFloat, removing: ClosedRange<CGFloat>?) {
        guard let host else { return }
        let axis = host.background?.layout.axis ?? .vertical
        let move: CGAffineTransform
        if axis == .vertical {
            move = CGAffineTransform(translationX: 0, y: delta)
        } else {
            move = CGAffineTransform(translationX: delta, y: 0)
        }
        var strokes: [PKStroke] = []
        for var stroke in host.canvas.drawing.strokes {
            let middle = axis.mid(of: stroke.renderBounds)
            if let removing, removing.contains(middle) { continue }
            if middle > value { stroke.transform = stroke.transform.concatenating(move) }
            strokes.append(stroke)
        }
        let before = host.canvas.drawing
        let shifted = PKDrawing(strokes: strokes)
        host.canvas.drawing = shifted
        // Keep the earlier undo steps: they still restore a valid drawing.
        if let manager = host.canvas.undoManager {
            registerUndoStep(on: manager, target: host.canvas,
                undo: { [weak host] in host?.canvas.drawing = before },
                redo: { [weak host] in host?.canvas.drawing = shifted })
        }
        host.elementLayer.shiftElements(below: value, by: delta, removing: removing)
        contentDidChange()
    }

    /// Moves ink and elements along the pages' direction; `offset` says how
    /// far content at a given position moves (used to reorder pages).
    func moveContent(by offset: (CGFloat) -> CGFloat) {
        guard let host else { return }
        let axis = host.background?.layout.axis ?? .vertical
        var strokes = host.canvas.drawing.strokes
        for index in strokes.indices {
            let delta = offset(axis.mid(of: strokes[index].renderBounds))
            guard delta != 0 else { continue }
            let move: CGAffineTransform
            if axis == .vertical {
                move = CGAffineTransform(translationX: 0, y: delta)
            } else {
                move = CGAffineTransform(translationX: delta, y: 0)
            }
            strokes[index].transform = strokes[index].transform.concatenating(move)
        }
        let before = host.canvas.drawing
        let moved = PKDrawing(strokes: strokes)
        host.canvas.drawing = moved
        if let manager = host.canvas.undoManager {
            registerUndoStep(on: manager, target: host.canvas,
                undo: { [weak host] in host?.canvas.drawing = before },
                redo: { [weak host] in host?.canvas.drawing = moved })
        }
        host.elementLayer.moveElements(by: offset)
        contentDidChange()
    }

    /// Copies the ink and elements on a page (`rect`, with half the gap
    /// around it) along the pages' direction by `delta`, for a duplicated
    /// page.
    func duplicateContent(in rect: CGRect, by delta: CGFloat) {
        guard let host else { return }
        let axis = host.background?.layout.axis ?? .vertical
        let gap = PageLayout.pageGap / 2
        let range = (axis.minCorner(of: rect) - gap)...(axis.maxCorner(of: rect) + gap)
        let move: CGAffineTransform
        if axis == .vertical {
            move = CGAffineTransform(translationX: 0, y: delta)
        } else {
            move = CGAffineTransform(translationX: delta, y: 0)
        }
        var strokes = host.canvas.drawing.strokes
        for var stroke in host.canvas.drawing.strokes where range.contains(axis.mid(of: stroke.renderBounds)) {
            stroke.transform = stroke.transform.concatenating(move)
            strokes.append(stroke)
        }
        let before = host.canvas.drawing
        let copied = PKDrawing(strokes: strokes)
        host.canvas.drawing = copied
        if let manager = host.canvas.undoManager {
            registerUndoStep(on: manager, target: host.canvas,
                undo: { [weak host] in host?.canvas.drawing = before },
                redo: { [weak host] in host?.canvas.drawing = copied })
        }
        let current = host.elementLayer.elements
        let copies: [PageElement] = current.filter { range.contains(axis.mid(of: $0.frame)) }.map { element in
            PageElement(
                id: UUID(),
                frame: element.frame.offsetBy(dx: axis == .vertical ? 0 : delta, dy: axis == .vertical ? delta : 0),
                content: element.content,
                isLocked: element.isLocked
            )
        }
        if !copies.isEmpty { host.elementLayer.load(current + copies) }
        contentDidChange()
    }

    private static func selection(of view: PageElementView?) -> Selection? {
        if view is TextBoxView { return .text }
        if view is ImageElementView { return .image }
        if view is StickyNoteView { return .sticky }
        if view is CommentPinView { return .comment }
        return nil
    }

    // MARK: Sticky notes

    /// A new sticky note in the middle of what is shown; returns its id.
    @discardableResult
    func addSticky(_ note: StickyNote = StickyNote(), at center: CGPoint? = nil) -> UUID? {
        guard let host else { return nil }
        return host.elementLayer.addSticky(note, centeredAt: center ?? host.visibleCenter).id
    }

    func updateSticky(_ id: UUID, with note: StickyNote) {
        host?.elementLayer.updateSticky(id, with: note)
    }

    func removeElement(_ id: UUID) {
        host?.elementLayer.removeElement(id)
    }

    // MARK: Comments

    /// A new comment pin in the middle of what is shown; returns its id.
    @discardableResult
    func addComment(_ comment: NoteComment = NoteComment(), at center: CGPoint? = nil) -> UUID? {
        guard let host else { return nil }
        return host.elementLayer.addComment(comment, centeredAt: center ?? host.visibleCenter).id
    }

    func updateComment(_ id: UUID, with comment: NoteComment) {
        host?.elementLayer.updateComment(id, with: comment)
    }

    /// Every comment pin in the note, with the page it is on. Open
    /// comments come before resolved ones, then oldest first.
    func comments(layout: PageLayout) -> [CommentItem] {
        let elements = self.elements ?? []
        let axis = layout.axis
        var result: [CommentItem] = []
        for element in elements {
            guard case let .comment(comment) = element.content else { continue }
            let middle = axis.mid(of: element.frame)
            let page = layout.pageRects.lastIndex { axis.minCorner(of: $0) - PageLayout.pageGap <= middle } ?? 0
            result.append(CommentItem(id: element.id, comment: comment, page: page))
        }
        return result.sorted {
            let first = $0.comment.isResolved ?? false
            let second = $1.comment.isResolved ?? false
            if first != second { return !first }
            return $0.comment.createdAt < $1.comment.createdAt
        }
    }

    /// Every sticky note in the note, with the page it is on.
    func stickies(layout: PageLayout) -> [StickyItem] {
        let elements = self.elements ?? []
        let axis = layout.axis
        var result: [StickyItem] = []
        for element in elements {
            guard case let .sticky(note) = element.content else { continue }
            let middle = axis.mid(of: element.frame) + (axis == .vertical ? 10 : 0)
            let page = layout.pageRects.lastIndex { axis.minCorner(of: $0) - PageLayout.pageGap <= middle } ?? 0
            result.append(StickyItem(id: element.id, note: note, page: page))
        }
        return result
    }

    /// The page a sticky note is on.
    func page(ofElement id: UUID, layout: PageLayout) -> Int {
        guard let element = (elements ?? []).first(where: { $0.id == id }) else { return currentPage }
        let axis = layout.axis
        let middle = axis.mid(of: element.frame) + (axis == .vertical ? 10 : 0)
        return layout.pageRects.lastIndex { axis.minCorner(of: $0) - PageLayout.pageGap <= middle } ?? currentPage
    }

    /// A drop: ink, text and sticky notes are placed here; pictures, notes
    /// and pages go to the editor.
    func receive(_ drop: CanvasDrop, at point: CGPoint) {
        guard let host else { return }
        switch drop {
        case let .ink(drawing):
            addInk(drawing, centeredAt: point)
        case let .text(text):
            let attributed = NSAttributedString(string: text, attributes: TextBoxStyle.defaultAttributes)
            host.elementLayer.addTextBox(attributed, below: CGRect(x: point.x - 160, y: point.y - 12, width: 320, height: 0))
        case let .sticky(note):
            host.elementLayer.addSticky(note, centeredAt: point)
        case .image, .note, .page:
            onDrop?(drop, point)
        }
    }

    /// Ink moved so its middle lands on `center` (or the middle of the view).
    func addInk(_ drawing: PKDrawing, centeredAt center: CGPoint? = nil) {
        guard let target = center ?? visibleCenter else { return }
        let bounds = drawing.bounds
        let move = CGAffineTransform(translationX: target.x - bounds.midX, y: target.y - bounds.midY)
        let strokes: [PKStroke] = drawing.strokes.map { stroke in
            var copy = stroke
            copy.transform = copy.transform.concatenating(move)
            return copy
        }
        addStrokes(strokes)
    }

    /// A stored picture placed at `center` (a drop), at most 300 points wide.
    func placeImage(file: String, image: UIImage, pixelSize: CGSize, at center: CGPoint) {
        guard let host else { return }
        let width: CGFloat = min(300, pixelSize.width / 2)
        let height: CGFloat = width * pixelSize.height / max(pixelSize.width, 1)
        host.elementLayer.addImage(file: file, image: image, size: CGSize(width: width, height: height), centeredAt: center)
    }

    /// Adds ink (in canvas coordinates) with an undo step.
    func addStrokes(_ strokes: [PKStroke]) {
        guard let host, !strokes.isEmpty else { return }
        let before = host.canvas.drawing
        var after = before
        after.strokes.append(contentsOf: strokes)
        host.canvas.drawing = after
        if let manager = host.canvas.undoManager {
            registerUndoStep(on: manager, target: host.canvas,
                undo: { [weak host] in host?.canvas.drawing = before },
                redo: { [weak host] in host?.canvas.drawing = after })
        }
        contentDidChange()
    }

    /// A picture of part of the page as it looks (for AI that reads pictures).
    func picture(of rect: CGRect) -> UIImage? {
        host?.image(of: rect.insetBy(dx: -10, dy: -10), scale: 2)
    }

    /// Lights up a part of the page for a moment (a cited paragraph).
    func flash(_ rect: CGRect) {
        host?.flash(rect)
    }

    /// The middle of what is shown, in canvas coordinates.
    var visibleCenter: CGPoint? { host?.visibleCenter }

    /// Places text (an AI answer) on the page below `rect`.
    func placeText(_ text: NSAttributedString, below rect: CGRect) {
        host?.elementLayer.addTextBox(text, below: rect)
    }

    func insertImage(file: String, image: UIImage, pixelSize: CGSize, caption: NSAttributedString? = nil) {
        guard let host else { return }
        palette?.select(.text)
        applyTool()
        let frame = host.elementLayer.addImage(file: file, image: image, pixelSize: pixelSize, centeredAt: host.visibleCenter)
        if let caption { host.elementLayer.addTextBox(caption, below: frame) }
    }

    /// A text box in the middle of what is shown.
    func placeTextInView(_ text: NSAttributedString) {
        guard let host else { return }
        let center = host.visibleCenter
        host.elementLayer.addTextBox(text, below: CGRect(x: center.x - 240, y: center.y - 60, width: 480, height: 0))
    }

    /// Lasso › Make Editable Text: switches to the Text tool and puts the
    /// caret in the new text box, so the writing can be edited.
    private func beginEditingTextBox(_ box: TextBoxView) {
        guard let host else { return }
        palette?.select(.text)
        applyTool()
        host.elementLayer.selectElement(box)
        box.textView.becomeFirstResponder()
    }
}

extension CanvasController: UIPencilInteractionDelegate {
    /// Apple Pencil (2nd generation / Pro) double-tap: the action chosen in
    /// Gestures, or the system setting.
    func pencilInteractionDidTap(_ interaction: UIPencilInteraction) {
        let action = GestureSettingsStore.shared.action(for: .pencilDoubleTap)
        guard action == .system else {
            if let text = perform(action) { host?.fingerGestures.showHUD(text) }
            return
        }
        switch UIPencilInteraction.preferredTapAction {
        case .switchEraser, .switchPrevious:
            palette?.toggleEraser()
            applyTool()
        default:
            break
        }
    }
}

extension CanvasController {
    /// Does what a gesture is set to do. Returns the label to show.
    func perform(_ action: GestureAction) -> String? {
        if action.isEditorAction {
            onEditorAction?(action)
            return action == .commandPalette || action == .addSticky ? nil : tr(action.title)
        }
        switch action {
        case .system, .none:
            return nil
        case .undo:
            refreshUndoState()
            guard canUndo else { return tr("Nothing to Undo") }
            undo()
            return "\u{21BA}  " + tr("Undo")
        case .redo:
            refreshUndoState()
            guard canRedo else { return tr("Nothing to Redo") }
            redo()
            return "\u{21BB}  " + tr("Redo")
        case .toggleEraser:
            return switchTool { $0.toggle(.eraser) }
        case .toggleLasso:
            return switchTool { $0.toggle(.lasso) }
        case .toggleHighlighter:
            return switchTool { $0.toggle(.highlighter) }
        case .previousTool:
            return switchTool { $0.switchToPrevious() }
        case .nextPage:
            guard currentPage + 1 < pageCount else { return tr("Last Page") }
            scrollToPage(currentPage + 1)
            return nil
        case .previousPage:
            guard currentPage > 0 else { return tr("First Page") }
            scrollToPage(currentPage - 1)
            return nil
        case .toggleToolbar, .readingMode, .commandPalette, .addSticky:
            return nil
        }
    }

    private func switchTool(_ change: (ToolPalette) -> Void) -> String? {
        guard let palette else { return nil }
        change(palette)
        applyTool()
        return tr(palette.tool.title)
    }
}
