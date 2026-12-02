import SwiftUI

/// Floating toolbar combining Notability's two-row layout (tools above,
/// colors and widths below) with Apple Notes-style pens that rise when picked
/// and show their color. Drag it by its handle or any empty part of the bar
/// to dock it on any edge: on the left or right it stands upright in two
/// columns, pens pointing at the page.
/// Collapses to a small pill, or hides completely.
struct DrawingToolbar<InsertMenu: View>: View {
    @EnvironmentObject private var palette: ToolPalette
    @ObservedObject var canvas: CanvasController
    @Binding var pencilOnly: Bool
    /// The edge the toolbar is docked to.
    let edge: ToolbarEdge
    /// Dragging the grip, measured in `ToolbarPlacement.coordinateSpace`.
    let onMove: (DragGesture.Value) -> Void
    let onMoveEnded: (DragGesture.Value) -> Void
    /// The drag stopped without an end (cancelled by the system).
    var onMoveCancelled: () -> Void = {}
    @GestureState private var isMoving = false
    let onHide: () -> Void
    @ViewBuilder let insertMenu: () -> InsertMenu

    @AppStorage("toolbarCollapsed") private var isCollapsed = false
    @State private var customColor = Color.black
    @State private var isAdjustingWidth = false
    @State private var isAdjustingHighlighter = false
    @State private var isCustomizing = false
    @State private var isNamingPalette = false
    @State private var paletteName = ""
    /// Why the keyboard didn't come up after "Show Keyboard", if it didn't.
    @State private var keyboardHelp: String?

    private var isVertical: Bool { edge.isVertical }

    private static var textColors: [InkColor] {
        [.init(0, 0, 0), .init(0.15, 0.40, 0.95), .init(0.90, 0.20, 0.20),
         .init(0.15, 0.65, 0.30), .init(0.95, 0.60, 0.10), .init(0.55, 0.30, 0.85)]
    }

    var body: some View {
        Group {
            if isCollapsed {
                collapsedBar
            } else {
                fullBar
            }
        }
        .padding(.horizontal, isVertical ? 6 : 10)
        .padding(.vertical, isVertical ? 10 : 6)
        .background {
            // Dragging the bar itself (between its buttons) moves it, like Notability.
            RoundedRectangle(cornerRadius: Theme.Radius.huge, style: .continuous)
                .fill(.regularMaterial)
                .contentShape(Rectangle())
                .gesture(moveGesture)
        }
        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.huge, style: .continuous).stroke(Color.primary.opacity(0.08)).allowsHitTesting(false))
        .shadow(color: .black.opacity(0.12), radius: 10, y: 4)
        .animation(.snappy(duration: 0.2), value: isCollapsed)
        .animation(.snappy(duration: 0.15), value: palette.tool)
    }

    // MARK: Layout

    /// Tools and options side by side when upright (tools nearest the screen
    /// edge), otherwise in two rows.
    @ViewBuilder
    private var fullBar: some View {
        if isVertical {
            HStack(alignment: .top, spacing: Theme.Spacing.xs) {
                if edge == .trailing {
                    optionsStack
                    toolsStack
                        .padding(.leading, 4)
                        .overlay(alignment: .leading) { hairline }
                } else {
                    toolsStack
                        .padding(.trailing, 4)
                        .overlay(alignment: .trailing) { hairline }
                    optionsStack
                }
            }
        } else {
            VStack(spacing: Theme.Spacing.xs) {
                toolsStack
                    .padding(.bottom, 4)
                    .overlay(alignment: .bottom) { hairline }
                optionsStack
            }
        }
    }

    /// Scrolls when the screen is too small for every tool; the handle stays
    /// outside the scrolling part so dragging it always moves the bar.
    private var toolsStack: some View {
        AxisStack(vertical: isVertical, spacing: isVertical ? 0 : 2) {
            grip
            undoRedoButtons
            barDivider
            scrollingIfNeeded(isVertical ? .vertical : .horizontal) {
                AxisStack(vertical: isVertical, spacing: isVertical ? 0 : 2) {
                    ForEach(palette.toolbarTools) { tool in
                        toolButton(tool)
                    }
                    barDivider
                    presetButtons
                    barDivider
                    actionButtons
                }
            }
        }
    }

    private var optionsStack: some View {
        AxisStack(vertical: isVertical, spacing: isVertical ? 6 : 8) {
            optionsContent
        }
        .frame(minWidth: isVertical ? 38 : nil, minHeight: isVertical ? nil : 36)
    }

    private var collapsedBar: some View {
        AxisStack(vertical: isVertical, spacing: Theme.Spacing.md) {
            grip
            undoRedoButtons
            Image(systemName: palette.tool.systemImage)
                .font(.title3)
            if palette.tool.isInking {
                Circle()
                    .fill(palette.style(for: palette.tool).selectedColor.color)
                    .frame(width: 18, height: 18)
            }
            Button {
                isCollapsed = false
            } label: {
                icon(expandSymbol)
            }
            .accessibilityLabel("Expand Toolbar")
        }
    }

    /// Undo and redo first on the bar, shown even when it is collapsed.
    @ViewBuilder
    private var undoRedoButtons: some View {
        Button {
            canvas.undo()
        } label: {
            icon("arrow.uturn.backward")
        }
        .disabled(!canvas.canUndo)
        .accessibilityLabel("Undo")
        Button {
            canvas.redo()
        } label: {
            icon("arrow.uturn.forward")
        }
        .disabled(!canvas.canRedo)
        .accessibilityLabel("Redo")
    }

    @ViewBuilder
    private var actionButtons: some View {
        Menu {
            insertMenu()
        } label: {
            icon("plus.circle")
        }
        .accessibilityLabel("Insert")
        toggleButton("Ruler", systemImage: "ruler", isOn: $canvas.isRulerActive)
        toggleButton("Hold to Snap Shapes", systemImage: "skew", isOn: $palette.snapsShapes)
        RefineHandwritingButton(size: CGSize(width: 38, height: isVertical ? 34 : 38))
        toggleButton(
            "Draw with Finger",
            systemImage: pencilOnly ? "hand.raised.slash" : "hand.draw",
            isOn: Binding(get: { !pencilOnly }, set: { pencilOnly = !$0 })
        )
        barDivider
        Button {
            isCustomizing = true
        } label: {
            icon("gearshape")
        }
        .accessibilityLabel("Customize Toolbar")
        .sheet(isPresented: $isCustomizing) {
            ToolbarCustomizer { canvas.applyTool() }
                .environmentObject(palette)
        }
        Button(action: onHide) {
            icon("eye.slash")
        }
        .accessibilityLabel("Hide Toolbar")
        Button {
            isCollapsed = true
        } label: {
            icon(collapseSymbol)
        }
        .accessibilityLabel("Collapse Toolbar")
    }

    /// Colors and widths for pens, eraser modes, or text formatting, laid out
    /// along the bar.
    @ViewBuilder
    private var optionsContent: some View {
        let style = palette.style(for: palette.tool)
        switch palette.tool {
        case .quill, .fountainPen, .pen, .monoline, .pencil, .crayon, .watercolor, .marker, .highlighter:
            ForEach(style.colors, id: \.self) { color in
                colorSwatch(color, isSelected: color == style.selectedColor) {
                    palette.selectColor(color)
                    canvas.applyTool()
                }
                .contextMenu {
                    Button(role: .destructive) {
                        palette.removeColor(color)
                        canvas.applyTool()
                    } label: {
                        Label("Remove Color", systemImage: "trash")
                    }
                }
            }
            ColorPicker("Custom Color", selection: $customColor, supportsOpacity: false)
                .labelsHidden()
                .onChange(of: customColor) {
                    palette.selectCustomColor(InkColor(customColor))
                    canvas.applyTool()
                }
            paletteMenu
            barDivider
            widthButtons(style)
            if palette.tool == .highlighter {
                barDivider
                highlighterButton
            }

        case .eraser:
            eraserModes
            eraserReturnToggle
            barDivider
            widthButtons(style)

        case .lasso:
            hint("Circle ink or PDF text to select it. Drag ink to move it; tap the selection for Style, Make Editable Text, Highlight and more.")

        case .laser:
            ForEach(style.colors, id: \.self) { color in
                colorSwatch(color, isSelected: color == style.selectedColor) {
                    palette.selectColor(color)
                    canvas.applyTool()
                }
            }
            barDivider
            laserTailToggle
            hint("Point at the page while you explain; the line fades away and isn't saved.")

        case .text:
            switch canvas.selection {
            case .text:
                textFormattingItems
            case .image:
                hint("Drag to move. Use the corner handle to resize.")
                barDivider
                elementArrangementControls
                barDivider
                deleteButton
            case .sticky:
                hint("Drag the sticky note to move it, or the corner to resize. Tap it to write in it.")
                barDivider
                elementArrangementControls
                barDivider
                deleteButton
            case .comment:
                hint("Drag the comment pin to move it. Tap it to open its thread.")
                barDivider
                elementArrangementControls
                barDivider
                deleteButton
            case nil:
                textInputModeButton
                hint("Tap the page to add a text box. Tap a box or image to edit it.")
            }
        }
    }

    // MARK: Pen presets and palettes

    /// Saved pens, then + to save the current one.
    @ViewBuilder
    private var presetButtons: some View {
        let active = palette.activePresetID
        ForEach(palette.presets) { preset in
            Button {
                palette.apply(preset)
                canvas.applyTool()
            } label: {
                PenPresetChip(preset: preset, isSelected: preset.id == active)
                    .frame(width: 38, height: isVertical ? 36 : 38)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(tr(preset.tool.title)))
            .contextMenu {
                Button(role: .destructive) {
                    palette.removePreset(preset.id)
                } label: {
                    Label("Delete Preset", systemImage: "trash")
                }
            }
        }
        Button {
            palette.saveCurrentAsPreset()
        } label: {
            icon("plus.square.dashed")
        }
        .disabled(!palette.tool.isInking || active != nil)
        .accessibilityLabel("Save Pen as Preset")
    }

    /// Named palettes for the current pen's colors.
    private var paletteMenu: some View {
        Menu {
            Section("Use a Palette") {
                ForEach(palette.allPalettes) { item in
                    Button {
                        palette.applyPalette(item)
                        canvas.applyTool()
                    } label: {
                        Text(verbatim: item.displayName)
                    }
                }
            }
            Section {
                Button {
                    paletteName = ""
                    isNamingPalette = true
                } label: {
                    Label("Save These Colors as a Palette…", systemImage: "square.and.arrow.down")
                }
            }
        } label: {
            icon("swatchpalette")
        }
        .accessibilityLabel("Color Palettes")
        .alert("New Palette", isPresented: $isNamingPalette) {
            TextField("Palette name", text: $paletteName)
            Button("Cancel", role: .cancel) {}
            Button("Save") { palette.saveColorsAsPalette(named: paletteName) }
        }
    }

    private var textFormattingItems: some View {
        let textView = canvas.selectedTextView
        _ = canvas.formattingRevision
        return Group {
            formatButton("textformat.size.smaller", label: "Smaller") { canvas.formatText { $0.adjustFontSize(by: -2) } }
            formatButton("textformat.size.larger", label: "Larger") { canvas.formatText { $0.adjustFontSize(by: 2) } }
            fontMenu
            alignmentMenu
            lineSpacingMenu
            barDivider
            formatButton("bold", label: "Bold", isOn: textView?.hasFontTrait(.traitBold) ?? false) {
                canvas.formatText { $0.toggleFontTrait(.traitBold) }
            }
            formatButton("italic", label: "Italic", isOn: textView?.hasFontTrait(.traitItalic) ?? false) {
                canvas.formatText { $0.toggleFontTrait(.traitItalic) }
            }
            formatButton("underline", label: "Underline", isOn: textView?.hasAttribute(.underlineStyle) ?? false) {
                canvas.formatText { $0.toggleLineStyle(.underlineStyle) }
            }
            formatButton("strikethrough", label: "Strikethrough", isOn: textView?.hasAttribute(.strikethroughStyle) ?? false) {
                canvas.formatText { $0.toggleLineStyle(.strikethroughStyle) }
            }
            formatButton("list.bullet", label: "Bulleted List") { canvas.formatText { $0.toggleBulletList() } }
            barDivider
            showKeyboardButton
            textInputModeButton
            barDivider
            ForEach(Self.textColors, id: \.self) { color in
                colorSwatch(color, isSelected: false, size: 22) {
                    canvas.formatText { $0.applyTextColor(color.uiColor) }
                }
            }
            barDivider
            rewriteMenu
            barDivider
            elementArrangementControls
            barDivider
            deleteButton
        }
    }

    /// Rewrites the text in the box with the AI service (fix, shorten,
    /// expand, re-tone or bulletize), on the selection or the whole box.
    private var rewriteMenu: some View {
        Menu {
            ForEach(AIRewriteMode.allCases) { mode in
                Button {
                    Task { await canvas.rewriteSelectedText(mode) }
                } label: {
                    Label(tr(mode.title), systemImage: mode.systemImage)
                }
            }
        } label: {
            Image(systemName: "wand.and.stars.text")
                .frame(width: 34, height: 32)
        }
        .accessibilityLabel(tr("Rewrite with AI"))
    }

    /// The font the writing is in, as Goodnotes' font family picker.
    private var fontMenu: some View {
        _ = canvas.formattingRevision
        let current = canvas.selectedTextView?.currentTextFont
        return Menu {
            ForEach(TextFont.allCases) { family in
                Button {
                    canvas.formatText { $0.applyTextFont(family) }
                } label: {
                    if current == family {
                        Label(tr(family.title), systemImage: "checkmark")
                    } else {
                        Text(tr(family.title))
                    }
                }
            }
        } label: {
            Image(systemName: "textformat")
                .frame(width: 34, height: 32)
        }
        .accessibilityLabel(trMessage("Font"))
    }

    /// Where the lines of the selected text sit (left, center, right or
    /// justified).
    private var alignmentMenu: some View {
        _ = canvas.formattingRevision
        let current = canvas.selectedTextView?.currentTextAlignment ?? .natural
        return Menu {
            ForEach([NSTextAlignment.left, .center, .right, .justified], id: \.rawValue) { alignment in
                let item = alignmentItem(alignment)
                Button {
                    canvas.formatText { $0.applyTextAlignment(alignment) }
                } label: {
                    if isCurrent(alignment, in: current) {
                        Label(tr(item.title), systemImage: "checkmark")
                    } else {
                        Label(tr(item.title), systemImage: item.symbol)
                    }
                }
            }
        } label: {
            Image(systemName: alignmentItem(current).symbol)
                .frame(width: 34, height: 32)
        }
        .accessibilityLabel(trMessage("Alignment"))
    }

    /// What an alignment option is called and drawn as.
    private func alignmentItem(_ alignment: NSTextAlignment) -> (title: String, symbol: String) {
        switch alignment {
        case .center: ("Align Center", "text.aligncenter")
        case .right: ("Align Right", "text.alignright")
        case .justified: ("Justify", "text.justify")
        default: ("Align Left", "text.alignleft")
        }
    }

    private func isCurrent(_ alignment: NSTextAlignment, in current: NSTextAlignment) -> Bool {
        switch (alignment, current) {
        case (.left, .left), (.left, .natural): true
        default: alignment == current
        }
    }

    /// How far the lines of the selected text sit apart.
    private var lineSpacingMenu: some View {
        _ = canvas.formattingRevision
        let current = canvas.selectedTextView?.currentLineSpacingMultiple ?? 1
        return Menu {
            ForEach(TextLineSpacing.allCases) { spacing in
                Button {
                    canvas.formatText { $0.applyLineSpacing(multiple: spacing.multiple) }
                } label: {
                    if abs(current - spacing.multiple) < 0.01 {
                        Label(tr(spacing.title), systemImage: "checkmark")
                    } else {
                        Label(tr(spacing.title), systemImage: "arrow.up.and.down.text.horizontal")
                    }
                }
            }
        } label: {
            Image(systemName: "arrow.up.and.down.text.horizontal")
                .frame(width: 34, height: 32)
        }
        .accessibilityLabel(trMessage("Line Spacing"))
    }

    // MARK: Eraser

    @ViewBuilder
    private var eraserModes: some View {
        if isVertical {
            toggleButton("Pixel Eraser", systemImage: "eraser", isOn: eraserMode(wholeStrokes: false))
            toggleButton("Whole Stroke Eraser", systemImage: "eraser.line.dashed", isOn: eraserMode(wholeStrokes: true))
            toggleButton("Highlighter Only", systemImage: "highlighter", isOn: $palette.eraseHighlighterOnly)
        } else {
            Picker("Eraser", selection: $palette.erasesWholeStrokes) {
                Text("Pixel").tag(false)
                Text("Whole Stroke").tag(true)
            }
            .pickerStyle(.segmented)
            .frame(width: 220)
            .onChange(of: palette.erasesWholeStrokes) { canvas.applyTool() }
            // Highlighter-only toggle for horizontal (upright) layout.
            toggleButton("Highlighter Only", systemImage: "highlighter", isOn: $palette.eraseHighlighterOnly)
        }
    }

    private func eraserMode(wholeStrokes: Bool) -> Binding<Bool> {
        Binding(
            get: { palette.erasesWholeStrokes == wholeStrokes },
            set: { isOn in
                guard isOn else { return }
                palette.erasesWholeStrokes = wholeStrokes
                canvas.applyTool()
            }
        )
    }

    /// Notability's "Tail": a short trail that follows the pencil, instead of
    /// the whole line fading after the pencil lifts.
    private var laserTailToggle: some View {
        let isOn = palette.laserLeavesTail
        return Button {
            palette.laserLeavesTail.toggle()
            canvas.applyTool()
        } label: {
            HStack(spacing: Theme.Spacing.sm) {
                Image(systemName: "scribble")
                if !isVertical {
                    Text("Tail")
                        .font(.footnote.weight(.medium))
                }
            }
            .padding(.horizontal, isVertical ? 0 : 10)
            .frame(minWidth: 38, minHeight: 32)
            .foregroundStyle(isOn ? Color.inkAccent : Color.primary)
            .background(isOn ? Color.inkAccent.opacity(0.15) : Color.clear, in: Capsule())
        }
        .accessibilityLabel("Laser Tail")
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    /// After erasing, go straight back to the tool used before the eraser.
    private var eraserReturnToggle: some View {
        let isOn = palette.returnsAfterErasing
        return Button {
            palette.returnsAfterErasing.toggle()
        } label: {
            HStack(spacing: Theme.Spacing.sm) {
                Image(systemName: "arrow.uturn.backward")
                if !isVertical {
                    Text("Back to Last Tool")
                        .font(.footnote.weight(.medium))
                }
            }
            .padding(.horizontal, isVertical ? 0 : 10)
            .frame(minWidth: 38, minHeight: 32)
            .foregroundStyle(isOn ? Color.inkAccent : Color.primary)
            .background(isOn ? Color.inkAccent.opacity(0.15) : Color.clear, in: Capsule())
        }
        .accessibilityLabel("Switch Back to the Last Tool After Erasing")
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    // MARK: Tools

    private func toolButton(_ tool: DrawingTool) -> some View {
        let isSelected = palette.tool == tool
        return Button {
            if isSelected, tool.usesWidth {
                isAdjustingWidth = true
            }
            palette.select(tool)
            canvas.applyTool()
        } label: {
            ZStack(alignment: markAlignment) {
                toolImage(tool, isSelected: isSelected)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: tool.isInking ? tipAlignment : .center)
                    .offset(tool.isInking ? penSink(isSelected: isSelected) : .zero)
                // Notability's mark under (or beside) the selected tool.
                Capsule()
                    .fill(isSelected ? Color.inkAccent : Color.clear)
                    .frame(width: isVertical ? 3 : 18, height: isVertical ? 18 : 3)
            }
            .frame(width: isVertical ? 44 : 34, height: isVertical ? 32 : 44)
            .clipped()
        }
        .accessibilityLabel(tr(tool.title))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder
    private func toolImage(_ tool: DrawingTool, isSelected: Bool) -> some View {
        if tool.isInking {
            // Realistic pens, like Apple Notes, pointing at the page.
            PenIcon(tool: tool, color: palette.style(for: tool).selectedColor.color)
                .frame(width: 22, height: 38)
                .shadow(color: .black.opacity(isSelected ? 0.28 : 0.16), radius: isSelected ? 3 : 1.5, y: 1)
                .rotationEffect(.degrees(penAngle))
                .frame(width: isVertical ? 38 : 22, height: isVertical ? 22 : 38)
        } else {
            Image(systemName: tool.systemImage)
                .font(.title3)
                .symbolVariant(isSelected ? .fill : .none)
                .foregroundStyle(isSelected ? Color.inkAccent : Color.primary)
        }
    }

    /// Pens point up in a horizontal bar and sideways toward the page when upright.
    private var penAngle: Double {
        switch edge {
        case .leading: 90
        case .trailing: -90
        case .top, .bottom: 0
        }
    }

    private var tipAlignment: Alignment {
        switch edge {
        case .leading: .trailing
        case .trailing: .leading
        case .top, .bottom: .top
        }
    }

    private var markAlignment: Alignment {
        switch edge {
        case .leading: .leading
        case .trailing: .trailing
        case .top, .bottom: .bottom
        }
    }

    /// Pens sit low in their slot and rise toward the page when picked.
    private func penSink(isSelected: Bool) -> CGSize {
        let depth: CGFloat = isSelected ? 2 : 8
        switch edge {
        case .leading: return CGSize(width: -depth, height: 0)
        case .trailing: return CGSize(width: depth, height: 0)
        case .top, .bottom: return CGSize(width: 0, height: depth)
        }
    }

    // MARK: Widths

    private func widthButtons(_ style: ToolStyle) -> some View {
        let widths = style.widths(for: palette.tool)
        let range = palette.tool.widthRange
        return AxisStack(vertical: isVertical, spacing: Theme.Spacing.sm) {
            ForEach(widths.indices, id: \.self) { index in
                Button {
                    if index == style.widthIndex {
                        isAdjustingWidth = true
                    } else {
                        palette.selectWidth(index)
                        canvas.applyTool()
                    }
                } label: {
                    // Each dot is sized like its width on the slider's scale.
                    let diameter = 4 + 20 * WidthLevelBar.position(forWidth: widths[index], in: range)
                    Circle()
                        .fill(Color.primary)
                        .frame(width: diameter, height: diameter)
                        .frame(width: 30, height: 30)
                        .background(index == style.widthIndex ? Color.inkAccent.opacity(0.2) : Color.clear, in: Circle())
                        .overlay(Circle().stroke(index == style.widthIndex ? Color.inkAccent : Color.clear, lineWidth: 1.5))
                }
                .accessibilityLabel(["Thin", "Medium", "Thick"][min(index, 2)])
            }
        }
        .popover(isPresented: $isAdjustingWidth) {
            widthSlider
                .presentationCompactAdaptation(.popover)
        }
    }

    /// The highlighter's own controls: how see-through it is, and whether it
    /// draws a straight line like Notability.
    private var highlighterButton: some View {
        Button {
            isAdjustingHighlighter = true
        } label: {
            Image(systemName: "circle.lefthalf.filled")
                .frame(width: 34, height: 32)
                .foregroundStyle(Color.inkAccent)
                .background(Color.inkAccent.opacity(0.12), in: RoundedRectangle(cornerRadius: Theme.Radius.sm))
        }
        .accessibilityLabel(trMessage("Highlighter Opacity and Line"))
        .popover(isPresented: $isAdjustingHighlighter) {
            highlighterPanel
                .presentationCompactAdaptation(.popover)
        }
    }

    private var highlighterPanel: some View {
        let percent = Int((palette.highlighterOpacity * 100).rounded())
        return VStack(alignment: .leading, spacing: Theme.Spacing.xxl) {
            // The highlight colour at the chosen see-through amount.
            RoundedRectangle(cornerRadius: Theme.Radius.sm, style: .continuous)
                .fill(palette.style(for: .highlighter).selectedColor.color.opacity(palette.highlighterOpacity))
                .frame(height: 44)
                .overlay(
                    RoundedRectangle(cornerRadius: Theme.Radius.sm, style: .continuous)
                        .stroke(Color.primary.opacity(0.12))
                )
            Label {
                Text(trMessage("Opacity: {}%").replacingOccurrences(of: "{}", with: String(percent)))
            } icon: {
                Image(systemName: "circle.lefthalf.filled")
            }
            .font(.subheadline.weight(.medium))
            Slider(value: $palette.highlighterOpacity, in: 0.12...0.7, step: 0.02)
                .onChange(of: palette.highlighterOpacity) {
                    canvas.applyTool()
                }
            Toggle(isOn: $palette.straightenHighlights) {
                VStack(alignment: .leading, spacing: Theme.Spacing.x2) {
                    Text("Straight Highlights")
                    Text("Highlights come out as straight, even lines that follow the text.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding()
        .frame(width: 320)
    }

    /// Notability-style width bar with a live preview stroke; drag along it to
    /// change the width smoothly.
    private var widthSlider: some View {
        let tool = palette.tool
        let style = palette.style(for: tool)
        let range = tool.inkWidthRange
        let current = tool.clampedWidth(style.selectedWidth(for: tool))
        let previewColor = tool.isInking ? style.selectedColor.color : Color.secondary
        // The box keeps its size; only the line in it grows and shrinks. Tools
        // wider than the box are drawn to scale, so every step still shows.
        let previewHeight: CGFloat = 92
        let previewScale = min(1, (previewHeight - 28) / max(range.upperBound, 1))

        return VStack(spacing: Theme.Spacing.xxl) {
            // Preview of the stroke at the chosen width.
            Canvas { context, size in
                var wave = Path()
                wave.move(to: CGPoint(x: 12, y: size.height / 2))
                wave.addCurve(
                    to: CGPoint(x: size.width - 12, y: size.height / 2),
                    control1: CGPoint(x: size.width * 0.35, y: size.height / 2 - 14),
                    control2: CGPoint(x: size.width * 0.65, y: size.height / 2 + 14)
                )
                let opacity = tool == .highlighter ? palette.highlightAlpha : 1
                let lineWidth = max(current * previewScale, 0.75)
                if style.ignoresPressure(for: tool) || !tool.isInking {
                    context.stroke(
                        wave,
                        with: .color(previewColor.opacity(opacity)),
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                    )
                } else {
                    // With pressure on, the stroke swells smoothly toward the
                    // middle, like a real pen stroke.
                    // Drawn in one layer, so the overlapping pieces of see-through
                    // ink don't darken where they meet.
                    let pieces = 40
                    var faded = context
                    faded.opacity = opacity
                    faded.drawLayer { layer in
                        for piece in 0..<pieces {
                            let start = Double(piece) / Double(pieces)
                            let middle = start + 0.5 / Double(pieces)
                            let factor: Double = 0.45 + 0.55 * Math.sine(Double.pi * middle)
                            layer.stroke(
                                wave.trimmedPath(from: start, to: start + 1 / Double(pieces) + 0.004),
                                with: .color(previewColor),
                                style: StrokeStyle(lineWidth: lineWidth * factor, lineCap: .round)
                            )
                        }
                    }
                }
            }
            .frame(height: previewHeight)

            // Levels 1...20, mapped onto the tool's real width range.
            WidthLevelBar(position: Binding(
                get: { WidthLevelBar.position(forWidth: current, in: range) },
                set: {
                    palette.setSelectedWidth(WidthLevelBar.width(atPosition: $0, in: range))
                    canvas.applyTool()
                }
            ))
            if tool.isInking {
                Divider()
                Toggle(isOn: Binding(
                    get: { !palette.style(for: tool).ignoresPressure(for: tool) },
                    set: { palette.setIgnoresPressure(!$0) }
                )) {
                    VStack(alignment: .leading, spacing: Theme.Spacing.x2) {
                        Text("Pressure Sensitivity")
                        Text("Off keeps the width even however hard you press.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                if tool != .highlighter {
                    Toggle(isOn: Binding(
                        get: { palette.neonOn },
                        set: { on in
                            palette.neonOn = on
                            canvas.applyTool()
                        }
                    )) {
                        VStack(alignment: .leading, spacing: Theme.Spacing.x2) {
                            Text("Neon Glow")
                            Text("Adds a soft halo of the same colour behind every stroke.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .tint(Color.inkAccent)
                }
            }
        }
        .padding()
        .frame(width: 340)
    }

    // MARK: Controls

    /// The handle for dragging the toolbar to another edge.
    private var grip: some View {
        Capsule()
            .fill(Color.secondary.opacity(0.55))
            .frame(width: isVertical ? 26 : 5, height: isVertical ? 5 : 26)
            .frame(width: isVertical ? 44 : 24, height: isVertical ? 24 : 44)
            .contentShape(Rectangle())
            .gesture(moveGesture)
            .onChange(of: isMoving) {
                if !isMoving { onMoveCancelled() }
            }
            .accessibilityLabel("Move Toolbar")
            .accessibilityHint("Drag to any edge of the screen.")
    }

    private var moveGesture: some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .named(ToolbarPlacement.coordinateSpace))
            .updating($isMoving) { _, moving, _ in moving = true }
            .onChanged { onMove($0) }
            .onEnded { onMoveEnded($0) }
    }

    /// Chevrons point toward the edge to collapse and away from it to expand.
    private var collapseSymbol: String {
        switch edge {
        case .top: "chevron.up"
        case .bottom: "chevron.down"
        case .leading: "chevron.left"
        case .trailing: "chevron.right"
        }
    }

    private var expandSymbol: String {
        switch edge {
        case .top: "chevron.down"
        case .bottom: "chevron.up"
        case .leading: "chevron.right"
        case .trailing: "chevron.left"
        }
    }

    private func colorSwatch(_ color: InkColor, isSelected: Bool, size: CGFloat = 26, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Circle()
                .fill(color.color)
                .frame(width: size, height: size)
                .overlay(Circle().stroke(Color.primary.opacity(0.15), lineWidth: 1))
                .padding(3)
                .overlay(Circle().stroke(isSelected ? Color.inkAccent : Color.clear, lineWidth: 2.5))
        }
        .accessibilityLabel("Color")
    }

    /// Brings up the keyboard, which iPadOS hides after a tap with Apple Pencil.
    private var showKeyboardButton: some View {
        Button {
            canvas.showKeyboard()
            KeyboardHelp.checkAfterShowing { keyboardHelp = $0 }
        } label: {
            HStack(spacing: Theme.Spacing.sm) {
                Image(systemName: "keyboard")
                if !isVertical {
                    Text("Show Keyboard")
                        .font(.footnote.weight(.medium))
                }
            }
            .padding(.horizontal, isVertical ? 0 : 10)
            .frame(minWidth: 38, minHeight: 32)
            .foregroundStyle(.white)
            .background(Color.inkAccent, in: Capsule())
        }
        .accessibilityLabel("Show Keyboard")
        .alert(
            "Keyboard",
            isPresented: Binding(get: { keyboardHelp != nil }, set: { if !$0 { keyboardHelp = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(keyboardHelp ?? "")
        }
    }

    /// Typing on the keyboard, or handwriting turned into text.
    private var textInputModeButton: some View {
        _ = canvas.formattingRevision
        let mode = TextInputMode.current
        return Button {
            canvas.toggleTextInputMode()
        } label: {
            HStack(spacing: Theme.Spacing.sm) {
                Image(systemName: mode.switchSymbol)
                if !isVertical {
                    Text(mode == .keyboard ? "Write with Pencil" : "Use Keyboard")
                        .font(.footnote.weight(.medium))
                }
            }
            .padding(.horizontal, isVertical ? 0 : 10)
            .frame(minWidth: 38, minHeight: 32)
            .background(Color.inkAccent.opacity(0.12), in: Capsule())
        }
        .accessibilityLabel(trMessage(mode.switchLabel))
    }

    private func formatButton(_ systemImage: String, label: String, isOn: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .frame(width: 34, height: 32)
                .foregroundStyle(isOn ? Color.inkAccent : Color.primary)
                .background(isOn ? Color.inkAccent.opacity(0.15) : Color.clear, in: RoundedRectangle(cornerRadius: Theme.Radius.sm))
        }
        .accessibilityLabel(trMessage(label))
    }

    private var deleteButton: some View {
        Button(role: .destructive) {
            canvas.deleteSelectedElement()
        } label: {
            Image(systemName: "trash")
                .frame(width: 34, height: 32)
        }
        .disabled(canvas.selectedElementIsLocked)
        .accessibilityLabel("Delete")
    }

    /// Lock and stacking order for the selected element.
    private var elementArrangementControls: some View {
        Group {
            let locked = canvas.selectedElementIsLocked
            Button {
                canvas.toggleLockSelectedElement()
            } label: {
                Image(systemName: locked ? "lock.fill" : "lock.open")
                    .frame(width: 34, height: 32)
                    .foregroundStyle(locked ? Color.inkAccent : Color.primary)
                    .background(locked ? Color.inkAccent.opacity(0.15) : Color.clear, in: RoundedRectangle(cornerRadius: Theme.Radius.sm))
            }
            .accessibilityLabel(tr(locked ? "Unlock" : "Lock"))
            Button {
                canvas.sendSelectedElementBackward()
            } label: {
                Image(systemName: "square.2.layers.3d.bottom.filled")
                    .frame(width: 34, height: 32)
            }
            .accessibilityLabel(tr("Send Backward"))
            Button {
                canvas.bringSelectedElementForward()
            } label: {
                Image(systemName: "square.2.layers.3d.top.filled")
                    .frame(width: 34, height: 32)
            }
            .accessibilityLabel(tr("Bring Forward"))
        }
    }

    private func toggleButton(_ title: String, systemImage: String, isOn: Binding<Bool>) -> some View {
        Button {
            isOn.wrappedValue.toggle()
        } label: {
            icon(systemImage)
                .foregroundStyle(isOn.wrappedValue ? Color.inkAccent : Color.primary)
                .background(isOn.wrappedValue ? Color.inkAccent.opacity(0.15) : Color.clear, in: RoundedRectangle(cornerRadius: 9))
        }
        .accessibilityLabel(tr(title))
    }

    private func icon(_ systemImage: String) -> some View {
        Image(systemName: systemImage)
            .font(.title3)
            .frame(width: 38, height: isVertical ? 34 : 38)
    }

    /// A line of tips in a horizontal bar; an info button when upright.
    @ViewBuilder
    private func hint(_ text: String) -> some View {
        if isVertical {
            HintButton(text: text)
        } else {
            Text(tr(text))
                .font(.footnote)
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .frame(maxWidth: 520)
        }
    }

    private var barDivider: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.12))
            .frame(width: isVertical ? 26 : 1, height: isVertical ? 1 : 26)
            .padding(isVertical ? .vertical : .horizontal, 4)
    }

    /// The line between the tools and the options, as long as what it overlays.
    private var hairline: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.12))
            .frame(width: isVertical ? 1 : nil, height: isVertical ? nil : 1)
    }

    /// The content as it is when it fits, otherwise scrollable along `axis`.
    private func scrollingIfNeeded<Content: View>(_ axis: Axis.Set, @ViewBuilder content: () -> Content) -> some View {
        let built = content()
        return ViewThatFits(in: axis) {
            built
            ScrollView(axis, showsIndicators: false) {
                built
            }
        }
    }
}

/// An HStack, or a VStack when `vertical`.
private struct AxisStack<Content: View>: View {
    let vertical: Bool
    var spacing: CGFloat?
    @ViewBuilder let content: () -> Content

    var body: some View {
        if vertical {
            VStack(spacing: spacing, content: content)
        } else {
            HStack(spacing: spacing, content: content)
        }
    }
}

/// An info button showing a tip, for the upright toolbar where a line of
/// text does not fit.
private struct HintButton: View {
    let text: String
    @State private var isShowing = false

    var body: some View {
        Button {
            isShowing = true
        } label: {
            Image(systemName: "info.circle")
                .font(.title3)
                .frame(width: 38, height: 34)
        }
        .accessibilityLabel(tr(text))
        .popover(isPresented: $isShowing) {
            Text(tr(text))
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: 260)
                .padding()
                .presentationCompactAdaptation(.popover)
        }
    }
}

/// Opens the Refine Handwriting settings; lit while any is on.
private struct RefineHandwritingButton: View {
    @ObservedObject private var store = HandwritingSettingsStore.shared
    let size: CGSize
    @State private var isShowing = false

    var body: some View {
        Button {
            isShowing = true
        } label: {
            Image(systemName: "wand.and.stars")
                .font(.title3)
                .frame(width: size.width, height: size.height)
                .foregroundStyle(store.settings.isActive ? Color.inkAccent : Color.primary)
                .background(store.settings.isActive ? Color.inkAccent.opacity(0.15) : Color.clear, in: RoundedRectangle(cornerRadius: 9))
        }
        .accessibilityLabel("Refine Handwriting")
        .popover(isPresented: $isShowing) {
            HandwritingSettingsView()
                .presentationCompactAdaptation(.popover)
        }
    }
}
