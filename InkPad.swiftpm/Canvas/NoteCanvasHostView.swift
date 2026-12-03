import PencilKit
import SwiftUI
import UIKit

/// Stacks three layers that zoom and scroll together:
/// page background (bottom), text boxes and images, and a transparent
/// PencilKit canvas (top), which owns scrolling and zooming. During audio
/// playback a replay canvas sits above the ink (see `InkReplay`).
///
/// The background and elements are siblings behind the canvas rather than
/// canvas subviews: PencilKit paints its own background over anything
/// inserted beneath its ink. They follow the canvas's zoom and scroll instead.
final class NoteCanvasHostView: UIView {
    let canvas = PKCanvasView()
    let elementLayer = ElementLayerView()
    /// Above the ink: the lasso line and selection box.
    let selectionOverlay = SelectionOverlayView()
    /// Living Notes bubbles next to handwriting.
    let livingOverlay = LivingInkOverlay()
    private(set) var lasso: LassoSelection!
    /// Above everything, in screen coordinates: the laser pointer's trail.
    private let laserOverlay = LaserOverlayView()
    private(set) var laser: LaserPointer!
    private var replay: InkReplay!
    private var savedPanTouchTypes: [NSNumber]?
    private var savedPanMinimumTouches = 1
    private let pageBackground = PageBackgroundView()
    let predictiveOverlay = PredictiveInkOverlay()
    private(set) var background: NoteBackground?
    private var fitScale: CGFloat = 0
    private lazy var textTap = UITapGestureRecognizer(target: self, action: #selector(handleTextTap(_:)))
    /// During playback, a finger tap on ink plays from when it was written.
    private lazy var seekTap = UITapGestureRecognizer(target: self, action: #selector(handleSeekTap(_:)))
    private var suspendedRecognizers: [UIGestureRecognizer] = []
    /// Two-finger tap to undo, three-finger tap to redo.
    let fingerGestures = FingerGestures()
    /// Opens a sticky note tapped outside the Text tool (finger, or the
    /// pencil while it isn't drawing).
    private lazy var stickyTap = UITapGestureRecognizer(target: self, action: #selector(handleStickyTap(_:)))
    private let stickyTapDelegate = StickyTapDelegate()
    /// Drops from the note beside (ink, pictures, text, notes, pages).
    let dropHandler = CanvasDropHandler()
    /// Dragging the lasso selection or an element out.
    let dragSource = CanvasDragSource()
    private lazy var dragInteraction = UIDragInteraction(delegate: dragSource)

    /// Reports the page in the middle of the screen and the page count.
    var onVisiblePageChange: ((_ current: Int, _ count: Int) -> Void)?
    /// Reports the part of the page content now on screen (canvas coordinates).
    var onViewportChange: ((CGRect) -> Void)?

    /// Returns keyboard shortcuts for common actions when a hardware keyboard is connected.
    override var keyCommands: [UIKeyCommand]? {
        guard canvasController != nil else { return nil }
        return [
            // Undo
            UIKeyCommand(input: "z", modifierFlags: .command, action: #selector(undo)),
            // Redo
            UIKeyCommand(input: "z", modifierFlags: .shift, action: #selector(redo)),
            // Bring Forward
            UIKeyCommand(input: "]", modifierFlags: .command, action: #selector(bringForward)),
            // Send Backward
            UIKeyCommand(input: "[", modifierFlags: .command, action: #selector(sendBackward)),
            // Lock Element
            UIKeyCommand(input: "l", modifierFlags: .shift, action: #selector(toggleLock)),
            // Delete Selected
            UIKeyCommand(input: "delete", modifierFlags: [], action: #selector(deleteSelected)),
        ]
    }

    /// Returns keyboard shortcuts for common actions when a hardware keyboard is connected.

    override init(frame: CGRect) {
        super.init(frame: frame)
        // Ink colors keep their light-mode form on every paper.
        overrideUserInterfaceStyle = .light
        backgroundColor = UIColor(white: 0.88, alpha: 1)

        canvas.backgroundColor = .clear
        canvas.isOpaque = false
        canvas.alwaysBounceVertical = true
        textTap.isEnabled = false
        canvas.addGestureRecognizer(textTap)
        seekTap.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.direct.rawValue)]
        seekTap.isEnabled = false
        canvas.addGestureRecognizer(seekTap)

        replay = InkReplay(canvas: canvas)
        addSubview(pageBackground)
        addSubview(elementLayer)
        addSubview(canvas)
        addSubview(predictiveOverlay)
        addSubview(replay.mirror)
        addSubview(selectionOverlay)
        addSubview(livingOverlay)
        lasso = LassoSelection(host: self, overlay: selectionOverlay)
        laserOverlay.frame = bounds
        laserOverlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(laserOverlay)
        laser = LaserPointer(gestureView: canvas, overlay: laserOverlay)
        fingerGestures.install(on: canvas, hudHost: self)
        stickyTapDelegate.host = self
        stickyTap.delegate = stickyTapDelegate
        dropHandler.host = self
        dragSource.host = self
        addInteraction(UIDropInteraction(delegate: dropHandler))
        dragInteraction.isEnabled = false
        addInteraction(dragInteraction)
        stickyTap.cancelsTouchesInView = true
        canvas.addGestureRecognizer(stickyTap)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// A picture of part of the canvas as it looks: page (PDF or paper) and ink.
    func image(of rect: CGRect, scale: CGFloat = 2.5) -> UIImage? {
        guard let background, rect.width > 1, rect.height > 1 else { return nil }
        let drawing = canvas.drawing
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = true
        return UIGraphicsImageRenderer(size: rect.size, format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: rect.size))
            let cg = context.cgContext
            cg.translateBy(x: -rect.minX, y: -rect.minY)
            for (index, pageRect) in background.layout.pageRects.enumerated() where pageRect.intersects(rect) {
                background.drawPage(at: index, in: cg)
            }
            let ink = InkSnapshot.snapshot(of: drawing, from: rect, scale: scale)
            ink.draw(in: rect)
        }
    }

    /// PDF text under `rect`, in canvas coordinates.
    func pdfText(in rect: CGRect) -> PDFTextHit? {
        background?.pdfText(in: rect)
    }

    func configure(_ background: NoteBackground) {
        guard background != self.background else { return }
        self.background = background
        elementLayer.axis = background.layout.axis
        canvas.alwaysBounceVertical = background.layout.axis == .vertical
        canvas.alwaysBounceHorizontal = background.layout.axis == .horizontal
        pageBackground.configure(background)
        updateZoomGeometry()
    }

    enum Mode {
        /// The pencil draws ink.
        case draw
        /// The pencil and fingers edit text boxes and images.
        case text
        /// The pencil (or a finger, with finger drawing on) draws a lasso
        /// selection; scrolling moves to fingers (or two fingers).
        case lasso
        /// The pencil (or a finger, with finger drawing on) points with a
        /// fading laser; scrolling moves to fingers (or two fingers).
        case laser
        /// Reading: nothing draws or edits; fingers and the pencil scroll.
        case read
    }

    private(set) var mode: Mode = .draw

    /// Switches between drawing, text and lasso.
    ///
    /// Outside drawing, PencilKit's own taps (its Select All / Paste / Insert
    /// Space menu) are switched off; otherwise they show that menu and delay
    /// our own gestures. Scrolling, zooming and our gestures stay active.
    func setMode(_ newMode: Mode) {
        guard newMode != mode else {
            if mode == .lasso || mode == .laser { applyLassoTouches() }
            return
        }

        // Leave the old mode.
        switch mode {
        case .text:
            elementLayer.isInteractive = false
            textTap.isEnabled = false
        case .lasso, .laser:
            if let savedPanTouchTypes { canvas.panGestureRecognizer.allowedTouchTypes = savedPanTouchTypes }
            canvas.panGestureRecognizer.minimumNumberOfTouches = savedPanMinimumTouches
            lasso.setEnabled(false, pencilOnly: canvas.drawingPolicy == .pencilOnly)
            laser.setEnabled(false, pencilOnly: canvas.drawingPolicy == .pencilOnly)
        case .draw, .read:
            break
        }

        // Suspend PencilKit's gestures when leaving drawing, restore them when returning.
        if mode == .draw {
            let kept: [UIGestureRecognizer] = [
                canvas.panGestureRecognizer, canvas.drawingGestureRecognizer, textTap, seekTap, lasso.pan, lasso.tap,
                laser.press,
            ] + [canvas.pinchGestureRecognizer].compactMap { $0 }
            suspendedRecognizers = Self.gestureRecognizers(in: canvas).filter { recognizer in
                recognizer.isEnabled && !kept.contains { $0 === recognizer }
            }
            suspendedRecognizers.forEach { $0.isEnabled = false }
        } else if newMode == .draw {
            suspendedRecognizers.forEach { $0.isEnabled = true }
            suspendedRecognizers = []
        }

        // Enter the new mode.
        mode = newMode
        switch newMode {
        case .text:
            elementLayer.isInteractive = true
            textTap.isEnabled = true
        case .lasso, .laser:
            savedPanTouchTypes = canvas.panGestureRecognizer.allowedTouchTypes
            savedPanMinimumTouches = canvas.panGestureRecognizer.minimumNumberOfTouches
            applyLassoTouches()
        case .draw, .read:
            break
        }
        canvas.drawingGestureRecognizer.isEnabled = newMode == .draw
        // Press and hold to drag the selection or an element to the note beside.
        dragInteraction.isEnabled = newMode == .lasso || newMode == .text
        updateSeekTap()
    }

    /// A fresh note starts in draw mode without a mode switch, so PencilKit's
    /// extra tap/selection gestures stay live and swallow the first pen
    /// touches. Put the canvas in the same state as after a tool change.
    func prepareForDrawing() {
        guard mode == .draw else { return }
        mode = .read
        setMode(.draw)
    }

    /// Re-applies lasso touch settings after "Draw with Finger" changes.
    func refreshLassoMode() {
        if mode == .lasso || mode == .laser { applyLassoTouches() }
        updateSeekTap()
    }

    private func applyLassoTouches() {
        let pencilOnly = canvas.drawingPolicy == .pencilOnly
        canvas.panGestureRecognizer.allowedTouchTypes = pencilOnly
            ? [NSNumber(value: UITouch.TouchType.direct.rawValue)]
            : (savedPanTouchTypes ?? canvas.panGestureRecognizer.allowedTouchTypes)
        canvas.panGestureRecognizer.minimumNumberOfTouches = pencilOnly ? 1 : 2
        lasso.setEnabled(mode == .lasso, pencilOnly: pencilOnly)
        laser.setEnabled(mode == .laser, pencilOnly: pencilOnly)
    }

    private static func gestureRecognizers(in view: UIView) -> [UIGestureRecognizer] {
        (view.gestureRecognizers ?? []) + view.subviews.flatMap { gestureRecognizers(in: $0) }
    }

    // Elements are below the canvas, so route touches to them in text mode.
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        if elementLayer.isInteractive,
           let hit = elementLayer.hitTest(convert(point, to: elementLayer), with: event) {
            return hit
        }
        return super.hitTest(point, with: event)
    }

    @objc private func handleStickyTap(_ gesture: UITapGestureRecognizer) {
        guard let view = elementLayer.sticky(at: gesture.location(in: elementLayer)) else {
            if let pin = elementLayer.comment(at: gesture.location(in: elementLayer)) {
                pin.handleTap()
            }
            return
        }
        elementLayer.onStickyTap?(view)
    }

    @objc private func handleTextTap(_ gesture: UITapGestureRecognizer) {
        if elementLayer.selected != nil {
            elementLayer.endEditing(true)
            elementLayer.selectElement(nil)
            return
        }
        let point = gesture.location(in: elementLayer)
        guard let rects = background?.layout.pageRects, rects.contains(where: { $0.contains(point) }) else { return }
        elementLayer.addTextBox(at: point)
    }

    // MARK: Layout

    override func layoutSubviews() {
        super.layoutSubviews()
        // On rotation UIKit lays out inside its rotation animation. Animating the
        // page layers while PencilKit redraws at the new zoom makes the page
        // wobble, so everything is placed at its final position at once.
        UIView.performWithoutAnimation {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            relayout()
            CATransaction.commit()
        }
    }

    private func relayout() {
        let newFitScale = bounds.width / PageLayout.pageWidth
        guard newFitScale > 0, abs(newFitScale - fitScale) > 0.0001 else {
            if canvas.frame != bounds { canvas.frame = bounds }
            updateZoomGeometry()
            return
        }
        // The point of the page in the middle of the screen, in canvas coordinates.
        let oldZoom = canvas.zoomScale
        let anchor = CGPoint(
            x: (canvas.contentOffset.x + canvas.bounds.width / 2) / max(oldZoom, 0.0001),
            y: (canvas.contentOffset.y + canvas.bounds.height / 2) / max(oldZoom, 0.0001)
        )
        let hadContent = fitScale != 0

        canvas.frame = bounds
        // Keep "fit to width" across rotation unless the user zoomed in.
        let wasFitted = !hadContent || abs(oldZoom - fitScale) < 0.0001
        fitScale = newFitScale
        canvas.minimumZoomScale = newFitScale
        canvas.maximumZoomScale = newFitScale * 5
        if wasFitted || canvas.zoomScale < newFitScale {
            canvas.zoomScale = newFitScale
        }
        updateZoomGeometry()
        if hadContent {
            keepVisible(anchor)
        }
        zoomDidEnd()
    }

    /// Scrolls so `point` (canvas coordinates) is in the middle of the screen,
    /// within the content.
    private func keepVisible(_ point: CGPoint) {
        let zoom = canvas.zoomScale
        let inset = canvas.adjustedContentInset
        let size = canvas.contentSize
        let visible = canvas.bounds.size
        let maxX = max(size.width + inset.right - visible.width, -inset.left)
        let maxY = max(size.height + inset.bottom - visible.height, -inset.top)
        let x = min(max(point.x * zoom - visible.width / 2, -inset.left), maxX)
        let y = min(max(point.y * zoom - visible.height / 2, -inset.top), maxY)
        canvas.setContentOffset(CGPoint(x: x, y: y), animated: false)
        updateScrollPosition()
    }

    /// Call when the zoom scale or the pages change.
    func updateZoomGeometry() {
        let size = background?.layout.contentSize ?? PageLayout.templatePageSize
        let zoom = canvas.zoomScale
        let scaledSize = CGSize(width: size.width * zoom, height: size.height * zoom)
        if canvas.contentSize != scaledSize {
            canvas.contentSize = scaledSize
        }
        for view in [pageBackground, elementLayer, predictiveOverlay, selectionOverlay, livingOverlay] as [UIView] {
            view.transform = .identity
            view.bounds = CGRect(origin: .zero, size: size)
            view.transform = CGAffineTransform(scaleX: zoom, y: zoom)
        }
        updateScrollPosition()
    }

    /// Call when the canvas scrolls.
    func updateScrollPosition() {
        let size = pageBackground.bounds.size
        let zoom = canvas.zoomScale
        let offset = canvas.contentOffset
        let center = CGPoint(x: size.width * zoom / 2 - offset.x, y: size.height * zoom / 2 - offset.y)
        pageBackground.center = center
        elementLayer.center = center
        predictiveOverlay.center = center
        selectionOverlay.center = center
        livingOverlay.center = center
        replay.syncGeometry()
        reportVisiblePage()
        onViewportChange?(visibleRect)
    }

    /// The part of the page content now on screen, in canvas coordinates.
    var visibleRect: CGRect {
        let zoom = canvas.zoomScale
        let inset = canvas.adjustedContentInset
        return CGRect(
            x: (canvas.contentOffset.x + inset.left) / zoom,
            y: (canvas.contentOffset.y + inset.top) / zoom,
            width: (canvas.bounds.width - inset.left - inset.right) / zoom,
            height: (canvas.bounds.height - inset.top - inset.bottom) / zoom
        )
    }

    /// Call when a pinch ends: re-rasterize text for the new zoom.
    func zoomDidEnd() {
        let screenScale = window?.screen.scale ?? 2
        elementLayer.setRenderScale(min(screenScale * canvas.zoomScale, 6))
    }

    // MARK: Audio replay

    /// Fades ink written during `interval` after `now`; `nil` ends the replay.
    func setReplay(_ interval: DateInterval?, now: Date) {
        replay.show(interval, now: now)
        updateSeekTap()
    }

    /// Call after the ink changes.
    func inkDidChange() {
        if replay.isActive { replay.drawingDidChange() }
    }

    /// Tapping ink to hear it needs fingers free: not while they draw or edit text.
    private func updateSeekTap() {
        seekTap.isEnabled = replay.isActive && mode != .text && canvas.drawingPolicy == .pencilOnly
    }

    var onInkTapped: ((Date) -> Void)?
weak var canvasController: CanvasController?
    @objc private func handleSeekTap(_ gesture: UITapGestureRecognizer) {
        guard let date = replay.inkDate(near: gesture.location(in: elementLayer)) else { return }
        onInkTapped?(date)
    }

    // MARK: Pages

    func scrollToPage(_ index: Int) {
        guard let rects = background?.layout.pageRects, rects.indices.contains(index) else { return }
        let axis = background?.layout.axis ?? .vertical
        let inset = canvas.adjustedContentInset
        let zoom = canvas.zoomScale
        if axis == .vertical {
            let maxY = max(canvas.contentSize.height + inset.bottom - canvas.bounds.height, -inset.top)
            let y = min(rects[index].minY * zoom - inset.top, maxY)
            canvas.setContentOffset(CGPoint(x: canvas.contentOffset.x, y: y), animated: false)
        } else {
            let maxX = max(canvas.contentSize.width + inset.right - canvas.bounds.width, -inset.left)
            let x = min(rects[index].minX * zoom - inset.left, maxX)
            canvas.setContentOffset(CGPoint(x: x, y: canvas.contentOffset.y), animated: false)
        }
    }

    /// The middle of the visible area, in canvas coordinates.
    var visibleCenter: CGPoint {
        convert(CGPoint(x: bounds.midX, y: bounds.midY), to: elementLayer)
    }

    private func reportVisiblePage() {
        guard let layout = background?.layout, !layout.pageRects.isEmpty, canvas.zoomScale > 0 else { return }
        let axis = layout.axis
        let middle: CGFloat
        if axis == .vertical {
            middle = (canvas.contentOffset.y + canvas.bounds.height / 2) / canvas.zoomScale
        } else {
            middle = (canvas.contentOffset.x + canvas.bounds.width / 2) / canvas.zoomScale
        }
        let current = layout.pageRects.lastIndex { axis.minCorner(of: $0) <= middle } ?? 0
        onVisiblePageChange?(current, layout.pageRects.count)
    }
}

extension NoteCanvasHostView {
    /// Whether the sticky-note tap may start here.
    func stickyTapShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
        // With the Text tool the sticky note handles its own taps.
        guard mode != .text else { return false }
        let point = gesture.location(in: elementLayer)
        return elementLayer.sticky(at: point) != nil || elementLayer.comment(at: point) != nil
    }
    func stickyTapAccepts(_ touch: UITouch) -> Bool {
        // The pencil draws in drawing mode; a finger tap opens the note.
        if touch.type == .pencil { return mode != .draw }
        return mode != .draw || canvas.drawingPolicy == .pencilOnly
    }
}

/// Lets the sticky-note tap start only on a sticky note.
@MainActor
final class StickyTapDelegate: NSObject, UIGestureRecognizerDelegate {
    weak var host: NoteCanvasHostView?

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        return host?.stickyTapShouldBegin(gestureRecognizer) ?? false
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        return host?.stickyTapAccepts(touch) ?? false
    }

    // PencilKit's own one-finger tap (its Select All / Insert Space menu)
    // waits, so tapping a sticky note doesn't also show that menu.
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
        guard let tap = other as? UITapGestureRecognizer else { return false }
        return tap.numberOfTouchesRequired == 1
    }
}


extension NoteCanvasHostView {
    // MARK: Keyboard command handling
    @objc func undo() {
        canvasController?.undo()
    }

    @objc func redo() {
        canvasController?.redo()
    }

    @objc func bringForward() {
        canvasController?.bringSelectedElementForward()
    }

    @objc func sendBackward() {
        canvasController?.sendSelectedElementBackward()
    }

    @objc func toggleLock() {
        canvasController?.toggleLockSelectedElement()
    }

    @objc func deleteSelected() {
        canvasController?.deleteSelectedElement()
    }

    @objc func toggleReadingMode() {
        canvasController?.setReading(true)
    }

    // MARK: A yellow glow over `rect` (canvas coordinates) that fades away.
    func flash(_ rect: CGRect) {
        let glow = UIView(frame: rect.insetBy(dx: -6, dy: -4))
        glow.backgroundColor = UIColor.systemYellow.withAlphaComponent(0.35)
        glow.layer.cornerRadius = 6
        glow.layer.borderColor = UIColor.systemOrange.cgColor
        glow.layer.borderWidth = 2
        glow.isUserInteractionEnabled = false
        glow.alpha = 0
        selectionOverlay.addSubview(glow)
        UIView.animate(withDuration: 0.25, animations: { glow.alpha = 1 }, completion: { _ in
            UIView.animate(withDuration: 0.8, delay: 2.4, options: [], animations: { glow.alpha = 0 }, completion: { _ in
                glow.removeFromSuperview()
            })
        })
    }
}
