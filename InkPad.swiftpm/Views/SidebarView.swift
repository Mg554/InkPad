import SwiftUI

/// The sidebar's three tabs.
private enum SidebarTab: String, CaseIterable, Identifiable {
    case now, notes, tools
    var id: Self { self }
    var title: String {
        switch self {
        case .now: "Now"
        case .notes: "Notes"
        case .tools: "Tools"
        }
    }
    var systemImage: String {
        switch self {
        case .now: "sparkles"
        case .notes: "tray.full"
        case .tools: "square.grid.2x2"
        }
    }
}

/// A room is a named filter over the tools and folders in reach.
private struct SidebarRoom: Identifiable, Hashable {
    enum Group: String, CaseIterable, Identifiable {
        case study, make, focus, manage
        var id: Self { self }
        var title: String {
            switch self {
            case .study: "Study"
            case .make: "Make"
            case .focus: "Focus"
            case .manage: "Manage"
            }
        }
    }

    let id: String
    let name: String
    let groups: [Group]
    let folderIDs: [UUID]

    static let all: [SidebarRoom] = [
        SidebarRoom(id: "study", name: "Study", groups: [.study, .focus], folderIDs: []),
        SidebarRoom(id: "lecture", name: "Lecture", groups: [.study, .make], folderIDs: []),
        SidebarRoom(id: "create", name: "Create", groups: [.make, .manage], folderIDs: []),
    ]
}

/// A destination pinned to Now. The id is stable across launches.
private struct PinnedDestination: Identifiable, Hashable {
    let id: String
    let scope: LibraryScope

    static func from(_ scope: LibraryScope) -> PinnedDestination? {
        // Add a case here whenever a new LibraryScope case is added.
        switch scope {
        case .allNotes: return PinnedDestination(id: "all", scope: scope)
        case .unfiled: return PinnedDestination(id: "unfiled", scope: scope)
        case .favorites: return PinnedDestination(id: "favorites", scope: scope)
        case .tag(let tag): return PinnedDestination(id: "tag:" + tag, scope: scope)
        case .folder(let id): return PinnedDestination(id: "folder:" + id.uuidString, scope: scope)
        case .collection(let id): return PinnedDestination(id: "collection:" + id.uuidString, scope: scope)
        case .planner: return PinnedDestination(id: "planner", scope: scope)
        case .study: return PinnedDestination(id: "study", scope: scope)
        case .aiChat: return PinnedDestination(id: "aiChat", scope: scope)
        case .graph: return PinnedDestination(id: "graph", scope: scope)
        case .pdfTools: return PinnedDestination(id: "pdfTools", scope: scope)
        case .gps: return PinnedDestination(id: "gps", scope: scope)
        case .boards: return PinnedDestination(id: "boards", scope: scope)
        case .bookmarks: return PinnedDestination(id: "bookmarks", scope: scope)
        case .web: return PinnedDestination(id: "web", scope: scope)
        case .meetings: return PinnedDestination(id: "meetings", scope: scope)
        case .canvas: return PinnedDestination(id: "canvas", scope: scope)
        case .mindMaps: return PinnedDestination(id: "mindMaps", scope: scope)
        case .flowmodoro: return PinnedDestination(id: "flowmodoro", scope: scope)
        case .reminders: return PinnedDestination(id: "reminders", scope: scope)
        case .expenses: return PinnedDestination(id: "expenses", scope: scope)
        case .calculator: return PinnedDestination(id: "calculator", scope: scope)
        case .plugins: return PinnedDestination(id: "plugins", scope: scope)
        case .insights: return PinnedDestination(id: "insights", scope: scope)
        case .slides: return PinnedDestination(id: "slides", scope: scope)
        default: return nil
        }
    }
}

struct SidebarView: View {
    @EnvironmentObject private var store: LibraryStore
    @EnvironmentObject private var workspace: WorkspaceStore
    @Environment(\.noteNavigation) private var navigation
    @Binding var scope: LibraryScope?
    @State private var prompt: NamePrompt?
    @State private var folderToDelete: Folder?
    @State private var collapsed: Set<UUID> = []
    @State private var showsBackup = false
    @State private var showsRecentlyDeleted = false
    @State private var showsThemes = false
    @State private var showsSettings = false
    @State private var editedCollection: SmartCollection?
    @AppStorage("sidebarTab") private var tabRaw = "now"
    @AppStorage("sidebarRoom") private var roomID = ""
    @AppStorage("sidebarPins") private var pinsRaw = "[]"
    @State private var searchText = ""
    @Namespace private var tabNamespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showsAllPins = false
    @State private var isImportingPDF = false
    @State private var isShowingTemplates = false
    /// Applied once the Themes sheet has closed (applying rebuilds the app).
    @State private var themeToApply: ThemeRecipe?
    @AppStorage(BackupView.lastBackupKey) private var lastBackupAt: Double = 0
    @AppStorage(AutoBackupFrequency.lastKey) private var lastAutomaticAt: Double = 0
    @AppStorage("simpleMode") private var simpleMode = false

    /// No backup of any kind for two weeks while there are notes.
    private var backupIsOverdue: Bool {
        !store.notes.isEmpty && Date().timeIntervalSince1970 - max(lastBackupAt, lastAutomaticAt) > 14 * 86_400
    }

    private var expandedFolders: Set<UUID> {
        Set(store.folders.map(\.id)).subtracting(collapsed)
    }

    private var tab: SidebarTab { SidebarTab(rawValue: tabRaw) ?? .now }
    private var activeRoom: SidebarRoom? { SidebarRoom.all.first { $0.id == roomID } }
    private var pins: [String] {
        (try? JSONDecoder().decode([String].self, from: Data(pinsRaw.utf8))) ?? []
    }
    private var pinned: [PinnedDestination] {
        // One lookup table per render instead of scanning every pinnable
        // scope for every pin (that was O(pins × scopes) on each redraw).
        let available = Dictionary(
            pinnableScopes()
                .compactMap { PinnedDestination.from($0) }
                .map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let resolved = pins.compactMap { available[$0] }
        // A destination hidden by Simple Mode keeps its stored ID but leaves
        // the list; it comes back when Simple Mode is turned off (D6).
        return simpleMode ? resolved.filter { !SimpleModePolicy.hides($0.scope) } : resolved
    }

    private func setPins(_ values: [String]) {
        guard let data = try? JSONEncoder().encode(values),
              let text = String(data: data, encoding: .utf8) else { return }
        pinsRaw = text
    }

    private func pin(_ destination: PinnedDestination) {
        guard !pins.contains(destination.id) else { return }
        var values = pins
        values.append(destination.id)
        setPins(values)
    }

    private func pinnableScopes() -> [LibraryScope] {
        var scopes: [LibraryScope] = [.allNotes, .unfiled, .favorites]
        scopes += store.folderTree().map { .folder($0.folder.id) }
        scopes += store.collections.map { .collection($0.id) }
        scopes += [
            .planner, .study, .aiChat, .graph, .pdfTools, .gps, .boards,
            .bookmarks, .web, .meetings, .canvas, .mindMaps, .flowmodoro,
            .reminders, .expenses, .calculator, .plugins, .insights, .slides,
        ]
        return scopes
    }

    var body: some View {
        VStack(spacing: 0) {
            tabBar
            Divider()
            Group {
                switch tab {
                case .now:
                    nowTab
                case .notes:
                    List(selection: $scope) {
            Section("Library") {
                SidebarSyncRow()
                Label("All Notes", systemImage: "tray.full")
                    .tag(LibraryScope.allNotes)
                Label("Unfiled", systemImage: "tray")
                    .tag(LibraryScope.unfiled)
                HStack {
                    Label("Favorites", systemImage: "star")
                    Spacer()
                    let count = store.notes.filter(\.favorite).count
                    if count > 0 {
                        Text("\(count)").foregroundStyle(.secondary)
                    }
                }
                .tag(LibraryScope.favorites)
                // Graph reads notes and tags, so it lives with the library.
                Label("Graph", systemImage: "circle.hexagongrid")
                    .tag(LibraryScope.graph)
                // Favorite notes: open one, or drag it onto an open note to
                // put it beside that one.
                ForEach(store.notes.filter(\.favorite).prefix(6)) { note in
                    Button {
                        navigation.openNote(note.id)
                    } label: {
                        Label { Text(verbatim: note.title).lineLimit(1) } icon: { Image(systemName: "star.fill").foregroundStyle(.yellow) }
                            .font(.subheadline)
                    }
                    .padding(.leading, 18)
                    .draggable(CanvasDragType.notePayload(note.id))
                }
                Button {
                    CommandCenter.shared.sheet = .quickCapture
                } label: {
                    Label("Quick Capture", systemImage: "bolt.badge.clock")
                }
                Button {
                    openTodayNote()
                } label: {
                    Label("Today's Note", systemImage: "calendar.badge.clock")
                }
                Button {
                    showsRecentlyDeleted = true
                } label: {
                    HStack {
                        Label("Recently Deleted", systemImage: "trash")
                        Spacer()
                        if !store.trashedNotes.isEmpty {
                            Text("\(store.trashedNotes.count)")
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }

            SidebarToDo(scope: $scope)
            SidebarWorkspaces()
            Section {
                ForEach(BuiltInCollection.allCases) { collection in
                    Label(tr(collection.title), systemImage: collection.systemImage)
                        .tag(LibraryScope.builtIn(collection))
                }
                ForEach(store.collections) { collection in
                    Label { Text(verbatim: collection.name) } icon: { Image(systemName: "sparkles.rectangle.stack") }
                        .tag(LibraryScope.collection(collection.id))
                        .contextMenu {
                            Button {
                                editedCollection = collection
                            } label: {
                                Label("Edit Rules…", systemImage: "slider.horizontal.3")
                            }
                            Button(role: .destructive) {
                                if scope == .collection(collection.id) { scope = .allNotes }
                                store.deleteCollection(collection.id)
                            } label: {
                                Label("Delete Collection", systemImage: "trash")
                            }
                        }
                }
            } header: {
                HStack {
                    Text("Smart Collections")
                    Spacer()
                    Button {
                        editedCollection = SmartCollection(name: "")
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("New Smart Collection")
                }
            }

            // Rooms never hide library content (D1): tags show in every room.
            if !store.allTags.isEmpty {
                Section("Tags") {
                    ForEach(store.allTags, id: \.self) { tag in
                        Label("#\(tag)", systemImage: "number")
                            .tag(LibraryScope.tag(tag))
                    }
                }
            }

            Section {
                ForEach(visibleFolders) { row in
                    folderRow(row)
                }
            } header: {
                HStack {
                    Text("Folders")
                    Spacer()
                    Button {
                        promptNewFolder(in: nil)
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("New Folder")
                }
            }
                    }
                case .tools:
                    toolsTab
                }
            }
        }
        .themedBackground(sidebar: true)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showsBackup = true
                } label: {
                    Label("Backup", systemImage: backupIsOverdue ? "externaldrive.badge.exclamationmark" : "externaldrive.badge.icloud")
                        .foregroundStyle(backupIsOverdue ? Color.orange : Color.inkAccent)
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showsThemes = true
                } label: {
                    Label("Themes", systemImage: "paintbrush")
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showsSettings = true
                } label: {
                    Label("Settings", systemImage: "gearshape")
                }
                .keyboardShortcut(",", modifiers: .command)
            }
        }
        .sheet(isPresented: $showsBackup) {
            BackupView()
        }
        .sheet(isPresented: $showsThemes, onDismiss: {
            if let themeToApply {
                self.themeToApply = nil
                DispatchQueue.main.async { ThemeSettings.shared.apply(themeToApply) }
            }
        }) {
            ThemeView { themeToApply = $0 }
        }
        .sheet(isPresented: $showsSettings) {
            SettingsView()
        }
        .sheet(isPresented: $showsRecentlyDeleted) {
            RecentlyDeletedView()
        }
        .sheet(item: $editedCollection) { collection in
            CollectionEditor(collection: collection)
                .environmentObject(store)
        }
        .sheet(isPresented: $isImportingPDF) {
            DocumentPicker(contentTypes: [.pdf]) { urls in
                importPDFs(urls)
            }
            .ignoresSafeArea()
        }
        .sheet(isPresented: $isShowingTemplates) {
            TemplateGallery(
                title: "New Note",
                applyTitle: "Create",
                paper: ThemeSettings.current.paperForNewNotes ? ThemeSettings.current.paper : .white
            ) { template, paper in
                if let note = store.createNote(in: nil, template: template, paper: paper) {
                    navigation.openNote(note.id)
                }
            }
        }
        .namePrompt($prompt)
        // The tab is a browsing mode: only a tap on the tab bar changes it.
        // Nothing here follows `scope` (see D2 in the implementation brief).
        .confirmationDialog(
            "Delete \"\(folderToDelete?.name ?? "")\"?",
            isPresented: Binding(
                get: { folderToDelete != nil },
                set: { if !$0 { folderToDelete = nil } }
            ),
            titleVisibility: .visible,
            presenting: folderToDelete
        ) { folder in
            Button("Delete Folder", role: .destructive) {
                if scope == .folder(folder.id) {
                    scope = folder.parentID.map { LibraryScope.folder($0) } ?? .allNotes
                }
                store.deleteFolder(folder.id)
            }
        } message: { _ in
            Text("Its notes and subfolders move up one level. No notes are deleted.")
        }
    }

    private func folderRow(_ row: FolderRow) -> some View {
        let folder = row.folder
        return HStack(spacing: Theme.Spacing.sm) {
            if row.hasChildren {
                Button {
                    if collapsed.contains(folder.id) {
                        collapsed.remove(folder.id)
                    } else {
                        collapsed.insert(folder.id)
                    }
                } label: {
                    Image(systemName: collapsed.contains(folder.id) ? "chevron.right" : "chevron.down")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 16)
                        // Points the right way in Arabic too.
                        .flipsForRightToLeftLayoutDirection(true)
                }
                .buttonStyle(.plain)
            } else {
                Color.clear.frame(width: 16)
            }
            Label {
                Text(tr(folder.name))
                    .lineLimit(1)
                    .truncationMode(.tail)
            } icon: {
                Image(systemName: "folder.fill")
                    .foregroundStyle(folder.color.tint)
            }
            if folder.aiAccess != .allowed {
                Spacer()
                AIAccessBadge(access: folder.aiAccess)
                    .font(.caption)
            }
            if folder.isLocked == true, !store.isFolderUnlocked(folder.id) {
                Spacer()
                Image(systemName: "lock.fill")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Spacer()
                let count = store.notes.filter { $0.folderID == folder.id }.count
                if count > 0 {
                    Text("\(count)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
        }
        .padding(.leading, CGFloat(row.depth) * 18)
        .tag(LibraryScope.folder(folder.id))
        .contextMenu {
            Button {
                if let pinned = PinnedDestination.from(.folder(folder.id)) { pin(pinned) }
            } label: {
                Label(tr("Pin to Now"), systemImage: "pin")
            }
            Button {
                promptNewFolder(in: folder.id)
            } label: {
                Label("New Subfolder", systemImage: "folder.badge.plus")
            }
            Button {
                prompt = NamePrompt(
                    title: "Rename Folder",
                    initialText: folder.name,
                    confirmTitle: "Rename"
                ) { store.renameFolder(folder.id, to: $0) }
            } label: {
                Label("Rename", systemImage: "pencil")
            }
            Menu {
                ForEach(FolderColor.allCases) { color in
                    Button {
                        store.setFolderColor(folder.id, to: color)
                    } label: {
                        Label { Text(tr(color.title)) } icon: { color.menuDot(selected: folder.color == color) }
                    }
                }
            } label: {
                Label("Color", systemImage: "paintpalette")
            }
            AIAccessMenu(
                current: folder.aiAccess,
                inherited: store.folderAIAccess(folder.parentID)
            ) { store.setAIAccess($0, forFolder: folder.id) }
            Button {
                if folder.isLocked == true {
                    // Removing the protection needs Face ID too.
                    Task {
                        let reason = trMessage("Unlock \(folder.name).")
                        switch await NoteLock.authenticate(reason: reason) {
                        case .unlocked:
                            store.setFolderLocked(false, for: folder.id)
                            CommandCenter.shared.say("Folder unlocked.")
                        case .failed:
                            CommandCenter.shared.say("Locked folders open with Face ID or the passcode.")
                        case .needsPasscode:
                            CommandCenter.shared.say("Set a passcode on this iPad — locked folders open with Face ID or the passcode.")
                        }
                    }
                } else {
                    store.setFolderLocked(true, for: folder.id)
                    CommandCenter.shared.say("Folder locked.")
                }
            } label: {
                Label(folder.isLocked == true ? "Unlock Folder" : "Lock Folder", systemImage: folder.isLocked == true ? "lock.open" : "lock")
            }
            Button(role: .destructive) {
                folderToDelete = folder
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
    }

    private func promptNewFolder(in parentID: UUID?) {
        prompt = NamePrompt(
            title: parentID == nil ? "New Folder" : "New Subfolder",
            initialText: "",
            confirmTitle: "Create"
        ) { name in
            if let folder = store.createFolder(named: name, in: parentID) {
                if let parentID { collapsed.remove(parentID) }
                scope = .folder(folder.id)
            }
        }
    }
    // MARK: Tabs

    private var visibleFolders: [FolderRow] {
        let rows = store.folderTree(expanded: expandedFolders)
        guard let room = activeRoom, !room.folderIDs.isEmpty else { return rows }
        let allowed = Set(room.folderIDs)
        return rows.filter { allowed.contains($0.folder.id) }
    }

    // MARK: Wording

    /// The sidebar has its own Arabic wording: the same English word means
    /// something else elsewhere ("Study" is also a tool group and a screen
    /// title), so rooms and groups use `Room ...` / `Group ...` keys.
    private func roomTitle(_ room: SidebarRoom) -> String {
        localized("Room " + room.name, fallback: room.name)
    }

    private func groupTitle(_ group: SidebarRoom.Group) -> String {
        localized("Group " + group.title, fallback: group.title)
    }

    private func localized(_ key: String, fallback: String) -> String {
        let translated = tr(key)
        return translated == key ? fallback : translated
    }

    private var tabBar: some View {
        HStack(spacing: 6) {
            ForEach(SidebarTab.allCases) { item in
                Button {
                    tabRaw = item.rawValue
                } label: {
                    VStack(spacing: 2) {
                        Image(systemName: item.systemImage)
                            .font(.subheadline.weight(.semibold))
                            .symbolRenderingMode(.hierarchical)
                        Text(tr(item.title))
                            .font(.caption2.weight(.medium))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 7)
                    .foregroundStyle(tab == item ? Color.inkAccent : Color.secondary)
                    .background {
                        if tab == item {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Color.inkAccent.opacity(0.13))
                                .matchedGeometryEffect(id: "tabBackground", in: tabNamespace)
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tr(item.title))
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .floatingGlass(in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        // The selected tab slides; nothing moves when Reduce Motion is on.
        .animation(reduceMotion ? nil : .snappy(duration: 0.2), value: tab)
    }

    // MARK: Now tab

    private var dueCards: Int {
        workspace.flashcardDecks.reduce(0) { $0 + $1.dueCount }
    }

    private var dueToday: [PlanTask] {
        let end = Calendar.current.startOfDay(for: Date()).addingTimeInterval(86_400)
        return workspace.tasks.filter { $0.status != .done && ($0.dueDate.map { $0 < end } ?? false) }
    }

    private var waitingDistractions: Int {
        workspace.distractions.filter { !$0.isDone }.count
    }

    private var focusMinutesToday: Int {
        let start = Calendar.current.startOfDay(for: Date())
        return workspace.flowSessions.filter { $0.endedAt >= start }.reduce(0) { $0 + $1.workSeconds } / 60
    }

    private var pagesToday: Int {
        let start = Calendar.current.startOfDay(for: Date())
        return store.notes.filter { $0.modifiedAt >= start }.reduce(0) { $0 + ($1.pageCount ?? 0) }
    }

    private var recentNotes: [NoteSummary] {
        Array(store.notes.sorted { $0.modifiedAt > $1.modifiedAt }.prefix(3))
    }

    /// No section is drawn with a zero or empty value: each block below is
    /// shown only when it has something to say.
    private var hasMetrics: Bool {
        focusMinutesToday > 0 || !dueToday.isEmpty || pagesToday > 0
    }

    private var hasUpNext: Bool {
        !dueToday.isEmpty || dueCards > 0 || waitingDistractions > 0
    }

    /// At most six pins are shown until Show all is tapped.
    private var shownPins: [PinnedDestination] {
        showsAllPins ? pinned : Array(pinned.prefix(6))
    }

    private func movePin(_ id: String, by offset: Int) {
        var values = pins
        guard let index = values.firstIndex(of: id) else { return }
        let target = index + offset
        guard values.indices.contains(target) else { return }
        values.swapAt(index, target)
        setPins(values)
    }

    private var nowTab: some View {
        List {
            Section {
                searchBar
                quickActions
            }
            if pinned.isEmpty {
                Section {
                    Label(tr("Pin your favourite tools here"), systemImage: "pin")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } else {
                Section(tr("Pinned")) {
                    ForEach(shownPins) { item in
                        Button { open(item.scope) } label: {
                            Label(title(for: item), systemImage: symbol(for: item))
                        }
                        .contextMenu {
                            Button { movePin(item.id, by: -1) } label: {
                                Label(tr("Move Up"), systemImage: "arrow.up")
                            }
                            Button { movePin(item.id, by: 1) } label: {
                                Label(tr("Move Down"), systemImage: "arrow.down")
                            }
                            Button(role: .destructive) {
                                var values = pins
                                values.removeAll { $0 == item.id }
                                setPins(values)
                            } label: {
                                Label(tr("Unpin"), systemImage: "pin.slash")
                            }
                        }
                    }
                    if pinned.count > 6 {
                        Button(showsAllPins ? tr("Show Less") : tr("Show all")) {
                            showsAllPins.toggle()
                        }
                        .font(.caption)
                    }
                }
            }
            if !recentNotes.isEmpty {
                Section(tr("Continue")) {
                    ForEach(recentNotes) { note in
                        Button { openNote(note.id) } label: {
                            HStack {
                                Image(systemName: note.isText ? "doc.text" : note.hasPDF == true ? "doc.richtext" : "pencil.and.scribble")
                                    .foregroundStyle(Color.inkAccent)
                                Text(verbatim: note.title).lineLimit(1)
                                Spacer()
                                Text(note.modifiedAt, style: .relative)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .draggable(CanvasDragType.notePayload(note.id))
                    }
                }
            }
            if hasMetrics {
                Section(tr("Today")) { metricsLine }
            }
            if hasUpNext {
                Section(tr("Up Next")) { upNextRows }
            }
        }
        .listStyle(.sidebar)
    }

    /// One secondary line; each value is dropped when it is zero.
    private var metricsLine: some View {
        var parts: [String] = []
        if focusMinutesToday > 0 { parts.append("\(focusMinutesToday) " + tr("min focus")) }
        if !dueToday.isEmpty { parts.append("\(dueToday.count) " + tr("to do")) }
        if pagesToday > 0 { parts.append("\(pagesToday) " + tr("pages")) }
        return Text(verbatim: parts.joined(separator: " · "))
            .font(.caption)
            .foregroundStyle(.secondary)
    }

    @ViewBuilder private var upNextRows: some View {
        if !dueToday.isEmpty {
            Label(countText(dueToday.count, one: "1 task due", many: "{} tasks due"),
                  systemImage: "checklist")
            ForEach(dueToday.prefix(3)) { task in
                Text(verbatim: task.title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.leading, 28)
            }
        }
        if dueCards > 0 {
            Label(countText(dueCards, one: "1 card due for review", many: "{} cards due for review"),
                  systemImage: "rectangle.on.rectangle.angled")
                .foregroundStyle(.purple)
        }
        if waitingDistractions > 0 {
            Button {
                CommandCenter.shared.sheet = .distractions
            } label: {
                Label(countText(waitingDistractions, one: "1 thought waiting", many: "{} thoughts waiting"),
                      systemImage: "tray.full")
                    .foregroundStyle(.orange)
            }
        }
    }

    private var searchBar: some View {
        HStack {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            // This field opens the command palette; it shows no inline
            // results, so its wording must not promise a note search.
            TextField(tr("Search or type a command"), text: $searchText)
                .textFieldStyle(.plain)
                .onSubmit { runSearch() }
            Text("⌘K")
                .font(.caption2.monospaced())
                .foregroundStyle(.secondary)
        }
        .padding(8)
        .background(Color.secondary.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
    }

    private var quickActions: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
            quick(tr("New Note"), "square.and.pencil") { quickNewNote() }
            quick(tr("Today's Note"), "calendar.badge.clock") { openTodayNote() }
            quick(tr("Quick Capture"), "bolt.badge.clock") { CommandCenter.shared.sheet = .quickCapture }
            quick(tr("New Task"), "checklist") { open(.planner) }
            // The canonical Quick Actions section: these two were merged in
            // from the notes workspace, which no longer repeats them.
            quick(tr("Import a File"), "square.and.arrow.down") { isImportingPDF = true }
            quick(tr("Find a Template"), "doc.on.doc") { isShowingTemplates = true }
        }
        .padding(.vertical, 4)
    }

    private func quick(_ title: String, _ systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Image(systemName: systemImage).foregroundStyle(Color.inkAccent)
                Text(title).font(.subheadline.weight(.medium)).lineLimit(1).minimumScaleFactor(0.8)
                Spacer()
            }
            .padding(10)
            .background(Color.inkAccent.opacity(0.09), in: RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
    }

    private func countText(_ count: Int, one: String, many: String) -> String {
        count == 1 ? tr(one) : trMessage(many).replacingOccurrences(of: "{}", with: String(count))
    }

    private func runSearch() {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return }
        CommandCenter.shared.prefill = query
        CommandCenter.shared.isPresented = true
    }

    /// Imports picked PDFs as notes, like the workspace import did before the
    /// Quick Actions merge. The store keeps its own copy of each file.
    private func importPDFs(_ urls: [URL]) {
        var lastImported: NoteSummary?
        for url in urls {
            if let note = store.importPDF(from: url, into: nil) {
                lastImported = note
            }
            // The picker handed us a temporary copy; the store has its own now.
            try? FileManager.default.removeItem(at: url)
        }
        if urls.count == 1, let lastImported {
            navigation.openNote(lastImported.id)
        }
    }

    private func quickNewNote() {
        guard let note = store.createNote(in: nil, template: .lined) else { return }
        navigation.openNote(note.id)
    }

    private func openTodayNote() {
        let today = dueToday.map(\.title)
        guard let note = store.dailyNote(tasks: today) else { return }
        navigation.openNote(note.id)
    }

    private func openNote(_ id: UUID) {
        navigation.openNote(id)
    }

    private func open(_ scope: LibraryScope) {
        CommandCenter.shared.navigate(scope)
    }

    private func title(for pinned: PinnedDestination) -> String {
        switch pinned.scope {
        case .allNotes: tr("All Notes")
        case .unfiled: tr("Unfiled")
        case .favorites: tr("Favorites")
        case .tag(let tag): "#" + tag
        case .folder(let id): store.folder(id)?.name ?? tr("Folder")
        case .collection(let id): store.collections.first { $0.id == id }?.name ?? tr("Collection")
        case .planner: tr("Planner")
        case .study: tr("Study with AI")
        case .aiChat: tr("AI Chat")
        case .graph: tr("Graph")
        case .pdfTools: tr("PDF Tools")
        case .gps: tr("Knowledge GPS")
        case .boards: tr("Boards")
        case .bookmarks: tr("Bookmarks")
        case .web: tr("Web Research")
        case .meetings: tr("Meeting Notes")
        case .canvas: tr("Infinite Canvas")
        case .mindMaps: tr("Mind Maps")
        case .flowmodoro: tr("Flowmodoro")
        case .reminders: tr("Reminders")
        case .expenses: tr("Expenses")
        case .calculator: tr("Calculator")
        case .plugins: tr("Plugins")
        case .insights: tr("InkPad Insights")
        case .slides: tr("Slides")
        default: tr("Tool")
        }
    }

    private func symbol(for pinned: PinnedDestination) -> String {
        switch pinned.scope {
        case .tag: "number"
        case .folder: "folder"
        case .collection: "sparkles.rectangle.stack"
        case .allNotes: "tray.full"
        case .unfiled: "tray"
        case .favorites: "star"
        case .planner: "checklist"
        case .study: "graduationcap"
        case .aiChat: "sparkles"
        case .graph: "circle.hexagongrid"
        case .pdfTools: "doc.on.doc"
        case .gps: "location.north.circle"
        case .boards: "rectangle.grid.3x2"
        case .bookmarks: "bookmark"
        case .web: "globe"
        case .meetings: "person.2.wave.2"
        case .canvas: "square.dashed"
        case .mindMaps: "point.3.connected.trianglepath.dotted"
        case .flowmodoro: "timer"
        case .reminders: "list.bullet.circle"
        case .expenses: "creditcard"
        case .calculator: "plus.forwardslash.minus"
        case .plugins: "puzzlepiece.extension"
        case .insights: "sparkles.rectangle.stack"
        case .slides: "rectangle.on.rectangle.angled"
        default: "square.grid.2x2"
        }
    }

    // MARK: Tools tab

    private var toolsTab: some View {
        List {
            Section(tr("Room")) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        roomChip(tr("All"), isOn: activeRoom == nil) { roomID = "" }
                        ForEach(SidebarRoom.all) { room in
                            roomChip(roomTitle(room), isOn: activeRoom?.id == room.id) {
                                roomID = room.id
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
                if let room = activeRoom {
                    HStack(spacing: Theme.Spacing.sm) {
                        Text(roomTitle(room))
                            .font(.caption.weight(.semibold))
                        Spacer()
                        Button {
                            roomID = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(tr("Clear Room"))
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .floatingGlass(in: Capsule())
                }
            }
            ForEach(toolGroups) { group in
                Section(groupTitle(group)) { toolRows(for: group) }
            }
        }
        .listStyle(.sidebar)
    }

    private var toolGroups: [SidebarRoom.Group] {
        activeRoom?.groups ?? SidebarRoom.Group.allCases
    }

    private var showsAdvancedTools: Bool {
        !simpleMode
    }

    private func roomChip(_ title: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(.medium))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .foregroundStyle(isOn ? Color.inkAccent : Color.secondary)
                .background(
                    Capsule().fill(isOn ? Color.inkAccent.opacity(0.15) : Color.secondary.opacity(0.1))
                )
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private func toolRows(for group: SidebarRoom.Group) -> some View {
        switch group {
        case .study:
            toolRow("Study with AI", "graduationcap", .study)
            toolRow("Knowledge GPS", "location.north.circle", .gps)
            if showsAdvancedTools {
                toolRow("Boards", "rectangle.grid.3x2", .boards)
                toolRow("InkPad Insights", "sparkles.rectangle.stack", .insights)
            }
        case .make:
            toolRow("Mind Maps", "point.3.connected.trianglepath.dotted", .mindMaps)
            toolRow("Slides", "rectangle.on.rectangle.angled", .slides)
            toolRow("Infinite Canvas", "square.dashed", .canvas)
            toolRow("PDF Tools", "doc.on.doc", .pdfTools)
            if showsAdvancedTools {
                toolRow("Web Research", "globe", .web)
                toolRow("Meeting Notes", "person.2.wave.2", .meetings)
            }
        case .focus:
            toolRow("Planner", "checklist", .planner)
            toolRow("Flowmodoro", "timer", .flowmodoro)
            Button {
                CommandCenter.shared.sheet = .distractions
            } label: {
                HStack {
                    Label(tr("Distraction Box"), systemImage: "tray.full")
                    Spacer()
                    let waiting = workspace.distractions.filter { !$0.isDone }.count
                    if waiting > 0 {
                        Text("\(waiting)")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.orange)
                    }
                }
            }
            .foregroundStyle(Color(uiColor: .label))
            Button {
                CommandCenter.shared.sheet = .garden
            } label: {
                Label(tr("Focus Garden"), systemImage: "leaf")
            }
            .foregroundStyle(Color(uiColor: .label))
        case .manage:
            toolRow("AI Chat", "sparkles", .aiChat)
            toolRow("Reminders", "list.bullet.circle", .reminders)
            toolRow("Expenses", "creditcard", .expenses)
            toolRow("Bookmarks", "bookmark", .bookmarks)
            toolRow("Calculator", "plus.forwardslash.minus", .calculator)
            if showsAdvancedTools {
                toolRow("Plugins", "puzzlepiece.extension", .plugins)
            }
        }
    }

    private func toolRow(_ title: String, _ systemImage: String, _ scope: LibraryScope) -> some View {
        Button {
            open(scope)
        } label: {
            Label(tr(title), systemImage: systemImage)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .tag(scope)
        .contextMenu {
            Button {
                if let pinned = PinnedDestination.from(scope) { pin(pinned) }
            } label: {
                Label(tr("Pin to Now"), systemImage: "pin")
            }
        }
    }

}
