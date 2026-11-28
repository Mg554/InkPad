import SwiftUI

/// Earlier versions of a note, found in the automatic backups and safety
/// copies kept on this iPad. A version comes back as a copy next to the
/// note, so nothing is overwritten.
struct NoteHistoryView: View {
    @EnvironmentObject private var store: LibraryStore
    @Environment(\.dismiss) private var dismiss
    let note: NoteSummary

    @State private var versions: [LibraryBackup.NoteVersion]?
    @State private var restoring: URL?
    @State private var message: String?
    @State private var previewing: LibraryBackup.NoteVersion?

    var body: some View {
        NavigationStack {
            Group {
                if let versions {
                    if versions.isEmpty {
                        ContentUnavailableView(
                            "No Earlier Versions",
                            systemImage: "clock.arrow.circlepath",
                            description: Text("Versions come from the automatic backups kept on this iPad. Turn them on in Backup (the drive button at the top of the sidebar).")
                        )
                    } else {
                        List(versions) { version in
                            row(version)
                        }
                    }
                } else {
                    ProgressView("Looking through backups…")
                }
            }
            .navigationTitle("Earlier Versions")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .alert("Version Restored", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(message ?? "")
            }
            .sheet(item: $previewing) { version in
                VersionPreview(version: version, current: store.note(note.id)) {
                    previewing = nil
                    restore(version)
                }
            }
        }
        .task {
            let id = note.id
            versions = await Task.detached(priority: .userInitiated) {
                LibraryBackup.versions(of: id)
            }.value
        }
    }

    private func row(_ version: LibraryBackup.NoteVersion) -> some View {
        let isCurrent = version.note.modifiedAt == store.note(note.id)?.modifiedAt
        return HStack(spacing: Theme.Spacing.xxl) {
            Image(systemName: "clock")
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 3) {
                Text("Edited \(version.note.modifiedAt.formatted(date: .abbreviated, time: .shortened))")
                    .font(.headline)
                Text(isCurrent ? "Same as now" : "Saved in the backup of \(version.backupDate.formatted(date: .abbreviated, time: .shortened))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if restoring == version.archive {
                ProgressView()
            } else {
                Button("Preview") { previewing = version }
                    .buttonStyle(.bordered)
                if !isCurrent {
                    Button("Restore as Copy") { restore(version) }
                        .buttonStyle(.bordered)
                        .disabled(restoring != nil)
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func restore(_ version: LibraryBackup.NoteVersion) {
        restoring = version.archive
        Task {
            defer { restoring = nil }
            do {
                _ = try await store.addFromBackup(at: version.archive, mode: .notes([note.id]))
                message = "The version from \(version.note.modifiedAt.formatted(date: .abbreviated, time: .shortened)) is next to the note as \"\(note.title) (from backup)\"."
            } catch {
                message = "Couldn't restore it: \(error.localizedDescription)"
            }
        }
    }
}

/// A read-only look at a saved version: what it held and how it differs from
/// the note now, before deciding to restore it.
private struct VersionPreview: View {
    let version: LibraryBackup.NoteVersion
    let current: NoteSummary?
    let restore: () -> Void

    @Environment(\.dismiss) private var dismiss

    private var pageDelta: Int {
        let then = version.note.pageCount ?? 0
        let now = current?.pageCount ?? 0
        return then - now
    }

    var body: some View {
        NavigationStack {
            List {
                Section(tr("Version")) {
                    detail(tr("Title"), verbatim: version.note.title)
                    detail(tr("Edited"), text: version.note.modifiedAt.formatted(date: .abbreviated, time: .shortened))
                    detail(tr("Backup"), text: version.backupDate.formatted(date: .abbreviated, time: .shortened))
                    detail(tr("Pages"), text: String(version.note.pageCount ?? 0))
                    detail(tr("Audio"), text: version.note.hasAudio == true ? tr("Yes") : tr("No"))
                    detail(tr("PDF"), text: version.note.hasPDF == true ? tr("Yes") : tr("No"))
                }
                Section(tr("Compared with Now")) {
                    detail(tr("Pages"), text: deltaText(pageDelta))
                    detail(tr("Title"), verbatim: current?.title == version.note.title ? tr("Same") : tr("Changed"))
                    detail(tr("Audio"), verbatim: version.note.hasAudio == current?.hasAudio ? tr("Same") : tr("Changed"))
                    detail(tr("PDF"), verbatim: version.note.hasPDF == current?.hasPDF ? tr("Same") : tr("Changed"))
                }
                Section {
                    Button(tr("Restore as Copy")) {
                        dismiss()
                        restore()
                    }
                }
            }
            .navigationTitle(tr("Preview Version"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("Done")) { dismiss() }
                }
            }
        }
    }

    private func detail(_ label: String, text: String) -> some View {
        HStack { Text(label); Spacer(); Text(text).foregroundStyle(.secondary) }
    }

    private func detail(_ label: String, verbatim: String) -> some View {
        HStack { Text(label); Spacer(); Text(verbatim: verbatim).foregroundStyle(.secondary).lineLimit(1) }
    }

    private func deltaText(_ delta: Int) -> String {
        if delta == 0 { return tr("Same") }
        return trMessage("{} pages").replacingOccurrences(of: "{}", with: (delta > 0 ? "+" : "") + String(delta))
    }
}
