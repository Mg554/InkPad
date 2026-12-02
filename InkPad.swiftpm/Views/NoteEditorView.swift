import PhotosUI
import PencilKit
import SwiftUI
import UniformTypeIdentifiers

struct NoteEditorView: View {
    @EnvironmentObject private var store: LibraryStore
    @EnvironmentObject private var palette: ToolPalette
    @EnvironmentObject private var workspace: WorkspaceStore
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dismiss) private var dismiss
    let noteID: UUID

    @StateObject private var session = EditorSession()
    @State private var exportedFile: ExportedFile?
    @State private var isExporting = false
    @State private var isShowingExportOptions = false
    @State private var isShowingTemplates = false
    @AppStorage("showPageSidebar") private var isShowingPages = false
    @AppStorage("showsMinimap") private var isShowingMinimap = false
    @State private var isPickingPhoto = false
    @State private var isPickingImageFile = false
    @State private var photoItem: PhotosPickerItem?
    @State private var prompt: NamePrompt?
    @AppStorage("pencilOnly") private var pencilOnly = true
    @AppStorage("toolbarEdge") private var toolbarEdge: ToolbarEdge = .top
    @AppStorage("toolbarAlignment") private var toolbarAlignment: ToolbarAlignment = .center
    @AppStorage("toolbarHidden") private var isToolbarHidden = false
    @AppStorage("simpleMode") private var simpleMode = false
    @AppStorage("autoHideHud") private var autoHideHud = true
    @State private var hudIsHidden = false
    @State private var toolbarBeforeHud = false
    @State private var hudRestoreTask: Task<Void, Never>?
    @State private var unlockedPages: Set<Int> = []
    /// While the toolbar is dragged: where it would dock (the drag itself
    /// stays inside the toolbar, so the page doesn't redraw on every move).
    @State private var dropTarget: ToolbarPlacement?
    @State private var recordingToDelete: AudioRecording?
    @State private var slidesRequest: SlidesRequest?
    @State private var studyRequest: SlidesRequest?
    /// Lasso › Think (Write → Think → Build).
    @State private var thinkRequest: ThinkRequest?
    @State private var reminderRequest: NoteReminderRequest?
    @State private var isShowingLiving = false
    @State private var livingTab = LivingTab.related
    /// What the side panel shows: Living Notes or the book's chapters.
    @State private var showsBookPanel = false
    @State private var bookResult: BookResult?
    @State private var isInsertingPages = false
    @State private var isSendingPages = false
    @State private var areaRequest: AreaRequest?
    /// The notebook beside the book.
    @StateObject private var notebook = NotebookController()
    @AppStorage("notebookWidth") private var notebookWidth: Double = 420
    @State private var notebookDragStart: Double?
    @State private var notebookSend: AreaRequest?
    /// Focus Mode in this note.
    @ObservedObject private var focus = FocusSession.shared
    @ObservedObject private var exam = ExamSession.shared
    @State private var showsCompanion = false
    /// Ask This Page in the side panel.
    @State private var showsAsk = false
    /// Writing tools: sticky notes, stickers and Reading Mode.
    @State private var stickyRequest: StickyRequest?
    @State private var isShowingStickies = false
    @State private var isShowingStickers = false
    /// Threaded anchored comments.
    @State private var commentRequest: CommentRequest?
    @State private var isShowingComments = false
    @State private var isReading = false
    @State private var toolbarWasHiddenBeforeReading = false
    @State private var toolbarWasHiddenBeforeExam = false
    /// Split workspace: another note or PDF beside this one.
    @StateObject private var split = SplitController()
    @State private var isPickingBeside = false
    @State private var workspacePrompt: NamePrompt?
    /// Insight tools: time-lapse, confidence, macros, exam and marginalia.
    @State private var showsTimeline = false
    @State private var showsConfidence = false
    @State private var showsMacro = false
    @State private var showsExam = false
    @State private var showsFocusPanel = false
    @State private var showsMarginalia = false
    @State private var showsRecall = false
    @State private var showsActivities = false
    @State private var showsLecturePack = false
    @State private var findRequest: FindOnPageRequest?
    /// Luxury AI tier, off by default: a heatmap of hesitation spots.
    @AppStorage("luxuryConfusionHeatmap") private var showsHeatmap = false
    @State private var frictionReport: FrictionReport?
    @State private var confusionSpot: FrictionPoint?
    @State private var pendingAsk: String?
    /// Luxury AI tier, off by default: an offline Socratic question in the margin.
    @AppStorage("luxuryGhostMargin") private var showsGhost = false
    @State private var ghostQuestion: GhostQuestion?
    @State private var showsLiveMath = false
    @State private var liveMathLines: [MathLine] = []
    @State private var sketch3D: Sketch3DRequest?

    private var canvas: CanvasController { session.canvas }
    private var title: String { store.note(noteID)?.title ?? "Note" }
    private var toolbarPlacement: ToolbarPlacement {
        ToolbarPlacement(edge: toolbarEdge, alignment: toolbarAlignment)
    }

    var body: some View {
        Group {
            if let content = session.initialContent, let background = session.background {
                HStack(spacing: 0) {
                    mainArea(content: content, background: background)
                    if notebook.isOpen {
                        notebookColumn
                            .transition(.move(edge: .trailing))
                    }
                    if isShowingPages, let snapshot = session.snapshot {
                        Divider()
                        PageSidebar(
                            canvas: canvas,
                            session: session,
                            noteID: noteID,
                            content: snapshot,
                            revision: session.snapshotRevision,
                            background: background,
                            insertPage: { session.insertPage(after: $0) },
                            deletePage: { session.deletePage(at: $0) },
                            movePage: { session.movePage(from: $0, to: $1) }
                        )
                        .transition(.move(edge: .trailing))
                    }
                }
                .animation(.snappy(duration: 0.25), value: isShowingPages)
                .animation(.snappy(duration: 0.25), value: notebook.isOpen)
            } else if let loadError = session.loadError {
                ContentUnavailableView(
                    "Could Not Open Note",
                    systemImage: "exclamationmark.triangle",
                    description: Text(trMessage(loadError))
                )
            } else {
                ProgressView()
            }
        }
        .task(id: showsHeatmap) {
            if showsHeatmap { analyzeFriction() }
        }
        .task(id: showsGhost) {
            await prepareGhost()
        }
        .overlay {
            if isExporting {
                ProgressView("Exporting…")
                    .padding(24)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: Theme.Radius.xxl))
            }
        }
        .navigationTitle(tr(title))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbar }
        .namePrompt($prompt)
        .paletteNoteCommands(noteID) { paletteCommands }
        .sheet(item: $exportedFile) { file in
            ShareSheet(items: file.urls)
        }
        .sheet(isPresented: $isShowingExportOptions) {
            ExportOptionsView(pageCount: canvas.pageCount, currentPage: canvas.currentPage) { options in
                export(options)
            }
        }
        .sheet(isPresented: $isShowingTemplates) {
            TemplateGallery(
                template: session.metadata?.template ?? .lined,
                paper: session.metadata?.paperColor ?? .white
            ) { template, paper in
                session.updateMetadata {
                    $0.template = template
                    $0.paperColor = paper == .white ? nil : paper
                }
            }
        }
        .sheet(isPresented: $isPickingImageFile) {
            DocumentPicker(contentTypes: [.image]) { urls in
                for url in urls {
                    if let data = try? Data(contentsOf: url) { insertImage(data) }
                    try? FileManager.default.removeItem(at: url)
                }
            }
            .ignoresSafeArea()
        }
        .photosPicker(isPresented: $isPickingPhoto, selection: $photoItem, matching: .images)
        .onChange(of: photoItem) {
            guard let item = photoItem else { return }
            photoItem = nil
            Task {
                if let data = try? await item.loadTransferable(type: Data.self) {
                    insertImage(data)
                }
            }
        }
        .confirmationDialog(
            "Delete \"\(recordingToDelete?.title ?? "")\"?",
            isPresented: Binding(
                get: { recordingToDelete != nil },
                set: { if !$0 { recordingToDelete = nil } }
            ),
            titleVisibility: .visible,
            presenting: recordingToDelete
        ) { recording in
            Button("Delete Recording", role: .destructive) {
                session.deleteRecording(recording.id)
            }
        } message: { _ in
            Text("The audio is deleted. What you wrote stays.")
        }
        .fullScreenCover(item: $slidesRequest) { request in
            DeckGeneratorView(sources: [noteID], liveContent: [noteID: request.content])
                .environmentObject(store)
                .environmentObject(workspace)
        }
        .sheet(item: $studyRequest) { request in
            StudyView(sources: [noteID], liveContent: [noteID: request.content], isSheet: true)
                .environmentObject(store)
                .environmentObject(workspace)
        }
        .sheet(item: $reminderRequest) { request in
            ReminderEditor(draft: request.draft())
                .environmentObject(store)
        }
        .sheet(item: $thinkRequest) { request in
            ThinkView(noteID: noteID, text: request.text, mode: request.mode, image: request.image) { markdown, title in
                canvas.placeText(TextBoxStyle.attributed(markdown: markdown, title: title), below: request.anchor)
            }
                .environmentObject(store)
                .environmentObject(workspace)
        }
        .onAppear {
            focus.openEditors += 1
            SyncEngine.shared.openNotes.insert(noteID)
            NoteOpsLog.append(.opened, to: store.noteDirectory(noteID))
        }
        .task {
            session.load(noteID: noteID, store: store)
            canvas.onThink = { text, rect, mode in
                let chosen = ThinkMode(rawValue: mode) ?? .explain
                let picture = canvas.picture(of: rect)?.jpegData(compressionQuality: 0.8)
                thinkRequest = ThinkRequest(text: text, anchor: rect, mode: chosen, image: picture)
            }
            canvas.livingNoteID = noteID
            canvas.aiNoteID = noteID
            canvas.mayUseAI = { id, onDevice in store.mayUseAI(id, onDevice: onDevice) }
            canvas.onReadArea = { image, rect in areaRequest = AreaRequest(image: image, rect: rect) }
            canvas.onConcept = { CommandCenter.shared.sheet = .concept($0) }
            if session.snapshot?.pdf != nil {
                canvas.onSendToNotebook = { image, rect in notebookSend = AreaRequest(image: image, rect: rect) }
            }
            canvas.onRemind = { text in
                let title = text.trimmingCharacters(in: .whitespacesAndNewlines)
                reminderRequest = NoteReminderRequest(noteID: noteID, title: title.isEmpty ? self.title : title)
            }
            connectWritingTools()
        }
        .overlay {
            FloatingPlacement(key: "livingBubble", x: 0.05, y: 0.92) {
            LivingBubble(noteID: noteID, isText: false) { tab in
                livingTab = tab
                showsBookPanel = false
                showsCompanion = false
                showsAsk = false
                isShowingLiving = true
            }
            }
        }
        .inspector(isPresented: $isShowingLiving) {
            sidePanel
                .inspectorColumnWidth(min: 300, ideal: 360, max: 440)
        }
        .sheet(isPresented: $showsFocusPanel) {
            FocusPanel()
                .environmentObject(workspace)
        }
        .modifier(FocusHUD(
            isActive: isFocusingHere,
            canvas: canvas,
            showsCompanion: Binding(get: { showsCompanion && isShowingLiving }, set: { show in
                showsCompanion = show
                showsBookPanel = false
                showsAsk = false
                isShowingLiving = show
            }),
            noteID: noteID,
            end: endFocus
        ))
        .modifier(WritingSheets(
            stickyRequest: $stickyRequest,
            isShowingStickies: $isShowingStickies,
            isShowingStickers: $isShowingStickers,
            commentRequest: $commentRequest,
            isShowingComments: $isShowingComments,
            stickyGroups: { stickyGroups },
            stickyItems: { stickyItems },
            finishSticky: finishSticky,
            openSticky: openSticky,
            commentItems: { commentItems },
            finishComment: finishComment,
            openComment: openComment,
            insertSticker: insertSticker,
            insertInk: insertInk
        ))
        .toolbar(isReading ? .hidden : .automatic, for: .navigationBar)
        .statusBarHidden(isReading)
        .overlay(alignment: .bottom) {
            if !isReading, !exam.isActive {
                AddPagePullTab { insertPageAbove() }
                    .padding(.bottom, 10)
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if hudIsHidden, !isReading, !exam.isActive {
                Button {
                    hudRestoreTask?.cancel()
                    restoreHud()
                } label: {
                    Label("Show Tools", systemImage: "eye")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(.regularMaterial, in: Capsule())
                }
                .buttonStyle(.plain)
                .padding(14)
            }
        }
        .overlay {
            if session.isPageLocked(canvas.currentPage), !unlockedPages.contains(canvas.currentPage) {
                ZStack {
                    Color(uiColor: .systemBackground).opacity(0.97).ignoresSafeArea()
                    VStack(spacing: Theme.Spacing.lg) {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 44))
                            .foregroundStyle(Color.inkAccent)
                        Text("This Page Is Locked").font(.title3.weight(.semibold))
                        Button {
                            unlockCurrentPage()
                        } label: {
                            Label("Unlock with Face ID", systemImage: "faceid")
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
            }
        }
        .overlay(alignment: .topTrailing) {
            if isReading {
                Button {
                    setReading(false)
                } label: {
                    Label("Done Reading", systemImage: "book.closed")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(.regularMaterial, in: Capsule())
                        .shadow(color: .black.opacity(0.12), radius: 6, y: 2)
                }
                .padding(16)
            }
        }
        .modifier(NotebookSendDialog(request: $notebookSend) { request, asText in
            sendToNotebook(request, asText: asText)
        })
        .modifier(BookSheets(
            noteID: noteID,
            session: session,
            canvas: canvas,
            title: title,
            bookResult: $bookResult,
            isInsertingPages: $isInsertingPages,
            isSendingPages: $isSendingPages,
            areaRequest: $areaRequest
        ))
        .modifier(SplitWiring(split: split, palette: palette, mainCanvas: canvas))
        .modifier(InsightEditorTools(
            noteID: noteID, title: title, canvas: canvas, page: canvas.currentPage,
            content: { session.currentContent() },
            showsTimeline: $showsTimeline, showsConfidence: $showsConfidence,
            showsMacro: $showsMacro, showsExam: $showsExam,
            showsMarginalia: $showsMarginalia, exportedFile: $exportedFile,
            onMacroAction: runMacro
        ))
        .sheet(isPresented: $isPickingBeside) {
            NotePickerSheet(excluding: noteID, title: "Open Beside") { openBeside($0) }
                .environmentObject(store)
        }
        .sheet(isPresented: $showsRecall) {
            RecallSheet(noteID: noteID).environmentObject(store).environmentObject(workspace)
        }
        .sheet(isPresented: $showsActivities) {
            ActivitySheet(noteID: noteID).environmentObject(store)
        }
        .sheet(item: $findRequest) { request in
            FindOnPageSheet(request: request) { page in
                canvas.scrollToPage(page)
            }
            .environmentObject(store)
        }
        .sheet(isPresented: $showsLiveMath) {
            LiveMathSheet(lines: liveMathLines)
        }
        .sheet(item: $sketch3D) { request in
            Sketch3DSheet(request: request)
        }
        .sheet(item: $confusionSpot) { spot in
            confusionDetail(spot)
        }
        .sheet(isPresented: $showsLecturePack) {
            LecturePackSheet(noteID: noteID).environmentObject(store).environmentObject(workspace)
        }
        .namePrompt($workspacePrompt)
        .onChange(of: HandwritingSettingsStore.shared.undoLevels) { _, count in
            canvas.setUndoLevels(count)
        }
        .onChange(of: exam.isActive) { _, active in
            // A closed-book exam hides the drawing tools and puts them back
            // afterwards, exactly like Reading Mode does.
            if active {
                toolbarWasHiddenBeforeExam = isToolbarHidden
                setToolbarHidden(true)
            } else if exam.noteID == noteID {
                setToolbarHidden(toolbarWasHiddenBeforeExam)
            }
        }
        .onDisappear {
            // An exam belongs to this note; leaving ends it so the command
            // palette is not closed in other notes.
            if exam.isActive, exam.noteID == noteID { exam.finish() }
            split.session?.save(thumbnail: true)
            SyncEngine.shared.openNotes.remove(noteID)
            // After the note is saved, send it.
            SyncEngine.shared.soon(delay: 4)
            // A new note that's unfiled or untitled: offer a title, folder and tags.
            if session.wasEdited {
                let id = noteID
                Task { await OrganizeAdvisor.shared.offer(after: id, store: store) }
            }
            LivingNotes.shared.markSeen(noteID)
            // Stopping a recording stores it in the note before the save.
            session.audio.stopAll()
            session.save(thumbnail: true)
            if notebook.isOpen { notebook.close() }
            // The focus session carries on in other notes; the toolbar comes back.
            if isFocusingHere { setToolbarHidden(focus.toolbarWasHidden) }
            focus.openEditors = max(focus.openEditors - 1, 0)
            indexHandwriting()
        }
        .onChange(of: scenePhase) {
            if scenePhase == .background {
                // Swift Playgrounds apps can't record in the background.
                session.audio.stopRecording()
                session.audio.pause()
            }
            if scenePhase != .active {
                session.save(thumbnail: true)
                notebook.session.save(thumbnail: true)
                split.session?.save(thumbnail: true)
            }
        }
    }

    /// The page, with the toolbar docked on whichever edge it was dragged to.
    /// Docked toolbars push the page aside rather than cover it.
    private func canvasArea(content: NoteContent, background: NoteBackground) -> some View {
        GeometryReader { proxy in
            NoteCanvas(
                initialContent: content,
                background: background,
                pencilOnly: pencilOnly,
                controller: canvas,
                palette: palette
            )
            .id(session.generation)
            .ignoresSafeArea(edges: isToolbarDocked(at: .bottom) ? [] : .bottom)
            .overlay {
                if showsHeatmap, let frictionReport {
                    ConfusionHeatmap(
                        report: frictionReport,
                        page: canvas.currentPage,
                        audio: session.audio,
                        selected: $confusionSpot
                    )
                    .allowsHitTesting(!isReading)
                }
            }
            .overlay(alignment: .topTrailing) {
                if showsGhost, let ghostQuestion, !isReading {
                    GhostMarginView(
                        question: ghostQuestion,
                        onPromote: { askGhost(ghostQuestion) },
                        onDismiss: { self.ghostQuestion = nil }
                    )
                    .padding(.trailing, 70)
                    .padding(.top, 60)
                }
            }
            .overlay(alignment: .top) {
                AudioPlaybackBar(
                    audio: session.audio,
                    noteID: noteID,
                    recordings: session.recordings,
                    open: { session.openRecording($0) },
                    rename: { renameRecording($0) },
                    share: { shareRecording($0) },
                    delete: { recordingToDelete = $0 }
                )
            }
            .overlay(alignment: .bottomTrailing) {
                PageNavigator(canvas: canvas) { isShowingPages.toggle() }
                    .padding(16)
            }
            .overlay(alignment: .topLeading) {
                if isShowingMinimap {
                    PageMinimapView(
                        canvas: canvas,
                        content: content,
                        background: background,
                        revision: session.snapshotRevision,
                        onClose: { isShowingMinimap = false }
                    )
                    .padding(16)
                }
            }
            .overlay(alignment: .trailing) {
                if !isShowingPages {
                    PageTabStrip(session: session, canvas: canvas)
                }
            }
            .safeAreaInset(edge: .top, spacing: 0) { dockedToolbar(.top, area: proxy.size) }
            .safeAreaInset(edge: .bottom, spacing: 0) { dockedToolbar(.bottom, area: proxy.size) }
            .safeAreaInset(edge: .leading, spacing: 0) { dockedToolbar(.leading, area: proxy.size) }
            .safeAreaInset(edge: .trailing, spacing: 0) { dockedToolbar(.trailing, area: proxy.size) }
            .overlay {
                if let dropTarget {
                    ToolbarDropPreview(placement: dropTarget)
                }
            }
            .overlay(alignment: toolbarPlacement.frameAlignment) {
                if isToolbarHidden && !isReading {
                    showToolbarButton
                }
            }
        }
        .coordinateSpace(name: ToolbarPlacement.coordinateSpace)
        // The page and the toolbar's edges keep their place in Arabic too.
        .environment(\.layoutDirection, .leftToRight)
    }

    private func isToolbarDocked(at edge: ToolbarEdge) -> Bool {
        !isToolbarHidden && toolbarEdge == edge
    }

    @ViewBuilder
    private func dockedToolbar(_ edge: ToolbarEdge, area: CGSize) -> some View {
        if isToolbarDocked(at: edge) {
            DockedToolbarHost(
                edge: edge,
                area: area,
                placement: toolbarPlacement,
                dropTarget: $dropTarget,
                dock: { target in
                    toolbarEdge = target.edge
                    toolbarAlignment = target.alignment
                }
            ) { onMove, onMoveEnded, onMoveCancelled in
                DrawingToolbar(
                    canvas: activeCanvas,
                    pencilOnly: $pencilOnly,
                    edge: edge,
                    onMove: onMove,
                    onMoveEnded: onMoveEnded,
                    onMoveCancelled: onMoveCancelled,
                    onHide: { setToolbarHidden(true) }
                ) {
                    insertMenu
                }
            }
        }
    }

    /// Brings a hidden toolbar back, from where it was docked.
    private var showToolbarButton: some View {
        Button {
            setToolbarHidden(false)
        } label: {
            Image(systemName: "pencil.tip.crop.circle")
                .font(.title2)
                .padding(10)
                .background(.regularMaterial, in: Circle())
                .shadow(color: .black.opacity(0.12), radius: 6, y: 2)
        }
        .padding(10)
        .accessibilityLabel("Show Toolbar")
    }

    @ViewBuilder
    private var sidePanel: some View {
        if showsAsk {
            AskPageView(noteID: noteID, session: session, canvas: canvas,
                        place: { text, rect, asSticky in
                placeAnswer(text, near: rect, asSticky: asSticky)
            }, initialQuestion: pendingAsk)
            .onAppear { pendingAsk = nil }
        } else if showsCompanion {
            FocusCompanionView(noteID: noteID, pageText: currentPageText)
        } else if showsBookPanel {
            BookPanel(session: session, canvas: canvas, noteID: noteID,
                      open: { result in bookResult = result },
                      onRecall: { showsRecall = true })
        } else {
            LivingPanel(noteID: noteID, tab: $livingTab)
        }
    }

    // MARK: Focus Mode

    /// A focus session runs (started here, in another note or on the Focus
    /// screen): it carries on while moving between notes.
    private var isFocusingHere: Bool { focus.isActive }

    private func startFocus() {
        // A session in another note ends first.
        if focus.isActive { focus.end(strokes: 0, concepts: [], workspace: workspace) }
        focus.toolbarWasHidden = isToolbarHidden
        setToolbarHidden(true)
        isShowingPages = false
        if notebook.isOpen { notebook.close() }
        showsBookPanel = false
        showsAsk = false
        showsCompanion = true
        isShowingLiving = true
        focus.start(title: title, noteID: noteID, strokes: canvas.drawing?.strokes.count ?? 0, workspace: workspace)
        focus.sawPage(canvas.currentPage, in: noteID)
        if !focus.isActive {
            showsCompanion = false
            isShowingLiving = false
            setToolbarHidden(focus.toolbarWasHidden)
        }
    }

    private func endFocus() {
        let related = LivingNotes.shared.related(to: noteID, store: store, limit: 5)
        var keys: [String] = []
        for item in related {
            for key in item.shared where !keys.contains(key) { keys.append(key) }
        }
        let concepts = keys.prefix(6).map { LivingNotes.shared.display(of: $0) }
        focus.end(strokes: canvas.drawing?.strokes.count ?? 0, concepts: concepts, workspace: workspace)
        showsCompanion = false
        isShowingLiving = false
        setToolbarHidden(focus.toolbarWasHidden)
    }

    /// The text of the page being read: the book page, or the handwriting read so far.
    private func currentPageText() -> String {
        if let pdf = session.snapshot?.pdf?.pdfDocument, let metadata = session.metadata {
            let pages = metadata.resolvedPages(pdfPageCount: pdf.pageCount)
            let page = canvas.currentPage
            if pages.indices.contains(page), case let .pdf(index) = pages[page] {
                return pdf.page(at: index)?.string ?? ""
            }
        }
        return store.recognizedText[noteID] ?? ""
    }

    // MARK: Notebook

    private var notebookColumn: some View {
        GeometryReader { geometry in
            let available = max(geometry.size.width, 320)
            // The side pane never spills past the window: it takes at most
            // 55% of it, and its handle cannot drag it wider than that.
            let ceiling = min(820, available * 0.55)
            let floor = min(280, ceiling)
            let width = min(max(CGFloat(notebookWidth), floor), ceiling)
            HStack(spacing: 0) {
                Rectangle()
                    .fill(Theme.Colors.hairline)
                    .frame(width: 1)
                    .overlay {
                        Capsule()
                            .fill(Color(uiColor: .tertiaryLabel))
                            .frame(width: 5, height: 44)
                    }
                    .frame(width: 14)
                    .contentShape(Rectangle())
                    .gesture(DragGesture()
                        .onChanged { value in
                            let start = notebookDragStart ?? Double(width)
                            notebookDragStart = start
                            notebookWidth = Double(min(max(start - Double(value.translation.width), floor), ceiling))
                        }
                        .onEnded { _ in notebookDragStart = nil })
                NotebookPane(notebook: notebook, session: notebook.session, bookCanvas: canvas, pencilOnly: pencilOnly) {
                    notebook.close()
                }
                .frame(width: width)
            }
            .onAppear { fitNotebookWidth(to: available) }
            .onChange(of: geometry.size.width) { fitNotebookWidth(to: available) }
        }
    }

    /// Keeps the side pane inside the window when the window changes size or
    /// the split comes in: a note that used to fit at 600 pt should shrink,
    /// not push the book off screen.
    private func fitNotebookWidth(to available: CGFloat) {
        let ceiling = min(820, available * 0.55)
        let floor = min(280, ceiling)
        if notebookWidth > Double(ceiling) {
            notebookWidth = Double(ceiling)
        } else if notebookWidth < Double(floor) {
            notebookWidth = Double(floor)
        }
    }

    private func openNotebook() {
        if split.isOpen { split.close(beside: noteID) }
        notebook.open(book: session, bookID: noteID, store: store)
    }

    private func sendToNotebook(_ request: AreaRequest, asText: Bool) {
        openNotebook()
        let page = notebook.layoutPage(containing: request.rect)
        Task {
            // A notebook opened just now needs a moment to show its canvas.
            try? await Task.sleep(for: .milliseconds(300))
            if asText {
                await notebook.sendText(of: request.image, fromLayoutPage: page)
            } else {
                await notebook.send(image: request.image, fromLayoutPage: page)
            }
        }
    }

    private func analyzeFriction() {
        guard let content = session.currentContent(), let background = session.background else { return }
        frictionReport = FrictionEngine.make(drawing: content.drawing, background: background)
    }

    private func confusionDetail(_ spot: FrictionPoint) -> some View {
        ConfusionDetailSheet(point: spot, noteID: noteID, onAsk: askAboutConfusion)
            .environmentObject(store)
    }

    private func askAboutConfusion() {
        let message = trMessage("Why did I get stuck at @page {}? What should I review?")
        pendingAsk = message.replacingOccurrences(of: "{}", with: String(canvas.currentPage + 1))
        openAsk()
    }

    private func prepareGhost() async {
        guard showsGhost else { ghostQuestion = nil; return }
        let words = await NoteTexts.text(of: noteID, store: store)
        ghostQuestion = GhostCritic.questions(in: words).first
    }

    private func askGhost(_ question: GhostQuestion) {
        pendingAsk = question.text
        openAsk()
    }

    private func openAsk() {
        guard !exam.isActive else {
            CommandCenter.shared.say(tr("AI is closed during an exam."))
            return
        }
        showsCompanion = false
        showsBookPanel = false
        showsAsk = true
        isShowingLiving = true
    }

    /// Solves or checks the handwritten math on the current page by sending a
    /// picture of it to the configured AI, the same way Write → Think works.
    private func solveMath() {
        guard !exam.isActive else {
            CommandCenter.shared.say(tr("AI is closed during an exam."))
            return
        }
        guard let background = session.background,
              background.layout.pageRects.indices.contains(canvas.currentPage) else { return }
        let page = background.layout.pageRects[canvas.currentPage]
        let image = canvas.picture(of: page)?.jpegData(compressionQuality: 0.8)
        let anchor = canvas.visibleCenter.map { CGRect(origin: $0, size: .zero) } ?? .zero
        thinkRequest = ThinkRequest(
            text: "The handwritten math on this page.",
            anchor: anchor,
            mode: .math,
            image: image
        )
    }

    private func trNote(_ pattern: String, _ values: String...) -> String {
        var text = pattern
        for value in values { text = text.replacingOccurrences(of: "{}", with: value) }
        return trMessage(text)
    }

    /// Runs the command a drawn Pencil Macro stands for.
    private func runMacro(_ action: MacroAction) {
        switch action {
        case .task:
            var task = PlanTask(title: "From " + title)
            task.notes = tr("Added with a Pencil Macro.")
            workspace.save(task)
            CommandCenter.shared.say(trNote("Task added from {}.", title))
        case .beside:
            isPickingBeside = true
        case .think:
            let anchor = canvas.visibleCenter.map { CGRect(origin: $0, size: .zero) } ?? .zero
            thinkRequest = ThinkRequest(text: trNote("The ideas on page {}.", String(canvas.currentPage + 1)), anchor: anchor, mode: .concepts, image: nil)
        case .sticky:
            addSticky()
        case .focus:
            if exam.isActive { exam.finish() }
            startFocus()
        case .ask:
            openAsk()
        }
    }

    /// Ends the timed exam and leaves something to come back to.
    private func finishExam() {
        guard exam.isActive else { return }
        let name = exam.title
        exam.finish()
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Date())
        var task = PlanTask(title: "Review: " + name, dueDate: tomorrow)
        task.notes = trNote("Closed-book exam on {}.", Date().formatted(date: .abbreviated, time: .shortened))
        workspace.save(task)
        var sticky = StickyNote(tint: .orange)
        sticky.text = trNote("Exam review: {}", name)
        canvas.addSticky(sticky, at: canvas.visibleCenter)
        CommandCenter.shared.say(tr("Exam ended. A review task and sticky are waiting."))
    }

    /// An answer from Ask This Page, put beside the paragraph it cites.
    private func placeAnswer(_ text: String, near rect: CGRect?, asSticky: Bool) {
        if asSticky {
            var note = StickyNote(tint: .blue)
            note.text = text
            let center: CGPoint? = rect.map { CGPoint(x: min($0.maxX + 110, PageLayout.pageWidth - 110), y: $0.midY) }
            canvas.addSticky(note, at: center)
        } else {
            let anchor = rect ?? CGRect(origin: canvas.visibleCenter ?? .zero, size: .zero)
            canvas.placeText(TextBoxStyle.attributed(markdown: text, title: tr("Answer")), below: anchor)
        }
    }

    private func openBookPanel() {
        showsAsk = false
        showsCompanion = false
        showsBookPanel = true
        isShowingLiving = true
    }

    /// This note's commands in Command Anywhere (⌘K).
    private var paletteCommands: [PaletteItem] {
        [
            PaletteItem(id: "ink-chapters", title: "Chapters & Bookmarks", subtitle: "Outline, bookmarks, reading progress, chapter mind maps",
                        systemImage: "book", tint: .brown, section: .thisNote, keywords: ["book", "outline", "فصول", "كتاب", "فهرس"]) {
                openBookPanel()
            },
            PaletteItem(id: "ink-focus", title: isFocusingHere ? "End Focus Mode" : "Focus Mode", subtitle: "Hide the tools, time the session, study companion beside the page",
                        systemImage: "scope", tint: .green, section: .thisNote, keywords: ["focus", "تركيز", "deep work"]) {
                if isFocusingHere { endFocus() } else { startFocus() }
            },
            PaletteItem(id: "ink-notebook", title: "Notebook Beside the Book", subtitle: "Write notes next to the book, a page for each chapter",
                        systemImage: "book.pages", tint: .brown, section: .thisNote, keywords: ["notebook", "notes", "دفتر", "ملاحظات"]) {
                openNotebook()
            },
            PaletteItem(id: "ink-insert-pages", title: "Insert Pages from Another PDF…", systemImage: "doc.on.doc", section: .thisNote,
                        keywords: ["pdf", "pages", "صفحات", "ادراج"]) {
                isInsertingPages = true
            },
            PaletteItem(id: "ink-send-pages", title: "Send Pages to a New Note…", systemImage: "doc.badge.plus", section: .thisNote,
                        keywords: ["extract", "pages", "قص", "صفحات"]) {
                isSendingPages = true
            },
            PaletteItem(id: "ink-study", title: "Study This with AI…", subtitle: "Flashcards, quizzes, summary, chat", systemImage: "graduationcap",
                        tint: .blue, section: .thisNote, keywords: ["flashcards", "quiz", "summary", "بطاقات", "اختبار", "لخص"]) {
                session.save(thumbnail: false)
                studyRequest = session.currentContent().map { SlidesRequest(content: $0) }
            },
            PaletteItem(id: "ink-slides", title: "Create Slides from This…", systemImage: "rectangle.on.rectangle.angled", tint: .orange,
                        section: .thisNote, keywords: ["presentation", "شرائح", "عرض"]) {
                slidesRequest = session.currentContent().map { SlidesRequest(content: $0) }
            },
            PaletteItem(id: "ink-export", title: "Export as PDF", systemImage: "square.and.arrow.up", tint: .green, section: .thisNote,
                        keywords: ["share", "pdf", "تصدير", "مشاركة"]) {
                export(PDFExportOptions())
            },
            PaletteItem(id: "ink-export-as", title: "Export as…", systemImage: "square.and.arrow.up.on.square", tint: .green, section: .thisNote,
                        keywords: ["pages", "password", "تصدير"]) {
                isShowingExportOptions = true
            },
            PaletteItem(id: "ink-add-page", title: "Add a Page", systemImage: "doc.badge.plus", section: .thisNote, keywords: ["page", "صفحة"]) {
                session.insertPage(after: canvas.currentPage)
            },
            PaletteItem(id: "ink-paper", title: "Paper & Template…", systemImage: "doc.richtext", section: .thisNote,
                        keywords: ["lined", "grid", "background", "ورق", "قالب"]) {
                isShowingTemplates = true
            },
            PaletteItem(id: "ink-pages", title: isShowingPages ? "Hide Pages" : "Show Pages", systemImage: "sidebar.right", section: .thisNote,
                        keywords: ["thumbnails", "صفحات"]) {
                isShowingPages.toggle()
            },
            PaletteItem(id: "ink-find-page", title: "Find on Page", subtitle: "Find words in your handwriting and see where they are",
                        systemImage: "doc.text.magnifyingglass", section: .thisNote,
                        keywords: ["search", "handwriting", "ocr", "بحث", "خط"]) {
                if let content = session.currentContent(), let background = session.background {
                    findRequest = FindOnPageRequest(
                        noteID: noteID,
                        content: content,
                        background: background,
                        initialHits: store.cachedRecognizedHits(for: noteID)
                    )
                }
            },
            PaletteItem(id: "ink-live-math", title: "Work Out Live Math", subtitle: "Evaluate formulas written in this note, on this iPad",
                        systemImage: "function", section: .thisNote,
                        keywords: ["math", "formula", "calculate", "حساب", "معادلة"]) {
            Task {
                let words = await NoteTexts.text(of: noteID, store: store)
                liveMathLines = ReactiveMath.lines(in: words)
                showsLiveMath = true
            }
            },
            PaletteItem(id: "ink-ghost", title: showsGhost ? "Hide Socratic Ghost" : "Show Socratic Ghost",
                        subtitle: "An offline question in the margin; tap to ask the AI",
                        systemImage: "questionmark.bubble", section: .thisNote,
                        keywords: ["ghost", "socratic", "critique", "شبح", "سقراط"]) {
                showsGhost.toggle()
                if !showsGhost { ghostQuestion = nil }
            },
            PaletteItem(id: "ink-heatmap", title: showsHeatmap ? "Hide Confusion Heatmap" : "Show Confusion Heatmap",
                        subtitle: "Optional luxury tier: where writing slowed or was rewritten",
                        systemImage: "waveform.path.ecg", section: .thisNote,
                        keywords: ["friction", "heatmap", "confusion", "خريطة", "ارتباك"]) {
                showsHeatmap.toggle()
                if showsHeatmap { analyzeFriction() }
            },
            PaletteItem(id: "ink-toolbar", title: isToolbarHidden ? "Show Toolbar" : "Hide Toolbar", systemImage: "eye", section: .thisNote,
                        keywords: ["tools", "ادوات"]) {
                setToolbarHidden(!isToolbarHidden)
            },
            PaletteItem(id: "ink-ask", title: "Ask This Page", subtitle: "Answers with page and paragraph citations",
                        systemImage: "sparkles", tint: .purple, section: .thisNote, keywords: ["ask", "question", "اسأل", "سؤال"]) {
                openAsk()
            },
            PaletteItem(id: "ink-beside", title: split.isOpen ? "Close the Note Beside" : "Open Another Note Beside This…",
                        subtitle: "Two notes or PDFs side by side; drag ink, pictures, text and pages between them",
                        systemImage: "rectangle.split.2x1", tint: .indigo, section: .thisNote, keywords: ["split", "side", "بجانب", "تقسيم"]) {
                if split.isOpen { split.close(beside: noteID) } else { isPickingBeside = true }
            },
            PaletteItem(id: "ink-reading", title: isReading ? "End Reading Mode" : "Reading Mode", subtitle: "A clean page: no tools, nothing written by accident",
                        systemImage: "book", section: .thisNote, keywords: ["read", "clean", "قراءة"]) {
                setReading(!isReading)
            },
            PaletteItem(id: "ink-sticky", title: "Add a Sticky Note", systemImage: "note.text.badge.plus", tint: .yellow, section: .thisNote,
                        keywords: ["sticky", "post-it", "لاصقة", "ملاحظة"]) {
                addSticky()
            },
            PaletteItem(id: "ink-stickies", title: "Sticky Notes in This Note", systemImage: "note.text", section: .thisNote,
                        keywords: ["sticky", "لاصقة"]) {
                isShowingStickies = true
            },
            PaletteItem(id: "ink-comment", title: "Add a Comment", systemImage: "plus.bubble", section: .thisNote,
                        keywords: ["comment", "تعليق"]) {
                addComment()
            },
            PaletteItem(id: "ink-comments", title: "Comments in This Note", systemImage: "bubble.left.and.bubble.right.fill", section: .thisNote,
                        keywords: ["comment", "تعليق"]) {
                isShowingComments = true
            },
            PaletteItem(id: "ink-stickers", title: "Stickers…", systemImage: "seal", tint: .pink, section: .thisNote,
                        keywords: ["sticker", "emoji", "ملصق"]) {
                isShowingStickers = true
            },
            PaletteItem(id: "ink-ruler", title: "Ruler", systemImage: "ruler", section: .thisNote, keywords: ["مسطرة"]) {
                canvas.isRulerActive.toggle()
            },
            PaletteItem(id: "ink-rename", title: "Rename This Note…", systemImage: "pencil", section: .thisNote, keywords: ["اعادة تسمية"]) {
                prompt = NamePrompt(title: "Rename Note", initialText: title, confirmTitle: "Rename") { store.renameNote(noteID, to: $0) }
            },
            PaletteItem(id: "ink-timelapse", title: "Writing Time-Lapse", subtitle: "Watch the page fill in, then export a GIF", systemImage: "film.stack",
                        section: .thisNote, keywords: ["time lapse", "history", "timeline", "تاريخ", "زمن"]) {
                showsTimeline = true
            },
            PaletteItem(id: "ink-confidence", title: "Confidence Ink", subtitle: "Color the writing by how well you remember it", systemImage: "chart.bar.doc.horizontal",
                        section: .thisNote, keywords: ["memory", "weak", "ذكر", "ضعيف"]) {
                showsConfidence = true
            },
            PaletteItem(id: "ink-macro", title: "Run Pencil Macro", subtitle: "Draw a saved shape to run a command", systemImage: "command",
                        section: .thisNote, keywords: ["gesture", "shape", "ماكرو", "رسم"]) {
                showsMacro = true
            },
            PaletteItem(id: "ink-margin", title: "Margin Questions", subtitle: "Questions from your future self", systemImage: "clock.badge.questionmark",
                        section: .thisNote, keywords: ["review", "question", "سؤال", "مراجعة"]) {
                showsMarginalia = true
            },
            PaletteItem(id: "ink-exam", title: exam.isActive ? "End Closed-Book Exam" : "Closed-Book Exam…",
                        subtitle: "A timed session with search and AI closed", systemImage: "book.closed", tint: .orange,
                        section: .thisNote, keywords: ["exam", "test", "امتحان", "اختبار"]) {
                if exam.isActive { finishExam() } else { showsExam = true }
            },
            PaletteItem(id: "ink-recall", title: "Blank-Page Recall", subtitle: "Write from memory, then find the gaps",
                        systemImage: "doc.text.fill", tint: .green, section: .thisNote,
                        keywords: ["recall", "memory", "استذكار", "ذاكرة"]) {
                showsRecall = true
            },
            PaletteItem(id: "ink-activities", title: "Active Recall Activities", subtitle: "Fill blanks, order steps, explain and label",
                        systemImage: "questionmark.circle", tint: .blue, section: .thisNote,
                        keywords: ["activity", "quiz", "نشاط", "سؤال"]) {
                showsActivities = true
            },
            PaletteItem(id: "ink-lecture", title: "Lecture Study Pack", subtitle: "Notes, flashcards and questions from this recording",
                        systemImage: "waveform.and.magnifyingglass", tint: .purple, section: .thisNote,
                        keywords: ["lecture", "recording", "محاضرة", "تسجيل"]) {
                showsLecturePack = true
            },
        ]
    }

    // MARK: Writing tools

    private func connectWritingTools() {
        canvas.onStickyTapped = { id, note in
            let layout = session.displayLayout
            stickyRequest = StickyRequest(id: id, note: note, page: canvas.page(ofElement: id, layout: layout))
        }
        canvas.onCommentTapped = { id, comment in
            let layout = session.displayLayout
            commentRequest = CommentRequest(id: id, comment: comment, page: canvas.page(ofElement: id, layout: layout))
        }
        canvas.onAddComment = { point in
            guard let id = canvas.addComment(at: point) else { return }
            commentRequest = CommentRequest(id: id, comment: NoteComment(), page: canvas.currentPage)
        }
        canvas.onEditorAction = { action in handleEditorAction(action) }
        canvas.onTouchBegan = { if split.active != .main { split.active = .main } }
        canvas.onPencilTouch = { isPencil in
            guard isPencil, self.autoHideHud,
                  !self.exam.isActive, !self.isReading else { return }
            if !self.hudIsHidden {
                self.toolbarBeforeHud = self.isToolbarHidden
                self.hudIsHidden = true
                self.setToolbarHidden(true)
            }
            self.hudRestoreTask?.cancel()
            self.hudRestoreTask = Task { @MainActor in
                try? await Task.sleep(for: .seconds(2.5))
                guard !Task.isCancelled else { return }
                self.restoreHud()
            }
        }
        canvas.onDrop = { drop, point in handleDrop(drop, at: point, onMain: true) }
        if let beside = CommandCenter.shared.takePendingBeside(for: noteID) ?? SplitMemory.shared.openPartner(of: noteID) {
            openBeside(beside)
        }
        canvas.onSaveSticker = { drawing in
            if StickerStore.shared.add(ink: drawing, name: tr("Handwriting"), folder: nil) != nil {
                CommandCenter.shared.say(tr("Saved to My Stickers"))
            }
        }
        canvas.onTransformSketch = { drawing in
            sketch3D = Sketch3DRequest(drawing: drawing)
        }
        var target: Int? = CommandCenter.shared.takePendingPage(for: noteID)
        if let pdfPage = CommandCenter.shared.takePendingPDFPage(for: noteID), let metadata = session.metadata {
            // The book page's place among the note's pages (paper pages may sit between).
            let count: Int = session.snapshot?.pdf?.pageCount ?? 0
            let pages = metadata.resolvedPages(pdfPageCount: count)
            target = pages.firstIndex(where: { source in
                if case let .pdf(index) = source { return index == pdfPage }
                return false
            }) ?? min(pdfPage, max(pages.count - 1, 0))
        }
        if let page = target {
            Task {
                // Twice: once the canvas has laid out, and again after the
                // page thumbnails settle, so it lands exactly on the page.
                try? await Task.sleep(for: .milliseconds(400))
                canvas.scrollToPage(page)
                try? await Task.sleep(for: .milliseconds(500))
                canvas.scrollToPage(page)
            }
        }
    }

    // MARK: Split workspace

    /// The canvas the toolbar works on: the side last touched.
    private var activeCanvas: CanvasController {
        if split.active == .other, let other = split.session { return other.canvas }
        return canvas
    }

    @ViewBuilder
    private func mainArea(content: NoteContent, background: NoteBackground) -> some View {
        // Always the same stack, so the main canvas is never rebuilt when the
        // other note opens, swaps, floats or closes.
        SplitStack(split: split, close: { split.close(beside: noteID) }) {
            canvasArea(content: content, background: background)
                .overlay(alignment: .top) { activeMark(.main) }
        } second: {
            if let other = split.session {
                SplitPane(split: split, session: other, mainID: noteID, pencilOnly: pencilOnly,
                          pick: { isPickingBeside = true }, saveWorkspace: promptWorkspace)
                    .id(split.otherID)
            } else {
                Color.clear
            }
        }
    }

    /// A thin accent line on the side the toolbar works on.
    @ViewBuilder
    private func activeMark(_ side: SplitController.Side) -> some View {
        if split.isOpen, split.maximized == nil, !split.floating, split.active == side,
           UserDefaults.standard.string(forKey: SplitPrefs.style) == SplitWindowStyle.classic.rawValue {
            Rectangle().fill(Color.inkAccent).frame(height: 3).allowsHitTesting(false)
        }
    }

    private func openBeside(_ id: UUID) {
        guard id != noteID else { return }
        if notebook.isOpen { notebook.close() }
        withAnimation(SplitController.motion) { split.open(id, beside: noteID, store: store) }
        guard let other = split.session else { return }
        other.canvas.onTouchBegan = { if split.active != .other { split.active = .other } }
        other.canvas.onDrop = { drop, point in handleDrop(drop, at: point, onMain: false) }
        other.canvas.onSendAcross = { drawing in canvas.addInk(drawing) }
        canvas.onSendAcross = { drawing in split.session?.canvas.addInk(drawing) }
    }

    private func promptWorkspace() {
        guard let otherID = split.otherID else { return }
        let suggested = title + " + " + (store.note(otherID)?.title ?? "")
        workspacePrompt = NamePrompt(title: "Save as a Workspace", initialText: suggested, confirmTitle: "Save") { name in
            SplitMemory.shared.saveWorkspace(SavedWorkspace(
                name: name,
                first: noteID,
                second: otherID,
                vertical: split.vertical,
                firstPage: canvas.currentPage,
                secondPage: split.session?.canvas.currentPage
            ))
            CommandCenter.shared.say(tr("Saved to Workspaces in the sidebar"))
        }
    }

    /// Something dropped on one side: pictures are stored in that note,
    /// a note opens beside, a page is copied in.
    private func handleDrop(_ drop: CanvasDrop, at point: CGPoint, onMain: Bool) {
        let targetSession: EditorSession? = onMain ? session : split.session
        let targetID: UUID? = onMain ? noteID : split.otherID
        guard let targetSession, let targetID else { return }
        switch drop {
        case let .image(image):
            guard let data = image.pngData() else { return }
            Task {
                guard let added = await store.addImage(data, to: targetID, keepsTransparency: true),
                      let directory = targetSession.imageDirectory,
                      let saved = UIImage(contentsOfFile: directory.appendingPathComponent(added.file).path)
                else { return }
                targetSession.canvas.placeImage(file: added.file, image: saved, pixelSize: added.size, at: point)
            }
        case let .note(id):
            if id != noteID { openBeside(id) }
        case let .page(sourceID, index):
            guard sourceID != targetID else { return }
            copyPage(index, from: sourceID, into: targetSession)
        case .ink, .text, .sticky:
            break
        }
    }

    /// Copies a page (ink, elements, PDF page and size) into the note on the
    /// other side, after the page shown there.
    private func copyPage(_ index: Int, from sourceID: UUID, into target: EditorSession) {
        let open: EditorSession? = sourceID == noteID ? session : (split.otherID == sourceID ? split.session : nil)
        guard let source = open?.currentContent() ?? (try? store.loadContent(for: sourceID)),
              let current = target.currentContent() else { return }
        let after = target.canvas.currentPage
        Task {
            do {
                let lifted = PageTransfer.lift([index], from: source)
                let updated = try PageTransfer.insert(lifted, from: source, into: current, at: .after(after))
                guard await target.replaceContent(updated) else { return }
                try? await Task.sleep(for: .milliseconds(450))
                target.canvas.scrollToPage(after + 1)
                CommandCenter.shared.say(tr("Page copied"))
            } catch {
                store.errorMessage = error.localizedDescription
            }
        }
    }

    private func handleEditorAction(_ action: GestureAction) {
        switch action {
        case .toggleToolbar:
            if isReading { setReading(false) } else { setToolbarHidden(!isToolbarHidden) }
        case .readingMode:
            setReading(!isReading)
        case .commandPalette:
            CommandCenter.shared.show()
        case .addSticky:
            addSticky()
        default:
            break
        }
    }

    /// Reading Mode: hides the tools and the bars; the page can't be written on.
    private func setReading(_ reading: Bool) {
        guard reading != isReading else { return }
        if reading {
            toolbarWasHiddenBeforeReading = isToolbarHidden
            setToolbarHidden(true)
            isShowingPages = false
        } else {
            setToolbarHidden(toolbarWasHiddenBeforeReading)
        }
        withAnimation(.snappy(duration: 0.25)) { isReading = reading }
        canvas.setReading(reading)
    }

    private func addSticky() {
        if isReading { setReading(false) }
        guard let id = canvas.addSticky() else { return }
        stickyRequest = StickyRequest(id: id, note: StickyNote(), page: canvas.currentPage)
    }

    private var stickyItems: [StickyItem] {
        canvas.stickies(layout: session.displayLayout)
    }

    // MARK: Comments

    private func addComment(at point: CGPoint? = nil) {
        if isReading { setReading(false) }
        guard let id = canvas.addComment(at: point ?? canvas.visibleCenter) else { return }
        commentRequest = CommentRequest(id: id, comment: NoteComment(), page: canvas.currentPage)
    }

    private var commentItems: [CommentItem] {
        canvas.comments(layout: session.displayLayout)
    }

    private func openComment(_ id: UUID, page: Int) {
        canvas.scrollToPage(page)
        guard let item = commentItems.first(where: { $0.id == id }) else { return }
        Task {
            // After the list sheet has gone.
            try? await Task.sleep(for: .milliseconds(450))
            commentRequest = CommentRequest(id: id, comment: item.comment, page: page)
        }
    }

    /// Saves or removes a comment pin. A pin whose thread is still empty is
    /// taken off the page, so an abandoned thread leaves no pin behind.
    private func finishComment(_ request: CommentRequest, _ outcome: CommentOutcome) {
        switch outcome {
        case let .save(comment):
            let empty = comment.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                && (comment.replies ?? []).isEmpty
            if empty {
                canvas.removeElement(request.id)
            } else {
                canvas.updateComment(request.id, with: comment)
            }
        case .delete:
            canvas.removeElement(request.id)
        }
    }

    private var stickyGroups: [String] {
        var names: [String] = []
        for item in stickyItems {
            if let group = item.note.group, !names.contains(group) { names.append(group) }
        }
        return names
    }

    private func openSticky(_ id: UUID, page: Int) {
        canvas.scrollToPage(page)
        guard let item = stickyItems.first(where: { $0.id == id }) else { return }
        Task {
            // After the list sheet has gone.
            try? await Task.sleep(for: .milliseconds(450))
            stickyRequest = StickyRequest(id: id, note: item.note, page: page)
        }
    }

    private func finishSticky(_ request: StickyRequest, _ outcome: StickyOutcome) {
        switch outcome {
        case let .save(note):
            canvas.updateSticky(request.id, with: note)
        case .delete:
            canvas.removeElement(request.id)
        case let .makeTask(note):
            var task = PlanTask(title: note.headline.isEmpty ? trMessage("Sticky note on page \(request.page + 1)") : note.headline)
            task.notes = note.text
            task.noteID = noteID
            task.notePage = request.page
            workspace.save(task)
            var linked = note
            linked.taskID = task.id
            canvas.updateSticky(request.id, with: linked)
            CommandCenter.shared.say(tr("Added to the Planner"))
        case let .turnIntoPage(note):
            canvas.removeElement(request.id)
            turnIntoPage(note, after: request.page)
        }
    }

    /// A new page after `page` with the sticky note's text and handwriting.
    private func turnIntoPage(_ note: StickyNote, after page: Int) {
        session.insertPage(after: page)
        // The canvas works in display coordinates: the new page's place is
        // where the open canvas shows it.
        let rects = session.displayLayout.pageRects
        guard rects.indices.contains(page + 1) else { return }
        let rect = rects[page + 1]
        var top: CGFloat = rect.minY + 48
        let text = note.text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty {
            let font = UIFont(name: "Noteworthy-Light", size: 22) ?? UIFont.systemFont(ofSize: 20)
            let attributed = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: UIColor.black])
            canvas.placeText(attributed, below: CGRect(x: rect.minX + 48, y: top - 12, width: rect.width - 96, height: 0))
            let lines: CGFloat = CGFloat(text.split(separator: "\n").count + text.count / 40)
            top += lines * 32 + 40
        }
        if let drawing = note.drawing, !drawing.strokes.isEmpty {
            let side: CGFloat = min(rect.width - 96, 480)
            let scale: CGFloat = side / StickyNote.inkSize.width
            let place = CGAffineTransform(scaleX: scale, y: scale)
                .concatenating(CGAffineTransform(translationX: rect.minX + 48, y: top))
            let strokes: [PKStroke] = drawing.strokes.map { stroke in
                var copy = stroke
                copy.transform = copy.transform.concatenating(place)
                return copy
            }
            canvas.addStrokes(strokes)
        }
    }

    private func insertSticker(_ image: UIImage) {
        guard let data = image.pngData() else { return }
        Task {
            guard let added = await store.addImage(data, to: noteID, keepsTransparency: true),
                  let directory = session.imageDirectory,
                  let saved = UIImage(contentsOfFile: directory.appendingPathComponent(added.file).path)
            else { return }
            canvas.insertImage(file: added.file, image: saved, pixelSize: added.size)
        }
    }

    /// Saved handwriting goes back on the page as ink, in the middle of the view.
    private func insertInk(_ drawing: PKDrawing) {
        guard let center = canvas.visibleCenter else { return }
        let bounds = drawing.bounds
        let move = CGAffineTransform(translationX: center.x - bounds.midX, y: center.y - bounds.midY)
        let strokes: [PKStroke] = drawing.strokes.map { stroke in
            var copy = stroke
            copy.transform = copy.transform.concatenating(move)
            return copy
        }
        canvas.addStrokes(strokes)
    }

    private func unlockCurrentPage() {
        let page = canvas.currentPage
        Task {
            let result = await NoteLock.authenticate(reason: trMessage("Unlock page \(page + 1)."))
            if case .unlocked = result { unlockedPages.insert(page) }
        }
    }

    private func restoreHud() {
        guard hudIsHidden else { return }
        hudIsHidden = false
        setToolbarHidden(toolbarBeforeHud)
    }

    private func setToolbarHidden(_ hidden: Bool) {
        withAnimation(.snappy(duration: 0.25)) {
            isToolbarHidden = hidden
        }
    }

    private func moveToolbar(to edge: ToolbarEdge) {
        withAnimation(.snappy(duration: 0.3)) {
            toolbarEdge = edge
            toolbarAlignment = .center
            isToolbarHidden = false
        }
    }

    /// Adds a page above the one being written on: the pull tab under the
    /// page is dragged upward, so the new sheet slides in where the finger
    /// pulled instead of appearing at the end of the note.
    private func insertPageAbove() {
        session.insertPage(after: max(canvas.currentPage - 1, 0))
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    // MARK: Menus

    @ViewBuilder
    private var insertMenu: some View {
        Button {
            isPickingPhoto = true
        } label: {
            Label("Photo", systemImage: "photo")
        }
        Button {
            isPickingImageFile = true
        } label: {
            Label("Image from Files", systemImage: "folder")
        }
        Button {
            palette.select(.text)
            canvas.applyTool()
        } label: {
            Label("Text Box", systemImage: "textformat")
        }
        Button {
            addSticky()
        } label: {
            Label("Sticky Note", systemImage: "note.text.badge.plus")
        }
        Button {
            isShowingStickers = true
        } label: {
            Label("Stickers…", systemImage: "seal")
        }
        Divider()
        Button {
            session.insertPage(after: canvas.currentPage)
        } label: {
            Label("Add Page", systemImage: "doc.badge.plus")
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button {
                CommandCenter.shared.navigate(.allNotes)
                dismiss()
            } label: {
                Label(tr("All Notes"), systemImage: "chevron.left")
            }
            .accessibilityLabel(tr("Back to All Notes"))
        }
        ToolbarItemGroup(placement: .topBarTrailing) {
            Button {
                if focus.isActive { showsFocusPanel = true } else { startFocus() }
            } label: {
                Label(focus.isActive ? tr("Focus Time") : tr("Focus"), systemImage: "scope")
            }
            .accessibilityLabel(focus.isActive ? tr("Reopen Focus Timer") : tr("Start Focus"))
            RecordButton(audio: session.audio) { session.startRecording() }
                .disabled(session.metadata == nil)
            if !session.recordings.isEmpty {
                Menu {
                    ForEach(session.recordings) { recording in
                        Button {
                            withAnimation(.snappy(duration: 0.25)) { session.openRecording(recording) }
                        } label: {
                            Label("\(recording.title) · \(AudioClock.string(recording.duration))", systemImage: "waveform")
                        }
                    }
                } label: {
                    Label("Recordings", systemImage: "waveform")
                }
            }

            if !simpleMode {
                Button {
                    if showsAsk && isShowingLiving { isShowingLiving = false } else { openAsk() }
                } label: {
                    Label("Ask This Page", systemImage: "sparkles")
                }
                .disabled(session.metadata == nil)
            }

            if !simpleMode {
                Button {
                    guard !exam.isActive else {
                        CommandCenter.shared.say(tr("AI is closed during an exam."))
                        return
                    }
                    session.save(thumbnail: false)
                    studyRequest = session.currentContent().map { SlidesRequest(content: $0) }
                } label: {
                    Label("Study with AI", systemImage: "graduationcap")
                }
                .disabled(session.metadata == nil)
            }

            if !simpleMode {
                Button {
                    isShowingMinimap.toggle()
                } label: {
                    Label("Overview", systemImage: "map")
                }
                .disabled(session.metadata == nil)
            }

            if !simpleMode {
                Button {
                    solveMath()
                } label: {
                    Label("Solve Math", systemImage: "function")
                }
                .disabled(session.metadata == nil)
            }

            UndoRedoButtons(canvas: canvas)

            Button {
                export(PDFExportOptions())
            } label: {
                Label("Quick Export", systemImage: "square.and.arrow.up")
            }
            .disabled(session.metadata == nil || isExporting)

            Menu {
                Section {
                    Button {
                        export(PDFExportOptions())
                    } label: {
                        Label("Quick Export (PDF, All Pages)", systemImage: "square.and.arrow.up")
                    }
                    Button {
                        isShowingExportOptions = true
                    } label: {
                        Label("Export as…", systemImage: "square.and.arrow.up.on.square")
                    }
                }
                Section {
                    Button {
                        guard !exam.isActive else {
                            CommandCenter.shared.say(tr("AI is closed during an exam."))
                            return
                        }
                        slidesRequest = session.currentContent().map { SlidesRequest(content: $0) }
                    } label: {
                        Label("Create Slides from This Note…", systemImage: "rectangle.on.rectangle.angled")
                    }
                }
                Section {
                    Button {
                        openBookPanel()
                    } label: {
                        Label("Chapters & Bookmarks", systemImage: "book")
                    }
                    Button {
                        openNotebook()
                    } label: {
                        Label("Notebook Beside the Book", systemImage: "book.pages")
                    }
                    Button {
                        isInsertingPages = true
                    } label: {
                        Label("Insert Pages from Another PDF…", systemImage: "doc.on.doc")
                    }
                    Button {
                        isSendingPages = true
                    } label: {
                        Label("Send Pages to a New Note…", systemImage: "doc.badge.plus")
                    }
                }
                Section {
                    Button {
                        let page = canvas.currentPage
                        let title = store.note(noteID)?.title ?? tr("Note")
                        let pageTitle = trMessage("Page {}").replacingOccurrences(of: "{}", with: String(page + 1))
                        workspace.addBookmark(SavedBookmark(
                            kind: .page,
                            title: title + " · " + pageTitle,
                            noteID: noteID,
                            page: page
                        ))
                    } label: {
                        Label("Bookmark This Page", systemImage: "bookmark")
                    }
                    Button {
                        setReading(true)
                    } label: {
                        Label("Reading Mode", systemImage: "book")
                    }
                    Button {
                        isShowingStickies = true
                    } label: {
                        Label("Sticky Notes…", systemImage: "note.text")
                    }
                }
                Section {
                    Button {
                        showsTimeline = true
                    } label: {
                        Label("Writing Time-Lapse", systemImage: "film.stack")
                    }
                    Button {
                        showsConfidence = true
                    } label: {
                        Label("Confidence Ink", systemImage: "chart.bar.doc.horizontal")
                    }
                    Button {
                        showsMacro = true
                    } label: {
                        Label("Run Pencil Macro", systemImage: "command")
                    }
                    Button {
                        showsMarginalia = true
                    } label: {
                        Label("Margin Questions", systemImage: "clock.badge.questionmark")
                    }
                    Button {
                        if exam.isActive { finishExam() } else { showsExam = true }
                    } label: {
                        Label(exam.isActive ? "End Closed-Book Exam" : "Closed-Book Exam…", systemImage: "book.closed")
                    }
                }
                Section {
                    Button {
                        setToolbarHidden(!isToolbarHidden)
                    } label: {
                        Label(isToolbarHidden ? "Show Toolbar" : "Hide Toolbar", systemImage: isToolbarHidden ? "eye" : "eye.slash")
                    }
                    Menu {
                        ForEach(ToolbarEdge.allCases) { edge in
                            Button {
                                moveToolbar(to: edge)
                            } label: {
                                Label(tr(edge.title), systemImage: edge.systemImage)
                            }
                        }
                    } label: {
                        Label("Move Toolbar", systemImage: "arrow.up.and.down.and.arrow.left.and.right")
                    }
                }
                Section {
                    Button {
                        isShowingTemplates = true
                    } label: {
                        Label("Template Settings", systemImage: "doc.richtext")
                    }
                    Button {
                        session.insertPage(after: canvas.currentPage)
                    } label: {
                        Label("Add Page After This One", systemImage: "doc.badge.plus")
                    }
                }
                Section {
                    Button {
                        prompt = NamePrompt(
                            title: "Rename Note",
                            initialText: title,
                            confirmTitle: "Rename"
                        ) { store.renameNote(noteID, to: $0) }
                    } label: {
                        Label("Rename", systemImage: "pencil")
                    }
                    if let note = store.note(noteID) {
                        Text("Edited \(note.modifiedAt.formatted(date: .abbreviated, time: .shortened))")
                    }
                }
            } label: {
                Label("More", systemImage: "ellipsis.circle")
            }
            .disabled(session.metadata == nil)

            if session.metadata?.pdfFile != nil {
                Button {
                    openBookPanel()
                } label: {
                    Label("Chapters & Bookmarks", systemImage: "book")
                }
                Button {
                    if notebook.isOpen { notebook.close() } else { openNotebook() }
                } label: {
                    Label("Notebook", systemImage: notebook.isOpen ? "book.pages.fill" : "book.pages")
                }
            }

            let waiting = workspace.dueMarginalia.filter { $0.noteID == noteID }.count
            if waiting > 0 {
                Button {
                    showsMarginalia = true
                } label: {
                    Label("\(waiting)", systemImage: "clock.badge.questionmark")
                }
                .tint(.orange)
                .accessibilityLabel("Margin Questions")
            }

            Button {
                if isFocusingHere { endFocus() } else { startFocus() }
            } label: {
                Label(isFocusingHere ? "End Focus" : "Focus Mode", systemImage: "scope")
            }
            .tint(isFocusingHere ? Color.green : Color.inkAccent)

            if workspace.flowTimer?.phase == .working {
                Button {
                    CommandCenter.shared.sheet = .catchDistraction
                } label: {
                    Label("Catch a Distraction", systemImage: "tray.and.arrow.down")
                }
                .tint(.orange)
            }

            Button {
                if split.isOpen {
                    withAnimation(SplitController.motion) { split.close(beside: noteID) }
                } else {
                    isPickingBeside = true
                }
            } label: {
                Label(split.isOpen ? "Close the Note Beside" : "Open Beside…", systemImage: split.isOpen ? "rectangle.righthalf.inset.filled" : "rectangle.split.2x1")
            }
            .disabled(session.metadata == nil)

            Button {
                isShowingPages.toggle()
            } label: {
                Label("Pages", systemImage: "sidebar.right")
            }
            .disabled(session.metadata == nil)
        }
    }

    // MARK: Actions

    private func export(_ options: PDFExportOptions) {
        guard !isExporting, let content = session.currentContent() else { return }
        session.save(thumbnail: false)
        isExporting = true
        let noteTitle = title
        Task {
            let result = await Task.detached(priority: .userInitiated) {
                Result { try PDFExporter.export(content, title: noteTitle, options: options) }
            }.value
            isExporting = false
            switch result {
            case let .success(url):
                exportedFile = ExportedFile(url: url)
            case let .failure(error):
                store.errorMessage = "Could not export the PDF: \(error.localizedDescription)"
            }
        }
    }

    /// Reads the handwriting again after changes, so search and AI study find it.
    private func indexHandwriting() {
        guard session.wasEdited, let content = session.currentContent() else { return }
        Task {
            _ = await NoteTexts.text(of: noteID, store: store, live: content, refresh: true)
        }
    }

    private func renameRecording(_ recording: AudioRecording) {
        prompt = NamePrompt(
            title: "Rename Recording",
            initialText: recording.title,
            confirmTitle: "Rename"
        ) { session.renameRecording(recording.id, to: $0) }
    }

    private func shareRecording(_ recording: AudioRecording) {
        if let url = store.exportedAudioURL(recording, of: noteID) {
            exportedFile = ExportedFile(url: url)
        }
    }

    private func insertImage(_ data: Data) {
        Task {
            guard let added = await store.addImage(data, to: noteID),
                  let directory = session.imageDirectory,
                  let image = UIImage(contentsOfFile: directory.appendingPathComponent(added.file).path)
            else { return }
            canvas.insertImage(file: added.file, image: image, pixelSize: added.size)
        }
    }
}

/// "Create Slides" or "Study with AI" opened from the editor, with the note
/// as it is now (including ink not saved yet).
private struct SlidesRequest: Identifiable {
    let id = UUID()
    let content: NoteContent
}

/// Observes the canvas directly so undo state updates without re-rendering the editor.
private struct UndoRedoButtons: View {
    @ObservedObject var canvas: CanvasController

    var body: some View {
        Button {
            canvas.undo()
        } label: {
            Label("Undo", systemImage: "arrow.uturn.backward")
        }
        .disabled(!canvas.canUndo)

        Button {
            canvas.redo()
        } label: {
            Label("Redo", systemImage: "arrow.uturn.forward")
        }
        .disabled(!canvas.canRedo)
    }
}

/// The sheets of the book tools in a note: chapter mind maps and concept
/// graphs, inserting pages from another PDF, and sending pages to a new note.
private struct BookSheets: ViewModifier {
    @EnvironmentObject private var store: LibraryStore
    @EnvironmentObject private var workspace: WorkspaceStore
    let noteID: UUID
    @ObservedObject var session: EditorSession
    @ObservedObject var canvas: CanvasController
    let title: String
    @Binding var bookResult: BookResult?
    @Binding var isInsertingPages: Bool
    @Binding var isSendingPages: Bool
    @Binding var areaRequest: AreaRequest?

    func body(content: Content) -> some View {
        content
            .sheet(item: $areaRequest) { request in
                AreaTextSheet(request: request, noteID: noteID) { text, rect in
                    canvas.placeText(text, below: rect)
                }
                .environmentObject(store)
            }
            .fullScreenCover(item: $bookResult) { result in
                resultView(result)
                    .environmentObject(store)
                    .environmentObject(workspace)
            }
            .sheet(isPresented: $isInsertingPages) {
                InsertPagesSheet(afterPage: canvas.currentPage) { pages, document in
                    try session.insertPDFPages(pages, from: document, after: canvas.currentPage)
                }
                .environmentObject(store)
            }
            .sheet(isPresented: $isSendingPages) {
                if let current = session.currentContent() {
                    SendPagesSheet(content: current, title: title, folderID: store.note(noteID)?.folderID, currentPage: canvas.currentPage)
                        .environmentObject(store)
                }
            }
    }

    @ViewBuilder
    private func resultView(_ result: BookResult) -> some View {
        switch result {
        case let .mindMap(id):
            NavigationStack {
                MindMapEditor(mapID: id)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Done") { bookResult = nil }
                        }
                    }
            }
        case let .conceptGraph(title, graph, first, last):
            ConceptGraphView(title: title, graph: graph) { concept in
                pages(mentioning: concept, from: first, to: last)
            } goToPage: { page in
                let pages = session.snapshot?.metadata.resolvedPages(pdfPageCount: session.snapshot?.pdf?.pageCount ?? 0) ?? []
                if let index = PDFToolKit.layoutIndex(ofPDFPage: page, in: pages) {
                    canvas.scrollToPage(index)
                }
            }
        }
    }

    private func pages(mentioning concept: String, from first: Int, to last: Int) -> [Int] {
        guard let document = session.snapshot?.pdf?.pdfDocument else { return [] }
        return (first...last).filter { index in
            document.page(at: index)?.string?.localizedCaseInsensitiveContains(concept) ?? false
        }
    }
}

/// Lasso › Send to Notebook: as a picture or as text.
private struct NotebookSendDialog: ViewModifier {
    @Binding var request: AreaRequest?
    let send: (AreaRequest, Bool) -> Void

    func body(content: Content) -> some View {
        content.confirmationDialog("Send to Notebook", isPresented: Binding(get: { request != nil }, set: { if !$0 { request = nil } }), titleVisibility: .visible) {
            Button("As a Picture") {
                if let request { send(request, false) }
                request = nil
            }
            Button("As Text (Read on This iPad)") {
                if let request { send(request, true) }
                request = nil
            }
            Button("Cancel", role: .cancel) { request = nil }
        } message: {
            Text("With the book's page number, on the notebook page you're on.")
        }
    }
}

/// While focusing in a note: a small timer, catch a distraction, the
/// companion, and End; then the wrap-up.
private struct FocusHUD: ViewModifier {
    let isActive: Bool
    @ObservedObject var canvas: CanvasController
    @Binding var showsCompanion: Bool
    let noteID: UUID
    let end: () -> Void
    @EnvironmentObject private var workspace: WorkspaceStore
    @State private var showsPanel = false
    @AppStorage("focusHUDCollapsed") private var isCollapsed = false

    func body(content: Content) -> some View {
        content
            .overlay {
                if isActive {
                    FloatingPlacement(key: "focusHUD", x: 0.5, y: 0.035) {
                        Group {
                            if isCollapsed { compactHud } else { hud }
                        }
                        .transition(.scale(scale: 0.9).combined(with: .opacity))
                    }
                }
            }
            .sheet(isPresented: $showsPanel) {
                FocusPanel()
                    .environmentObject(workspace)
            }
            .animation(.snappy, value: isActive)
            .onChange(of: canvas.currentPage) {
                FocusSession.shared.sawPage(canvas.currentPage, in: noteID)
            }
    }

    private var hud: some View {
        HStack(spacing: Theme.Spacing.xxl) {
            Image(systemName: "scope").foregroundStyle(.green)
            Button { showsPanel = true } label: {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    VStack(alignment: .leading, spacing: 0) {
                        Text(Flowmodoro.clock(FocusSession.shared.elapsed(at: context.date)))
                            .font(.headline.monospacedDigit())
                        if let left = FocusSession.shared.remaining(at: context.date) {
                            Text(trMessage("{} left").replacingOccurrences(of: "{}", with: Flowmodoro.clock(left)))
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .buttonStyle(.plain)
            Divider().frame(height: 22)
            Button {
                CommandCenter.shared.sheet = .catchDistraction
            } label: {
                Image(systemName: "tray.and.arrow.down")
            }
            .accessibilityLabel("Catch a Distraction")
            Button {
                showsCompanion.toggle()
            } label: {
                Image(systemName: showsCompanion ? "lightbulb.fill" : "lightbulb")
            }
            .accessibilityLabel("Study Companion")
            Button {
                withAnimation(.snappy) { isCollapsed = true }
            } label: {
                Image(systemName: "chevron.up")
            }
            .accessibilityLabel("Collapse Focus Bar")
            Button("End", role: .destructive, action: end)
                .font(.subheadline.weight(.semibold))
        }
        .buttonStyle(.borderless)
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
        // Solid enough to read over the page's text.
        .background(Theme.Colors.surface.opacity(0.94), in: Capsule())
        .overlay(Capsule().stroke(Color.green.opacity(0.45), lineWidth: 1))
        .shadow(color: .black.opacity(0.18), radius: 10, y: 3)
    }

    /// A collapsed dot with the elapsed clock; tap it to open the bar again.
    private var compactHud: some View {
        Button {
            withAnimation(.snappy) { isCollapsed = false }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "scope").foregroundStyle(.green)
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Text(Flowmodoro.clock(FocusSession.shared.elapsed(at: context.date)))
                        .font(.caption.monospacedDigit())
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(Theme.Colors.surface.opacity(0.94), in: Capsule())
            .overlay(Capsule().stroke(Color.green.opacity(0.5), lineWidth: 1))
            .shadow(color: .black.opacity(0.18), radius: 8, y: 3)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Expand Focus Bar")
    }
}

/// The docked drawing toolbar while it is dragged: follows the finger
/// without redrawing the page, lifts a little, then glides with a spring
/// into its new place before it docks there.
private struct DockedToolbarHost<Bar: View>: View {
    let edge: ToolbarEdge
    let area: CGSize
    let placement: ToolbarPlacement
    @Binding var dropTarget: ToolbarPlacement?
    let dock: (ToolbarPlacement) -> Void
    @ViewBuilder let bar: (
        _ onMove: @escaping (DragGesture.Value) -> Void,
        _ onMoveEnded: @escaping (DragGesture.Value) -> Void,
        _ onMoveCancelled: @escaping () -> Void
    ) -> Bar

    @State private var drag: CGSize = .zero
    @State private var frame: CGRect = .zero
    @State private var isDragging = false

    var body: some View {
        bar(moved, ended, cancelled)
            .background {
                GeometryReader { proxy in
                    Color.clear.onChange(of: proxy.frame(in: .named(ToolbarPlacement.coordinateSpace)), initial: true) { _, newFrame in
                        if drag == .zero { frame = newFrame }
                    }
                }
            }
            .scaleEffect(isDragging ? 1.03 : 1)
            .shadow(color: .black.opacity(isDragging ? 0.22 : 0), radius: isDragging ? 18 : 0, y: isDragging ? 8 : 0)
            .offset(drag)
            .animation(.spring(response: 0.25, dampingFraction: 0.8), value: isDragging)
            .padding(ToolbarPlacement.margin)
            .frame(
                maxWidth: edge.isVertical ? nil : .infinity,
                maxHeight: edge.isVertical ? .infinity : nil,
                alignment: placement.frameAlignment
            )
    }

    private func target(for value: DragGesture.Value) -> ToolbarPlacement {
        ToolbarPlacement.drop(at: value.location, translation: value.translation, toolbarFrame: frame, from: placement, in: area)
    }

    private func moved(_ value: DragGesture.Value) {
        // Follows the finger exactly, with no animation lag.
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            drag = value.translation
            isDragging = true
        }
        let next = target(for: value)
        // The page redraws only when the dock outline moves.
        if next != dropTarget { dropTarget = next }
    }

    /// The system cut the drag off (a call, a sheet, a busy moment): no
    /// end comes, so the toolbar springs back instead of staying stuck.
    private func cancelled() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            guard isDragging else { return }
            isDragging = false
            dropTarget = nil
            withAnimation(.spring(response: 0.38, dampingFraction: 0.78)) { drag = .zero }
        }
    }

    private func ended(_ value: DragGesture.Value) {
        let next = target(for: value)
        dropTarget = nil
        isDragging = false
        guard next != placement, frame != .zero else {
            withAnimation(.spring(response: 0.38, dampingFraction: 0.78)) { drag = .zero }
            return
        }
        // Glide to where it will dock: the same shape on the same orientation,
        // or its middle onto the new spot when it turns upright or flat.
        let sameShape: Bool = next.edge.isVertical == edge.isVertical
        let landing: CGRect
        if sameShape {
            landing = next.dockedFrame(barSize: frame.size, in: area)
        } else {
            let turned = CGSize(width: frame.height, height: frame.width)
            landing = next.dockedFrame(barSize: turned, in: area)
        }
        let delta = CGSize(width: landing.midX - frame.midX, height: landing.midY - frame.midY)
        // Docks as soon as it reaches its place, not after the spring's last wobble.
        withAnimation(.spring(response: 0.36, dampingFraction: 0.84), completionCriteria: .logicallyComplete) {
            drag = delta
        } completion: {
            if sameShape {
                // Already in place: dock without any visible jump.
                var instant = Transaction()
                instant.disablesAnimations = true
                withTransaction(instant) {
                    dock(next)
                    drag = .zero
                }
            } else {
                withAnimation(.easeOut(duration: 0.18)) {
                    dock(next)
                    drag = .zero
                }
            }
        }
    }
}

/// The sheets for sticky notes and stickers, kept apart so the editor's
/// body stays quick to type-check.
private struct WritingSheets: ViewModifier {
    @EnvironmentObject private var workspace: WorkspaceStore
    @Binding var stickyRequest: StickyRequest?
    @Binding var isShowingStickies: Bool
    @Binding var isShowingStickers: Bool
    @Binding var commentRequest: CommentRequest?
    @Binding var isShowingComments: Bool
    let stickyGroups: () -> [String]
    let stickyItems: () -> [StickyItem]
    let finishSticky: (StickyRequest, StickyOutcome) -> Void
    let openSticky: (UUID, Int) -> Void
    let commentItems: () -> [CommentItem]
    let finishComment: (CommentRequest, CommentOutcome) -> Void
    let openComment: (UUID, Int) -> Void
    let insertSticker: (UIImage) -> Void
    let insertInk: (PKDrawing) -> Void

    func body(content: Content) -> some View {
        content
            .sheet(item: $stickyRequest) { request in
                StickyNoteEditor(request: request, groups: stickyGroups()) { outcome in
                    finishSticky(request, outcome)
                }
                .environmentObject(workspace)
            }
            .sheet(isPresented: $isShowingStickies) {
                StickyListView(items: stickyItems(), open: openSticky)
            }
            .sheet(item: $commentRequest) { request in
                CommentThreadEditor(request: request) { outcome in
                    finishComment(request, outcome)
                }
            }
            .sheet(isPresented: $isShowingComments) {
                CommentListView(items: commentItems(), open: openComment)
            }
            .sheet(isPresented: $isShowingStickers) {
                StickerStudioView(insertImage: insertSticker, insertInk: insertInk)
            }
    }
}

/// The note beside: its bar, its canvas and, if shown, its pages.
private struct SplitPane: View {
    @EnvironmentObject private var palette: ToolPalette
    @ObservedObject var split: SplitController
    @ObservedObject var session: EditorSession
    let mainID: UUID
    let pencilOnly: Bool
    let pick: () -> Void
    let saveWorkspace: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            SplitPaneHeader(split: split, canvas: session.canvas, mainID: mainID, pick: pick, saveWorkspace: saveWorkspace)
                .overlay(alignment: .top) {
                    if split.active == .other, split.maximized == nil, !split.floating,
                       UserDefaults.standard.string(forKey: SplitPrefs.style) == SplitWindowStyle.classic.rawValue {
                        Rectangle().fill(Color.inkAccent).frame(height: 3).allowsHitTesting(false)
                    }
                }
            Divider()
            HStack(spacing: 0) {
                if let content = session.initialContent, let background = session.background {
                    NoteCanvas(
                        initialContent: content,
                        background: background,
                        pencilOnly: pencilOnly,
                        controller: session.canvas,
                        palette: palette
                    )
                    .id(session.generation)
                    .clipped()
                    .environment(\.layoutDirection, .leftToRight)
                } else if let error = session.loadError {
                    ContentUnavailableView("Could Not Open Note", systemImage: "exclamationmark.triangle", description: Text(trMessage(error)))
                } else {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                if split.showsPages, let snapshot = session.snapshot, let background = session.background, let id = split.otherID {
                    Divider()
                    PageSidebar(
                        canvas: session.canvas,
                        session: session,
                        noteID: id,
                        content: snapshot,
                        revision: session.snapshotRevision,
                        background: background,
                        insertPage: { session.insertPage(after: $0) },
                        deletePage: { session.deletePage(at: $0) },
                        movePage: { session.movePage(from: $0, to: $1) }
                    )
                    .frame(width: 180)
                    .transition(.move(edge: .trailing))
                }
            }
        }
        .background(Theme.Colors.surface)
    }
}

/// Keeps the note beside in step: the same pen, and scrolling together.
private struct SplitWiring: ViewModifier {
    @ObservedObject var split: SplitController
    let palette: ToolPalette
    @ObservedObject var mainCanvas: CanvasController

    func body(content: Content) -> some View {
        content
            .onReceive(palette.objectWillChange) {
                guard let other = split.session else { return }
                DispatchQueue.main.async { other.canvas.applyTool() }
            }
            .onChange(of: split.syncsScroll) {
                guard split.syncsScroll, let other = split.session else { return }
                split.pageOffset = other.canvas.currentPage - mainCanvas.currentPage
            }
            .onChange(of: mainCanvas.currentPage) {
                guard split.syncsScroll, let other = split.session else { return }
                let target: Int = max(mainCanvas.currentPage + split.pageOffset, 0)
                if target != other.canvas.currentPage, target < other.canvas.pageCount {
                    other.canvas.scrollToPage(target)
                }
            }
    }
}
