import Foundation
import PencilKit
import UIKit

enum StoreError: LocalizedError {
    case newerFormat(file: String, version: Int)
    case noteNotFound
    case invalidPDFReference(String)
    case unreadableImage

    var errorDescription: String? {
        switch self {
        case let .newerFormat(file, version):
            "\(file) was written by a newer version of InkPad (format \(version))."
        case .noteNotFound:
            "This note no longer exists."
        case let .invalidPDFReference(name):
            "note.json refers to an invalid PDF file name (\(name))."
        case .unreadableImage:
            "The image could not be read."
        }
    }
}

/// File names inside a note's folder.
private enum NoteFiles {
    static let metadataFile = "note.json"
    static let drawingFile = "drawing.data"
    static let thumbnailFile = "thumbnail.png"
    static let pdfFile = "document.pdf"
    static let markdownFile = "note.md"
    static let audioFolder = "audio"
    static let textFile = "text.json"
    static let hitsFile = "ocr-hits.json"
}

/// What the library knows about a text note's contents, read from its
/// Markdown when the library opens and after every save.
struct TextNoteInfo: Equatable {
    var text: String
    var links: [NoteLinks.Link]
    var tags: [String]

    init(text: String) {
        self.text = text
        links = NoteLinks.links(in: text)
        tags = NoteLinks.tags(in: text)
    }

    /// The first lines without Markdown heading marks, for cards.
    var preview: String {
        String(text.prefix(400))
            .split(separator: "\n", omittingEmptySubsequences: true)
            .prefix(8)
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "# ")) }
            .joined(separator: "\n")
    }
}

/// Owns everything InkPad stores on disk.
///
/// Layout under `Documents/InkPad/`:
/// - `library.json`: folders and note summaries
/// - `notes/<id>/note.json`: per-note metadata
/// - `notes/<id>/drawing.data`: PencilKit drawing
/// - `notes/<id>/document.pdf`: imported PDF (PDF notes only, never modified)
/// - `notes/<id>/images/<name>.jpg`: images placed on the pages
/// - `notes/<id>/thumbnail.png`: first-page preview (derived, safe to lose)
/// - `notes/<id>/note.md`: a text note's Markdown
/// - `notes/<id>/audio/<name>.m4a`: audio recordings (written by the recorder)
/// - `notes/<id>/text.json`: handwriting and PDF text read with Vision
///   (derived, safe to lose; used by search and AI study)
@MainActor
final class LibraryStore: ObservableObject {
    /// The library the app is showing; App Intents (Siri and Shortcuts)
    /// reach the library through it. Set when the app opens.
    static weak var active: LibraryStore?

    @Published private(set) var folders: [Folder] = []
    @Published private(set) var notes: [NoteSummary] = []
    @Published var errorMessage: String?
    /// Set when the existing library could not be read safely. Writes are
    /// refused so the unreadable data is never overwritten.
    @Published private(set) var isReadOnly = false
    /// Contents of text notes, for links, backlinks, tags, search and previews.
    @Published private(set) var textIndex: [UUID: TextNoteInfo] = [:]
    @Published private(set) var customTemplates: [TextTemplate] = []
    /// Recognized handwriting of handwritten notes, for search.
    @Published private(set) var recognizedText: [UUID: String] = [:]
    /// Recently Deleted, newest first. Their files stay until they are
    /// deleted for good, by hand or after `trashDays` days.
    @Published private(set) var trashedNotes: [NoteSummary] = []
    static let trashDays = 30
    /// Custom Order, per list (`LibraryScope.orderKey`).
    @Published private(set) var customOrders: [String: [UUID]] = [:]
    /// The owner's smart collections.
    @Published private(set) var collections: [SmartCollection] = []

    /// `Documents/InkPad/`, the whole library (also read by backups).
    let rootURL: URL
    private let fileManager = FileManager.default
    /// Note files are written here, off the main thread, one save at a time.
    /// Backups run here too, so they never read a half-written note.
    let writeQueue = DispatchQueue(label: "InkPad.noteWrites", qos: .userInitiated)
    /// Changes when a restored backup replaces the library, so open screens close.
    @Published private(set) var libraryGeneration = 0
    /// Notes unlocked with Face ID (or the passcode) in this session.
    /// They lock again when the app goes to the background.
    @Published private(set) var unlockedNoteIDs: Set<UUID> = []
    /// Folders unlocked with Face ID since the app was last in the
    /// background; everything inside them shows again.
    @Published private(set) var unlockedFolderIDs: Set<UUID> = []
    /// Bumps whenever a note is locked or unlocked, so open screens react.
    @Published private(set) var lockRevision = 0

    private var indexURL: URL { rootURL.appendingPathComponent("library.json") }

    init(rootURL: URL? = nil) {
        self.rootURL = rootURL ?? Self.defaultRootURL
        loadIndex()
        removeExpiredTrash()
        // The text of every note is read after the library shows, so
        // InkPad opens quickly however many notes there are.
        loadTextsInBackground()
        refreshFactsInBackground()
    }

    /// Reads each handwritten note's page count, PDF and recordings off the
    /// main thread (for collections and the list view), and keeps them in
    /// the index without changing when the notes were edited.
    private func refreshFactsInBackground() {
        let items: [(UUID, URL)] = notes.filter { !$0.isText }.map { ($0.id, noteDirectory($0.id)) }
        guard !items.isEmpty else { return }
        Task {
            let read = await Task.detached(priority: .utility) { Self.readFacts(items) }.value
            var changed = false
            for (id, facts) in read {
                guard let index = notes.firstIndex(where: { $0.id == id }) else { continue }
                if apply(facts, to: index) { changed = true }
            }
            if changed, !isReadOnly { saveIndex() }
        }
    }

    private nonisolated static func readFacts(_ items: [(UUID, URL)]) -> [(UUID, NoteFacts)] {
        var result: [(UUID, NoteFacts)] = []
        for (id, directory) in items {
            let url = directory.appendingPathComponent(NoteFiles.metadataFile)
            guard let data = try? Data(contentsOf: url),
                  let metadata = try? JSONDecoder.inkpad.decode(NoteMetadata.self, from: data)
            else { continue }
            var noteFacts = facts(of: metadata)
            // Older notes list their PDF pages only in the PDF itself.
            if metadata.pages == nil, let file = metadata.pdfFile, isPlainFileName(file),
               let pdf = CGPDFDocument(directory.appendingPathComponent(file) as CFURL) {
                noteFacts.pageCount = pdf.numberOfPages + metadata.pageCount
            }
            result.append((id, noteFacts))
        }
        return result
    }

    private nonisolated static func facts(of metadata: NoteMetadata) -> NoteFacts {
        let pages: [PageSource]? = metadata.pages
        let pdfPages: Int = pages?.count ?? 0
        let count: Int = pages != nil ? pdfPages : metadata.pageCount
        return NoteFacts(
            hasAudio: !(metadata.recordings ?? []).isEmpty,
            hasPDF: metadata.pdfFile != nil,
            pageCount: max(count, 1)
        )
    }

    /// Returns whether anything changed.
    private func apply(_ facts: NoteFacts, to index: Int) -> Bool {
        let note = notes[index]
        guard note.hasAudio != facts.hasAudio || note.hasPDF != facts.hasPDF || note.pageCount != facts.pageCount else { return false }
        notes[index].hasAudio = facts.hasAudio
        notes[index].hasPDF = facts.hasPDF
        notes[index].pageCount = facts.pageCount
        return true
    }

    /// Reads text notes and the recognized text of handwritten notes off
    /// the main thread, then adds what wasn't saved meanwhile.
    private func loadTextsInBackground() {
        // Locked notes stay out of the text index, so search, previews,
        // links and Living Notes never see their contents.
        let items: [(UUID, Bool, URL)] = notes
            .filter { isUnlocked($0.id) }
            .map { ($0.id, $0.isText, noteDirectory($0.id)) }
        Task {
            let read = await Task.detached(priority: .userInitiated) { Self.readTexts(items) }.value
            var texts = textIndex
            for (id, info) in read.texts where texts[id] == nil { texts[id] = info }
            var recognized = recognizedText
            for (id, text) in read.recognized where recognized[id] == nil { recognized[id] = text }
            textIndex = texts
            recognizedText = recognized
            // The library is what Spotlight shows; locked notes stay out.
            await SpotlightIndex.reindex(notes.filter { isUnlocked($0.id) }, previews: Self.previews(texts, recognized))
        }
    }

    /// The opening text of each indexed note: a text note's first lines,
    /// or a handwritten note's recognized writing.
    private static func previews(_ texts: [UUID: TextNoteInfo], _ recognized: [UUID: String]) -> [UUID: String] {
        var previews: [UUID: String] = [:]
        for (id, info) in texts { previews[id] = info.preview }
        for (id, text) in recognized { previews[id] = text }
        return previews
    }

    /// The note's opening text, for one-note index updates.
    private func spotlightPreview(for id: UUID) -> String? {
        textIndex[id]?.preview ?? recognizedText[id]
    }

    /// Puts every unlocked note into Spotlight again (`Rebuild Spotlight
    /// Search` in the command palette). Returns a line for the owner.
    func rebuildSpotlightIndex() async -> String {
        await SpotlightIndex.reindex(notes.filter { isUnlocked($0.id) }, previews: Self.previews(textIndex, recognizedText))
    }

    private nonisolated static func readTexts(_ items: [(UUID, Bool, URL)]) -> (texts: [UUID: TextNoteInfo], recognized: [UUID: String]) {
        var texts: [UUID: TextNoteInfo] = [:]
        var recognized: [UUID: String] = [:]
        for (id, isText, directory) in items {
            if isText {
                let url = directory.appendingPathComponent(NoteFiles.markdownFile)
                if let text = try? String(contentsOf: url, encoding: .utf8) { texts[id] = TextNoteInfo(text: text) }
            } else {
                let url = directory.appendingPathComponent(NoteFiles.textFile)
                if let data = try? Data(contentsOf: url), let saved = try? JSONDecoder().decode(RecognizedText.self, from: data) {
                    recognized[id] = saved.text
                }
            }
        }
        return (texts, recognized)
    }

    nonisolated static var defaultRootURL: URL {
        FileManager.default
            .urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("InkPad", isDirectory: true)
    }

    /// Reads everything again from disk, after a backup was restored.
    /// The note texts load in the background, so the library appears
    /// right away however many notes there are.
    func reload() {
        folders = []
        notes = []
        customTemplates = []
        textIndex = [:]
        recognizedText = [:]
        trashedNotes = []
        customOrders = [:]
        collections = []
        isReadOnly = false
        loadIndex()
        removeExpiredTrash()
        loadTextsInBackground()
        refreshFactsInBackground()
        libraryGeneration += 1
    }

    // MARK: Queries

    func note(_ id: UUID) -> NoteSummary? {
        notes.first { $0.id == id }
    }

    func folder(_ id: UUID) -> Folder? {
        folders.first { $0.id == id }
    }

    func notes(in scope: LibraryScope) -> [NoteSummary] {
        let matching: [NoteSummary]
        switch scope {
        case .allNotes: matching = notes
        case .unfiled: matching = notes.filter { $0.folderID == nil }
        case .planner, .expenses, .mindMaps, .slides, .study, .aiChat, .calculator, .plugins, .flowmodoro, .reminders, .graph, .pdfTools, .gps, .insights, .boards, .bookmarks, .web, .meetings, .canvas: matching = []
        case .favorites: matching = notes.filter(\.favorite)
        case let .builtIn(collection): matching = notes.filter { matches($0, builtIn: collection) }
        case let .collection(id):
            if let collection = collections.first(where: { $0.id == id }) {
                matching = notes.filter { matches($0, collection: collection) }
            } else {
                matching = []
            }
        case let .tag(tag):
            let key = NoteLinks.key(tag)
            matching = notes.filter { tags(of: $0).contains { NoteLinks.key($0) == key } }
        case let .folder(id): matching = notes.filter { $0.folderID == id }
        }
        return matching.sorted { $0.modifiedAt > $1.modifiedAt }
    }

    // MARK: Organizing

    /// Notes linked to unfinished Planner tasks (set by the library view).
    @Published var openTaskNotes: Set<UUID> = []

    /// A note with tasks still to do: open `- [ ]` items in a text note, or
    /// an unfinished Planner task linked to it.
    func hasOpenTasks(_ note: NoteSummary) -> Bool {
        if openTaskNotes.contains(note.id) { return true }
        guard let text = textIndex[note.id]?.text else { return false }
        return text.contains("- [ ]")
    }

    func matches(_ note: NoteSummary, builtIn collection: BuiltInCollection) -> Bool {
        switch collection {
        case .recent:
            return note.modifiedAt > Date().addingTimeInterval(-7 * 24 * 3600)
        case .pdfs:
            return note.hasPDF == true
        case .audio:
            return note.hasAudio == true
        case .tasks:
            return hasOpenTasks(note)
        case .untitled:
            let title = note.title.trimmingCharacters(in: .whitespaces)
            return title.isEmpty || title.hasPrefix("Untitled") || title.hasPrefix("Note ")
        }
    }

    func matches(_ note: NoteSummary, collection: SmartCollection) -> Bool {
        switch collection.kind {
        case .any: break
        case .handwritten: if note.isText || note.hasPDF == true { return false }
        case .pdf: if note.hasPDF != true { return false }
        case .text: if !note.isText { return false }
        }
        if let tag = collection.tag, !tag.isEmpty {
            let key = NoteLinks.key(tag)
            if !tags(of: note).contains(where: { NoteLinks.key($0) == key }) { return false }
        }
        if let days = collection.editedWithinDays, days > 0 {
            let since = Date().addingTimeInterval(-Double(days) * 24 * 3600)
            if note.modifiedAt < since { return false }
        }
        if collection.needsAudio, note.hasAudio != true { return false }
        if collection.needsOpenTasks, !hasOpenTasks(note) { return false }
        if collection.onlyFavorites, !note.favorite { return false }
        return true
    }

    /// The notes of a list in the chosen order, pinned notes split off.
    func arranged(_ list: [NoteSummary], sort: NoteSort, scope: LibraryScope) -> (pinned: [NoteSummary], others: [NoteSummary]) {
        let ordered = ordered(list, sort: sort, scope: scope)
        let pinned = ordered.filter(\.isPinned)
            .sorted { ($0.pinnedAt ?? .distantPast) < ($1.pinnedAt ?? .distantPast) }
        let others = ordered.filter { !$0.isPinned }
        return (pinned, others)
    }

    func ordered(_ list: [NoteSummary], sort: NoteSort, scope: LibraryScope) -> [NoteSummary] {
        switch sort {
        case .edited:
            return list.sorted { $0.modifiedAt > $1.modifiedAt }
        case .created:
            return list.sorted { $0.createdAt > $1.createdAt }
        case .name:
            return list.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        case .pages:
            return list.sorted { lhs, rhs in
                let left: Int = lhs.pageCount ?? 0
                let right: Int = rhs.pageCount ?? 0
                if left != right { return left > right }
                return lhs.modifiedAt > rhs.modifiedAt
            }
        case .custom:
            // Notes not placed yet come first, newest first, then the saved order.
            let order: [UUID] = customOrders[scope.orderKey] ?? []
            var position: [UUID: Int] = [:]
            for (index, id) in order.enumerated() { position[id] = index }
            let unplaced = list.filter { position[$0.id] == nil }.sorted { $0.modifiedAt > $1.modifiedAt }
            let placed = list.filter { position[$0.id] != nil }.sorted { (position[$0.id] ?? 0) < (position[$1.id] ?? 0) }
            return unplaced + placed
        }
    }

    /// Custom Order: puts `id` just before `target` in the list as shown.
    func moveInCustomOrder(_ id: UUID, before target: UUID, shown: [UUID], scope: LibraryScope) {
        guard canWrite(), id != target else { return }
        var order = shown.filter { $0 != id }
        let index = order.firstIndex(of: target) ?? order.count
        order.insert(id, at: index)
        customOrders[scope.orderKey] = order
        saveIndex()
    }

    func setFavorite(_ favorite: Bool, for id: UUID) {
        guard canWrite(), let index = notes.firstIndex(where: { $0.id == id }) else { return }
        notes[index].isFavorite = favorite ? true : nil
        saveIndex()
    }

    func setPinned(_ pinned: Bool, for id: UUID) {
        guard canWrite(), let index = notes.firstIndex(where: { $0.id == id }) else { return }
        notes[index].pinnedAt = pinned ? Date() : nil
        saveIndex()
    }

    func setCover(_ cover: NoteCover?, for id: UUID) {
        guard canWrite(), let index = notes.firstIndex(where: { $0.id == id }) else { return }
        notes[index].cover = cover
        saveIndex()
    }

    func saveCollection(_ collection: SmartCollection) {
        guard canWrite() else { return }
        if let index = collections.firstIndex(where: { $0.id == collection.id }) {
            collections[index] = collection
        } else {
            collections.append(collection)
        }
        saveIndex()
    }

    func deleteCollection(_ id: UUID) {
        guard canWrite() else { return }
        collections.removeAll { $0.id == id }
        customOrders[LibraryScope.collection(id).orderKey] = nil
        saveIndex()
    }

    /// Library tags plus, for text notes, the #tags in the text.
    func tags(of note: NoteSummary) -> [String] {
        var seen: Set<String> = []
        return ((note.tags ?? []) + (textIndex[note.id]?.tags ?? [])).filter { seen.insert(NoteLinks.key($0)).inserted }
    }

    var allTags: [String] {
        var seen: Set<String> = []
        return notes.flatMap { tags(of: $0) }
            .filter { seen.insert(NoteLinks.key($0)).inserted }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    /// Title, tags, and for text notes the whole text.
    func matches(_ note: NoteSummary, search: String) -> Bool {
        let query = SearchQuery.parse(search)
        if !query.text.isEmpty {
            let needle = query.text
            let found = note.title.localizedCaseInsensitiveContains(needle)
                || tags(of: note).contains { $0.localizedCaseInsensitiveContains(needle.trimmingCharacters(in: CharacterSet(charactersIn: "#"))) }
                || (textIndex[note.id]?.text.localizedCaseInsensitiveContains(needle) ?? false)
                || (recognizedText[note.id]?.localizedCaseInsensitiveContains(needle) ?? false)
            guard found else { return false }
        }
        for tag in query.tags {
            let key = NoteLinks.key(tag)
            guard tags(of: note).contains(where: { NoteLinks.key($0) == key }) else { return false }
        }
        if !query.folder.isEmpty {
            guard let id = folders.first(where: { $0.name.localizedCaseInsensitiveContains(query.folder) })?.id,
                  note.folderID == id else { return false }
        }
        if !query.kind.isEmpty {
            switch query.kind.lowercased() {
            case "text", "markdown": guard note.isText else { return false }
            case "handwritten", "ink": guard !note.isText else { return false }
            case "pdf", "book": guard note.hasPDF == true else { return false }
            default: return false
            }
        }
        if let hasAudio = query.hasAudio, hasAudio, note.hasAudio != true { return false }
        if let before = query.before, note.modifiedAt > before { return false }
        return true
    }

    func note(titled title: String) -> NoteSummary? {
        let key = NoteLinks.key(title)
        return notes.first { NoteLinks.key($0.title) == key }
    }

    /// Notes whose text links to this note, with the line of each mention.
    func backlinks(to id: UUID) -> [(note: NoteSummary, line: String)] {
        guard let target = note(id) else { return [] }
        let key = NoteLinks.key(target.title)
        return notes.compactMap { other -> (note: NoteSummary, line: String)? in
            guard other.id != id, let info = textIndex[other.id],
                  info.links.contains(where: { NoteLinks.key($0.title) == key })
            else { return nil }
            let line = info.text
                .split(separator: "\n")
                .first { line in NoteLinks.links(in: String(line)).contains { NoteLinks.key($0.title) == key } }
            return (other, line.map(String.init) ?? "")
        }
        .sorted { $0.note.modifiedAt > $1.note.modifiedAt }
    }

    func setTags(_ tags: [String], for id: UUID) {
        guard canWrite(), let index = notes.firstIndex(where: { $0.id == id }) else { return }
        notes[index].tags = tags.isEmpty ? nil : tags
        saveIndex()
    }

    /// Properties are saved with the note, not the workspace, so backups and
    /// the free sync folder carry them with the note's own files.
    func setProperties(_ properties: NoteProperties?, for id: UUID) {
        guard canWrite(), let index = notes.firstIndex(where: { $0.id == id }) else { return }
        let saved = properties?.isEmpty == true ? nil : properties
        guard notes[index].properties != saved else { return }
        notes[index].properties = saved
        saveIndex()
    }

    /// Sets one property without touching the others.
    func setProperty(_ field: NoteProperties.Field, to value: String?, for id: UUID) {
        let current = note(id)?.properties ?? NoteProperties()
        setProperties(current.setting(field, to: value), for: id)
    }

    // MARK: Locked Notes

    /// Saves the note's details the owner wrote in Note Info.
    func setDetails(_ text: String, for id: UUID) {
        guard canWrite(), let index = notes.firstIndex(where: { $0.id == id }) else { return }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let details = trimmed.isEmpty ? nil : trimmed
        guard notes[index].details != details else { return }
        notes[index].details = details
        saveIndex()
    }

    /// Whether the note may open right now: not locked, not inside a
    /// locked folder, or unlocked with Face ID since the app was last in
    /// the background.
    func isUnlocked(_ id: UUID) -> Bool {
        guard let found = note(id) else { return true }
        if found.locked { return unlockedNoteIDs.contains(id) }
        return !isInLockedFolder(found) || isFolderUnlocked(found.folderID)
    }

    // MARK: Locked folders

    /// Whether a folder's notes may show: every folder on the note's path
    /// must be unlocked (Face ID since the app was last in the background).
    func isFolderUnlocked(_ folderID: UUID?) -> Bool {
        guard let id = folderID, let folder = folder(id) else { return true }
        if folder.isLocked == true, !unlockedFolderIDs.contains(id) { return false }
        return isFolderUnlocked(folder.parentID)
    }

    /// Whether any locked folder holds `note` (directly or through a
    /// subfolder), so the note itself opens only after Face ID.
    func isInLockedFolder(_ note: NoteSummary) -> Bool {
        var current = note.folderID
        while let id = current, let folder = folder(id) {
            if folder.isLocked == true { return true }
            current = folder.parentID
        }
        return false
    }

    /// Locks or unlocks a folder (`Lock Folder` in the sidebar menu).
    /// Locking pulls the folder's notes out of search and Spotlight.
    func setFolderLocked(_ locked: Bool, for folderID: UUID) {
        guard canWrite(), let index = folders.firstIndex(where: { $0.id == folderID }) else { return }
        folders[index].isLocked = locked ? true : nil
        saveIndex()
        if locked {
            for note in notes where isInLockedFolder(note) {
                textIndex.removeValue(forKey: note.id)
                recognizedText.removeValue(forKey: note.id)
                unlockedNoteIDs.remove(note.id)
                SpotlightIndex.remove(note.id)
            }
            unlockedFolderIDs.remove(folderID)
        } else {
            unlockedFolderIDs.remove(folderID)
            loadTextsInBackground()
        }
        lockRevision += 1
    }

    /// Marks a locked folder unlocked for the rest of the session, and
    /// brings its notes' text back into the search index.
    func unlockFolder(_ folderID: UUID) {
        unlockedFolderIDs.insert(folderID)
        loadTextsInBackground()
        lockRevision += 1
    }

    /// Locks every unlocked folder again (the app went to the background).
    func lockUnlockedFolders() {
        guard !unlockedFolderIDs.isEmpty else { return }
        for id in unlockedFolderIDs where folder(id)?.isLocked == true {
            for note in notes where isInLockedFolder(note) {
                SpotlightIndex.remove(note.id)
            }
        }
        unlockedFolderIDs = []
        lockRevision += 1
    }

    /// Locks or unlocks a note (`Lock Note` in the card menu). Locking also
    /// pulls the note's text and recognized handwriting out of the index,
    /// so nothing of it stays searchable or visible anywhere.
    func setLocked(_ locked: Bool, for id: UUID) {
        guard canWrite(), let index = notes.firstIndex(where: { $0.id == id }) else { return }
        notes[index].isLocked = locked ? true : nil
        saveIndex()
        if locked {
            textIndex.removeValue(forKey: id)
            recognizedText.removeValue(forKey: id)
            unlockedNoteIDs.remove(id)
            SpotlightIndex.remove(id)
        } else {
            reloadTexts(for: id)
        }
        lockRevision += 1
    }

    /// Marks a note unlocked for the rest of the session.
    func unlockNote(_ id: UUID) {
        unlockedNoteIDs.insert(id)
        reloadTexts(for: id)
        lockRevision += 1
    }

    /// Locks every unlocked note and folder again (the app went to the
    /// background): both kinds leave Spotlight, together with the search
    /// index.
    func lockUnlockedNotes() {
        let hadNotes = !unlockedNoteIDs.isEmpty
        let hadFolders = !unlockedFolderIDs.isEmpty
        guard hadNotes || hadFolders else { return }
        // Locked notes leave Spotlight too, together with the search index.
        if hadNotes {
            for id in unlockedNoteIDs where note(id)?.locked == true {
                SpotlightIndex.remove(id)
            }
            unlockedNoteIDs = []
        }
        if hadFolders {
            for id in unlockedFolderIDs where folder(id)?.isLocked == true {
                for note in notes where isInLockedFolder(note) {
                    SpotlightIndex.remove(note.id)
                }
            }
            unlockedFolderIDs = []
        }
        lockRevision += 1
    }

    /// Reads one note's text back into the index (after an unlock).
    private func reloadTexts(for id: UUID) {
        guard let note = note(id) else { return }
        let directory = noteDirectory(id)
        let isText = note.isText
        Task {
            let read = await Task.detached(priority: .userInitiated) {
                Self.readTexts([(id, isText, directory)])
            }.value
            for (key, info) in read.texts { textIndex[key] = info }
            for (key, text) in read.recognized { recognizedText[key] = text }
            SpotlightIndex.update(note, preview: spotlightPreview(for: id))
        }
    }

    /// Whether the note has an imported PDF (a book).
    func hasPDF(_ id: UUID) -> Bool {
        FileManager.default.fileExists(atPath: noteDirectory(id).appendingPathComponent(NoteFiles.pdfFile).path)
    }

    /// The note's thumbnail, read and decoded off the main thread at card
    /// size and kept in memory, so the library scrolls smoothly.
    func cardThumbnail(for id: UUID, modifiedAt: Date) async -> UIImage? {
        let key = "\(id.uuidString)-\(modifiedAt.timeIntervalSince1970)" as NSString
        if let cached = Self.thumbnailCache.object(forKey: key) { return cached }
        let url = noteDirectory(id).appendingPathComponent(NoteFiles.thumbnailFile)
        let image: UIImage? = await Task.detached(priority: .userInitiated) {
            guard let full = UIImage(contentsOfFile: url.path) else { return nil }
            let width: CGFloat = 420
            guard full.size.width > width else { return full.preparingForDisplay() ?? full }
            let size = CGSize(width: width, height: full.size.height * width / full.size.width)
            return full.preparingThumbnail(of: size) ?? full
        }.value
        if let image { Self.thumbnailCache.setObject(image, forKey: key) }
        return image
    }

    private static let thumbnailCache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 300
        return cache
    }()

    // MARK: AI Firewall

    /// The strictest AI Firewall level of the note and the folders it is
    /// in. A note that no longer exists is treated as never.
    func aiAccess(of id: UUID) -> AIAccess {
        guard let note = note(id) else { return .never }
        return max(note.aiAccess, folderAIAccess(note.folderID))
    }

    /// The strictest level of the folder and its parents.
    func folderAIAccess(_ id: UUID?) -> AIAccess {
        var result = AIAccess.allowed
        var current = id
        var visited: Set<UUID> = []
        while let folderID = current, visited.insert(folderID).inserted, let folder = folder(folderID) {
            result = max(result, folder.aiAccess)
            current = folder.parentID
        }
        return result
    }

    /// Whether this AI (on the iPad, or an online service) may read the note.
    func mayUseAI(_ id: UUID, onDevice: Bool) -> Bool {
        aiAccess(of: id).permits(onDevice: onDevice)
    }

    func setAIAccess(_ access: AIAccess, forNote id: UUID) {
        guard canWrite(), let index = notes.firstIndex(where: { $0.id == id }) else { return }
        notes[index].hiddenFromAI = access == .never ? true : nil
        notes[index].aiOnDeviceOnly = access == .onDeviceOnly ? true : nil
        saveIndex()
    }

    func setAIAccess(_ access: AIAccess, forFolder id: UUID) {
        guard canWrite(), let index = folders.firstIndex(where: { $0.id == id }) else { return }
        folders[index].hiddenFromAI = access == .never ? true : nil
        folders[index].aiOnDeviceOnly = access == .onDeviceOnly ? true : nil
        saveIndex()
    }

    // MARK: Folders

    /// Folders in tree order. A folder whose parent is missing is shown at the
    /// top level, and its stored `parentID` is kept as-is.
    func folderTree(expanded: Set<UUID>? = nil) -> [FolderRow] {
        let ids = Set(folders.map(\.id))
        var children: [UUID?: [Folder]] = [:]
        for folder in folders {
            let parent = folder.parentID.flatMap { ids.contains($0) ? $0 : nil }
            children[parent, default: []].append(folder)
        }
        var rows: [FolderRow] = []
        var visited: Set<UUID> = []
        func visit(_ parent: UUID?, depth: Int) {
            let sorted = (children[parent] ?? []).sorted {
                $0.name.localizedStandardCompare($1.name) == .orderedAscending
            }
            for folder in sorted where visited.insert(folder.id).inserted {
                let hasChildren = !(children[folder.id] ?? []).isEmpty
                rows.append(FolderRow(folder: folder, depth: depth, hasChildren: hasChildren))
                if expanded?.contains(folder.id) ?? true {
                    visit(folder.id, depth: depth + 1)
                }
            }
        }
        visit(nil, depth: 0)
        return rows
    }

    @discardableResult
    func createFolder(named name: String, in parentID: UUID? = nil) -> Folder? {
        guard canWrite() else { return nil }
        let parent = parentID.flatMap { folder($0) }
        let newFolder = Folder(name: cleaned(name, fallback: "New Folder"), parentID: parent?.id, color: parent?.color)
        folders.append(newFolder)
        saveIndex()
        return newFolder
    }

    func renameFolder(_ id: UUID, to name: String) {
        guard canWrite(), let index = folders.firstIndex(where: { $0.id == id }) else { return }
        folders[index].name = cleaned(name, fallback: folders[index].name)
        saveIndex()
    }

    func setFolderColor(_ id: UUID, to color: FolderColor?) {
        guard canWrite(), let index = folders.firstIndex(where: { $0.id == id }) else { return }
        folders[index].color = color
        saveIndex()
    }

    /// Deletes the folder only. Its notes and subfolders move to its parent
    /// (or to the top level / Unfiled).
    func deleteFolder(_ id: UUID) {
        guard canWrite(), let deleted = folder(id) else { return }
        folders.removeAll { $0.id == id }
        for index in folders.indices where folders[index].parentID == id {
            folders[index].parentID = deleted.parentID
        }
        for index in notes.indices where notes[index].folderID == id {
            notes[index].folderID = deleted.parentID
        }
        saveIndex()
    }

    // MARK: Notes

    func createNote(in folderID: UUID?, template: PageTemplate, paper: PaperColor = .white) -> NoteSummary? {
        guard canWrite() else { return nil }
        let now = Date()
        let id = UUID()
        var metadata = NoteMetadata(template: template)
        metadata.paperColor = paper == .white ? nil : paper
        let content = NoteContent(
            metadata: metadata,
            drawing: PKDrawing(),
            pdf: nil,
            directory: noteDirectory(id)
        )
        do {
            try Self.write(content, thumbnail: true)
        } catch {
            try? fileManager.removeItem(at: noteDirectory(id))
            errorMessage = "Could not create the note: \(error.localizedDescription)"
            return nil
        }
        return addNote(id: id, title: "Note \(now.formatted(date: .abbreviated, time: .shortened))", folderID: folderID)
    }

    /// Copies the PDF into a new note; the original file is left untouched.
    func importPDF(from sourceURL: URL, into folderID: UUID?) -> NoteSummary? {
        guard canWrite() else { return nil }
        let id = UUID()
        let directory = noteDirectory(id)
        var importedPageCount = 0
        do {
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
            let pdfURL = directory.appendingPathComponent(NoteFiles.pdfFile)
            importedPageCount = 0
            let isScoped = sourceURL.startAccessingSecurityScopedResource()
            defer { if isScoped { sourceURL.stopAccessingSecurityScopedResource() } }
            try fileManager.copyItem(at: sourceURL, to: pdfURL)
            let pdf = try PDFBackground(url: pdfURL)
            importedPageCount = pdf.pageCount
            let content = NoteContent(
                metadata: NoteMetadata(template: .blank, pageCount: 0, pdfFile: NoteFiles.pdfFile),
                drawing: PKDrawing(),
                pdf: pdf,
                directory: directory
            )
            try Self.write(content, thumbnail: true)
        } catch {
            try? fileManager.removeItem(at: directory)
            errorMessage = "Could not import the PDF: \(error.localizedDescription)"
            return nil
        }
        let title = sourceURL.deletingPathExtension().lastPathComponent
        NoteOpsLog.append(.pdfImported, detail: "\(importedPageCount) pages", to: directory)
        return addNote(id: id, title: cleaned(title, fallback: "Imported PDF"), folderID: folderID)
    }

    // MARK: Text notes

    var templates: [TextTemplate] { TextTemplate.builtIns + customTemplates }

    func createTextNote(titled title: String, template: TextTemplate? = nil, in folderID: UUID?, extraText: String = "") -> NoteSummary? {
        guard canWrite() else { return nil }
        let id = UUID()
        let name = cleaned(title, fallback: "Untitled")
        let body = (template?.filled(title: name) ?? "# \(name)\n\n") + extraText
        do {
            try writeMarkdown(body, for: id)
        } catch {
            try? fileManager.removeItem(at: noteDirectory(id))
            errorMessage = "Could not create the note: \(error.localizedDescription)"
            return nil
        }
        textIndex[id] = TextNoteInfo(text: body)
        let added = addNote(id: id, title: name, folderID: folderID, kind: .text)
        SpotlightIndex.update(added, preview: textIndex[id]?.preview)
        return added
    }

    func loadMarkdown(for id: UUID) throws -> String {
        guard note(id)?.isText == true else { throw StoreError.noteNotFound }
        return try String(contentsOf: noteDirectory(id).appendingPathComponent(NoteFiles.markdownFile), encoding: .utf8)
    }

    @discardableResult
    func saveMarkdown(_ text: String, for id: UUID) -> Bool {
        guard canWrite(), let index = notes.firstIndex(where: { $0.id == id }) else { return false }
        do {
            try writeMarkdown(text, for: id)
        } catch {
            errorMessage = "Could not save the note: \(error.localizedDescription)"
            return false
        }
        textIndex[id] = TextNoteInfo(text: text)
        notes[index].modifiedAt = Date()
        NoteOpsLog.append(.textSaved, detail: "\(text.count) characters", to: noteDirectory(id))
        saveIndex()
        SpotlightIndex.update(notes[index], preview: textIndex[id]?.preview)
        return true
    }

    /// Adds text at the end of a note (Siri › Add to Note). Text notes get
    /// Markdown; ink notes get a text box on their last page. Fails when the
    /// note is open in an editor (the open copy would overwrite this change)
    /// or writing did not go through.
    func appendText(_ text: String, to noteID: UUID) async -> Bool {
        guard canWrite(), let note = note(noteID) else { return false }
        let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return false }
        if note.isText {
            let url = noteDirectory(noteID).appendingPathComponent(NoteFiles.markdownFile)
            let existing = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
            var updated = existing
            if !updated.hasSuffix("\n") && !updated.isEmpty { updated += "\n" }
            updated += "\n" + body + "\n"
            return saveMarkdown(updated, for: noteID)
        }
        // An ink note: a text box near the bottom of its last page.
        guard SyncEngine.shared.openNotes.contains(noteID) == false,
              var content = try? loadContent(for: noteID) else { return false }
        let background = content.makeBackground()
        guard let lastPage = background.layout.pageRects.last else { return false }
        let writing = NSAttributedString(string: body, attributes: TextBoxStyle.defaultAttributes)
        guard let rtf = TextBoxStyle.rtfData(from: writing) else { return false }
        let element = PageElement(
            id: UUID(),
            frame: CGRect(
                x: lastPage.minX + 24,
                y: max(lastPage.minY + 24, lastPage.maxY - 200),
                width: min(TextBoxStyle.defaultWidth, lastPage.width - 48),
                height: 44
            ),
            content: .text(rtf: rtf)
        )
        content.metadata.elements = (content.metadata.elements ?? []) + [element]
        return await saveContent(content, for: noteID, thumbnail: true)
    }

    /// Opens today's note in "Daily Notes", creating both if needed.
    /// `tasks` (from the planner) are listed in a new note.
    func dailyNote(for date: Date = Date(), tasks: [String] = []) -> NoteSummary? {
        let title = date.formatted(.iso8601.year().month().day())
        let folder = folders.first { $0.parentID == nil && $0.name == "Daily Notes" }
            ?? createFolder(named: "Daily Notes")
        if let existing = notes.first(where: { $0.title == title && $0.folderID == folder?.id }) {
            return existing
        }
        let template = templates.first { $0.id == TextTemplate.dailyNoteID }
        let taskList = tasks.isEmpty ? "" : "\n## Today's Tasks\n" + tasks.map { "- [ ] \($0)" }.joined(separator: "\n") + "\n"
        return createTextNote(titled: title, template: template, in: folder?.id, extraText: taskList)
    }

    func saveTemplate(named name: String, body: String) {
        guard canWrite() else { return }
        customTemplates.append(TextTemplate(name: cleaned(name, fallback: "My Template"), body: body))
        saveIndex()
    }

    func deleteTemplate(_ id: UUID) {
        guard canWrite() else { return }
        customTemplates.removeAll { $0.id == id }
        saveIndex()
    }

    private func writeMarkdown(_ text: String, for id: UUID) throws {
        let directory = noteDirectory(id)
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data(text.utf8).write(to: directory.appendingPathComponent(NoteFiles.markdownFile), options: .atomic)
    }

    /// Renames the note and, like Obsidian, updates [[links]] to it in text notes.
    func renameNote(_ id: UUID, to title: String) {
        guard canWrite(), let index = notes.firstIndex(where: { $0.id == id }) else { return }
        let oldTitle = notes[index].title
        let newTitle = cleaned(title, fallback: oldTitle)
        notes[index].title = newTitle
        saveIndex()
        SpotlightIndex.update(notes[index], preview: spotlightPreview(for: id))
        guard NoteLinks.key(oldTitle) != NoteLinks.key(newTitle) else { return }
        let oldKey = NoteLinks.key(oldTitle)
        for (otherID, info) in textIndex where otherID != id {
            let written = Set(info.links.map(\.title).filter { NoteLinks.key($0) == oldKey })
            guard !written.isEmpty else { continue }
            var text = info.text
            for spelling in written {
                text = text
                    .replacingOccurrences(of: "[[\(spelling)]]", with: "[[\(newTitle)]]")
                    .replacingOccurrences(of: "[[\(spelling)|", with: "[[\(newTitle)|")
            }
            saveMarkdown(text, for: otherID)
        }
    }

    /// A copy of a note with all its files, next to it.
    @discardableResult
    func duplicateNote(_ id: UUID) -> NoteSummary? {
        guard canWrite(), let original = note(id) else { return nil }
        let newID = UUID()
        do {
            try fileManager.copyItem(at: noteDirectory(id), to: noteDirectory(newID))
        } catch {
            errorMessage = "Could not copy the note: \(error.localizedDescription)"
            return nil
        }
        var copy = addNote(id: newID, title: trMessage("\(original.title) copy"), folderID: original.folderID, kind: original.kind)
        copy.tags = original.tags
        copy.cover = original.cover
        copy.hasAudio = original.hasAudio
        copy.hasPDF = original.hasPDF
        copy.pageCount = original.pageCount
        if let index = notes.firstIndex(where: { $0.id == newID }) { notes[index] = copy }
        if original.isText,
           let text = try? String(contentsOf: noteDirectory(newID).appendingPathComponent(NoteFiles.markdownFile), encoding: .utf8) {
            textIndex[newID] = TextNoteInfo(text: text)
        }
        saveIndex()
        SpotlightIndex.update(copy, preview: spotlightPreview(for: newID))
        return copy
    }

    func moveNote(_ id: UUID, to folderID: UUID?) {
        guard canWrite(), let index = notes.firstIndex(where: { $0.id == id }) else { return }
        notes[index].folderID = folderID
        saveIndex()
    }

    /// Moves the note to Recently Deleted; its files are kept so it can be
    /// put back.
    func deleteNote(_ id: UUID) {
        guard canWrite(), var note = note(id) else { return }
        note.deletedAt = Date()
        notes.removeAll { $0.id == id }
        trashedNotes.insert(note, at: 0)
        textIndex[id] = nil
        recognizedText[id] = nil
        saveIndex()
        SpotlightIndex.remove(id)
    }

    /// Puts a deleted note back, in its folder if that still exists.
    func restoreNote(_ id: UUID) {
        guard canWrite(), var note = trashedNotes.first(where: { $0.id == id }) else { return }
        note.deletedAt = nil
        if let folderID = note.folderID, folder(folderID) == nil {
            note.folderID = nil
        }
        trashedNotes.removeAll { $0.id == id }
        notes.append(note)
        if note.isText,
           let text = try? String(contentsOf: noteDirectory(id).appendingPathComponent(NoteFiles.markdownFile), encoding: .utf8) {
            textIndex[id] = TextNoteInfo(text: text)
        }
        if !note.isText,
           let data = try? Data(contentsOf: noteDirectory(id).appendingPathComponent(NoteFiles.textFile)),
           let saved = try? JSONDecoder().decode(RecognizedText.self, from: data) {
            recognizedText[id] = saved.text
        }
        saveIndex()
        SpotlightIndex.update(note, preview: spotlightPreview(for: id))
    }

    /// Removes a deleted note's files for good. It stays in Recently
    /// Deleted if that fails.
    func deleteNotePermanently(_ id: UUID) {
        guard canWrite(), trashedNotes.contains(where: { $0.id == id }) else { return }
        guard removeNoteFiles(id) else { return }
        trashedNotes.removeAll { $0.id == id }
        saveIndex()
    }

    /// Deletes a note for good, straight from the library: no Recently
    /// Deleted step, the files are removed at once. Use with care.
    func deleteNoteForGood(_ id: UUID) {
        guard canWrite(), note(id) != nil || trashedNotes.contains(where: { $0.id == id }) else { return }
        guard removeNoteFiles(id) else { return }
        notes.removeAll { $0.id == id }
        trashedNotes.removeAll { $0.id == id }
        textIndex[id] = nil
        recognizedText[id] = nil
        saveIndex()
        SpotlightIndex.remove(id)
    }

    func emptyTrash() {
        guard canWrite() else { return }
        trashedNotes.removeAll { removeNoteFiles($0.id) }
        saveIndex()
    }

    /// Days left before a deleted note is removed for good.
    func daysLeft(in note: NoteSummary, now: Date = Date()) -> Int {
        guard let deletedAt = note.deletedAt else { return Self.trashDays }
        let days = Calendar.current.dateComponents([.day], from: deletedAt, to: now).day ?? 0
        return max(0, Self.trashDays - days)
    }

    private func removeExpiredTrash() {
        guard !isReadOnly else { return }
        let limit = Date().addingTimeInterval(-Double(Self.trashDays) * 86_400)
        let expired = trashedNotes.filter { ($0.deletedAt ?? .distantPast) < limit }
        guard !expired.isEmpty else { return }
        let removed = Set(expired.filter { removeNoteFiles($0.id) }.map(\.id))
        trashedNotes.removeAll { removed.contains($0.id) }
        saveIndex()
    }

    private func removeNoteFiles(_ id: UUID) -> Bool {
        let directory = noteDirectory(id)
        guard fileManager.fileExists(atPath: directory.path) else { return true }
        do {
            try fileManager.removeItem(at: directory)
            return true
        } catch {
            errorMessage = "Could not delete the note: \(error.localizedDescription)"
            return false
        }
    }

    func loadContent(for id: UUID) throws -> NoteContent {
        guard note(id) != nil else { throw StoreError.noteNotFound }
        let directory = noteDirectory(id)
        let metadataData = try Data(contentsOf: directory.appendingPathComponent(NoteFiles.metadataFile))
        let metadata = try JSONDecoder.inkpad.decode(NoteMetadata.self, from: metadataData)
        guard metadata.version <= NoteMetadata.currentVersion else {
            throw StoreError.newerFormat(file: NoteFiles.metadataFile, version: metadata.version)
        }
        let drawingData = try Data(contentsOf: directory.appendingPathComponent(NoteFiles.drawingFile))
        var pdf: PDFBackground?
        if let pdfFile = metadata.pdfFile {
            // Only a plain file name inside the note's own folder is accepted.
            guard isPlainFileName(pdfFile) else { throw StoreError.invalidPDFReference(pdfFile) }
            pdf = try PDFBackground(url: directory.appendingPathComponent(pdfFile))
        }
        return NoteContent(
            metadata: metadata,
            drawing: try PKDrawing(data: drawingData),
            pdf: pdf,
            directory: directory
        )
    }

    /// Points a closed note at another PDF file in its folder with the same
    /// pages (a searchable copy), and removes the old file.
    func replacePDF(of id: UUID, with url: URL) throws {
        let content = try loadContent(for: id)
        let pdf = try PDFBackground(url: url)
        guard pdf.pageCount == content.pdf?.pageCount else { throw PDFToolError.unreadable }
        var metadata = content.metadata
        let old = content.pdf?.fileURL
        metadata.pdfFile = url.lastPathComponent
        let updated = NoteContent(metadata: metadata, drawing: content.drawing, pdf: pdf, directory: content.directory)
        try Self.write(updated, thumbnail: false)
        if let old, old != url { try? fileManager.removeItem(at: old) }
    }

    /// Writes the note off the main thread. Returns `false` when nothing was
    /// written, so the caller keeps its unsaved changes.
    func saveContent(_ content: NoteContent, for id: UUID, thumbnail: Bool) async -> Bool {
        guard canWrite(), note(id) != nil else { return false }
        let result: Result<Void, Error> = await withCheckedContinuation { continuation in
            writeQueue.async {
                continuation.resume(returning: Result { try Self.write(content, thumbnail: thumbnail) })
            }
        }
        switch result {
        case .success:
            if let index = notes.firstIndex(where: { $0.id == id }) {
                notes[index].modifiedAt = Date()
                var facts = Self.facts(of: content.metadata)
                if let pdf = content.pdf, content.metadata.pages == nil {
                    facts.pageCount = pdf.pageCount + content.metadata.pageCount
                }
                _ = apply(facts, to: index)
                saveIndex()
            }
            return true
        case let .failure(error):
            errorMessage = "Could not save the note: \(error.localizedDescription)"
            return false
        }
    }

    /// Stores an image for placing on a page. Returns its file name and pixel size.
    /// `keepsTransparency` stores a PNG (stickers) instead of a JPEG.
    func addImage(_ data: Data, to id: UUID, keepsTransparency: Bool = false) async -> (file: String, size: CGSize)? {
        guard canWrite(), note(id) != nil else { return nil }
        let directory = noteDirectory(id).appendingPathComponent("images", isDirectory: true)
        let result: Result<(String, CGSize), Error> = await withCheckedContinuation { continuation in
            writeQueue.async {
                continuation.resume(returning: Result { try Self.writeImage(data, to: directory, keepsTransparency: keepsTransparency) })
            }
        }
        switch result {
        case let .success((file, size)):
            return (file, size)
        case let .failure(error):
            errorMessage = "Could not add the image: \(error.localizedDescription)"
            return nil
        }
    }

    // MARK: Audio

    /// Where the recorder writes a note's audio.
    func audioDirectory(for id: UUID) -> URL {
        noteDirectory(id).appendingPathComponent(NoteFiles.audioFolder, isDirectory: true)
    }

    func deleteAudioFile(_ file: String, for id: UUID) {
        guard canWrite(), isPlainFileName(file) else { return }
        try? fileManager.removeItem(at: audioDirectory(for: id).appendingPathComponent(file))
        try? fileManager.removeItem(at: transcriptURL(file, of: id))
    }

    // MARK: Transcripts (Voice → Timeline)

    /// `audio/<file>.transcript.json`, next to the recording.
    private func transcriptURL(_ file: String, of id: UUID) -> URL {
        audioDirectory(for: id).appendingPathComponent(file + ".transcript.json")
    }

    func transcript(of recording: AudioRecording, in id: UUID) -> AudioTranscript? {
        guard isPlainFileName(recording.file),
              let data = try? Data(contentsOf: transcriptURL(recording.file, of: id)),
              let transcript = try? JSONDecoder().decode(AudioTranscript.self, from: data),
              transcript.version <= AudioTranscript.currentVersion
        else { return nil }
        return transcript
    }

    func saveTranscript(_ transcript: AudioTranscript, of recording: AudioRecording, in id: UUID) {
        guard canWrite(), isPlainFileName(recording.file), note(id) != nil else { return }
        do {
            try fileManager.createDirectory(at: audioDirectory(for: id), withIntermediateDirectories: true)
            try JSONEncoder().encode(transcript).write(to: transcriptURL(recording.file, of: id), options: .atomic)
        } catch {
            errorMessage = "Could not save the transcript: \(error.localizedDescription)"
        }
    }

    /// A copy of the recording named after the note, for sharing.
    func exportedAudioURL(_ recording: AudioRecording, of id: UUID) -> URL? {
        guard isPlainFileName(recording.file) else { return nil }
        let source = audioDirectory(for: id).appendingPathComponent(recording.file)
        let name = exportFileName("\(note(id)?.title ?? "Note") - \(recording.title)", fallback: "Recording")
        let target = fileManager.temporaryDirectory.appendingPathComponent(name).appendingPathExtension("m4a")
        do {
            if fileManager.fileExists(atPath: target.path) {
                try fileManager.removeItem(at: target)
            }
            try fileManager.copyItem(at: source, to: target)
            return target
        } catch {
            errorMessage = "Could not share the recording: \(error.localizedDescription)"
            return nil
        }
    }

    // MARK: Recognized text

    private struct RecognizedText: Codable {
        /// When it was read, as seconds since 2001.
        var readAt: TimeInterval
        var text: String
    }

    /// The note's recognized text, if it was read since the note last changed.
    func cachedRecognizedText(for id: UUID) -> String? {
        guard let note = note(id),
              let data = try? Data(contentsOf: noteDirectory(id).appendingPathComponent(NoteFiles.textFile)),
              let saved = try? JSONDecoder().decode(RecognizedText.self, from: data),
              saved.readAt + 1 >= note.modifiedAt.timeIntervalSinceReferenceDate
        else { return nil }
        return saved.text
    }

    func saveRecognizedText(_ text: String, for id: UUID) {
        guard !isReadOnly, note(id) != nil else { return }
        let saved = RecognizedText(readAt: Date().timeIntervalSinceReferenceDate, text: text)
        guard let data = try? JSONEncoder().encode(saved) else { return }
        try? data.write(to: noteDirectory(id).appendingPathComponent(NoteFiles.textFile), options: .atomic)
        recognizedText[id] = text
    }

    /// Recognized lines with their page positions, read on this iPad.
    func cachedRecognizedHits(for id: UUID) -> [OCRHit] {
        guard let note = note(id),
              let data = try? Data(contentsOf: noteDirectory(id).appendingPathComponent(NoteFiles.hitsFile)),
              let saved = try? JSONDecoder().decode(OCRHitFile.self, from: data),
              saved.readAt + 1 >= note.modifiedAt.timeIntervalSinceReferenceDate
        else { return [] }
        return saved.hits
    }

    /// Stores OCR hits next to the plain text. An empty list clears stale hits.
    func saveRecognizedHits(_ hits: [OCRHit], for id: UUID) {
        guard !isReadOnly, note(id) != nil else { return }
        let saved = OCRHitFile(readAt: Date().timeIntervalSinceReferenceDate, hits: hits)
        guard let data = try? JSONEncoder().encode(saved) else { return }
        try? data.write(to: noteDirectory(id).appendingPathComponent(NoteFiles.hitsFile), options: .atomic)
    }

    // MARK: Persistence

    func noteDirectory(_ id: UUID) -> URL {
        rootURL
            .appendingPathComponent("notes", isDirectory: true)
            .appendingPathComponent(id.uuidString, isDirectory: true)
    }

    private func addNote(id: UUID, title: String, folderID: UUID?, kind: NoteKind? = nil) -> NoteSummary {
        let now = Date()
        let summary = NoteSummary(id: id, title: title, folderID: folderID, createdAt: now, modifiedAt: now, kind: kind)
        notes.append(summary)
        saveIndex()
        return summary
    }

    private nonisolated static func write(_ content: NoteContent, thumbnail: Bool) throws {
        let directory = content.directory
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try content.drawing.dataRepresentation()
            .write(to: directory.appendingPathComponent(NoteFiles.drawingFile), options: .atomic)
        try JSONEncoder.inkpad.encode(content.metadata)
            .write(to: directory.appendingPathComponent(NoteFiles.metadataFile), options: .atomic)
        // The thumbnail is derived data; failing to write it must not fail the save.
        if thumbnail, let png = ThumbnailRenderer.pngData(for: content) {
            try? png.write(to: directory.appendingPathComponent(NoteFiles.thumbnailFile), options: .atomic)
        }
    }

    /// Downscales large photos so pages stay responsive; keeps the aspect ratio.
    private nonisolated static func writeImage(_ data: Data, to directory: URL, keepsTransparency: Bool) throws -> (String, CGSize) {
        guard let image = UIImage(data: data) else { throw StoreError.unreadableImage }
        let maxSide: CGFloat = 2048
        let pixelSize = CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
        let factor = min(1, maxSide / max(pixelSize.width, pixelSize.height))
        let size = CGSize(width: (pixelSize.width * factor).rounded(), height: (pixelSize.height * factor).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = !keepsTransparency
        let resized = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        let encoded: Data? = keepsTransparency ? resized.pngData() : resized.jpegData(compressionQuality: 0.85)
        guard let encoded else { throw StoreError.unreadableImage }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = UUID().uuidString + (keepsTransparency ? ".png" : ".jpg")
        try encoded.write(to: directory.appendingPathComponent(file), options: .atomic)
        return (file, size)
    }

    private func loadIndex() {
        guard fileManager.fileExists(atPath: indexURL.path) else { return }
        do {
            let index = try JSONDecoder.inkpad.decode(LibraryIndex.self, from: Data(contentsOf: indexURL))
            guard index.version <= LibraryIndex.currentVersion else {
                throw StoreError.newerFormat(file: "library.json", version: index.version)
            }
            folders = index.folders
            notes = index.notes
            customTemplates = index.textTemplates ?? []
            trashedNotes = (index.trash ?? []).sorted { ($0.deletedAt ?? .distantPast) > ($1.deletedAt ?? .distantPast) }
            customOrders = index.customOrders ?? [:]
            collections = index.collections ?? []
        } catch {
            isReadOnly = true
            errorMessage = "Your library could not be read (\(error.localizedDescription)). "
                + "InkPad opened read-only so nothing is overwritten."
        }
    }

    /// The index has changes that are not on disk yet.
    private var indexNeedsWrite = false
    private var indexWriteTask: Task<Void, Never>?

    /// Marks the index for a background write. Bursts of edits coalesce
    /// into one write a moment later, so the interface never waits for
    /// `library.json` (it used to be re-encoded on the main thread on
    /// every change, which stalled with larger libraries).
    private func saveIndex() {
        indexNeedsWrite = true
        indexWriteTask?.cancel()
        indexWriteTask = Task {
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            await writeIndexNow()
        }
    }

    /// Writes a pending index change right away, off the main thread.
    /// Backups, restores, syncs and leaving the app wait for this first.
    func flushIndex() async {
        indexWriteTask?.cancel()
        indexWriteTask = nil
        await writeIndexNow()
    }

    private func writeIndexNow() async {
        guard indexNeedsWrite, !isReadOnly else { return }
        indexNeedsWrite = false
        let index = LibraryIndex(
            version: LibraryIndex.currentVersion,
            folders: folders,
            notes: notes,
            textTemplates: customTemplates.isEmpty ? nil : customTemplates,
            trash: trashedNotes.isEmpty ? nil : trashedNotes,
            customOrders: customOrders.isEmpty ? nil : customOrders,
            collections: collections.isEmpty ? nil : collections
        )
        let url = indexURL
        let root = rootURL
        let result: Result<Void, Error> = await withCheckedContinuation { continuation in
            // The same serial queue that writes note files, so an index
            // write never lands between a note's parts.
            writeQueue.async {
                continuation.resume(returning: Result {
                    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
                    try JSONEncoder.inkpad.encode(index).write(to: url, options: .atomic)
                })
            }
        }
        if case .failure(let error) = result {
            // Try again with the next flush, so a full disk or a hiccup
            // does not silently drop the change.
            indexNeedsWrite = true
            errorMessage = "Could not save the library: \(error.localizedDescription)"
        }
    }

    private func canWrite() -> Bool {
        if isReadOnly {
            errorMessage = "The library is read-only because it could not be read safely."
        }
        return !isReadOnly
    }

    private func cleaned(_ name: String, fallback: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? fallback : trimmed
    }
}

extension JSONEncoder {
    static var inkpad: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }
}

extension JSONDecoder {
    static var inkpad: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
