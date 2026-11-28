import SwiftUI

/// One panel for bookmarks to a note, a page, a saved search or a title.
struct BookmarksView: View {
    @EnvironmentObject private var workspace: WorkspaceStore
    @State private var draft: SavedBookmark?
    @State private var draftTitle = ""
    @State private var draftQuery = ""
    @State private var draftKind: SavedBookmark.Kind = .search

    var body: some View {
        List {
            if workspace.bookmarks.isEmpty {
                ContentUnavailableView {
                    Label(tr("No Bookmarks Yet"), systemImage: "bookmark")
                } description: {
                    Text(tr("Bookmark a note, a page or a search to come back to it in one tap."))
                }
                .listRowBackground(Color.clear)
            } else {
                ForEach(workspace.bookmarks) { item in
                    Button { open(item) } label: {
                        HStack(spacing: 12) {
                            Image(systemName: symbol(item.kind))
                                .foregroundStyle(Color.inkAccent)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: item.title)
                                if let query = item.query, !query.isEmpty {
                                    Text(verbatim: query).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            if let page = item.page {
                                Text(trMessage("Page {}").replacingOccurrences(of: "{}", with: String(page + 1)))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .swipeActions {
                        Button(role: .destructive) {
                            workspace.deleteBookmark(item.id)
                        } label: {
                            Label(tr("Delete"), systemImage: "trash")
                        }
                    }
                }
            }
        }
        .navigationTitle(tr("Bookmarks"))
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    draftTitle = ""
                    draftQuery = ""
                    draftKind = .search
                    draft = SavedBookmark(kind: .search, title: "")
                } label: {
                    Label(tr("New Bookmark"), systemImage: "plus")
                }
            }
        }
        .sheet(item: $draft) { _ in editor }
        .themedBackground()
    }

    private var editor: some View {
        NavigationStack {
            Form {
                Picker(tr("Kind"), selection: $draftKind) {
                    Text(tr("Search")).tag(SavedBookmark.Kind.search)
                    Text(tr("Title")).tag(SavedBookmark.Kind.title)
                }
                .pickerStyle(.segmented)
                TextField(tr("Name"), text: $draftTitle)
                TextField(draftKind == .search ? tr("Search notes, text, handwriting and #tags") : tr("Title"), text: $draftQuery)
            }
            .navigationTitle(tr("New Bookmark"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(tr("Cancel")) { draft = nil }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("Save")) {
                        let text = draftQuery.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !text.isEmpty else { return }
                        let name = draftTitle.isEmpty ? text : draftTitle
                        workspace.addBookmark(SavedBookmark(
                            kind: draftKind,
                            title: name,
                            query: draftKind == .search ? text : nil
                        ))
                        draft = nil
                    }
                }
            }
        }
    }

    private func symbol(_ kind: SavedBookmark.Kind) -> String {
        switch kind {
        case .note: "doc"
        case .page: "doc.text"
        case .search: "magnifyingglass"
        case .title: "textformat"
        }
    }

    private func open(_ item: SavedBookmark) {
        switch item.kind {
        case .note, .page:
            guard let id = item.noteID else { return }
            if let page = item.page {
                CommandCenter.shared.openNote(id, page: page)
            } else {
                CommandCenter.shared.openNote(id)
            }
        case .search, .title:
            CommandCenter.shared.prefill = item.query ?? ""
            CommandCenter.shared.isPresented = true
        }
    }
}
