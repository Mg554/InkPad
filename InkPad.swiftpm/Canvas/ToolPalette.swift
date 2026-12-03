import PencilKit
import SwiftUI

enum DrawingTool: String, Codable, CaseIterable, Identifiable {
    case quill, fountainPen, pen, monoline, pencil, crayon, watercolor, marker, highlighter, eraser, text, lasso, laser

    var id: Self { self }

    var title: String {
        switch self {
        case .quill: "Quill"
        case .fountainPen: "Fountain Pen"
        case .pen: "Pen"
        case .monoline: "Monoline"
        case .pencil: "Pencil"
        case .crayon: "Crayon"
        case .watercolor: "Watercolor"
        case .marker: "Marker"
        case .highlighter: "Highlighter"
        case .eraser: "Eraser"
        case .text: "Text"
        case .lasso: "Lasso"
        case .laser: "Laser Pointer"
        }
    }

    var systemImage: String {
        switch self {
        case .quill: "signature"
        case .fountainPen: "paintbrush.pointed"
        case .pen: "pencil.tip"
        case .monoline: "pencil.line"
        case .pencil: "pencil"
        case .crayon: "pencil.and.scribble"
        case .watercolor: "paintbrush"
        case .marker: "highlighter"
        case .highlighter: "highlighter"
        case .eraser: "eraser"
        case .text: "textformat"
        case .lasso: "lasso"
        case .laser: "cursorarrow.rays"
        }
    }

    /// Pens and the highlighter: they have colors and draw ink.
    var isInking: Bool {
        switch self {
        case .eraser, .text, .lasso, .laser: false
        default: true
        }
    }

    var usesWidth: Bool { isInking || self == .eraser }

    /// The PencilKit ink behind each pen. The quill is a broad fountain-pen
    /// nib (thick downstrokes, thin sideways strokes), like an old dip pen.
    /// The highlighter is Notability-style: an even, see-through stroke that
    /// does not change with pressure (see `highlighterOpacity`); the marker is
    /// PencilKit's own felt-tip marker, as in Apple Notes.
    var inkType: PKInkingTool.InkType? {
        switch self {
        case .quill, .fountainPen: .fountainPen
        case .pen: .pen
        case .monoline, .highlighter: .monoline
        case .pencil: .pencil
        case .crayon: .crayon
        case .watercolor: .watercolor
        case .marker: .marker
        case .eraser, .text, .lasso, .laser: nil
        }
    }

    /// Highlighter ink is translucent so text underneath stays readable.
    static let highlighterOpacity: CGFloat = 0.38

    /// The range offered by the width slider.
    var widthRange: ClosedRange<CGFloat> {
        switch self {
        case .pen, .fountainPen, .monoline: 0.5...20
        case .quill: 2...30
        case .pencil, .crayon: 1...24
        case .watercolor: 2...40
        case .marker: 2...40
        case .highlighter: 4...60
        case .eraser: 4...100
        case .text, .lasso, .laser: 1...1
        }
    }

    /// The range PencilKit actually honours for this pen's ink. Widths
    /// outside it are silently clamped by the system, so the slider stays
    /// inside it and the chosen width is the width you get.
    var inkWidthRange: ClosedRange<CGFloat> {
        guard let ink = inkType else { return widthRange }
        let valid = ink.validWidthRange
        let lower = valid.lowerBound
        let upper = valid.upperBound
        guard upper > lower else { return widthRange }
        let low = max(widthRange.lowerBound, lower)
        let high = min(widthRange.upperBound, upper)
        return low <= high ? low...high : widthRange
    }

    /// Clamps a width to what this pen can really draw.
    func clampedWidth(_ width: CGFloat) -> CGFloat {
        let range = inkWidthRange
        return min(max(width, range.lowerBound), range.upperBound)
    }

    /// Three width presets (thin, medium, thick) in canvas points.
    var widthPresets: [CGFloat] {
        switch self {
        case .pen, .fountainPen, .monoline: [1.5, 3, 6]
        case .quill: [5, 9, 15]
        case .pencil, .crayon: [2.5, 5, 10]
        case .watercolor: [6, 12, 22]
        case .marker: [4, 8, 16]
        case .highlighter: [10, 18, 30]
        case .eraser: [8, 20, 50]
        case .text, .lasso, .laser: []
        }
    }

    var defaultColors: [InkColor] {
        switch self {
        case .laser:
            // Presentation colours: a pointer has to read from the back row
            // on a bright projector and on a dark page.
            [.init(1.00, 0.18, 0.22), .init(1.00, 0.45, 0.10), .init(1.00, 0.75, 0.10),
             .init(0.65, 1.00, 0.15), .init(0.20, 0.95, 0.40), .init(0.10, 0.95, 0.85),
             .init(0.25, 0.65, 1.00), .init(0.45, 0.40, 1.00), .init(0.80, 0.35, 1.00),
             .init(1.00, 0.30, 0.75), .init(1.00, 1.00, 1.00), .init(0.10, 0.10, 0.12)]
        case .highlighter:
            [.init(0.98, 0.92, 0.25), .init(0.55, 0.92, 0.35), .init(0.45, 0.85, 0.98),
             .init(0.98, 0.55, 0.75), .init(0.99, 0.70, 0.30), .init(0.75, 0.60, 0.98)]
        case .quill:
            // Iron-gall browns and inks of old letters.
            [.init(0.24, 0.15, 0.09), .init(0.08, 0.08, 0.10), .init(0.12, 0.18, 0.40),
             .init(0.45, 0.10, 0.10), .init(0.35, 0.28, 0.12)]
        default:
            [.init(0.10, 0.10, 0.12), .init(0.15, 0.40, 0.95), .init(0.90, 0.20, 0.20),
             .init(0.15, 0.65, 0.30), .init(0.95, 0.60, 0.10), .init(0.55, 0.30, 0.85)]
        }
    }
}

extension PKStroke {
    /// Highlight ink: the highlighter is the see-through monoline stroke.
    /// The Monoline pen is the same ink type but opaque, so the transparency
    /// is what tells them apart.
    var isHighlighterInk: Bool {
        ink.inkType == .monoline && ink.color.cgColor.alpha < 0.99
    }
}

/// An sRGB color that can be stored in user defaults.
struct InkColor: Codable, Hashable {
    var red: Double
    var green: Double
    var blue: Double

    init(_ red: Double, _ green: Double, _ blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    init(_ color: Color) {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        UIColor(color).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        self.init(Double(red), Double(green), Double(blue))
    }

    var uiColor: UIColor { UIColor(red: red, green: green, blue: blue, alpha: 1) }
    var color: Color { Color(uiColor) }
}

/// Per-tool palette: preset colors, the selected color and width.
struct ToolStyle: Codable, Equatable {
    var colors: [InkColor]
    var selectedColor: InkColor
    var widthIndex: Int
    /// Widths the user set with the slider, replacing the tool's presets.
    var customWidths: [CGFloat]?
    /// `true` keeps the width even however hard the pencil presses.
    /// `nil` uses the tool's default.
    var pressureOff: Bool?
    /// Neon: the pen leaves a soft halo of its own colour behind the stroke.
    /// `nil` is off, so older saved styles decode unchanged.
    var neon: Bool?

    func ignoresPressure(for tool: DrawingTool) -> Bool {
        pressureOff ?? (tool == .highlighter)
    }

    func widths(for tool: DrawingTool) -> [CGFloat] {
        let presets = tool.widthPresets.map { tool.clampedWidth($0) }
        guard let customWidths, customWidths.count == presets.count else { return presets }
        return customWidths.map { tool.clampedWidth($0) }
    }

    func selectedWidth(for tool: DrawingTool) -> CGFloat {
        let widths = widths(for: tool)
        return widths.isEmpty ? 0 : widths[min(max(widthIndex, 0), widths.count - 1)]
    }

    init(tool: DrawingTool) {
        colors = tool.defaultColors
        selectedColor = colors.first ?? InkColor(0, 0, 0)
        widthIndex = 1
    }
}

/// The selected drawing tool and each tool's style. Shared by all notes and
/// remembered between launches.
@MainActor
final class ToolPalette: ObservableObject {
    private struct Saved: Codable {
        var tool: DrawingTool
        var styles: [DrawingTool: ToolStyle]
        var erasesWholeStrokes: Bool
        var eraseHighlighterOnly: Bool
        var snapsShapes: Bool?
        var returnsAfterErasing: Bool?
        var toolbarOrder: [DrawingTool]?
        var hiddenTools: [DrawingTool]?
        var laserLeavesTail: Bool?
        var highlighterOpacity: Double?
        var straightenHighlights: Bool?
        var presets: [PenPreset]?
        var palettes: [ColorPalette]?
    }

    private static let defaultsKey = "toolPalette"

    @Published var tool: DrawingTool = .pen { didSet { save() } }
    @Published private(set) var styles: [DrawingTool: ToolStyle] = [:] { didSet { save() } }
    @Published var erasesWholeStrokes = false { didSet { save() } }
    /// When on, the eraser removes only strokes whose ink type is highlighter
    /// (monoline). Other strokes are left intact.
    @Published var eraseHighlighterOnly = false { didSet { save() } }
    /// Hold the pencil still at the end of a stroke to turn it into a straight
    /// line or shape.
    @Published var snapsShapes = true { didSet { save() } }
    /// After an erase, switch straight back to the tool used before the eraser.
    @Published var returnsAfterErasing = true { didSet { save() } }
    /// The tools in the toolbar's order, including hidden ones.
    @Published private(set) var toolbarOrder: [DrawingTool] = DrawingTool.allCases { didSet { save() } }
    /// Tools taken off the toolbar (Customize Toolbar).
    @Published private(set) var hiddenTools: Set<DrawingTool> = [] { didSet { save() } }
    /// The laser leaves a short tail that follows the pencil; otherwise the
    /// whole line stays until you lift the pencil, then fades away.
    @Published var laserLeavesTail = false { didSet { save() } }
    /// How see-through the highlighter is, 0…1 (Notability keeps text readable
    /// through the colour).
    @Published var highlighterOpacity: Double = Double(DrawingTool.highlighterOpacity) { didSet { save() } }
    /// Notability's highlighter draws a straight, even line rather than the
    /// hand's wobble, so a highlight follows the line of text.
    @Published var straightenHighlights = true { didSet { save() } }
    /// Saved pens shown in the toolbar (PenPresets.swift).
    @Published var presets: [PenPreset] = [] { didSet { save() } }
    /// The owner's named color palettes; built-in ones are added on top.
    @Published var palettes: [ColorPalette] = [] { didSet { save() } }

    private var pendingSave: DispatchWorkItem?

    /// The tool to return to after a temporary switch (Apple Pencil
    /// double-tap, or finishing an erase).
    private var previousTool: DrawingTool = .pen

    init() {
        if let data = UserDefaults.standard.data(forKey: Self.defaultsKey),
           let saved = try? JSONDecoder().decode(Saved.self, from: data) {
            tool = saved.tool
            styles = saved.styles
            // Colours added to a tool since the styles were saved are merged
            // in, so a new palette (the laser's, the highlighter's) shows up
            // without anyone having to reset their pens.
            for (savedTool, savedStyle) in styles {
                var style = savedStyle
                let missing = savedTool.defaultColors.filter { !style.colors.contains($0) }
                guard !missing.isEmpty else { continue }
                style.colors.append(contentsOf: missing)
                styles[savedTool] = style
            }
            erasesWholeStrokes = saved.erasesWholeStrokes
            eraseHighlighterOnly = saved.eraseHighlighterOnly
            snapsShapes = saved.snapsShapes ?? true
            returnsAfterErasing = saved.returnsAfterErasing ?? true
            toolbarOrder = Self.completeOrder(saved.toolbarOrder ?? DrawingTool.allCases)
            hiddenTools = Set(saved.hiddenTools ?? [])
            laserLeavesTail = saved.laserLeavesTail ?? false
            highlighterOpacity = saved.highlighterOpacity ?? Double(DrawingTool.highlighterOpacity)
            straightenHighlights = saved.straightenHighlights ?? true
            presets = saved.presets ?? []
            palettes = saved.palettes ?? []
        }
    }

    // MARK: Toolbar

    /// The tools shown in the toolbar, in order.
    var toolbarTools: [DrawingTool] {
        toolbarOrder.filter { !hiddenTools.contains($0) }
    }

    func isShown(_ tool: DrawingTool) -> Bool {
        !hiddenTools.contains(tool)
    }

    /// Shows or hides a tool; at least one tool always stays.
    func setShown(_ shown: Bool, for tool: DrawingTool) {
        if shown {
            hiddenTools.remove(tool)
        } else if toolbarTools.count > 1 {
            hiddenTools.insert(tool)
            if self.tool == tool, let first = toolbarTools.first {
                select(first)
            }
        }
    }

    func moveTools(from source: IndexSet, to destination: Int) {
        toolbarOrder.move(fromOffsets: source, toOffset: destination)
    }

    func resetToolbar() {
        toolbarOrder = DrawingTool.allCases
        hiddenTools = []
    }

    /// A saved order with tools added in later versions put at the end.
    private static func completeOrder(_ order: [DrawingTool]) -> [DrawingTool] {
        var seen = Set<DrawingTool>()
        let known = order.filter { seen.insert($0).inserted }
        return known + DrawingTool.allCases.filter { !seen.contains($0) }
    }

    func style(for tool: DrawingTool) -> ToolStyle {
        styles[tool] ?? ToolStyle(tool: tool)
    }

    func select(_ newTool: DrawingTool) {
        if newTool != tool { previousTool = tool }
        tool = newTool
    }

    /// Switches to the eraser, or back to the previous tool when already erasing.
    func toggleEraser() {
        select(tool == .eraser ? (previousTool == .eraser ? .pen : previousTool) : .eraser)
    }

    /// Switches to `other`, or back to the previous tool when already on it.
    func toggle(_ other: DrawingTool) {
        if tool == other {
            select(previousTool == other ? .pen : previousTool)
        } else {
            select(other)
        }
    }

    /// Back to the tool used before this one.
    func switchToPrevious() {
        select(previousTool == tool ? .pen : previousTool)
    }

    /// Back to the tool used before the eraser.
    func returnFromEraser() {
        guard tool == .eraser else { return }
        toggleEraser()
    }

    func selectColor(_ color: InkColor) {
        var style = style(for: tool)
        style.selectedColor = color
        if !style.colors.contains(color) {
            style.colors.append(color)
        }
        styles[tool] = style
    }

    /// For the color picker, which reports every intermediate color while
    /// dragging: replaces the selected custom color instead of adding another.
    func selectCustomColor(_ color: InkColor) {
        var style = style(for: tool)
        if !tool.defaultColors.contains(style.selectedColor),
           let index = style.colors.firstIndex(of: style.selectedColor) {
            style.colors[index] = color
        } else if !style.colors.contains(color) {
            style.colors.append(color)
        }
        style.selectedColor = color
        styles[tool] = style
    }

    /// Replaces the current tool's color row (a palette), keeping the
    /// selected color when the new row has it.
    func setColors(_ colors: [InkColor]) {
        guard let first = colors.first else { return }
        var style = style(for: tool)
        style.colors = colors
        if !colors.contains(style.selectedColor) { style.selectedColor = first }
        styles[tool] = style
    }

    func removeColor(_ color: InkColor) {
        var style = style(for: tool)
        guard style.colors.count > 1 else { return }
        style.colors.removeAll { $0 == color }
        if style.selectedColor == color, let first = style.colors.first {
            style.selectedColor = first
        }
        styles[tool] = style
    }

    func setIgnoresPressure(_ ignores: Bool) {
        var style = style(for: tool)
        style.pressureOff = ignores
        styles[tool] = style
    }

    /// Changes the selected width preset's value (from the slider).
    func setSelectedWidth(_ width: CGFloat) {
        var style = style(for: tool)
        var widths = style.widths(for: tool)
        guard widths.indices.contains(style.widthIndex) else { return }
        widths[style.widthIndex] = tool.clampedWidth(width)
        style.customWidths = widths
        styles[tool] = style
    }

    func selectWidth(_ index: Int) {
        var style = style(for: tool)
        style.widthIndex = index
        styles[tool] = style
    }

    /// Neon glow for the open pen: off by default, saved with its styles.
    var neonOn: Bool {
        get { style(for: tool).neon == true }
        set {
            var style = style(for: tool)
            style.neon = newValue ? true : nil
            styles[tool] = style
        }
    }

    /// The chosen see-through amount, kept inside a readable range.
    var highlightAlpha: CGFloat {
        CGFloat(min(max(highlighterOpacity, 0.1), 0.8))
    }

    /// The PencilKit tool for the current selection.
    var pkTool: PKTool {
        let style = style(for: tool)
        let width = tool.clampedWidth(style.selectedWidth(for: tool))
        let color = style.selectedColor.uiColor
        switch tool {
        case .eraser:
            // "Highlighter Only" rubs out highlight ink with the bitmap
            // eraser; the pen ink is put back afterwards, so it is untouched.
            let type: PKEraserTool.EraserType = erasesWholeStrokes && !eraseHighlighterOnly ? .vector : .bitmap
            return PKEraserTool(type, width: width)
        case .lasso, .text, .laser:
            // Drawing is switched off while these tools are active.
            return PKLassoTool()
        case .highlighter:
            return PKInkingTool(.monoline, color: color.withAlphaComponent(highlightAlpha), width: width)
        default:
            return PKInkingTool(tool.inkType ?? .pen, color: color, width: width)
        }
    }

    /// Coalesces saves, so dragging the width slider does not encode on every step.
    private func save() {
        pendingSave?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.saveNow() }
        pendingSave = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: work)
    }

    private func saveNow() {
        let saved = Saved(
            tool: tool,
            styles: styles,
            erasesWholeStrokes: erasesWholeStrokes,
            eraseHighlighterOnly: eraseHighlighterOnly,
            snapsShapes: snapsShapes,
            returnsAfterErasing: returnsAfterErasing,
            toolbarOrder: toolbarOrder,
            hiddenTools: Array(hiddenTools),
            laserLeavesTail: laserLeavesTail,
            highlighterOpacity: highlighterOpacity,
            straightenHighlights: straightenHighlights,
            presets: presets,
            palettes: palettes
        )
        if let data = try? JSONEncoder().encode(saved) {
            UserDefaults.standard.set(data, forKey: Self.defaultsKey)
        }
    }
}
