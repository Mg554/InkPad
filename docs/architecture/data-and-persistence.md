# Data and Persistence

## Ownership

`InkPadApp` owns `LibraryStore`, `WorkspaceStore`, and `ToolPalette` as `@StateObject` and injects them into the root view (`InkPad.swiftpm/App/InkPadApp.swift:4-10,18-32`). Views generally observe them with `@EnvironmentObject`. `LibraryStore` and `WorkspaceStore` are `@MainActor` observable objects. Feature-specific settings and controllers are often shared singletons, `@StateObject`, `@ObservedObject`, local `@State`, or `@AppStorage`.

## File persistence

| Data | Location / format | Write/read boundary | Evidence and status |
|---|---|---|---|
| Library index: folders, note summaries, templates, trash, custom ordering, smart collections | `Documents/InkPad/library.json` (versioned Codable `LibraryIndex`) | `LibraryStore.loadIndex`, debounced `saveIndex` / `flushIndex`, serial write queue, atomic JSON | `Storage/LibraryStore.swift:58-120,1350-1425`; `Models/Library.swift:225-244` VERIFIED |
| Handwritten/PDF note metadata | `Documents/InkPad/notes/<UUID>/note.json` | `NoteMetadata` Codable; written by `EditorSession` through `LibraryStore.saveContent` | `Models/NoteContent.swift:199-247`; `Storage/LibraryStore.swift` around `write` at 1319-1325; `Views/EditorSession.swift:494-527` VERIFIED |
| PencilKit ink | `notes/<UUID>/drawing.data` | `PKDrawing.dataRepresentation()` and atomic write; save after edits and explicit close/export paths | `Storage/LibraryStore.swift:1319-1325`; `EditorSession.swift:437-453,478-527` VERIFIED |
| Imported PDFs | `notes/<UUID>/<document-*.pdf or document.pdf>` | Copied/imported within note storage; PDF file treated as input for editing/annotations and replaced by new file on PDF page operations | `Storage/LibraryStore.swift` (import/load/save routines); `Views/EditorSession.swift:251-301`; `Models/NoteContent.swift:213-219,253-269` VERIFIED source; exact editor annotation behavior NOT TESTED |
| Text notes | `notes/<UUID>/note.md` plus index summary | Markdown file loaded/saved by `LibraryStore`; text index derived from note text | `Storage/LibraryStore.swift:857-903,962-968` VERIFIED |
| Images | `notes/<UUID>/images/<UUID>.jpg` or `.png` | Resized by store; element model stores filename | `Storage/LibraryStore.swift:1330-1348`; `Models/PageElement.swift:5-18`; VERIFIED |
| Audio recordings | `notes/<UUID>/audio/<name>.m4a`; transcript JSON adjacent | `EditorSession`/`AudioController`; transcript stored as `*.transcript.json` | `Storage/LibraryStore.swift:1200-1299`; `Views/EditorSession.swift:362-412`; VERIFIED source, recording runtime NOT TESTED |
| OCR text / hits | `notes/<UUID>/text.json`, `ocr-hits.json` | Derived, timestamped cache; invalidated by note modification time | `Storage/LibraryStore.swift:1237-1299`; VERIFIED |
| Workspace models | `Documents/InkPad/workspace.json` (versioned Codable `WorkspaceFile`) | `WorkspaceStore` debounces 600ms, atomic encode on serial queue, flush on app background | `Storage/WorkspaceStore.swift:3-47,662-724,726-794`; `App/InkPadApp.swift:43-50`; VERIFIED |
| Slide deck images | `Documents/InkPad/decks/<id>/` | Workspace store creates and writes images under deck directory | `Storage/WorkspaceStore.swift:329-346`; VERIFIED |
| Backups | ZIP of `Documents/InkPad/`, `backup.json` manifest; safety copies under sibling `Documents/InkPad Safety Copies/` | `LibraryBackup` serializes/restores library; API keys excluded by code comments | `Storage/LibraryBackup.swift:1-60,517-620`; VERIFIED design in source; backup/restore NOT TESTED |
| User-selected sync folder | picked Files folder containing `InkPad Sync/`; bookmark/settings in UserDefaults | `SyncEngine` controls schedule, parts, conflict handling and sync | `Storage/SyncEngine.swift:3-48`; actual service behavior NOT TESTED |

### Note content schema

`NoteContent` bundles mutable `NoteMetadata`, `PKDrawing`, read-only `PDFBackground`, and note directory; `PageElement` holds rich text RTF, image filename, sticky note, comment, or tape data (`Models/NoteContent.swift:249-271`; `Models/PageElement.swift:5-36`). `NoteMetadata` holds PDF filename, paper/template/page layout, element records, recordings, bookmarks/reading progress, notebook links and locked-page indexes (`NoteContent.swift:199-247`). This is the persistence boundary; `EditorSession.currentContent()` reads the live canvas and transforms display coordinates back to stored coordinates (`Views/EditorSession.swift:437-453`).

### Save behavior

- Editor changes call `markEdited`; a 2-second trailing autosave is coalesced, with safeguards against scheduling a fresh task for every stroke (`EditorSession.swift:478-492`).
- `save(thumbnail:)` captures current canvas content then awaits `store.saveContent`; thumbnail refresh is optional and intentionally deferred in routine autosaves (`EditorSession.swift:494-527`).
- Library index and workspace writes coalesce after 600 ms and have explicit async flushes; errors set read-only/error state rather than silently continuing writes (`LibraryStore.swift:1384-1425`; `WorkspaceStore.swift:726-794`).
- App background transition locks unlocked notes, flushes index/workspace, and schedules sync (`App/InkPadApp.swift:39-54`).
- None of the timing or crash-recovery claims were tested by terminating the app.

## Workspace model families

`WorkspaceStore` publishes tasks, expenses/budget, mind maps, decks, flashcards, quizzes, study chats, general AI chats, Flowmodoro tasks/sessions/timer, distractions, knowledge maps, marginalia, boards, bookmarks and canvases (`Storage/WorkspaceStore.swift:8-38`). `WorkspaceFile` serializes these fields (`Models/Workspace.swift:158-190`). Apple Reminders are a separate EventKit service rather than a workspace JSON list. Tool-specific ephemeral editor state does not become persistent just because a screen exists.

## UserDefaults and AppStorage

The sidebar keys are the principal subject of this discovery: `sidebarTab` (String `now`), `sidebarRoom` (String `""`), and `sidebarPins` (JSON String `[]`) are explicitly declared in `Views/SidebarView.swift:100-102`. AppStorage wraps standard defaults. A source scan also found these settings keys; values below are source defaults, not user/device values:

| Key(s) | Defaults / representation | Evidence |
|---|---|---|
| `appLanguage` | String `en` fallback; `en`/`ar` | `App/AppLanguage.swift:6-11,40-45,55-63` |
| `appearance` | enum `.system` | `Views/Appearance.swift:5-8`; `App/InkPadApp.swift:11` |
| `simpleMode` | Bool `false` | `Views/SidebarView.swift:108`; `Views/NoteEditorView.swift:29` |
| `sidebarTab`, `sidebarRoom`, `sidebarPins` | String `now`, empty String, JSON `[]` | `Views/SidebarView.swift:100-102` |
| `librarySort`, `libraryLayout` | enum raw values; edited/grid | `Models/LibraryOrganize.swift:4-7,33-36`; `NotesGridView.swift:38-42` |
| `themeRecipe`, `savedThemes` | Codable JSON in defaults | `Views/Theme/Theme.swift:236-275` |
| `toolPalette` | Codable JSON | `Canvas/ToolPalette.swift:234,272,499` |
| `aiSettings` | Codable JSON; API credentials use Keychain service `InkPad.AI` | `AI/AISettings.swift:136,251` |
| `scrollAxis` | enum default vertical | `Canvas/ScrollAxis.swift:9-10,33` |
| `textBoxInput` | enum fallback keyboard | `Canvas/TextBoxView.swift:7-18` |
| `showPageSidebar` / `showsMinimap` / `pencilOnly` / `toolbarHidden` / `toolbarCollapsed` / `autoHideHud` / `focusHUDCollapsed` | Bools: false / false / true / false / false / true / false | `Views/NoteEditorView.swift:19-30,1922`; `Views/DrawingToolbar.swift:24` |
| `toolbarEdge` / `toolbarAlignment` / `notebookWidth` | `top` / `center` / `420` (enums persisted as raw values) | `Views/NoteEditorView.swift:26-27,54`; `Views/ToolbarPlacement.swift:5-34` |
| `luxuryConfusionHeatmap`, `luxuryGhostMargin` | Bool false | `NoteEditorView.swift:89,94`; `InsightHubView.swift:13` |
| `commandButtonShows`, `commandButtonX`, `commandButtonY` | true and normalized placement defaults in `CommandButtonSettings` / `FloatingPlacement` | `Command/CommandPalette.swift:363-372`; `Views/FloatingPlacement.swift:1-20` |
| `syncSettings` | encoded `SyncEngine.Saved`; includes picked folder bookmark and sync prefs | `Storage/SyncEngine.swift:23-48,60-82` |
| `splitMemory` | Codable JSON: partners, open-with, saved workspaces | `Views/SplitWorkspace.swift:29-48` |
| `splitWindowStyle`, `splitSnaps`, `splitSpring`, `splitDots`, `splitFloating`, `splitVertical` | raw string/default style, Booleans | `Views/SplitWindows.swift:4-8,112-114,390-395` |
| `plannerMode` | Planner enum raw value; todo default | `Views/PlannerView.swift:5-11`; sidebar sets raw `To-Do` in `ToDoList.swift` |
| `todoShowsDone` | Bool false | `Views/ToDoList.swift:19` |
| `distractionView`, `distractionBubble`, `distractionBubbleCorner`, `distractionPreferredShape` | jar, true, integer 3, auto raw value | `Views/DistractionJar.swift:5-8`; `Views/DistractionBox.swift:12` |
| `flowLook`, `insightSettings` | Codable JSON conforming to `StoredLook` | `Views/FlowStyle.swift:8-9`; `Features/InsightModels.swift:69-70`; persistence helper `Views/Theme/ScreenStyle.swift:362-375` |
| `stickerTab`, `stickerCutsOut`, `stickerCollection` | packs, true, all | `Views/StickerStudioView.swift:30-32` |
| `graphShowsTags`, `graphShowsOrphans` | true, true | `Views/GraphView.swift:6-7` |
| `luxuryConfusionHeatmap`, `retrieveEveryPages`, `smartPDFDarkMode` | false, 5, false | `Views/InsightHubView.swift:13,43-44` |
| `transcriptionMethod` | automatic | `Views/SettingsView.swift:16` |
| `autoBackupFrequency`, `autoBackupKeep`, `lastAutoBackupAt`, `lastBackupAt` | weekly, 5, timestamp 0, timestamp 0 | `Views/BackupView.swift:7,23`; `Storage/LibraryBackup.swift:541-543`; `SidebarView.swift:106-107` |
| `voiceCommandLanguage` | preferred language enum | `Command/CommandPalette.swift:12` |
| `gestureActions` | Codable JSON | `Canvas/GestureSettings.swift:102,107-137` |
| `inkUndoLevels` | integer 200 | `Views/NoteEditorView.swift:417`; `Canvas/CanvasController.swift:141` |
| `predictiveInk` | true unless explicit value exists | `Canvas/PredictiveInkOverlay.swift:13-16` |
| `luxuryGhostMargin` (also Socratic visibility key) and others | additional optional features | `Views/NoteEditorView.swift:94`; values are enumerated where used |
| `organizeDismissed`, Living Notes `acceptedLinks`, `dismissedLinks`, `seenLinks` | sets/dictionary in UserDefaults | `AI/OrganizeAdvisor.swift:26,49`; `Living/LivingNotes.swift:85-126` |
| `pluginEnabled` key and `appLanguage` | `[String]` enabled plugins and language string | `Plugins/PluginStore.swift:18,33`; `App/AppLanguage.swift:41-57` |
| `recentCommands` | String array; recent palette item ids | `Command/CommandCenter.swift:149-200` |
| `lastSync` metadata, keys for AI settings | Various settings in `SyncEngine` / `AISettings`; AI keys stored separately in Keychain | `SyncEngine.swift:23-48`; `AI/AISettings.swift:251` |

This table is a targeted inventory of discovered keys, not a guarantee that every literal/indirect default key in 71k lines is listed. For all keys, see the source-wide `@AppStorage` and `UserDefaults` call sites. Keychain/API secret values are intentionally not enumerated.

## State classification

| State | Classification | Reason |
|---|---|---|
| Notes/folders/collections/index and workspace records | Persistent | Versioned JSON plus note subdirectories |
| Ink, metadata, PDF, images, recordings | Persistent | Note-directory files |
| OCR/search text and thumbnails | Derived persistent cache | Read/rebuilt from source content, can be regenerated |
| `LibraryView.scope`, `shownScope`, `path`, sheet flags | Transient UI | Local state, no persistence declaration in root |
| Sidebar tab/room/pins | Persistent preference | AppStorage values |
| `SidebarView.collapsed` folders, searchText | Transient UI | `@State` values reset with view lifecycle |
| `activeRoom`, tool groups, due metrics, recent notes | Derived | Computed from persisted preferences/data/current time |
| `LibraryStore.unlockedNoteIDs`, unlockedFolderIDs | Session in-memory security state | Cleared when background lock path runs |
| `CommandCenter.isPresented`, prefill, sheet, toast | Transient shared in-memory state | Published singleton properties |
| Theme/appearance/language settings | Persistent preference plus shared observable state | Defaults-backed settings are loaded into singleton |
| Tool palette preset/settings | Persistent preference plus shared observable state | Codable defaults payload |
| Search suggestions / device-specific framework state | Unknown | Not exhaustively audited |

## AI Firewall and privacy boundary

`Folder` and `NoteSummary` contain `hiddenFromAI` / `aiOnDeviceOnly`; store exposes effective access and checks parent folder restrictions (`Models/Library.swift:18-30,41-87,109-140`; `Storage/LibraryStore.swift:694-734`). The codebase instructions further state all note-text AI paths must use `NoteTexts.sources` or `LibraryStore.isHiddenFromAI`; static inspection here did not exhaustively trace every provider call. Treat any AI-path redesign as security-sensitive and verify all callsites before changes. Runtime/network behavior is NOT TESTED.

## Read-only safeguards and open questions

Both stores set read-only on decode failure and refuse writes; this is a preservation design in source, not a tested recovery guarantee (`LibraryStore.swift:1350-1368`; `WorkspaceStore.swift:691-723`). Existing models evolve through versioned Codable files. Runtime tests should cover old-version decoding, interrupted writes, missing PDFs/assets, full storage, backup restore, and read-only error visibility.