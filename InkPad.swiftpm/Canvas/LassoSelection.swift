import PencilKit
import SwiftUI
import UIKit

/// Notability-style lasso: circle ink to select it, then use the menu
/// (Style, Think, Copy as Text, Duplicate, Cut, Copy, Paste, Delete) or drag the
/// selection. Circling a PDF's printed text selects that text, to copy or
/// highlight. Replaces PencilKit's lasso, which cannot restyle strokes.
@MainActor
final class LassoSelection: NSObject, @preconcurrency UIEditMenuInteractionDelegate, UIGestureRecognizerDelegate {
    enum DashStyle: String, CaseIterable, Identifiable {
        case solid, dashed, dotted
        var id: Self { self }
    }

    private weak var host: NoteCanvasHostView?
    /// Called after the drawing changes, to save and refresh undo state.
    var onChange: (() -> Void)?
    /// Think: the selected writing (read with Vision) or PDF text, to turn
    /// into concepts, flashcards, questions or an explanation.
    /// The words, where they are, and the AI action chosen (a `ThinkMode` raw value).
    var onThink: ((String, CGRect, String) -> Void)?
    /// Remind Me: the selected writing as text, for a new reminder.
    var onRemind: ((String) -> Void)?
    /// Text from Area: a picture of the lassoed area (page and ink), and where it is.
    var onReadArea: ((UIImage, CGRect) -> Void)?
    /// Save as Sticker: the selected ink, moved to start at 0,0.
    var onSaveSticker: ((PKDrawing) -> Void)?
    /// Luxury tier: the selected ink as a rotatable 3D preview.
    var onTransformSketch: ((PKDrawing) -> Void)?
    /// Send to Notebook (books with a notebook beside them).
    var onSendArea: ((UIImage, CGRect) -> Void)?
    /// Make Editable Text: the handwriting became a text box, to edit it.
    var onMakeEditableText: ((TextBoxView) -> Void)?
    /// Add Comment: where the comment pin goes (canvas coordinates).
    var onAddComment: ((CGPoint) -> Void)?
    /// A lassoed area with no ink or PDF text in it (for example a scan).
    private var area: CGRect?

    private let overlay: SelectionOverlayView
    private(set) lazy var pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
    private(set) lazy var tap = UITapGestureRecognizer(target: self, action: #selector(handleTap(_:)))
    private lazy var menu = UIEditMenuInteraction(delegate: self)

    /// Strokes in the selection (solid; dashes are applied when committing).
    private var selected: [PKStroke] = []
    /// Everything else in the drawing.
    private var others: [PKStroke] = []
    /// PDF text inside the lasso.
    private var textHit: PDFTextHit?
    private var dash: DashStyle = .solid
    private var lassoPoints: [CGPoint] = []
    private var moveStart: CGPoint?
    private var drawingBeforeMove: PKDrawing?

    static let pasteboardType = "com.apple.drawing"

    init(host: NoteCanvasHostView, overlay: SelectionOverlayView) {
        self.host = host
        self.overlay = overlay
        super.init()
        pan.maximumNumberOfTouches = 1
        pan.delegate = self
        tap.delegate = self
        pan.isEnabled = false
        tap.isEnabled = false
        host.canvas.addGestureRecognizer(pan)
        host.canvas.addGestureRecognizer(tap)
        host.addInteraction(menu)
    }

    var hasSelection: Bool { !selected.isEmpty }
    private var hasTextSelection: Bool { textHit != nil }

    func setEnabled(_ enabled: Bool, pencilOnly: Bool) {
        pan.isEnabled = enabled
        tap.isEnabled = enabled
        let pencil = [NSNumber(value: UITouch.TouchType.pencil.rawValue)]
        let all = [UITouch.TouchType.direct, .pencil, .indirectPointer].map { NSNumber(value: $0.rawValue) }
        pan.allowedTouchTypes = pencilOnly ? pencil : all
        if !enabled { clearSelection() }
    }

    // MARK: Gestures

    @objc private func handlePan(_ gesture: UIPanGestureRecognizer) {
        let point = gesture.location(in: overlay)
        switch gesture.state {
        case .began:
            menu.dismissMenu()
            if hasSelection, selectionBounds.insetBy(dx: -16, dy: -16).contains(point) {
                beginMove(at: point)
            } else {
                clearSelection()
                lassoPoints = [point]
                overlay.showLasso(lassoPoints)
            }
        case .changed:
            if let moveStart {
                overlay.moveSnapshot(by: CGPoint(x: point.x - moveStart.x, y: point.y - moveStart.y))
            } else {
                lassoPoints.append(point)
                overlay.showLasso(lassoPoints)
            }
        case .ended:
            if let moveStart {
                endMove(by: CGPoint(x: point.x - moveStart.x, y: point.y - moveStart.y))
            } else {
                finishLasso()
            }
        default:
            if moveStart != nil { endMove(by: .zero) }
            overlay.showLasso([])
        }
    }

    @objc private func handleTap(_ gesture: UITapGestureRecognizer) {
        let point = gesture.location(in: overlay)
        if hasSelection || hasTextSelection, selectionBounds.contains(point) {
            presentMenu()
        } else {
            clearSelection()
            if UIPasteboard.general.contains(pasteboardTypes: [Self.pasteboardType]) {
                pastePoint = point
                presentMenu(at: point)
            }
        }
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        false
    }

    // MARK: Selecting

    private func finishLasso() {
        overlay.showLasso([])
        guard let host, lassoPoints.count > 4 else { return }
        let polygon = UIBezierPath()
        polygon.move(to: lassoPoints[0])
        lassoPoints.dropFirst().forEach { polygon.addLine(to: $0) }
        polygon.close()

        var inside: [PKStroke] = []
        var outside: [PKStroke] = []
        for stroke in host.canvas.drawing.strokes {
            let points = ShapeRecognizer.points(of: stroke)
            let hits = points.filter { polygon.contains($0) }.count
            if !points.isEmpty, Double(hits) / Double(points.count) >= 0.6 {
                inside.append(stroke)
            } else {
                outside.append(stroke)
            }
        }
        let hit = host.pdfText(in: polygon.bounds)
        lassoPoints = []
        guard !inside.isEmpty || hit != nil else {
            // Nothing to select: offer to read the area itself (scans, pictures).
            let bounds = polygon.bounds
            guard bounds.width > 24, bounds.height > 12 else { return }
            area = bounds
            overlay.showSelection(bounds)
            presentMenu(at: CGPoint(x: bounds.midX, y: bounds.minY))
            return
        }
        area = nil
        selected = inside
        others = outside
        textHit = hit
        dash = .solid
        overlay.showSelection(selectionBounds)
        presentMenu()
    }

    func clearSelection() {
        area = nil
        selected = []
        others = []
        textHit = nil
        overlay.showSelection(nil)
        menu.dismissMenu()
    }

    /// What dragging the selection carries: the ink, PDF text, and a picture.
    struct DragPayload {
        var drawing: PKDrawing?
        var text: String?
        var image: UIImage?
    }

    /// The selection under `point` (overlay coordinates), for dragging it
    /// to the note beside this one.
    func dragPayload(at point: CGPoint) -> DragPayload? {
        guard let host else { return nil }
        if hasSelection, selectionBounds.insetBy(dx: -16, dy: -16).contains(point) {
            let strokes = selected.flatMap { Self.dashed($0, style: dash) }
            let drawing = PKDrawing(strokes: strokes)
            let image = InkSnapshot.snapshot(of: drawing, from: drawing.bounds.insetBy(dx: -4, dy: -4), scale: 2)
            return DragPayload(drawing: drawing, text: nil, image: image)
        }
        if let textHit, selectionBounds.contains(point) {
            return DragPayload(drawing: nil, text: textHit.text, image: host.image(of: selectionBounds, scale: 2))
        }
        if let area, area.contains(point), let image = host.image(of: area, scale: 2) {
            return DragPayload(drawing: nil, text: nil, image: image)
        }
        return nil
    }

    /// Send to the Note Beside: the selected ink (split workspace).
    var onSendAcross: ((PKDrawing) -> Void)?

    private var selectionBounds: CGRect {
        let ink = selected.reduce(CGRect.null) { $0.union($1.renderBounds) }
        return (textHit?.lines ?? []).reduce(ink) { $0.union($1) }
    }

    // MARK: Moving

    private func beginMove(at point: CGPoint) {
        guard let host else { return }
        // Printed text stays where it is; only ink moves.
        textHit = nil
        moveStart = point
        drawingBeforeMove = host.canvas.drawing
        // Show the selection as an image while dragging; the canvas keeps the rest.
        let bounds = selectionBounds
        let image = InkSnapshot.snapshot(of: PKDrawing(strokes: selected), from: bounds, scale: (host.window?.screen.scale ?? 2) * host.canvas.zoomScale)
        host.canvas.drawing = PKDrawing(strokes: others)
        overlay.beginSnapshot(image, frame: bounds)
    }

    private func endMove(by offset: CGPoint) {
        guard let before = drawingBeforeMove else { return }
        moveStart = nil
        drawingBeforeMove = nil
        overlay.endSnapshot()
        let move = CGAffineTransform(translationX: offset.x, y: offset.y)
        selected = selected.map { stroke in
            var moved = stroke
            moved.transform = stroke.transform.concatenating(move)
            return moved
        }
        commit(replacing: before)
        presentMenu()
    }

    // MARK: Editing

    /// Puts the selection back into the drawing, with one undo step back to `before`.
    private func commit(replacing before: PKDrawing) {
        guard let host else { return }
        let after = PKDrawing(strokes: others + selected.flatMap { Self.dashed($0, style: dash) })
        host.canvas.drawing = after
        if let manager = host.canvas.undoManager {
            registerUndoStep(on: manager, target: host.canvas,
                undo: { [weak self, weak host] in
                    self?.clearSelection()
                    host?.canvas.drawing = before
                },
                redo: { [weak host] in host?.canvas.drawing = after })
        }
        overlay.showSelection(selectionBounds)
        onChange?()
    }

    private func edit(_ change: () -> Void) {
        guard let host else { return }
        let before = host.canvas.drawing
        change()
        commit(replacing: before)
    }

    var styleLevel: Int {
        let widths = selected.flatMap { $0.path.map(\.size.width) }.sorted()
        guard !widths.isEmpty else { return 5 }
        return WidthLevelBar.level(forWidth: widths[widths.count / 2], in: Self.widthRange)
    }

    var styleDash: DashStyle { dash }

    /// Widths offered for selected ink.
    static let widthRange: ClosedRange<CGFloat> = 1...30

    /// How big the selection is drawn, 1 = as drawn. Scaling uses the
    /// stroke's own transform, so the ink keeps its shape and pressure.
    var scaleLevel: Int {
        let factors = selected.map { Self.scaleFactor(of: $0) }
        guard let first = factors.first else { return 5 }
        return Self.scaleLevel(for: first)
    }

    private static func scaleFactor(of stroke: PKStroke) -> CGFloat {
        let transform = stroke.transform
        let sx = max(abs(transform.a), 0.01)
        let sy = max(abs(transform.d), 0.01)
        return (sx + sy) / 2
    }

    static func scaleLevel(for factor: CGFloat) -> Int {
        let raw = Int((factor * 5).rounded())
        return min(max(raw, 1), 9)
    }

    static func scaleFactor(forLevel level: Int) -> CGFloat {
        CGFloat(min(max(level, 1), 9)) / 5
    }

    /// Scales the selected ink about its own centre, so a snapped shape can
    /// be made bigger or smaller instead of staying fixed.
    func setScale(level: Int) {
        let target = Self.scaleFactor(forLevel: level)
        edit {
            selected = selected.map { stroke in
                let current = Self.scaleFactor(of: stroke)
                guard current > 0 else { return stroke }
                let factor = target / current
                let bounds = stroke.renderBounds
                let centre = CGPoint(x: bounds.midX, y: bounds.midY)
                let scale = CGAffineTransform(scaleX: factor, y: factor)
                let around = CGAffineTransform(translationX: centre.x, y: centre.y)
                    .concatenating(scale)
                    .concatenating(CGAffineTransform(translationX: -centre.x, y: -centre.y))
                var resized = stroke
                resized.transform = stroke.transform.concatenating(around)
                return resized
            }
        }
    }

    func setWidth(level: Int) {
        let target = WidthLevelBar.width(forLevel: level, in: Self.widthRange)
        edit {
            selected = selected.map { stroke in
                let widths = stroke.path.map(\.size.width).sorted()
                guard !widths.isEmpty, widths[widths.count / 2] > 0 else { return stroke }
                let factor = target / widths[widths.count / 2]
                let points = stroke.path.map { point in
                    PKStrokePoint(
                        location: point.location, timeOffset: point.timeOffset,
                        size: CGSize(width: point.size.width * factor, height: point.size.height * factor),
                        opacity: point.opacity, force: point.force, azimuth: point.azimuth, altitude: point.altitude
                    )
                }
                var resized = stroke
                resized.path = PKStrokePath(controlPoints: points, creationDate: stroke.path.creationDate)
                return resized
            }
        }
    }

    /// Recolors the selection; translucent ink (highlighter) keeps its transparency.
    func setColor(_ color: UIColor) {
        edit {
            selected = selected.map { stroke in
                var alpha: CGFloat = 1
                stroke.ink.color.getRed(nil, green: nil, blue: nil, alpha: &alpha)
                var recolored = stroke
                recolored.ink = PKInk(stroke.ink.inkType, color: color.withAlphaComponent(alpha))
                return recolored
            }
        }
    }

    /// Smooths the selected writing, levels its lines and evens word sizes.
    private func refineSelection() {
        let settings = HandwritingSettingsStore.shared.settings
        edit { selected = HandwritingRefiner.refine(selected, settings: settings) }
        presentMenu()
    }

    /// Reads the lassoed area as it looks (page and ink) with Vision.
    private func readArea(_ rect: CGRect) {
        guard let host, let image = host.image(of: rect) else { return }
        let target = rect
        clearSelection()
        onReadArea?(image, target)
    }

    private func sendArea(_ rect: CGRect) {
        guard let host, let image = host.image(of: rect) else { return }
        clearSelection()
        onSendArea?(image, rect)
    }

    func setDash(_ style: DashStyle) {
        edit { dash = style }
    }

    // MARK: Menu

    private var pastePoint: CGPoint?

    private func presentMenu() {
        let bounds = selectionBounds
        presentMenu(at: CGPoint(x: bounds.midX, y: bounds.minY))
    }

    private func presentMenu(at point: CGPoint) {
        guard let host else { return }
        let location = overlay.convert(point, to: host)
        menu.presentEditMenu(with: UIEditMenuConfiguration(identifier: nil, sourcePoint: location))
    }

    func editMenuInteraction(_ interaction: UIEditMenuInteraction, menuFor configuration: UIEditMenuConfiguration, suggestedActions: [UIMenuElement]) -> UIMenu? {
        var actions: [UIMenuElement] = []
        let readable = area ?? (hasSelection || hasTextSelection ? selectionBounds : nil)
        if let readable {
            actions.append(UIAction(title: "Text from Area", image: UIImage(systemName: "text.viewfinder")) { [weak self] _ in
                self?.readArea(readable)
            })
            if onSendArea != nil {
                actions.append(UIAction(title: "Send to Notebook", image: UIImage(systemName: "book.pages")) { [weak self] _ in
                    self?.sendArea(readable)
                })
            }
        }
        if hasTextSelection {
            actions += [
                UIAction(title: "Copy Text", image: UIImage(systemName: "doc.on.doc")) { [weak self] _ in self?.copyPDFText() },
                aiMenu(forInk: false),
                UIAction(title: "Highlight", image: UIImage(systemName: "highlighter")) { [weak self] _ in self?.highlightPDFText() },
            ]
        }
        if hasSelection {
            actions += [
                UIAction(title: "Style", image: UIImage(systemName: "paintpalette")) { [weak self] _ in self?.showStylePanel() },
                UIAction(title: "Refine", image: UIImage(systemName: "wand.and.stars")) { [weak self] _ in self?.refineSelection() },
                aiMenu(forInk: true),
                UIAction(title: "Remind Me", image: UIImage(systemName: "bell")) { [weak self] _ in
                    self?.readSelectedInk { text in self?.onRemind?(text) }
                },
                UIAction(title: "Copy as Text", image: UIImage(systemName: "text.viewfinder")) { [weak self] _ in self?.copyInkAsText() },
                UIAction(title: tr("Make Editable Text"), image: UIImage(systemName: "character.textbox")) { [weak self] _ in self?.makeEditableText() },
                UIAction(title: tr("Add Comment"), image: UIImage(systemName: "plus.bubble")) { [weak self] _ in self?.offerComment() },
                UIAction(title: "Save as Sticker", image: UIImage(systemName: "seal")) { [weak self] _ in self?.saveAsSticker() },
                UIAction(title: tr("Transform Sketch"), image: UIImage(systemName: "cube.transparent"),
                         attributes: onTransformSketch == nil ? .hidden : []) { [weak self] _ in self?.transformSketch() },
                UIAction(title: "Send to the Note Beside", image: UIImage(systemName: "rectangle.righthalf.inset.filled.arrow.right"),
                         attributes: onSendAcross == nil ? .hidden : []) { [weak self] _ in self?.sendAcross() },
                UIAction(title: "Duplicate", image: UIImage(systemName: "plus.square.on.square")) { [weak self] _ in self?.duplicateSelection() },
                UIAction(title: "Cut", image: UIImage(systemName: "scissors")) { [weak self] _ in self?.cutSelection() },
                UIAction(title: "Copy", image: UIImage(systemName: "doc.on.doc")) { [weak self] _ in self?.copySelection() },
            ]
        }
        if UIPasteboard.general.contains(pasteboardTypes: [Self.pasteboardType]) {
            actions.append(UIAction(title: "Paste", image: UIImage(systemName: "doc.on.clipboard")) { [weak self] _ in self?.pasteFromClipboard() })
        }
        if hasSelection {
            actions.append(UIAction(title: "Delete", image: UIImage(systemName: "trash"), attributes: .destructive) { [weak self] _ in self?.deleteSelection() })
        }
        return actions.isEmpty ? nil : UIMenu(children: actions)
    }

    func editMenuInteraction(_ interaction: UIEditMenuInteraction, targetRectFor configuration: UIEditMenuConfiguration) -> CGRect {
        guard let host, hasSelection || hasTextSelection else { return .null }
        return overlay.convert(selectionBounds, to: host)
    }

    // Not named copy(), cut() or delete(): NSObject and UIResponder already
    // define methods with those names, which makes calls ambiguous.
    private func copySelection() {
        UIPasteboard.general.setData(PKDrawing(strokes: selected).dataRepresentation(), forPasteboardType: Self.pasteboardType)
    }

    private func cutSelection() {
        copySelection()
        deleteSelection()
    }

    private func deleteSelection() {
        edit { selected = [] }
        clearSelection()
    }

    private func duplicateSelection() {
        let copies = Self.offset(selected, by: CGPoint(x: 24, y: 24))
        edit {
            others += selected.flatMap { Self.dashed($0, style: dash) }
            selected = copies
        }
        presentMenu()
    }

    private func pasteFromClipboard() {
        guard let host,
              let data = UIPasteboard.general.data(forPasteboardType: Self.pasteboardType),
              let pasted = try? PKDrawing(data: data), !pasted.strokes.isEmpty
        else { return }
        // Place the pasted ink where the menu was opened, or just offset from the original.
        let bounds = pasted.bounds
        let target = pastePoint ?? CGPoint(x: bounds.midX + 24, y: bounds.midY + 24)
        pastePoint = nil
        let strokes = Self.offset(pasted.strokes, by: CGPoint(x: target.x - bounds.midX, y: target.y - bounds.midY))
        if !hasSelection {
            others = host.canvas.drawing.strokes
        } else {
            others += selected.flatMap { Self.dashed($0, style: dash) }
        }
        dash = .solid
        edit { selected = strokes }
        presentMenu()
    }

    // MARK: Text

    private func copyPDFText() {
        guard let text = textHit?.text else { return }
        UIPasteboard.general.string = text
        clearSelection()
    }

    /// Highlighter ink over each selected line of the PDF, as one undo step.
    private func highlightPDFText() {
        guard let host, let lines = textHit?.lines, !lines.isEmpty else { return }
        let before = host.canvas.drawing
        let alpha = host.canvasController?.palette?.highlightAlpha ?? DrawingTool.highlighterOpacity
        let color = UIColor(red: 0.98, green: 0.92, blue: 0.25, alpha: alpha)
        var drawing = host.canvas.drawing
        drawing.strokes += lines.map { Self.highlight($0, color: color) }
        host.canvas.drawing = drawing
        host.canvas.undoManager?.registerUndo(withTarget: host.canvas) { [weak self] canvas in
            self?.clearSelection()
            canvas.drawing = before
        }
        clearSelection()
        onChange?()
    }

    private static func highlight(_ line: CGRect, color: UIColor) -> PKStroke {
        let height = max(line.height, 4)
        let start = line.minX + height / 2
        let end = max(line.maxX - height / 2, start + 1)
        func point(_ x: CGFloat) -> PKStrokePoint {
            PKStrokePoint(
                location: CGPoint(x: x, y: line.midY), timeOffset: 0,
                size: CGSize(width: height, height: height),
                opacity: 1, force: 1, azimuth: 0, altitude: .pi / 2
            )
        }
        var points: [PKStrokePoint] = []
        var x = start
        while x < end {
            points.append(point(x))
            x += 4
        }
        points.append(point(end))
        return PKStroke(ink: PKInk(.monoline, color: color), path: PKStrokePath(controlPoints: points, creationDate: Date()))
    }

    /// Reads the selected handwriting with Vision and copies it as text.
    private func sendAcross() {
        guard !selected.isEmpty else { return }
        onSendAcross?(PKDrawing(strokes: selected.flatMap { Self.dashed($0, style: dash) }))
    }

    private func saveAsSticker() {
        guard !selected.isEmpty else { return }
        let solid = selected.flatMap { Self.dashed($0, style: dash) }
        let bounds = solid.reduce(CGRect.null) { $0.union($1.renderBounds) }
        let move = CGAffineTransform(translationX: -bounds.minX, y: -bounds.minY)
        let moved: [PKStroke] = solid.map { stroke in
            var copy = stroke
            copy.transform = copy.transform.concatenating(move)
            return copy
        }
        onSaveSticker?(PKDrawing(strokes: moved))
    }

    private func transformSketch() {
        guard !selected.isEmpty else { return }
        onTransformSketch?(PKDrawing(strokes: selected))
    }

    private func copyInkAsText() {
        readSelectedInk { text in
            guard !text.isEmpty else {
                CommandCenter.shared.say(tr("Nothing was read from that writing. Write larger or clearer, then try again."))
                return
            }
            UIPasteboard.general.string = text
        }
    }

    /// Make Editable Text: reads the selected handwriting and turns it into a
    /// text box in its place, which can then be typed and edited.
    private func makeEditableText() {
        guard hasSelection else { return }
        let region = selectionBounds.insetBy(dx: -12, dy: -12)
        let strokes = selected
        // Dark ink on white reads best, and bigger is read better.
        let picture = InkSnapshot.forReading(of: PKDrawing(strokes: strokes), from: region)
        guard let image = picture.cgImage else { return }
        Task.detached(priority: .userInitiated) {
            let lines = InkOCR.handwritingLines(in: image, mappedTo: region)
            await MainActor.run { [weak self] in
                guard let self else { return }
                guard !lines.isEmpty else {
                    CommandCenter.shared.say(tr("Nothing was read from that writing. Write larger or clearer, then try again."))
                    return
                }
                self.replaceSelection(withLines: lines, at: region, strokes: strokes)
            }
        }
    }

    /// Add Comment: a comment pin anchored above the selection's top edge.
    private func offerComment() {
        guard hasSelection else { return }
        let bounds = selectionBounds
        clearSelection()
        onAddComment?(CGPoint(x: bounds.midX, y: bounds.minY - 24))
    }

    /// Replaces the selected ink with a text box of what was read from it.
    private func replaceSelection(withLines lines: [(text: String, rect: CGRect)], at region: CGRect, strokes: [PKStroke]) {
        guard let host, !lines.isEmpty, hasSelection, selected.count == strokes.count else { return }
        let keeping = others
        let text = lines.map(\.text).joined(separator: "\n")
        // A typed line as tall as the writing's middle line, so the page
        // looks the same once the ink is gone.
        let heights = lines.map(\.rect.height).sorted()
        let lineHeight = heights.isEmpty ? 20 : heights[heights.count / 2]
        let font = UIFont.systemFont(ofSize: min(max(lineHeight * 0.8, 12), 44))
        let writing = NSAttributedString(string: text, attributes: [
            .font: font,
            .foregroundColor: UIColor.black,
        ])
        let padding = TextBoxStyle.padding
        let frame = CGRect(
            x: region.minX - padding,
            y: region.minY - padding,
            width: max(region.width + padding * 2, TextBoxStyle.minimumWidth),
            height: region.height + padding * 2
        )
        let before = host.canvas.drawing
        host.canvas.drawing = PKDrawing(strokes: keeping)
        let box = host.elementLayer.addTextBox(writing, at: frame)
        if let manager = host.canvas.undoManager {
            registerUndoStep(on: manager, target: host.canvas,
                undo: { [weak host] in
                    host?.elementLayer.detach(box.id)
                    host?.canvas.drawing = before
                },
                redo: { [weak host] in
                    host?.canvas.drawing = PKDrawing(strokes: keeping)
                    host?.elementLayer.restore(box)
                })
        }
        clearSelection()
        onChange?()
        onMakeEditableText?(box)
    }

    private func thinkAboutInk(_ mode: String = "concepts") {
        let rect = selectionBounds
        readSelectedInk { [weak self] text in self?.onThink?(text, rect, mode) }
    }

    private func thinkAboutPDFText(_ mode: String = "concepts") {
        guard let text = textHit?.text else { return }
        onThink?(text, selectionBounds, mode)
    }

    /// The AI submenu: each action opens Think on that action.
    private func aiMenu(forInk: Bool) -> UIMenu {
        let items: [(String, String, String)] = [
            ("Explain", "lightbulb", "explain"),
            ("Translate", "character.bubble", "translate"),
            ("Math Steps", "function", "math"),
            ("Summarize", "text.alignleft", "summary"),
            ("Flashcards", "rectangle.on.rectangle", "flashcards"),
            ("Exam Questions", "questionmark.bubble", "questions"),
            ("Concepts", "point.3.connected.trianglepath.dotted", "concepts"),
        ]
        let actions: [UIAction] = items.map { item in
            UIAction(title: tr(item.0), image: UIImage(systemName: item.1)) { [weak self] _ in
                if forInk { self?.thinkAboutInk(item.2) } else { self?.thinkAboutPDFText(item.2) }
            }
        }
        return UIMenu(title: tr("AI"), image: UIImage(systemName: "sparkles"), children: actions)
    }

    /// Reads the selected handwriting with Vision, off the main thread.
    private func readSelectedInk(_ done: @escaping @MainActor (String) -> Void) {
        guard hasSelection else { return }
        let bounds = selected.reduce(CGRect.null) { $0.union($1.renderBounds) }.insetBy(dx: -12, dy: -12)
        let drawing = PKDrawing(strokes: selected)
        // Dark ink on white reads best, and bigger is read better.
        let picture = InkSnapshot.forReading(of: drawing, from: bounds)
        guard let image = picture.cgImage else { return }
        Task.detached(priority: .userInitiated) {
            let text = InkOCR.handwritingText(in: image)
            await MainActor.run { done(text) }
        }
    }

    // MARK: Style panel

    private func showStylePanel() {
        guard let host, var presenter = Self.viewController(for: host) else { return }
        while let presented = presenter.presentedViewController { presenter = presented }
        let panel = UIHostingController(rootView: SelectionStylePanel(selection: SelectionStyleModel(lasso: self)))
        panel.modalPresentationStyle = .popover
        panel.preferredContentSize = CGSize(width: 380, height: 420)
        if let popover = panel.popoverPresentationController {
            popover.sourceView = host
            popover.sourceRect = overlay.convert(selectionBounds, to: host)
            popover.permittedArrowDirections = [.up, .down]
        }
        presenter.present(panel, animated: true)
    }

    private static func viewController(for view: UIView) -> UIViewController? {
        var responder: UIResponder? = view
        while let next = responder?.next {
            if let controller = next as? UIViewController { return controller }
            responder = next
        }
        return nil
    }

    // MARK: Helpers

    private static func offset(_ strokes: [PKStroke], by offset: CGPoint) -> [PKStroke] {
        let move = CGAffineTransform(translationX: offset.x, y: offset.y)
        return strokes.map { stroke in
            var moved = stroke
            moved.transform = stroke.transform.concatenating(move)
            return moved
        }
    }

    /// Splits a stroke into dashes or dots (PencilKit has no dashed ink).
    static func dashed(_ stroke: PKStroke, style: DashStyle) -> [PKStroke] {
        guard style != .solid else { return [stroke] }
        let points = Array(stroke.path.interpolatedPoints(by: .distance(1.5)))
        guard points.count > 2 else { return [stroke] }
        let widths = points.map(\.size.width).sorted()
        let width = max(widths[widths.count / 2], 1)
        let on = style == .dashed ? width * 3.5 : 0.01
        let off = style == .dashed ? width * 2.5 : width * 2
        var pieces: [PKStroke] = []
        var current: [PKStrokePoint] = []
        var travelled: CGFloat = 0
        var previous = points[0].location
        for point in points {
            travelled += Math.distance(point.location.x - previous.x, point.location.y - previous.y)
            previous = point.location
            let phase = travelled.truncatingRemainder(dividingBy: on + off)
            if phase <= on {
                current.append(point)
            } else if !current.isEmpty {
                pieces.append(piece(current, of: stroke))
                current = []
            }
        }
        if !current.isEmpty { pieces.append(piece(current, of: stroke)) }
        return pieces
    }

    private static func piece(_ points: [PKStrokePoint], of stroke: PKStroke) -> PKStroke {
        // A single point would not render; repeat it to draw a round dot.
        let controlPoints = points.count == 1 ? [points[0], points[0]] : points
        return PKStroke(
            ink: stroke.ink,
            path: PKStrokePath(controlPoints: controlPoints, creationDate: stroke.path.creationDate),
            transform: stroke.transform
        )
    }
}

/// Draws the lasso line, the selection box, and the dragged selection.
final class SelectionOverlayView: UIView {
    private let lassoLayer = CAShapeLayer()
    private let selectionLayer = CAShapeLayer()
    private let snapshotView = UIImageView()
    private var snapshotOrigin: CGPoint = .zero

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = .clear
        for shape in [lassoLayer, selectionLayer] {
            shape.fillColor = UIColor.systemBlue.withAlphaComponent(0.06).cgColor
            shape.strokeColor = UIColor.systemBlue.cgColor
            shape.lineWidth = 1.5
            shape.lineDashPattern = [6, 4]
            layer.addSublayer(shape)
        }
        lassoLayer.fillColor = UIColor.clear.cgColor
        addSubview(snapshotView)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func showLasso(_ points: [CGPoint]) {
        let path = UIBezierPath()
        if let first = points.first {
            path.move(to: first)
            points.dropFirst().forEach { path.addLine(to: $0) }
        }
        lassoLayer.path = path.cgPath
    }

    func showSelection(_ rect: CGRect?) {
        selectionLayer.path = rect.map { UIBezierPath(roundedRect: $0.insetBy(dx: -8, dy: -8), cornerRadius: Theme.Radius.md).cgPath }
    }

    func beginSnapshot(_ image: UIImage, frame: CGRect) {
        snapshotView.image = image
        snapshotView.frame = frame
        snapshotOrigin = frame.origin
        snapshotView.isHidden = false
    }

    func moveSnapshot(by offset: CGPoint) {
        snapshotView.frame.origin = CGPoint(x: snapshotOrigin.x + offset.x, y: snapshotOrigin.y + offset.y)
        // Move the selection box with it, without animation.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        selectionLayer.setAffineTransform(CGAffineTransform(translationX: offset.x, y: offset.y))
        CATransaction.commit()
    }

    func endSnapshot() {
        snapshotView.isHidden = true
        snapshotView.image = nil
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        selectionLayer.setAffineTransform(.identity)
        CATransaction.commit()
    }
}

/// Live state for the Style panel.
@MainActor
final class SelectionStyleModel: ObservableObject {
    private weak var lasso: LassoSelection?
    @Published var level: Int { didSet { if level != oldValue { lasso?.setWidth(level: level) } } }
    @Published var scale: Int { didSet { if scale != oldValue { lasso?.setScale(level: scale) } } }
    @Published var dash: LassoSelection.DashStyle { didSet { if dash != oldValue { lasso?.setDash(dash) } } }

    init(lasso: LassoSelection) {
        self.lasso = lasso
        level = lasso.styleLevel
        scale = lasso.scaleLevel
        dash = lasso.styleDash
    }

    func setColor(_ color: Color) {
        lasso?.setColor(UIColor(color))
    }
}
