import SwiftUI

/// Note-level verbs from Obsidian's note composer: split, merge and
/// extract. All three reuse `PageTransfer`, so handwriting stays editable.
struct NoteComposerSheet: View {
    enum Mode: String, CaseIterable, Identifiable {
        case split, extract, merge
        var id: Self { self }
        var label: String {
            switch self {
            case .split: "Split"
            case .extract: "Extract"
            case .merge: "Merge"
            }
        }
    }

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: LibraryStore

    let note: NoteSummary

    @State private var mode: Mode = .split
    @State private var source: NoteContent?
    @State private var splitAfter = 1
    @State private var selectedPages: Set<Int> = []
    @State private var targetID: UUID?
    @State private var newTitle = ""
    @State private var search = ""
    @State private var working = false
    @State private var problem: String?

    private var pageCount: Int {
        guard let source else { return note.pageCount ?? 1 }
        return source.metadata.resolvedPages(pdfPageCount: source.pdf?.pageCount ?? 0).count
    }

    private var targets: [NoteSummary] {
        let all = store.notes.filter { !$0.isText && $0.id != note.id }
        let list = search.isEmpty ? all : all.filter { $0.title.localizedCaseInsensitiveContains(search) }
        return Array(list.sorted { $0.modifiedAt > $1.modifiedAt }.prefix(40))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(tr("Action")) {
                    Picker(tr("Action"), selection: $mode) {
                        ForEach(Mode.allCases) { item in Text(tr(item.label)).tag(item) }
                    }
                    .pickerStyle(.segmented)
                }
                switch mode {
                case .split: splitSection
                case .extract: extractSection
                case .merge: mergeSection
                }
            }
            .navigationTitle(tr("Compose Note"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(tr("Cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(actionTitle) { run() }
                        .disabled(working || !canRun)
                }
            }
            .overlay {
                if working { ProgressView().padding(24).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16)) }
            }
            .alert(tr("Compose Note"), isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
                Button(tr("OK"), role: .cancel) {}
            } message: {
                Text(trMessage(problem ?? ""))
            }
            .task {
                source = try? store.loadContent(for: note.id)
                newTitle = note.title + " " + tr("Part 2")
            }
        }
    }

    private var actionTitle: String {
        switch mode {
        case .split: tr("Split")
        case .extract: tr("Extract")
        case .merge: tr("Merge")
        }
    }

    private var canRun: Bool {
        guard source != nil else { return false }
        switch mode {
        case .split: return pageCount > 1
        case .extract: return !selectedPages.isEmpty
        case .merge: return targetID != nil
        }
    }

    @ViewBuilder private var splitSection: some View {
        Section(tr("Split Here")) {
            Stepper(value: $splitAfter, in: 1...max(pageCount - 1, 1)) {
                Text(trMessage("After page {}").replacingOccurrences(of: "{}", with: String(splitAfter)))
            }
            TextField(tr("New Note Title"), text: $newTitle)
            Text(tr("The pages after the split go to a new note. This note keeps the earlier pages."))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var extractSection: some View {
        Section(tr("Pages")) {
            ForEach(0..<pageCount, id: \.self) { index in
                Button {
                    if selectedPages.contains(index) { selectedPages.remove(index) }
                    else { selectedPages.insert(index) }
                } label: {
                    HStack {
                        Text(trMessage("Page {}").replacingOccurrences(of: "{}", with: String(index + 1)))
                        Spacer()
                        if selectedPages.contains(index) {
                            Image(systemName: "checkmark").foregroundStyle(Color.inkAccent)
                        }
                    }
                }
                .foregroundStyle(Color.primary)
            }
            TextField(tr("New Note Title"), text: $newTitle)
        }
    }

    @ViewBuilder private var mergeSection: some View {
        Section(tr("Into Note")) {
            TextField(tr("Search notes"), text: $search)
            ForEach(targets) { target in
                Button {
                    targetID = target.id
                } label: {
                    HStack {
                        Image(systemName: target.hasPDF == true ? "doc.richtext" : "doc")
                        Text(verbatim: target.title).foregroundStyle(Color.primary)
                        Spacer()
                        if targetID == target.id {
                            Image(systemName: "checkmark").foregroundStyle(Color.inkAccent)
                        }
                    }
                }
            }
            Text(tr("All pages are appended at the end. This note stays where it is."))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func run() {
        guard let source else { return }
        working = true
        Task {
            defer { working = false }
            do {
                switch mode {
                case .split:
                    let moving = Array(splitAfter..<pageCount)
                    guard !moving.isEmpty else { return }
                    try await makeNote(with: moving, from: source)
                    let trimmed = try PageTransfer.removing(moving, from: source)
                    guard await store.saveContent(trimmed, for: note.id, thumbnail: true) else { return }
                    if let old = source.pdf?.fileURL, trimmed.metadata.pdfFile != source.metadata.pdfFile {
                        try? FileManager.default.removeItem(at: old)
                    }
                case .extract:
                    try await makeNote(with: selectedPages.sorted(), from: source)
                case .merge:
                    guard let targetID else { return }
                    let target = try store.loadContent(for: targetID)
                    let lifted = PageTransfer.lift(Array(0..<pageCount), from: source)
                    let updated = try PageTransfer.insert(lifted, from: source, into: target, at: .end)
                    guard await store.saveContent(updated, for: targetID, thumbnail: true) else { return }
                    if let old = target.pdf?.fileURL, updated.metadata.pdfFile != target.metadata.pdfFile {
                        try? FileManager.default.removeItem(at: old)
                    }
                }
                dismiss()
            } catch {
                problem = error.localizedDescription
            }
        }
    }

    private func makeNote(with pages: [Int], from source: NoteContent) async throws {
        guard let created = store.createNote(in: note.folderID, template: source.metadata.template) else { return }
        let blank = try store.loadContent(for: created.id)
        let lifted = PageTransfer.lift(pages, from: source)
        let withPages = try PageTransfer.insert(lifted, from: source, into: blank, at: .start)
        let withoutBlank = try PageTransfer.removing([0], from: withPages)
        guard await store.saveContent(withoutBlank, for: created.id, thumbnail: true) else { return }
        store.renameNote(created.id, to: newTitle.isEmpty ? tr("Untitled") : newTitle)
    }
}
