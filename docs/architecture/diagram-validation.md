# Mermaid Diagram Validation

## Source preservation

All seven diagrams are kept as editable Mermaid Markdown in `docs/architecture/diagrams/*.md` (one or more fenced `mermaid` blocks each). No diagram exists only as a rendered image.

## What was run

| Check | Tool | Result |
|---|---|---|
| Structural check (fences, `subgraph`/`end`, quotes, brackets, arrows, duplicate node IDs, orphan nodes) | Local Python validator | PASS for all 7 files |
| Real render of every Mermaid block (23 blocks) | `@mermaid-js/mermaid-cli` 12.2.0 via `mmdc`, installed under `/tmp` (not in the repo) | 23/23 rendered to SVG without errors |
| Label survival in the rendered SVG | Text search of the SVG output | Key labels present (e.g. `Graph: tab Tools…`, `unmapped scope…`, `Prefs: sidebarTab…`, `Lower coupling candidates…`, `No persistence identified for Calculator`) |
| Visual layout inspection | Owner/designer | **NOT TESTED** — this session's model cannot view images, so composition, overlap and readability of the rendered output still need a human look |

A successful render proves that Mermaid accepts the syntax; it does not prove that the diagram matches the app. The mapping tables below are that separate evidence.

## Verification convention

`VERIFIED` = node or edge is traceable to the cited source declaration. `INFERRED` = the relationship is a reasonable summary, not a literal call/ownership edge. Runtime is NOT TESTED in all cases.

## 1. Application architecture

| Node / edge | Source | Status |
|---|---|---|
| `InkPadApp` owns/injects `LibraryStore`, `ToolPalette`, `WorkspaceStore` | `App/InkPadApp.swift:4-10` | VERIFIED |
| `InkPadApp` → `LibraryView` | `App/InkPadApp.swift:18-20` | VERIFIED |
| `LibraryView` → `NavigationSplitView` → sidebar + detail | `Views/LibraryView.swift:250-261` | VERIFIED |
| Detail by `LibraryScope` → notes/editor/tool views | `Views/LibraryView.swift:109-169` | VERIFIED |
| `NoteEditorView` → `EditorSession` → `CanvasController` | `Views/NoteEditorView.swift:53,100-106`; `Views/EditorSession.swift:11-31` | VERIFIED |
| `CommandCenter` → `LibraryView` via `navigate(scope)` | `Views/LibraryView.swift:289-292` | VERIFIED |
| `LibraryView` ⇢ `SidebarView.syncTab` | `Views/SidebarView.swift:334,483-493` | VERIFIED (edge is dotted to show it is not containment) |
| Stores → `library.json` / `workspace.json` | `Storage/LibraryStore.swift:58-120`; `Storage/WorkspaceStore.swift:3-47` | VERIFIED |
| Stores → `LibraryBackup` | `Storage/LibraryBackup.swift:25-40` | VERIFIED |
| `ThemeSettings` / `LanguageSettings` → theme background and Arabic lookup | `Views/Theme/Theme.swift:236-277`; `App/AppLanguage.swift:34-63,95-116` | VERIFIED |
| `SettingsView` → `AboutView` → build stamp | `Views/SettingsView.swift:288-307`; `App/InkPadBuild.swift:6-12` | VERIFIED |
| `SyncEngine` → user-picked Files folder | `Storage/SyncEngine.swift:3-48` | VERIFIED |

No inferred node in this diagram.

## 2. UI component hierarchy

| Node / edge | Source | Status |
|---|---|---|
| Shared stores owned by `InkPadApp` | `App/InkPadApp.swift:6-8,28-30` | VERIFIED |
| Stores "observed" by `LibraryView`, `SidebarView`, `NoteEditorView` | `LibraryView.swift:6-7`; `SidebarView.swift:88-89`; `NoteEditorView.swift:7-9` | VERIFIED declarations; propagation through the environment is INFERRED (standard SwiftUI semantics) |
| Sidebar tabs and their sections | `SidebarView.swift:4-21,155-283,507-533,835-953` | VERIFIED |
| `NotesGridView` and `NoteEditorView` are siblings under the detail `NavigationStack` | `LibraryView.swift:148-168` | VERIFIED |
| Notes grid opens a note UUID through navigation | `LibraryView.swift:154`; `NoteNavigation.swift:5-25` | VERIFIED |
| Command launchers (⌘K, floating button, three-finger swipe) present the palette | `LibraryView.swift:275-297`; `Command/CommandPalette.swift:371-478` | VERIFIED |
| `CommandSheet` routes present sheet tools | `LibraryView.swift:294-330`; `Command/CommandCenter.swift:38-72` | VERIFIED |
| Tool rows select a scope or sheet; tool views are installed by the detail | `SidebarView.swift:835-953`; `LibraryView.swift:109-146` | VERIFIED |
| Settings / Themes / Backup sheets | `SidebarView.swift:284-353` | VERIFIED |

## 3. Navigation state machine

| State / edge | Source | Status |
|---|---|---|
| Tabs Now / Notes / Tools persist in `sidebarTab` | `SidebarView.swift:4-21,100,507-533` | VERIFIED |
| Scope → tab sync (Notes/Tools) | `SidebarView.swift:334,483-493` | VERIFIED |
| Unmapped scope keeps the tab (self-loops) | `SidebarView.swift:491-492` (default no-op) | VERIFIED for the no-op; the "stale tab" consequence is INFERRED |
| `scope`/`shownScope`/`path` and the two-step swap | `LibraryView.swift:7-18,178-203,263-273` | VERIFIED |
| Deferred `noteAfterSwitch` open | `LibraryView.swift:199-203` | VERIFIED |
| Graph tab is Tools but detail is the Notes fallback stack | `SidebarView.swift:485-488`; `LibraryView.swift:148-155` | VERIFIED split; visible effect INFERRED / NOT TESTED |
| Room preference affects tool groups and the Lecture tag exception | `SidebarView.swift:43-47,496-505,835-858` | VERIFIED |
| First-run pair: tab `now`, scope `allNotes` | `SidebarView.swift:100`; `LibraryView.swift:8` | VERIFIED defaults; visible mismatch INFERRED / NOT TESTED |
| Relaunch restoration from AppStorage | `@AppStorage` declarations | VERIFIED in source; runtime NOT TESTED |
| Locked note gate | `LibraryView.swift:49-52,65-81,158-165` | VERIFIED |

## 4. User interaction flows (17)

Each flow carries its own evidence line in [user-interaction-flows.md](diagrams/user-interaction-flows.md). Summary:

| Flow | Primary source | Status |
|---|---|---|
| 1 Create a note | `SidebarView.swift:689-710,743-747`; `NotesGridView.swift:896-961` | VERIFIED; runtime NOT TESTED |
| 2 Open an existing note | `LibraryView.swift:46-80`; `NotesGridView.swift:368-420` | VERIFIED; toast strings quoted from source |
| 3 Navigate tabs | `SidebarView.swift:483-493,507-533`; `LibraryView.swift:178-203` | VERIFIED; "stale tab" INFERRED |
| 4 Open a tool | `SidebarView.swift:761-769,934-951`; `CommandCatalog.swift:100-130` | VERIFIED |
| 5 Pin | `SidebarView.swift:121-152,403-410,934-950` | VERIFIED |
| 6 Unpin | `SidebarView.swift:576-584` | VERIFIED |
| 7 Switch rooms | `SidebarView.swift:43-47,496-505,648-670,835-858` | VERIFIED |
| 8 Clear room | `SidebarView.swift:120,588-599,648-670,840-844` | VERIFIED |
| 9 Search and open | `SidebarView.swift:675-687,736-741`; `NotesGridView.swift:47-55,166-177` | VERIFIED |
| 10 Command palette | `LibraryView.swift:275-297`; `CommandPalette.swift:36-127` | VERIFIED |
| 11 Import | `NotesGridView.swift:896-936`; `LibraryStore.swift:824-855` | VERIFIED |
| 12 Edit and save | `EditorSession.swift:437-527`; `LibraryStore.swift:1319-1325` | VERIFIED |
| 13 Today's Note | `SidebarView.swift:749-754`; `LibraryStore.swift:938-948` | VERIFIED |
| 14 Quick Capture | `StudyToolViews.swift:109-160`; `StudyFeatures.swift:66-80` | VERIFIED in source; runtime NOT TESTED |
| 15 Recently edited note | `SidebarView.swift:560-614,756-759` | VERIFIED |
| 16 Pinned destination | `SidebarView.swift:570-575,761-769` | VERIFIED |
| 17 Simple Mode | `InsightHubView.swift:286-297`; `SidebarView.swift:861-863`; `NoteEditorView.swift:1478-1517` | VERIFIED; discoverability INFERRED |

## 5. Data and persistence

| Node | Source | Status |
|---|---|---|
| `LibraryStore` / `WorkspaceStore` owned by the app | `App/InkPadApp.swift:6-8` | VERIFIED |
| `library.json` and note files | `LibraryStore.swift:58-120,1300-1326` | VERIFIED |
| `workspace.json` and deck images | `WorkspaceStore.swift:3-47,329-346,756-786` | VERIFIED |
| `sidebarTab` / `sidebarRoom` / `sidebarPins` defaults | `SidebarView.swift:100-102` | VERIFIED |
| `simpleMode`, `appLanguage`, theme/appearance keys | `SidebarView.swift:108`; `AppLanguage.swift:6-11`; `Theme.swift:238-239`; `Appearance.swift:5-8` | VERIFIED |
| Transient scope / shownScope / path / noteAfterSwitch | `LibraryView.swift:7-18` | VERIFIED |
| `CommandCenter` presented / sheet / toast | `CommandCenter.swift:74-81` | VERIFIED |
| Sidebar collapsed folders / search text | `SidebarView.swift:94,103` | VERIFIED |
| Derived caches (thumbnail, OCR) | `LibraryStore.swift:1237-1299`; `NotesGridView` thumbnails | VERIFIED as derived |
| `EditorSession` → store on autosave | `EditorSession.swift:478-527` | VERIFIED |
| Read-only on decode failure (`isReadOnly`) | `LibraryStore.swift:84,1363-1366`; `WorkspaceStore.swift:38,719-723` | VERIFIED |
| Backup ZIP and safety copies | `LibraryBackup.swift:25-40,138,179-183,227` | VERIFIED; safety copies are created by restore/add, not by ordinary backup |
| `SyncEngine` → stores and Files folder | `SyncEngine.swift:3-48`; `App/InkPadApp.swift:35` | VERIFIED |
| Keychain credentials | `AISettings.swift:251` | VERIFIED |

## 6. Feature dependency map

| Node / edge | Source | Status |
|---|---|---|
| `LibraryView` routing → `SidebarView`, editor, tools | `LibraryView.swift:109-169,250-273` | VERIFIED |
| `SidebarView` → `LibraryScope`, stores, `CommandCenter` | `SidebarView.swift:88-91,761-769` | VERIFIED |
| `LibraryView` → `CommandCenter` (installs callbacks) | `LibraryView.swift:289-292` | VERIFIED |
| `CommandCenter` → tool views | `CommandCenter.swift:183-189`; `LibraryView.swift:290-291` | INFERRED (indirect via scope/note callbacks) |
| `NoteEditorView` → stores, `EditorSession`, `ToolPalette` | `NoteEditorView.swift:7-9,14,53` | VERIFIED |
| `EditorSession` → `CanvasController`, `LibraryStore` | `EditorSession.swift:28,58,509` | VERIFIED |
| `WorkspaceStore` → `WorkspaceFile` | `WorkspaceStore.swift:756-786`; `Models/Workspace.swift:158-190` | VERIFIED |
| Stores → `LibraryBackup` | `LibraryBackup.swift:25-40` | VERIFIED |
| `SyncEngine` → stores | `SyncEngine.swift:34-47`; `App/InkPadApp.swift:35` | VERIFIED |
| Localization / theme → all views | `InkPadApp.swift:22-27`; `AppLanguage.swift:69-78`; `Theme.swift:279-282` | VERIFIED |
| AI Firewall → AI providers | `LibraryStore.swift:694-734`; `AI/AISettings.swift` | VERIFIED access check; provider call sites not exhaustively traced → INFERRED edge |
| Lower-coupling group | `CalculatorView.swift`; `RemindersView.swift`; `PluginsView.swift`; `BookmarksView.swift` | INFERRED (candidate, not measured) |
| Reminders → EventKit | `Reminders/RemindersView.swift`; `Reminders/ReminderCenter.swift` | VERIFIED |
| Bookmarks → `WorkspaceStore` | `WorkspaceStore.swift:206-218`; `BookmarksView.swift:4+` | VERIFIED |
| Calculator has no identified persistence | `CalculatorView.swift` (no store use found) | INFERRED from absence; a deeper audit could find caches |

## 7. Responsive iPad layout

| Node | Source | Status |
|---|---|---|
| iPad-only, portrait and landscape | `InkPad.swiftpm/Package.swift` (`supportedDeviceFamilies`, `supportedInterfaceOrientations`) | VERIFIED |
| `NavigationSplitView` with `detailOnly` when a note path is open | `LibraryView.swift:221-224,250-261` | VERIFIED |
| Adaptive notes grid / LazyVGrid screens | `NotesGridView.swift:297-308` and others | VERIFIED |
| Editor canvas LTR in Arabic | `NoteEditorView.swift:550-552` | VERIFIED |
| Toolbar edge docking and vertical layout | `DrawingToolbar.swift:9-62`; `ToolbarPlacement.swift:37-132` | VERIFIED |
| App-wide RTL for Arabic | `InkPadApp.swift:23-26`; `AppLanguage.swift:24-26,48-53` | VERIFIED |
| MeshGradient Glass with iOS 18 guard and fallback | `Theme.swift:352-384` | VERIFIED |
| Material surfaces | `CommandPalette.swift:52,490`; `NoteEditorView.swift:54` | VERIFIED |
| Reduced Motion in scenery | `Views/Theme/Scenery.swift:38` | VERIFIED |
| Native Liquid Glass `.glassEffect()` | Source-wide search found none | NOT IMPLEMENTED |
| Stage Manager, Dynamic Type, VoiceOver, pointer, Arabic expansion, Pencil feel | No runtime | NOT TESTED |

## Inferred relationships (collected)

- The "stale tab" consequence of the no-op `syncTab` default.
- The visible mismatch between the Now tab and the All Notes detail on first run.
- The visible effect of the Graph tab/detail split.
- Environment propagation of stores (declarations are verified; propagation is standard SwiftUI).
- `CommandCenter → tool views` and `AI Firewall → provider` edges (indirect).
- The lower-coupling candidate group.
- Calculator's lack of persistence (absence of evidence).
- All UX impact judgments in [ux-assessment.md](ux-assessment.md).

## Remaining owner action

The rendered SVGs need a human/designer look for layout quality (this session cannot view images). The diagrams were rendered to `/tmp/mermaid-check/out/` only for validation; no rendered artifact is part of the repository.