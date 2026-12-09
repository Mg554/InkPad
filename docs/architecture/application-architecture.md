# Application Architecture

## Executive view

InkPad is an iPad-only Swift Playgrounds package using SwiftUI with UIKit/PencilKit/PDFKit integration. `InkPadApp` creates the shared library, tool-palette, and workspace stores, then injects them into `LibraryView`. `LibraryView` owns the root `NavigationSplitView`, current library scope, the active detail section and note stack; `SidebarView` presents persisted Now / Notes / Tools tabs while the detail maps `LibraryScope` to library pages or individual tool views. The handwritten-note editor is a `NoteEditorView` backed by `EditorSession` and `CanvasController`.

## App composition

| Claim | Evidence | Status |
|---|---|---|
| `InkPadApp` is the SwiftUI app entry and owns the shared `LibraryStore`, `ToolPalette`, `WorkspaceStore`. | `InkPad.swiftpm/App/InkPadApp.swift:4-10` | VERIFIED |
| Root `LibraryView` receives locale, layout direction, theme tint/font, appearance, and the three environment objects. | `App/InkPadApp.swift:18-32` | VERIFIED |
| Startup begins sync, schedules a sync and automatic backup; background transition locks unlocked notes and flushes indexes/workspace. | `App/InkPadApp.swift:33-54` | VERIFIED; runtime NOT TESTED |
| Spotlight activity opens notes through `CommandCenter`. | `App/InkPadApp.swift:56-62` | VERIFIED; runtime NOT TESTED |
| `LibraryView` embeds `SidebarView` and the selected detail in a `NavigationSplitView`. | `Views/LibraryView.swift:250-261` | VERIFIED |
| The sidebar's three tab choices are persisted via `@AppStorage("sidebarTab")`; default is `now`. | `Views/SidebarView.swift:100-102,119` | VERIFIED in code; actual relaunch NOT TESTED |
| App build stamp is a static value (`4 · 4 Dec 2026`) shown in About independently of bundle version/build. | `App/InkPadBuild.swift:3-12`; `Views/SettingsView.swift:288-307` | VERIFIED |

## Navigation root and tool destinations

`LibraryView.section(of:)` classifies each scope, `detail` maps it to a SwiftUI page, and the Notes default branch creates a `NavigationStack(path: $path)` with UUID destinations for Markdown and handwritten notes (`Views/LibraryView.swift:83-169`). Tools include nested stacks where needed. On scope change, `switchSection()` clears the note path and, when crossing section identities, temporarily removes the prior stack before installing the next to avoid a code-commented SwiftUI path-type mismatch (`Views/LibraryView.swift:178-203,263-273`). This workaround is source evidence, not proof of device stability.

| Scope | Main destination | Evidence | Status |
|---|---|---|---|
| `allNotes`, `unfiled`, `folder`, `tag`, `favorites`, collections | `NotesGridView`; note destination is `MarkdownNoteView` or `NoteEditorView` | `LibraryView.swift:148-168` | VERIFIED mapping; runtime NOT TESTED |
| `planner`, `expenses`, `mindMaps`, `slides`, `study`, `aiChat`, `calculator`, `plugins`, `flowmodoro`, `reminders`, `pdfTools`, `gps`, `insights`, `boards`, `bookmarks`, `web`, `meetings`, `canvas` | Dedicated feature view | `LibraryView.swift:109-146` | VERIFIED mapping; feature workflows NOT TESTED |
| `graph` | `GraphView` within the Notes fallback stack | `LibraryView.swift:148-155` | VERIFIED mapping; semantic tab classification is Tools via `SidebarView.syncTab` |
| Distraction Box, Focus Garden, Quick Capture, Today Dashboard | `CommandSheet` modal destination | `LibraryView.swift:294-330`; `CommandCenter.swift:38-72` | VERIFIED mapping; runtime NOT TESTED |

The `LibraryScope` enum is in `Models/Library.swift:276-325`. It contains no `today`, `quickCapture`, or `distractions` scope: those are sheet actions. The enum comments define semantic intent for major destinations. Current sidebar `pinnableScopes()` supports folder, tag indirectly through `PinnedDestination.from`, collections and a selected scope list (`SidebarView.swift:55-84,143-152`); it does not offer every scope (for example `.builtIn`).

## Editor subsystem

`NoteEditorView` receives environment `LibraryStore`, `ToolPalette`, and `WorkspaceStore`; it owns `EditorSession`, notebook and split controllers and many transient presentation flags (`Views/NoteEditorView.swift:6-100`). It composes the canvas, optional notebook column, optional page sidebar, floating controls and many sheets (`NoteEditorView.swift:106-429,469-599`). `DrawingToolbar` binds to the active canvas/controller and global palette, and persists collapse state (`Views/DrawingToolbar.swift:9-60`). Toolbar placement is calculated as edge plus alignment (`Views/ToolbarPlacement.swift:5-132`); `NoteEditorView` persists edge/alignment/hidden status with AppStorage (`NoteEditorView.swift:19-30`).

`EditorSession` loads note content through `LibraryStore`, wires canvas edits to delayed autosave, then saves drawing and metadata through `LibraryStore.saveContent` (`Views/EditorSession.swift:54-75,437-453,478-527`). The page navigator controls current page and page sidebar; page sidebar supports page selection, insertion, deletion and reordering (`Views/PageNavigator.swift:4-42,47-70`; editor passes callbacks at `NoteEditorView.swift:115-128`). Runtime persistence, editing feel, PDF annotations and import/export are NOT TESTED here.

## Data, services, localization

- `LibraryStore` owns notes/folders, text index and related file I/O under `Documents/InkPad/` (`Storage/LibraryStore.swift:58-120`; `LibraryStore.swift:1300-1310`).
- `WorkspaceStore` owns planner and feature data in `workspace.json` plus deck image directories (`Storage/WorkspaceStore.swift:3-47`).
- `CommandCenter` is a shared router for palette actions, sheets, navigation closures, pending opens and toasts (`Command/CommandCenter.swift:38-200`).
- `SyncEngine` uses a user-picked Files folder and UserDefaults `syncSettings`; actual sync is NOT TESTED (`Storage/SyncEngine.swift:3-48`).
- Localization sets an environment Locale and layout direction, then installs a `Bundle.main` lookup hook for Arabic; UIKit nav/search semantic direction is forced accordingly (`App/InkPadApp.swift:23-26`; `App/AppLanguage.swift:4-63,80-115`).
- Theme settings are a shared observable object; recipe and saved looks persist in UserDefaults (`Views/Theme/Theme.swift:236-277`).

## Build and UI visual language

Package target is iOS 17 and `.iOSApplication`; orientations include portrait and both landscape directions, plus upside-down on iPad (`InkPad.swiftpm/Package.swift`). Theme supports a generated Glass backdrop using `MeshGradient` on iOS 18+ with a linear-gradient fallback, plus `.regularMaterial`/`.ultraThinMaterial` surfaces. A repository search found no `.glassEffect()` or `GlassEffectContainer` API; the app's “Glass” feature is custom background blending and material cards, not the native Liquid Glass API (`Views/Theme/Theme.swift:326-409`, `Views/Theme/ScreenStyle.swift:45-79`, `Command/CommandPalette.swift:52,490`). Adaptive grids exist; explicit size-class or Dynamic Type scaling policies were not found in the targeted search. Runtime layout support is NOT TESTED.

## Architectural risks

1. Sidebar and workspace routing share `LibraryScope`, `scope`, `shownScope`, `path`, and a deferred note id; navigation changes need tests that cross section types and open notes from all routes (`LibraryView.swift:15-18,46-62,178-203`).
2. Sidebar room visibility, auto-sync and pins are embedded in one large 953-line view, alongside persistence and actions (`SidebarView.swift`).
3. Editor is a 2,253-line view with numerous state flags, modifiers and sheet destinations; `EditorSession` and `CanvasController` own much of the actual edit/save lifecycle. Redesigning UI independently of these state boundaries risks breaking persistence or modal routing.
4. Store and feature types are compiled in one package target. Feature separation is primarily file/module convention rather than separate SwiftPM modules (`Package.swift`).
5. Global `CommandCenter.shared`, `ThemeSettings.shared`, `LanguageSettings.shared`, `SyncEngine.shared`, `FocusSession.shared` and `LivingNotes.shared` cross feature boundaries; changes to their contracts can affect many screens.

See the [dependency diagram](diagrams/feature-dependency-map.md) and [known limitations](known-limitations.md).