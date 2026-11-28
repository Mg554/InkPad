import SwiftUI

/// The small editor behind a board's "Edit Properties…" action. It only
/// writes optional fields on the note summary, so it never touches ink.
struct NotePropertiesSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: LibraryStore

    let noteID: UUID
    @State private var draft: NoteProperties

    init(noteID: UUID, initial: NoteProperties?) {
        self.noteID = noteID
        _draft = State(initialValue: initial ?? NoteProperties())
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(tr("Study Fields")) {
                    textField(.status)
                    textField(.subject)
                    numberField(.week)
                    numberField(.confidence)
                }
                Section {
                    Text(tr("These fields stay on this iPad and travel with the note in backups."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle(tr("Properties"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(tr("Cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("Save")) {
                        store.setProperties(draft, for: noteID)
                        dismiss()
                    }
                }
            }
        }
    }

    private func textField(_ field: NoteProperties.Field) -> some View {
        TextField(tr(field.label), text: Binding(
            get: { draft.value(field) ?? "" },
            set: { draft = draft.setting(field, to: $0) }
        ))
    }

    private func numberField(_ field: NoteProperties.Field) -> some View {
        TextField(tr(field.label), text: Binding(
            get: { draft.value(field) ?? "" },
            set: { draft = draft.setting(field, to: $0) }
        ))
        .keyboardType(.numberPad)
    }
}
