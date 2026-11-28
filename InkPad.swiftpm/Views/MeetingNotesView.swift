import SwiftUI

/// A hands-free study/meeting flow: record, transcribe on the iPad, then
/// turn the transcript into a summary note and Planner tasks. The AI step
/// obeys the AI Firewall and is skipped when the note cannot be read.
struct MeetingNotesView: View {
    @EnvironmentObject private var store: LibraryStore
    @EnvironmentObject private var workspace: WorkspaceStore
    @ObservedObject private var ai = AISettings.shared
    @StateObject private var audio = AudioController()

    @State private var meetingTitle = ""
    @State private var activeNoteID: UUID?
    @State private var status = ""
    @State private var transcript = ""
    @State private var summary = ""
    @State private var busy = false
    @State private var problem: String?

    var body: some View {
        Form {
            Section(tr("Meeting")) {
                TextField(tr("Title"), text: $meetingTitle)
                Button {
                    start()
                } label: {
                    Label(tr("Start Recording"), systemImage: "record.circle")
                }
                .disabled(busy || audio.isRecording)
                Button(role: .destructive) {
                    stop()
                } label: {
                    Label(tr("Stop and Transcribe"), systemImage: "stop.circle")
                }
                .disabled(!audio.isRecording)
                if !status.isEmpty {
                    Text(status).font(.caption).foregroundStyle(.secondary)
                }
            }
            if !transcript.isEmpty {
                Section(tr("Transcript")) {
                    Text(verbatim: transcript).font(.footnote).lineLimit(6)
                }
            }
            if !summary.isEmpty {
                Section(tr("Summary and Tasks")) {
                    Text(verbatim: summary).font(.footnote)
                    Text(tr("Action items were added to the To-Do list."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle(tr("Meeting Notes"))
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                if let id = activeNoteID {
                    Button(tr("Open Note")) {
                        CommandCenter.shared.openNote(id)
                    }
                }
            }
        }
        .alert(tr("Meeting Notes"), isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
            Button(tr("OK"), role: .cancel) {}
        } message: {
            Text(trMessage(problem ?? ""))
        }
        .onAppear {
            audio.onError = { message in problem = message }
        }
        .themedBackground()
    }

    private func start() {
        let name = meetingTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else {
            problem = tr("Give the meeting a title first.")
            return
        }
        guard let note = store.createNote(in: nil, template: .blank) else { return }
        store.renameNote(note.id, to: name)
        activeNoteID = note.id
        summary = ""
        transcript = ""
        status = tr("Recording…")
        Task { await audio.startRecording(into: store.noteDirectory(note.id)) }
    }

    private func stop() {
        audio.stopRecording()
        guard let recording = audio.lastRecording, let id = activeNoteID else { return }
        busy = true
        Task {
            defer { busy = false }
            await finish(recording, in: id)
        }
    }

    private func finish(_ recording: AudioRecording, in id: UUID) async {
        do {
            var content = try store.loadContent(for: id)
            content.metadata.recordings = (content.metadata.recordings ?? []) + [recording]
            guard await store.saveContent(content, for: id, thumbnail: false) else { return }
            let url = store.audioDirectory(for: id).appendingPathComponent(recording.file)
            status = tr("Listening on this iPad…")
            let phrases = try await Transcriber.transcribe(
                url,
                locale: .current,
                onDevice: true,
                duration: recording.duration
            ) { text in status = text }
            let result = AudioTranscript(
                language: Locale.current.identifier,
                phrases: phrases,
                chapters: Transcriber.outlineChapters(phrases, duration: recording.duration),
                chaptersByAI: false
            )
            store.saveTranscript(result, of: recording, in: id)
            transcript = result.text
            status = tr("Transcript saved with the recording.")
            try await summarize(result, in: id)
        } catch {
            problem = error.localizedDescription
            status = tr("Recording saved; transcription did not finish.")
        }
    }

    private func summarize(_ result: AudioTranscript, in id: UUID) async throws {
        guard let client = ai.client(for: .general) else {
            status = tr("Connect an AI service to make a summary.")
            return
        }
        guard store.mayUseAI(id, onDevice: ai.provider.isOnDevice) else {
            status = tr("This note is protected by the AI Firewall.")
            return
        }
        status = tr("Writing the summary…")
        let prompt = "Meeting transcript:\n" + result.timedLines
            + "\n\nWrite a short summary, then action items, one per line starting with '- '. Reply in the language of the transcript."
        let reply = try await client.complete(
            system: "You turn meeting transcripts into short notes and concrete tasks.",
            messages: [AIMessage(.user, prompt)]
        )
        summary = reply
        let name = store.note(id)?.title ?? tr("Meeting")
        _ = store.createTextNote(
            titled: trMessage("Summary: {}").replacingOccurrences(of: "{}", with: name),
            in: nil,
            extraText: "Source: " + name + "\n\n" + reply
        )
        for line in reply.components(separatedBy: .newlines) {
            let item = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard item.hasPrefix("- ") else { continue }
            let action = String(item.dropFirst(2)).trimmingCharacters(in: .whitespacesAndNewlines)
            if !action.isEmpty { workspace.quickAdd(action, due: nil) }
        }
        status = tr("Summary and tasks are ready.")
    }
}
