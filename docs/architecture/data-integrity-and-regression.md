# Data Integrity and Regression Risks

For every proposed change, this document states what data it can touch, what must be preserved, and how to test it. No cleanup or migration is authorized by this document. Runtime is **NOT TESTED**.

## Principle

InkPad stores the user's notes under `Documents/InkPad/` and preferences in UserDefaults (`Storage/LibraryStore.swift:58-120`; `Storage/WorkspaceStore.swift:3-47`). Both stores refuse writes after a decode failure (`LibraryStore.swift:1350-1368`; `WorkspaceStore.swift:691-723`). A change must never silently delete or rewrite unknown persisted identifiers, notes or workspace records. Before any migration: take a backup, keep the old keys readable, and make the change reversible.

## Data surfaces at risk

| Surface | Where stored | Evidence | Primary risk |
|---|---|---|---|
| Existing notes and files | `Documents/InkPad/notes/<UUID>/` (drawing, metadata, PDF, images, audio, markdown) | `LibraryStore.swift:58-120,1300-1326` | Loss or partial rewrite during page/PDF operations or restore |
| Library index | `library.json` (folders, summaries, trash, collections, custom orders) | `Models/Library.swift:225-244`; `LibraryStore.swift:1350-1425` | A schema change or prune that drops fields |
| Workspace records | `workspace.json` (tasks, study, focus, boards, bookmarks, canvases) | `Storage/WorkspaceStore.swift:662-794` | Same schema reused by many features |
| UserDefaults / AppStorage | Keys listed in [data-and-persistence.md](data-and-persistence.md) | source-wide scan | Silent key rename resets user settings |
| Sidebar preferences | `sidebarTab`, `sidebarRoom`, `sidebarPins` | `SidebarView.swift:100-102` | Losing pins or active room |
| Saved workspace state | `splitMemory` JSON | `Views/SplitWorkspace.swift:29-54` | Broken note references |
| Pinned destinations | JSON array inside `sidebarPins` | `SidebarView.swift:121-141` | Stale IDs or accidental deletion |
| Editor sessions | In-memory `EditorSession` + note files | `Views/EditorSession.swift:11-529` | Unsaved edits lost while switching |
| Navigation restoration | AppStorage values + in-memory `scope`/`path` | `LibraryView.swift:7-18`; `SidebarView.swift:100-102` | Mismatched tab/detail after launch |
| AI credentials | Keychain service `InkPad.AI` | `AI/AISettings.swift:251` | Must never enter backups or logs |

## Proposed changes and their data impact

### C1. Rooms filter library content (depends on decision 1)

| Aspect | Detail |
|---|---|
| Affected surfaces | Sidebar preferences (`sidebarRoom`), folder/tag visibility, navigation restoration, search results |
| Risk | A user who selected a room before the change may see fewer notes after it; a folder filter could hide notes of a locked folder or a recently restored folder |
| Preservation requirement | No note, folder, collection or pin is deleted or moved; rooms remain a pure display filter; clearing the room restores everything |
| Regression tests | (1) Set each room, relaunch, confirm the same room and no hidden data loss. (2) Count notes per scope with and without a room. (3) Clear the room and confirm all content returns. (4) Search while a room is active. (5) Arabic/RTL. |

### C2. Pin opens and tab switching (depends on decision 2)

| Aspect | Detail |
|---|---|
| Affected surfaces | `sidebarTab`, navigation detail, Back behavior; `sidebarPins` unchanged |
| Risk | A tab change without a detail change (the current inconsistency) or the reverse; a note opened from a pin can be closed by the section swap |
| Preservation requirement | Pins and their order unchanged; open editor content saved before a scope switch |
| Regression tests | Pin a tool and a folder; open each from Now; repeat from the palette; verify tab, detail, Back and that no unsaved editor content is lost. |

### C3. Orphan pin cleanup (depends on decision 3)

| Aspect | Detail |
|---|---|
| Affected surfaces | `sidebarPins` only |
| Risk | Pruning during a temporary state (backup restore in progress, folder deleted then restored) permanently loses a valid pin |
| Preservation requirement | Deletion only with an approved policy; a backup first; unresolved IDs reported, not silently discarded |
| Regression tests | Pin folder/collection → delete it → relaunch → check raw `sidebarPins` and visible rows. Restore a deleted folder from Recently Deleted and see whether a saved pin can resolve again. |

### C4. Per-tab remembered state (depends on decision 4)

| Aspect | Detail |
|---|---|
| Affected surfaces | In-memory `scope` (and possibly a new persisted key), navigation restoration |
| Risk | Two scopes competing for one detail stack; restoring an invalid scope after folders change |
| Preservation requirement | No change to `library.json`/`workspace.json`; invalid remembered scopes fall back to `.allNotes` |
| Regression tests | Switch tabs repeatedly, relaunch, delete the remembered folder, restore a backup, and confirm no blank or crashing detail. |

### C5. Quick Capture as a different workflow (depends on decision 5)

| Aspect | Detail |
|---|---|
| Affected surfaces | Daily note content (`note.md`), possibly `library.json` if a new note is created |
| Risk | Split captures between two notes; lost text if a new destination fails; duplicated entries |
| Preservation requirement | Existing daily-note entries stay readable and searchable; no text is dropped on failure; the fallback is explicit |
| Regression tests | Capture with the daily note existing/absent; capture while offline; capture with handwriting; verify the exact note and the appended text with timestamps. |

### C6. Simple Mode discoverability (depends on the Simple Mode scope decision, #6)

| Aspect | Detail |
|---|---|
| Affected surfaces | `simpleMode` key only |
| Risk | Adding a second toggle in two places can desynchronize if one writes a different key; none should |
| Preservation requirement | Same key, same default; existing state preserved |
| Regression tests | Toggle from each location, relaunch, confirm the same value; confirm hidden rows return. |

### C7. Tab/scope consistency (depends on decisions 2 and 7)

| Aspect | Detail |
|---|---|
| Affected surfaces | `sidebarTab` only (if only the tab is fixed) or `scope` too |
| Risk | Making the tab follow the detail is safe; making the detail follow the tab can unexpectedly close an open note |
| Preservation requirement | Opening a note must not be silently discarded by a tab tap |
| Regression tests | Fresh launch, tap each tab with a note open, relaunch. |

### C8. Graph tab classification (depends on decision 7)

| Aspect | Detail |
|---|---|
| Affected surfaces | `sidebarTab` |
| Risk | None to user data; only the tab shown |
| Regression tests | Open Graph from Tools and from the palette; verify tab, detail and Back. |

### C9. Arabic string coverage

| Aspect | Detail |
|---|---|
| Affected surfaces | Arabic table fragments (source), `appLanguage` |
| Risk | A wrong table key can translate an unintended string (keys are global English text) |
| Preservation requirement | Never translate note titles or user text (the localizer is only applied to UI literals) |
| Regression tests | Toggle Arabic, inspect every changed label, confirm no owner-written text changed. |

### C10. Liquid Glass / visual adoption (visual only)

| Aspect | Detail |
|---|---|
| Affected surfaces | None persisted (theme settings at most) |
| Risk | Legibility, contrast, performance on older devices; `#available` fallbacks |
| Preservation requirement | Theme recipe decoding stays backward compatible (`container.value(_:or:)`) |
| Regression tests | Light/dark, reduced transparency, older OS fallback, performance on a large library. |

## Cross-cutting regression checklist

1. Build in the simulator and on device; run only one heavy tool at a time (project instruction).
2. Snapshot `library.json`, `workspace.json` and UserDefaults before and after each phase; diff them.
3. Create a backup, make the change, restore the backup, reopen notes.
4. Open a note, edit, switch scope, and confirm the edit was saved (autosave is 2 s after edits stop; `EditorSession.swift:478-527`).
5. Repeat key flows in Arabic (RTL) and with a locked note/folder.
6. Confirm no API key appears in any backup or log.
7. **Autosave window (2 seconds) — the most important test, it touches user data:** edit a note, then switch scope within 2 seconds. `switchSection()` clears `path` (`LibraryView.swift:184-185`), removing `NoteEditorView`; its `onDisappear` calls `session.save(thumbnail: true)` (`NoteEditorView.swift:430-452`), and backgrounding also saves (`453-464`), so source saves on close and not only on the timer. What remains unknown is the race when a write is already in flight (`isSaving` → `pendingSave`, `EditorSession.swift:494-527`). Reopen the note and confirm the last strokes and text exist; repeat during a PDF page operation and during a recording.
8. **Pinned InkPad Insights + Simple Mode:** pin Insights, then enable Simple Mode. The pinned row still shows in Now because `pinnableScopes()` never checks `simpleMode` (`SidebarView.swift:121-152`), while the Tools row is hidden (`SidebarView.swift:861-863`). Whether that is desirable is a UX question, not a code fact. Runtime NOT TESTED.

## Remaining unknowns

- No automated test target or CI harness exists in the package (no test target in `InkPad.swiftpm/Package.swift`), so these are manual regression tests unless the owner adds a harness.
- Whether AppStorage restoration matches the stored values after an actual relaunch is `NOT TESTED`.
- Exact behavior of restore + sync + open editor at the same time is `UNKNOWN`.