import SwiftUI

/// Saved table, cards and kanban views over the same notes. A board stores
/// only the view: the notes and their properties stay in the library.
struct BoardView: View {
    @EnvironmentObject private var store: LibraryStore
    @EnvironmentObject private var workspace: WorkspaceStore

    let openNote: (UUID) -> Void

    @State private var selectedID: UUID?
    @State private var editingBoard: BoardSpec?
    @State private var editingPropertiesNote: NoteSummary?

    private var selected: BoardSpec? {
        if let selectedID, let found = workspace.boards.first(where: { $0.id == selectedID }) { return found }
        return workspace.boards.first
    }

    var body: some View {
        Group {
            if workspace.boards.isEmpty {
                empty
            } else {
                VStack(spacing: 0) {
                    boardPicker
                    Divider()
                    boardContent
                }
            }
        }
        .navigationTitle(tr("Boards"))
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    editingBoard = BoardSpec()
                } label: {
                    Label(tr("New Board"), systemImage: "plus")
                }
            }
        }
        .sheet(item: $editingBoard) { board in
            BoardEditor(board: board) { saved in
                workspace.saveBoard(saved)
                selectedID = saved.id
            }
        }
        .sheet(item: $editingPropertiesNote) { note in
            NotePropertiesSheet(noteID: note.id, initial: note.properties)
        }
        .themedBackground()
    }

    private var empty: some View {
        ContentUnavailableView {
            Label(tr("No Boards Yet"), systemImage: "rectangle.grid.3x2")
        } description: {
            Text(tr("Make a board to see your notes as a table, cards or a kanban wall."))
        } actions: {
            Button(tr("New Board")) { editingBoard = BoardSpec() }
        }
    }

    private var boardPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(workspace.boards) { board in
                    Button {
                        selectedID = board.id
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: board.view.systemImage)
                            Text(board.name)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(
                            selected?.id == board.id
                                ? Color.inkAccent.opacity(0.18)
                                : Color.secondary.opacity(0.08)
                        )
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(board.name)
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
        }
    }

    @ViewBuilder private var boardContent: some View {
        if let selected {
            switch selected.view {
            case .table: tableContent(selected)
            case .cards: cardsContent(selected)
            case .kanban: kanbanContent(selected)
            }
        }
    }

    private func sourceNotes(for board: BoardSpec) -> [NoteSummary] {
        let scope: LibraryScope = board.folderID.map { .folder($0) } ?? .allNotes
        var items = store.notes(in: scope)
        guard let field = board.filterField,
              let raw = board.filterText?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty else { return items }
        items = items.filter { note in
            guard let value = note.properties?.value(field) else { return false }
            return value.localizedCaseInsensitiveContains(raw)
        }
        return items
    }

    private func sorted(_ items: [NoteSummary], in board: BoardSpec) -> [NoteSummary] {
        switch board.sortBy {
        case .modified:
            return items.sorted {
                board.ascending ? $0.modifiedAt < $1.modifiedAt : $0.modifiedAt > $1.modifiedAt
            }
        case .title:
            return items.sorted {
                board.ascending ? $0.title < $1.title : $0.title > $1.title
            }
        case .property:
            return items.sorted { left, right in
                let a = left.properties?.value(board.groupBy) ?? ""
                let b = right.properties?.value(board.groupBy) ?? ""
                return board.ascending ? a < b : a > b
            }
        }
    }

    private func groups(for board: BoardSpec) -> [(key: String, notes: [NoteSummary])] {
        let items = sorted(sourceNotes(for: board), in: board)
        var result: [(key: String, notes: [NoteSummary])] = []
        for note in items {
            let raw = note.properties?.value(board.groupBy)
            let fallback = trMessage("No {}").replacingOccurrences(of: "{}", with: tr(board.groupBy.label))
            let key = raw?.isEmpty == false ? raw! : fallback
            if let index = result.firstIndex(where: { $0.key == key }) {
                result[index].notes.append(note)
            } else {
                result.append((key, [note]))
            }
        }
        return result
    }

    private func tableContent(_ board: BoardSpec) -> some View {
        List {
            ForEach(sorted(sourceNotes(for: board), in: board)) { note in
                Button { openNote(note.id) } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(note.title).font(.headline)
                        HStack(spacing: 10) {
                            ForEach(NoteProperties.Field.allCases) { field in
                                if let value = note.properties?.value(field) {
                                    Text("\(tr(field.label)): \(value)")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
                .contextMenu { propertiesMenu(note) }
            }
        }
        .listStyle(.plain)
    }

    private func cardsContent(_ board: BoardSpec) -> some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 190), spacing: 12)], spacing: 12) {
                ForEach(sorted(sourceNotes(for: board), in: board)) { note in
                    Button { openNote(note.id) } label: { card(note, in: board) }
                        .buttonStyle(.plain)
                        .contextMenu { propertiesMenu(note) }
                }
            }
            .padding()
        }
    }

    private func card(_ note: NoteSummary, in board: BoardSpec) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(note.title).font(.headline).lineLimit(2)
            Divider()
            ForEach(NoteProperties.Field.allCases) { field in
                if let value = note.properties?.value(field) {
                    HStack {
                        Text(tr(field.label)).font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Text(value).font(.caption)
                    }
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.secondary.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .accessibilityLabel(note.title)
    }

    private func kanbanContent(_ board: BoardSpec) -> some View {
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: 14) {
                ForEach(groups(for: board), id: \.key) { group in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(group.key).font(.headline)
                            Spacer()
                            Text("\(group.notes.count)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        ForEach(group.notes) { note in
                            Button { openNote(note.id) } label: { card(note, in: board) }
                                .buttonStyle(.plain)
                                .contextMenu { propertiesMenu(note) }
                        }
                    }
                    .frame(width: 250, alignment: .leading)
                    .padding(10)
                    .background(Color.secondary.opacity(0.06))
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                }
            }
            .padding()
        }
    }

    @ViewBuilder private func propertiesMenu(_ note: NoteSummary) -> some View {
        Button {
            editingPropertiesNote = note
        } label: {
            Label(tr("Edit Properties…"), systemImage: "slider.horizontal.3")
        }
        Button {
            editingBoard = selected
        } label: {
            Label(tr("Edit Board…"), systemImage: "pencil")
        }
    }
}

private struct BoardEditor: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: LibraryStore

    let board: BoardSpec
    let save: (BoardSpec) -> Void

    @State private var draft: BoardSpec

    init(board: BoardSpec, save: @escaping (BoardSpec) -> Void) {
        self.board = board
        self.save = save
        _draft = State(initialValue: board)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(tr("Board")) {
                    TextField(tr("Name"), text: $draft.name)
                    Picker(tr("View"), selection: $draft.view) {
                        ForEach(BoardSpec.ViewKind.allCases) { kind in
                            Text(tr(kind.label)).tag(kind)
                        }
                    }
                    Picker(tr("Folder"), selection: $draft.folderID) {
                        Text(tr("All Notes")).tag(nil as UUID?)
                        ForEach(store.folders) { folder in
                            Text(folder.name).tag(Optional(folder.id))
                        }
                    }
                }
                Section(tr("Group and Sort")) {
                    Picker(tr("Group By"), selection: $draft.groupBy) {
                        ForEach(NoteProperties.Field.allCases) { field in
                            Text(tr(field.label)).tag(field)
                        }
                    }
                    Picker(tr("Sort By"), selection: $draft.sortBy) {
                        ForEach(BoardSpec.SortKey.allCases) { key in
                            Text(tr(key.label)).tag(key)
                        }
                    }
                    Toggle(tr("Ascending"), isOn: $draft.ascending)
                }
                Section(tr("Filter")) {
                    Picker(tr("Property"), selection: $draft.filterField) {
                        Text(tr("None")).tag(nil as NoteProperties.Field?)
                        ForEach(NoteProperties.Field.allCases) { field in
                            Text(tr(field.label)).tag(Optional(field))
                        }
                    }
                    TextField(tr("Contains"), text: filterText)
                }
            }
            .navigationTitle(board.name.isEmpty ? tr("New Board") : tr("Edit Board"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(tr("Cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("Save")) {
                        save(draft)
                        dismiss()
                    }
                }
            }
        }
    }

    private var filterText: Binding<String> {
        Binding(
            get: { draft.filterText ?? "" },
            set: { draft.filterText = $0.isEmpty ? nil : $0 }
        )
    }
}
