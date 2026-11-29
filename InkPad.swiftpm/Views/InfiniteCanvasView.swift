import PhotosUI
import PencilKit
import SwiftUI

/// The postponed "infinite canvas": a pannable board of free-standing cards
/// with real layers. Cards can hold ink, text, images, notes, PDF pages or
/// links; nothing leaves the iPad.
struct InfiniteCanvasView: View {
    @EnvironmentObject private var store: LibraryStore
    @EnvironmentObject private var workspace: WorkspaceStore

    @State private var board: CanvasBoard?
    @State private var selectedID: UUID?
    @State private var offset: CGSize = .zero
    @State private var scale: CGFloat = 1
    @State private var panStart: CGSize?
    @State private var scaleStart: CGFloat?
    @State private var dragging: (id: UUID, start: CGPoint)?
    @State private var prompt: NamePrompt?
    @State private var showsLayers = false
    @State private var inkDraft: CanvasNode?
    @State private var showsNotePicker = false
    @State private var showsPDFPicker = false
    @State private var pdfPage = 1
    @State private var photoItem: PhotosPickerItem?
    @State private var showsPhotoPicker = false
    @State private var exported: ExportedFile?

    private var selected: CanvasNode? {
        guard let board, let selectedID else { return nil }
        return board.nodes.first { $0.id == selectedID }
    }

    private var visibleNodes: [CanvasNode] {
        guard let board else { return [] }
        let visible = Set(board.layers.filter(\.isVisible).map(\.id))
        return board.nodes.filter { visible.contains($0.layerID) }
    }

    var body: some View {
        Group {
            if let board {
                canvasArea(board)
            } else {
                ProgressView()
            }
        }
        .navigationTitle(tr("Infinite Canvas"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbar }
        .namePrompt($prompt)
        .inspector(isPresented: $showsLayers) {
            if let board {
                LayerPanel(board: Binding(
                    get: { board },
                    set: { save($0) }
                ), selected: $selectedID)
                    .environmentObject(workspace)
            }
        }
        .sheet(item: $inkDraft) { node in
            HandwrittenIdeaEditor(initial: inkData(node)) { data, text in
                var changed = node
                changed.kind = .ink(data ?? Data())
                changed.title = text.isEmpty ? tr("Handwriting") : text
                upsert(changed)
            }
        }
        .sheet(isPresented: $showsNotePicker) {
            notePicker { id in
                addNode(title: store.note(id)?.title ?? tr("Note"), kind: .note(id))
            }
        }
        .sheet(isPresented: $showsPDFPicker) {
            notePicker { id in
                addNode(title: "\(store.note(id)?.title ?? tr("PDF")) · \(trMessage("Page {}").replacingOccurrences(of: "{}", with: String(pdfPage)))", kind: .pdf(id, max(pdfPage - 1, 0)))
            }
        }
        .sheet(item: $exported) { file in
            ShareSheet(items: file.urls)
        }
        .photosPicker(isPresented: $showsPhotoPicker, selection: $photoItem, matching: .images)
        .onChange(of: photoItem) {
            Task {
                guard let item = photoItem else { return }
                photoItem = nil
                if let data = try? await item.loadTransferable(type: Data.self) {
                    addNode(title: tr("Picture"), kind: .image(data))
                }
            }
        }
        .task {
            if board == nil {
                if let first = workspace.canvases.first {
                    board = first
                } else {
                    let made = workspace.saveCanvas(CanvasBoard(name: tr("My Canvas")))
                    board = made
                }
            }
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button {
                prompt = NamePrompt(
                    title: tr("Rename Canvas"),
                    initialText: board?.name ?? "",
                    confirmTitle: tr("Save")
                ) { name in
                    guard var current = board else { return }
                    current.name = name
                    save(current)
                }
            } label: {
                Label(tr("Rename"), systemImage: "pencil")
            }
        }
        ToolbarItemGroup(placement: .primaryAction) {
            Menu {
                Button {
                    prompt = NamePrompt(title: tr("New Text Card"), initialText: "", confirmTitle: tr("Add")) { text in
                        guard !text.isEmpty else { return }
                        addNode(title: text, kind: .text(text))
                    }
                } label: {
                    Label(tr("Text Card"), systemImage: "text.bubble")
                }
                Button {
                    let node = CanvasNode(title: tr("Handwriting"), kind: .ink(Data()), layerID: activeLayerID)
                    inkDraft = node
                } label: {
                    Label(tr("Handwriting"), systemImage: "pencil.and.scribble")
                }
                Button { showsNotePicker = true } label: {
                    Label(tr("Note Card"), systemImage: "doc")
                }
                Button { showsPhotoPicker = true } label: {
                    Label(tr("Picture"), systemImage: "photo")
                }
                Button { showsPDFPicker = true } label: {
                    Label(tr("PDF Page"), systemImage: "doc.richtext")
                }
                Button {
                    prompt = NamePrompt(title: tr("Link"), initialText: "https://", confirmTitle: tr("Add")) { text in
                        guard !text.isEmpty else { return }
                        addNode(title: text, kind: .link(text))
                    }
                } label: {
                    Label(tr("Link"), systemImage: "link")
                }
            } label: {
                Label(tr("Add Card"), systemImage: "plus")
            }
            Button {
                guard let board else { return }
                if let url = try? CanvasPDFExporter.export(board) { exported = ExportedFile(url: url) }
            } label: {
                Label(tr("Export PDF"), systemImage: "square.and.arrow.up")
            }
            Button {
                showsLayers.toggle()
            } label: {
                Label(tr("Layers"), systemImage: "square.stack.3d.up")
            }
            Button {
                offset = .zero
                scale = 1
            } label: {
                Label(tr("Center"), systemImage: "scope")
            }
        }
    }

    private var activeLayerID: UUID {
        selected?.layerID ?? board?.layers.last?.id ?? UUID()
    }

    private func canvasArea(_ board: CanvasBoard) -> some View {
        GeometryReader { geometry in
            ZStack {
                Canvas { context, size in
                    var dots = Path()
                    let step: CGFloat = 48 * scale
                    let startX = (offset.width.truncatingRemainder(dividingBy: step) + step).truncatingRemainder(dividingBy: step)
                    let startY = (offset.height.truncatingRemainder(dividingBy: step) + step).truncatingRemainder(dividingBy: step)
                    var x = startX
                    while x < size.width {
                        var y = startY
                        while y < size.height {
                            dots.addEllipse(in: CGRect(x: x - 1, y: y - 1, width: 2, height: 2))
                            y += step
                        }
                        x += step
                    }
                    context.fill(dots, with: .color(Color.secondary.opacity(0.25)))
                }
                .allowsHitTesting(false)

                ForEach(visibleNodes) { node in
                    nodeCard(node)
                        .position(screen(node.position, in: geometry.size))
                        .gesture(nodeDrag(node))
                        .onTapGesture { selectedID = node.id }
                }
            }
            .clipped()
            .background {
                Color.clear
                    .contentShape(Rectangle())
                    .gesture(pan)
                    .simultaneousGesture(zoom)
                    .onTapGesture { selectedID = nil }
            }
        }
        .screenBackdrop(.plain)
    }

    private func screen(_ point: CGPoint, in size: CGSize) -> CGPoint {
        CGPoint(
            x: size.width / 2 + offset.width + point.x * scale,
            y: size.height / 2 + offset.height + point.y * scale
        )
    }

    private var pan: some Gesture {
        DragGesture()
            .onChanged { value in
                guard dragging == nil else { return }
                let start = panStart ?? offset
                panStart = start
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    offset = CGSize(width: start.width + value.translation.width, height: start.height + value.translation.height)
                }
            }
            .onEnded { _ in panStart = nil }
    }

    private var zoom: some Gesture {
        MagnificationGesture()
            .onChanged { value in
                let start = scaleStart ?? scale
                scaleStart = start
                scale = min(max(start * value, 0.25), 3)
            }
            .onEnded { _ in scaleStart = nil }
    }

    private func nodeDrag(_ node: CanvasNode) -> some Gesture {
        DragGesture()
            .onChanged { value in
                guard let layer = board?.layers.first(where: { $0.id == node.layerID }), !layer.isLocked else { return }
                var transaction = Transaction()
                transaction.disablesAnimations = true
                if dragging?.id != node.id {
                    dragging = (node.id, node.position)
                    selectedID = node.id
                }
                guard let start = dragging?.start else { return }
                withTransaction(transaction) {
                    move(node, to: CGPoint(
                        x: start.x + value.translation.width / scale,
                        y: start.y + value.translation.height / scale
                    ))
                }
            }
            .onEnded { _ in
                dragging = nil
                if let board { save(board) }
            }
    }

    @ViewBuilder
    private func nodeCard(_ node: CanvasNode) -> some View {
        let width = node.size.width * scale
        let height = node.size.height * scale
        VStack(alignment: .leading, spacing: 6) {
            switch node.kind {
            case let .text(text):
                Text(text).font(.body).lineLimit(6)
            case let .ink(data):
                if let image = inkImage(data) {
                    Image(uiImage: image).resizable().scaledToFit()
                } else {
                    Label(tr("Handwriting"), systemImage: "pencil.and.scribble")
                }
            case let .note(id):
                Label(store.note(id)?.title ?? tr("Missing Note"), systemImage: "doc.text")
                Text(tr("Tap to open")).font(.caption2).foregroundStyle(.secondary)
            case let .image(data):
                if let image = UIImage(data: data) {
                    Image(uiImage: image).resizable().scaledToFit()
                }
            case let .pdf(id, page):
                Label("\(store.note(id)?.title ?? tr("PDF")) · \(page + 1)", systemImage: "doc.richtext")
                Text(tr("Tap to open the page")).font(.caption2).foregroundStyle(.secondary)
            case let .link(url):
                Label(url, systemImage: "link").lineLimit(3)
            }
        }
        .padding(10)
        .frame(width: width, height: height)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(selectedID == node.id ? Color.inkAccent : Color.secondary.opacity(0.3), lineWidth: selectedID == node.id ? 2 : 1)
        )
        .rotationEffect(.degrees(node.rotation))
        .shadow(color: .black.opacity(selectedID == node.id ? 0.22 : 0.08), radius: 8, y: 4)
        .onTapGesture {
            activate(node)
        }
        .contextMenu {
            Button(tr("Text Card")) {
                prompt = NamePrompt(title: tr("Edit Card"), initialText: node.title, confirmTitle: tr("Save")) { text in
                    var changed = node
                    changed.kind = .text(text)
                    changed.title = text
                    upsert(changed)
                }
            }
            Button(tr("Delete Card"), role: .destructive) { remove(node.id) }
        }
    }

    private func activate(_ node: CanvasNode) {
        selectedID = node.id
        switch node.kind {
        case let .note(id), let .pdf(id, _):
            CommandCenter.shared.openNote(id)
        case let .link(url):
            if let link = URL(string: url) { UIApplication.shared.open(link) }
        case .ink:
            inkDraft = node
        default:
            break
        }
    }

    private func inkImage(_ data: Data) -> UIImage? {
        guard !data.isEmpty, let drawing = try? PKDrawing(data: data), !drawing.strokes.isEmpty else { return nil }
        return InkSnapshot.onWhite(of: drawing, from: drawing.bounds, scale: 1)
    }

    private func inkData(_ node: CanvasNode) -> Data? {
        if case let .ink(data) = node.kind { return data.isEmpty ? nil : data }
        return nil
    }

    private func move(_ node: CanvasNode, to point: CGPoint) {
        guard var board else { return }
        guard let index = board.nodes.firstIndex(where: { $0.id == node.id }) else { return }
        board.nodes[index].position = point
        self.board = board
    }

    private func addNode(title: String, kind: CanvasNodeKind) {
        guard var board else { return }
        let node = CanvasNode(
            title: title,
            kind: kind,
            position: CGPoint(x: -offset.width / scale, y: -offset.height / scale),
            layerID: activeLayerID
        )
        board.nodes.append(node)
        selectedID = node.id
        save(board)
    }

    private func upsert(_ node: CanvasNode) {
        guard var board else { return }
        if let index = board.nodes.firstIndex(where: { $0.id == node.id }) {
            board.nodes[index] = node
        } else {
            board.nodes.append(node)
        }
        save(board)
    }

    private func remove(_ id: UUID) {
        guard var board else { return }
        board.nodes.removeAll { $0.id == id }
        if selectedID == id { selectedID = nil }
        save(board)
    }

    private func save(_ board: CanvasBoard) {
        self.board = workspace.saveCanvas(board)
    }

    @ViewBuilder
    private func notePicker(pick: @escaping (UUID) -> Void) -> some View {
        NavigationStack {
            List(store.notes) { note in
                Button {
                    pick(note.id)
                } label: {
                    Label {
                        Text(verbatim: note.title)
                    } icon: {
                        Image(systemName: note.isText ? "doc.text" : "pencil.and.scribble")
                    }
                }
            }
            .navigationTitle(tr("Choose a Note"))
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("Done")) {
                        showsNotePicker = false
                        showsPDFPicker = false
                    }
                }
            }
        }
    }
}

/// The layer drawer: order, visibility, locks and card assignment.
private struct LayerPanel: View {
    @Binding var board: CanvasBoard
    @Binding var selected: UUID?
    @EnvironmentObject private var workspace: WorkspaceStore

    var body: some View {
        List {
            Section(tr("Layers")) {
                ForEach(board.layers.indices, id: \.self) { index in
                    HStack {
                        Button { board.layers[index].isVisible.toggle(); commit() } label: {
                            Image(systemName: board.layers[index].isVisible ? "eye" : "eye.slash")
                        }
                        .buttonStyle(.plain)
                        Button { board.layers[index].isLocked.toggle(); commit() } label: {
                            Image(systemName: board.layers[index].isLocked ? "lock.fill" : "lock.open")
                        }
                        .buttonStyle(.plain)
                        TextField(tr("Name"), text: Binding(
                            get: { board.layers[index].name },
                            set: { board.layers[index].name = $0; commit() }
                        ))
                        .textFieldStyle(.plain)
                    }
                }
                .onMove { from, to in
                    board.layers.move(fromOffsets: from, toOffset: to)
                    commit()
                }
                Button(tr("Add Layer")) {
                    board.layers.append(CanvasLayer(name: trMessage("Layer {}").replacingOccurrences(of: "{}", with: String(board.layers.count + 1))))
                    commit()
                }
            }
            Section(tr("Selected Card")) {
                if let id = selected, let node = board.nodes.first(where: { $0.id == id }) {
                    Picker(tr("Layer"), selection: Binding(
                        get: { node.layerID },
                        set: { new in
                            guard let index = board.nodes.firstIndex(where: { $0.id == id }) else { return }
                            board.nodes[index].layerID = new
                            commit()
                        }
                    )) {
                        ForEach(board.layers) { layer in
                            Text(layer.name).tag(layer.id)
                        }
                    }
                    Stepper(value: Binding(
                        get: { node.rotation },
                        set: { new in
                            guard let index = board.nodes.firstIndex(where: { $0.id == id }) else { return }
                            board.nodes[index].rotation = new
                            commit()
                        }
                    ), in: -180...180, step: 5) {
                        Text(trMessage("{}°").replacingOccurrences(of: "{}", with: String(Int(node.rotation))))
                    }
                } else {
                    Text(tr("Tap a card to choose its layer.")).foregroundStyle(.secondary)
                }
            }
        }
        .listStyle(.insetGrouped)
    }

    private func commit() { _ = workspace.saveCanvas(board) }
}
