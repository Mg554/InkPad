# Component Inventory

Statuses describe source evidence, not runtime quality. A `VERIFIED` row means the component or route exists in code; it does not assert successful execution on iPad. Runtime behavior remains **NOT TESTED** throughout this discovery.

| Component | Source file | Responsibility | State | Dependencies | Persistence | Status |
|---|---|---|---|---|---|---|
| App entry | `InkPad.swiftpm/App/InkPadApp.swift:4-65` | Build root, shared stores, locale/theme, lifecycle hooks | App-level `@StateObject`, `@ObservedObject`, `@AppStorage` | `LibraryView`, `SyncEngine`, store classes | Library/workspace stores and settings | VERIFIED; runtime NOT TESTED |
| Navigation root | `InkPad.swiftpm/Views/LibraryView.swift:5-433` | Scope, detail, note stack, split view, sheets and global overlays | `scope`, `shownScope`, `path`, visibility, deferred note | `SidebarView`, `CommandCenter`, note navigation, stores | Scope/path transient | VERIFIED; navigation stability NOT TESTED |
| Sidebar root | `InkPad.swiftpm/Views/SidebarView.swift:87-953` | Now / Notes / Tools tabs, settings buttons and scope routing | `@Binding scope`, `@AppStorage` tab/room/pins/simple mode, local sheets | LibraryStore, WorkspaceStore, CommandCenter, NoteNavigation | Sidebar keys and local app prefs | VERIFIED; runtime NOT TESTED |
| Sidebar tab bar | `SidebarView.swift:507-533` | Three selectable tabs, symbol + translated label | Derived selected `tab`; write `tabRaw` | SidebarView, AppStorage | `sidebarTab` | VERIFIED; keyboard/VoiceOver NOT TESTED |
| Now search | `SidebarView.swift:675-687,736-741` | Opens command palette with prefilled query | local `searchText`; global prefill/presentation | `CommandCenter` | Transient | VERIFIED source; search UX NOT TESTED |
| Now quick actions | `SidebarView.swift:689-710,743-754` | New note, Today's Note, Quick Capture, New Task | store writes; scope/navigation; command sheet | LibraryStore, WorkspaceStore, CommandCenter, LibraryView | Created content persists via stores | VERIFIED route; runtime NOT TESTED |
| Now pins | `SidebarView.swift:121-152,570-585` | Opens destinations and supports contextual unpin | pins raw JSON; derived resolvable destinations | `LibraryScope`, LibraryStore, CommandCenter | `sidebarPins` | VERIFIED; discoverability NOT TESTED |
| Now Continue / Today | `SidebarView.swift:537-647` | Recent three notes, metrics, due tasks/cards/distractions, empty copy | derived from stores and current date | LibraryStore, WorkspaceStore, DistractionBox sheet | Sources persist elsewhere | VERIFIED calculations; freshness/runtime NOT TESTED |
| Now rooms | `SidebarView.swift:648-670` | Select Study/Lecture/Create or clear to All Rooms | `roomID` | tool group selection and tag visibility | `sidebarRoom` | VERIFIED; room UX NOT TESTED |
| Notes tab | `SidebarView.swift:164-278` | All Notes, Unfiled, Favorites, favorite-note shortcuts, capture, daily note, trash, To-Do, saved workspaces, collections, tags, folders | `scope`, folder collapse and sheet state; stores | LibraryStore, WorkspaceStore, NoteNavigation, CommandCenter | `library.json`, workspace and prefs | VERIFIED; runtime NOT TESTED |
| To-Do sidebar section | `InkPad.swiftpm/Views/ToDoList.swift:380-432` | Shows up to seven incomplete due/undated tasks, quick add, All Tasks | local text draft; WorkspaceStore tasks; binds scope | WorkspaceStore, PlannerView | workspace.json; plannerMode set | VERIFIED; runtime NOT TESTED |
| Saved workspaces section | `InkPad.swiftpm/Views/SplitWorkspace.swift:378-430` | Reopens saved note/PDF pairs, contextual delete | `SplitMemory.shared` | LibraryStore, CommandCenter, split workspace | `splitMemory` JSON in defaults | VERIFIED; runtime NOT TESTED |
| Smart Collections | `SidebarView.swift:218-251`; `Storage/LibraryStore.swift:413-430` | Built-in and custom-rule list; create/edit/delete custom collection | store collections, scope | LibraryStore, `CollectionEditor` | library.json | VERIFIED source; rule correctness NOT TESTED |
| Tags | `SidebarView.swift:253-260,496-498` | Select tag; hidden only under Lecture room | `scope`, activeRoom | LibraryStore tag index | derived from note tags/text | VERIFIED; hidden-state discoverability issue |
| Folder tree | `SidebarView.swift:262-278,355-467,500-505` | Folder selection, expand/collapse, create, pin, rename, color, AI access, lock, delete | store folders plus transient collapsed IDs | LibraryStore, Face ID/passcode, AI access menu | library.json; collapsed IDs transient | VERIFIED source; runtime NOT TESTED |
| Tools tab | `SidebarView.swift:835-953` | Room chips and grouped destinations | activeRoom, simpleMode | LibraryScope, CommandCenter | sidebarRoom and simpleMode | VERIFIED; runtime NOT TESTED |
| Settings/Theme/Backup/Recently Deleted | `SidebarView.swift:284-353`; `Views/SettingsView.swift:1-100,288-337` | Toolbar opens backup/theme/settings; sheets and About build stamp | local sheet flags; settings globals | LibraryStore, WorkspaceStore, ThemeSettings, LanguageSettings | multiple keys, backups/files | VERIFIED mapping; runtime NOT TESTED |
| Command palette | `InkPad.swiftpm/Command/CommandPalette.swift:6-362` | Searchable command actions | CommandCenter state, voice language, local query/filter | CommandCatalog, CommandParser, stores | recent IDs and voice settings | VERIFIED source; all command behavior NOT TESTED |
| Palette launchers | `CommandPalette.swift:371-432`; `LibraryView.swift:275-297` | Floating command button, ⌘K and three-finger swipe | presentation state; floating placement | CommandCenter, SwiftUI/UIKit gesture | placement keys; visibility key | VERIFIED code; interaction NOT TESTED |
| Main notes workspace | `InkPad.swiftpm/Views/NotesGridView.swift:4-996` | List/grid/tree/shelf/timeline, search, create/import, selection and context menus | scoped notes, search/selection/sort/layout | LibraryStore, WorkspaceStore, navigation, AI, export | note data, sort/layout defaults | VERIFIED route; runtime NOT TESTED |
| Note cards and context | `NotesGridView.swift:368-616` | Open, drag, context actions for pin/favorite/lock/tag/move/study/export/delete etc. | local selection and confirmation state | LibraryStore, CommandCenter, NoteLock | library/workspace | VERIFIED source; gesture behavior NOT TESTED |
| Note editor | `InkPad.swiftpm/Views/NoteEditorView.swift:6-2253` | Canvas, toolbars, page management, metadata, PDF, audio, study and editing sheets | EditorSession/CanvasController plus local state and stored prefs | LibraryStore, ToolPalette, WorkspaceStore and many feature services | note files, workspace, numerous preferences | VERIFIED composition; runtime NOT TESTED |
| Editor session | `InkPad.swiftpm/Views/EditorSession.swift:11-529` | Load, track, transform and save note content; delayed autosave | `@Published` metadata/snapshot/generation; controller objects | LibraryStore, CanvasController, AudioController | note files via store | VERIFIED code; crash recovery NOT TESTED |
| Drawing toolbar | `InkPad.swiftpm/Views/DrawingToolbar.swift:9-1113` | Pen/tool selection, color/width, undo/redo, insertion, text formatting and toolbar customization | shared ToolPalette, CanvasController, toolbar local state | PencilKit canvas, AI rewrite, handwriting settings | palette settings, collapsed/placement prefs | VERIFIED source; pencil behavior NOT TESTED |
| Page navigation/sidebar/minimap | `InkPad.swiftpm/Views/PageNavigator.swift:4-363`; `PageMinimapView.swift:7-139`; `PageManagementViews.swift:156-192` | Page jump, thumbnails, insert/delete/reorder, page tabs and overview | canvas current page, session snapshot, local selections | EditorSession, CanvasController, renderers | NoteMetadata page order/bookmarks/locks | VERIFIED source; gestures/rendering NOT TESTED |
| Study with AI | `InkPad.swiftpm/Views/StudyView.swift:6-561`; `Views/StudyChatView.swift` | Note-grounded study chat, cards, quizzes, summaries and related study workflows | local route/input + WorkspaceStore and AI settings | AI services, NoteTexts, AI Firewall, LibraryStore, WorkspaceStore | study chats/cards/quizzes in workspace.json | VERIFIED implementation entry; generation/runtime NOT TESTED |
| Knowledge GPS | `Views/KnowledgeGPSViews.swift:1-918`; `Models/KnowledgeMap.swift` | Learning maps and progress | view state + WorkspaceStore | study/notes; optional AI | workspace.json | VERIFIED entry; workflow NOT TESTED |
| Boards | `Views/BoardView.swift:1-326`; `Models/Workspace.swift:196-271` | User-saved table/cards/kanban views over notes | WorkspaceStore specs, LibraryStore data | note properties and collections | workspace.json | VERIFIED entry; view semantics NOT TESTED |
| InkPad Insights | `Views/InsightHubView.swift:1-715`; `Features/InsightModels.swift` | Insight tools and study toolkit | local settings/state, WorkspaceStore, LibraryStore | AISettings, derived index, settings | `insightSettings`, selected AppStorage | VERIFIED entry; data correctness NOT TESTED |
| Mind Maps | `Views/MindMapView.swift:1-518`; `Models/Workspace.swift` | List/edit maps | WorkspaceStore and route | map models, note references | workspace.json | VERIFIED entry; runtime NOT TESTED |
| Slides | `Views/SlideDecksView.swift:1-106`; `Views/SlideDeckView.swift`; `Slides/` | Create/manage decks, present/export | WorkspaceStore, local path | Slide generation, note content, renderers | workspace.json and `decks/<id>` | VERIFIED entry; export NOT TESTED |
| Infinite Canvas | `Views/InfiniteCanvasView.swift:1-490`; `Models/InfiniteCanvas.swift` | Pannable layered board with card content | WorkspaceStore and local canvas selection | LibraryStore, canvas models, drag/drop, renderers | workspace.json | VERIFIED entry; interaction NOT TESTED |
| Graph | `Views/GraphView.swift:1-656`; AI/SemanticSearch + LibraryStore | Note-link graph and optional tag nodes | local graph options, app storage | text links/tags, notes | settings keys; note source data | VERIFIED entry; performance NOT TESTED |
| PDF Tools | `InkPad.swiftpm/PDFTools/PDFToolsView.swift:1-615` | PDF operations; originals intended to remain unchanged per source doc | local selection/sheets | PDFKit, PDFToolKit, LibraryStore | outputs create notes/files | VERIFIED entry; operations NOT TESTED |
| Web Research | `Views/WebResearchView.swift:1-174` | Browse, clip to text note with source URL | WebView bridge/state | WebKit and LibraryStore | note.md/library | VERIFIED entry; web/network behavior NOT TESTED |
| Meeting Notes | `Views/MeetingNotesView.swift:1-160` | Record/transcribe, create summary note/tasks | audio state and stores | Speech, AudioController, AI Firewall, workspace | audio files, notes and workspace tasks | VERIFIED entry; permissions/audio NOT TESTED |
| Planner | `Views/PlannerView.swift:1-615`; `Views/ToDoList.swift` | Task modes, list/calendar/board/etc. | WorkspaceStore, `plannerMode` | Store, reminders/review scheduling | workspace.json and plannerMode | VERIFIED entry; runtime NOT TESTED |
| Flowmodoro | `Views/FlowmodoroView.swift:1-436`; `Models/Flowmodoro.swift` | Focus timer, tasks/history and earned breaks | WorkspaceStore, FocusSession | audio/flow theme/garden | workspace.json, flowLook | VERIFIED entry; notification feature has known limitation |
| Distraction Box | `Views/DistractionJar.swift:84-190`; `Views/DistractionBox.swift:6-150` | Capture/organize waiting thoughts | WorkspaceStore, voice state, AppStorage prefs | Focus and command palette | workspace.json plus prefs | VERIFIED entry; runtime NOT TESTED |
| Focus Garden | `Views/GardenScene.swift:49-161`; `Views/FocusGarden.swift` | Garden and break activities | WorkspaceStore and garden view state | Flowmodoro sessions, scene/renderers | workspace models and settings | VERIFIED entry; visual/performance NOT TESTED |
| AI Chat | `InkPad.swiftpm/Views/AIChatView.swift:1-275` | General non-note chat with configured AI service | WorkspaceStore, AI settings | AI providers | workspace.json; credentials separately in Keychain | VERIFIED entry; provider/runtime NOT TESTED |
| Reminders | `InkPad.swiftpm/Reminders/RemindersView.swift:1-397` | View/edit Apple Reminders | EventKit center and view state | iOS Reminders permission, LibraryStore | external Apple Reminders database | VERIFIED entry; permission/device NOT TESTED |
| Expenses | `Views/ExpensesView.swift:1-576`; `Models/Workspace.swift:112-157` | Budget and expense ledger | WorkspaceStore | category/currency formatting | workspace.json | VERIFIED entry; calculations NOT TESTED |
| Bookmarks | `Views/BookmarksView.swift:1-123`; `Models/Library.swift:246-274` | Jump to notes, pages, saved searches and titles | WorkspaceStore | LibraryView/CommandCenter | workspace.json | VERIFIED entry; broken-target behavior NOT TESTED |
| Calculator | `Views/CalculatorView.swift:1-328`; `Calculator/MathExpression.swift` | Pencil equation and scientific calculator | local canvas/calculator state | MathExpression, PencilKit | No persistent calculation history found | VERIFIED entry; math/runtime NOT TESTED |
| Plugins | `Views/PluginsView.swift:1-89`; `Plugins/PluginStore.swift` | Enable supported integrations | PluginStore | external app/service integrations | enabled plugin IDs in defaults | VERIFIED entry; integration behavior NOT TESTED |
| `QuickCaptureSheet` | `Views/StudyToolViews.swift:109+` | One-tap capture into daily note | sheet-local draft and stores | LibraryStore, WorkspaceStore | daily note persisted in library | VERIFIED entry; runtime NOT TESTED |
| `TodayDashboard` | `Views/TodayDashboard.swift:6-119` | Up Next, due cards, marginalia and five recent notes | local recent IDs; WorkspaceStore/LibraryStore | CommandCenter sheet | derived; data persisted elsewhere | VERIFIED entry; not a sidebar Now section |
| `LibraryStore` | `Storage/LibraryStore.swift:73-120,270-300,694-734` | Owns library model access, file boundaries and AI access | MainActor observable object | file manager, notes, models, backup/index | Documents/InkPad | VERIFIED source; migration/recovery NOT TESTED |
| `WorkspaceStore` | `Storage/WorkspaceStore.swift:8-47,662-794` | Owns planning/study/focus/tool models | MainActor observable object | models, serialization, write queue | workspace.json | VERIFIED source; migration/recovery NOT TESTED |
| Localization | `InkPad.swiftpm/App/AppLanguage.swift:4-115`; `App/Arabic/Arabic*.swift` | Translate SwiftUI literal lookup and set RTL | shared LanguageSettings/Localizer | Bundle runtime subclass and Arabic table fragments | `appLanguage` | VERIFIED mechanism; all string coverage/rendering NOT TESTED |
| Build stamp/About | `App/InkPadBuild.swift:3-12`; `Views/SettingsView.swift:288-337` | Display build identity | static constants + bundle metadata | Settings navigation | source/package config | VERIFIED |

## Unfinished / placeholder / availability notes

- `ProView` is explicitly described as future plans with payments deferred (`Views/SettingsView.swift:339+`); it is not evidence that paid features or payments exist.
- `InkPadBuild.number` and `day` are manually maintained static values; no automatic build-stamp generation was found (`App/InkPadBuild.swift:6-11`).
- Some feature behaviors depend on permissions, connected AI providers, Files folder bookmarks, Reminders, speech recognition, or supported iOS version. Static View presence is not runtime proof.
- Flowmodoro's break-end system notification was intentionally removed because UserNotifications crashes in Swift Playgrounds per project instructions; installed-app restoration remains an open thread. This is documented project context, not re-tested in this session.
- No native `.glassEffect()` usage was found. Custom GlassBlend and material surfaces exist, which are not equivalent to native Liquid Glass.

## `LibraryScope` inventory

Defined in `InkPad.swiftpm/Models/Library.swift:276-325`: `allNotes`, `unfiled`, `folder(UUID)`, `planner`, `expenses`, `mindMaps`, `slides`, `study`, `aiChat`, `calculator`, `plugins`, `flowmodoro`, `reminders`, `tag(String)`, `graph`, `pdfTools`, `gps`, `insights`, `boards`, `bookmarks`, `web`, `meetings`, `canvas`, `favorites`, `builtIn(BuiltInCollection)`, `collection(UUID)`.

No enum case can be declared orphaned from this pass: many routes come from CommandCatalog, note-context actions, deep links, or app workflows in addition to the sidebar. The sidebar exposes every tool case through the Tools tab rows or Focus group buttons, and every library case through the Notes tab (`SidebarView.swift:164-278,835-953`). `TodayDashboard`, `QuickCapture`, Distraction Box and Focus Garden are `CommandSheet` destinations rather than `LibraryScope` cases (`CommandCenter.swift:38-72`). Every route still needs runtime verification.

## Complete UI Element Registry

Scope: this registry covers the global overlays and launchers, sidebar chrome and its three tabs, the notes workspace, the editor's top bar, the drawing toolbar, the command palette and the command sheets. It does not enumerate every control inside each of the 20 tool destination views; those are registered at tool level in [feature-registry.md](feature-registry.md). Interactive vs decorative icons are distinguished in each row.

Notation:

- **L** = SwiftUI string literal (localizable through the `Bundle.main` hook; the exact Arabic table key is not audited here). **V** = verbatim `String` or `Text(verbatim:)` (not localized). **T** = explicit `tr`/`trMessage`. **A** = accessibility label literal (same lookup path; not audited). **–** = no user-visible text.
- Interactions: `tap`, `LP` = long-press context menu, `RC` = right-click (same menu), `drag`, `swipe`, `keys`. No pointer-hover API was found in the inspected code, so hover is not listed.
- Status is source evidence only; runtime behavior is **NOT TESTED** throughout.

### A. Global overlays and launchers

| Element (label · SF Symbol) | Parent / location | Action → destination | Interactions | Visibility / enabled | Empty / error | A11y | Shortcut | Arabic / RTL | Source | Status |
|---|---|---|---|---|---|---|---|---|---|---|
| Floating command button · `command` | `LibraryView` overlay, floating | Opens the command palette (`CommandCenter.show()`) | `tap`; `drag` moves it, persisted as a screen fraction | Hidden while the palette is presented; shown when `commandButtonShows` | – | Label `Command Anywhere`, hint `Drag to move it`, trait button | ⌘K also opens | A | `Command/CommandPalette.swift:371-397`; `Views/LibraryView.swift:282`; `Views/FloatingPlacement.swift:6-54` | VERIFIED source; runtime NOT TESTED |
| Command palette panel | `LibraryView` overlay | Type, handwrite or speak a command, search or destination; pick a row | `tap` rows; keys ↑ ↓ Esc Return; scrim tap closes | Shown while `CommandCenter.isPresented` | Empty-result rendering not inspected in this pass | Field focused after 0.35 s; full a11y not audited | ↑ ↓ Esc Return | Placeholder is a bilingual literal | `Command/CommandPalette.swift:36-127`; `Views/LibraryView.swift:284-288` | VERIFIED source; runtime NOT TESTED |
| Command toast | `LibraryView` bottom overlay | Shows `CommandCenter.toast` for 2.8 s | – | While `toast != nil` | – | No announcement verified | – | L | `Command/CommandPalette.swift:481-497`; `Command/CommandCenter.swift:200-208` | VERIFIED; a11y NOT TESTED |
| Focus pill | Bottom overlay | Opens the focus screen? (action not inspected in this pass) | Not inspected | While a focus session runs, no editor open and focus screen closed | – | Not inspected | – | – | `Views/LibraryView.swift:366-372`; `Views/FocusMode.swift:579+` | UNKNOWN action; presence VERIFIED |
| Organize banner | Bottom overlay | Suggests organizing (actions not inspected) | Not inspected | While suggestions are pending and no editor is open | – | Not inspected | – | – | `Views/LibraryView.swift:359-365`; `AI/OrganizeAdvisor.swift:242` | UNKNOWN action; presence VERIFIED |
| Catch bubble | Overlay while focusing | Catch a distraction (opens the catch sheet? not inspected) | Not inspected | Timer working, catch preference on, focus screen closed | – | Not inspected | – | – | `Views/LibraryView.swift:396-413`; `Views/DistractionJar.swift:951+` | UNKNOWN action; presence VERIFIED |
| Garden growth toast | Top overlay | Transient plant-growth message | – | While a toast exists | – | Not inspected | – | – | `Views/LibraryView.swift:414-420`; `Views/GardenScene.swift:556+` | VERIFIED presence |
| Focus screen | Full-screen cover | Focus HUD while focusing | Not inspected | While `CommandCenter.showsFocusScreen` | – | Not inspected | – | – | `Views/LibraryView.swift:373-377`; `Views/FocusMode.swift:416+` | VERIFIED presentation |

### B. Sidebar chrome

| Element (label · SF Symbol) | Parent / location | Action → destination | Interactions | Visibility / enabled | Empty / error | A11y | Shortcut | Arabic / RTL | Source | Status |
|---|---|---|---|---|---|---|---|---|---|---|
| Now tab · `sparkles` | Sidebar tab bar | Selects the Now pane | `tap` | Always | – | Label `tr(Now)` | – | T (`Now => الآن`) | `Views/SidebarView.swift:4-21,507-533` | VERIFIED; relaunch NOT TESTED |
| Notes tab · `tray.full` | Sidebar tab bar | Selects the Notes pane | `tap` | Always | – | Label `tr(Notes)` | – | T (`Notes => الملاحظات`) | same | VERIFIED; relaunch NOT TESTED |
| Tools tab · `square.grid.2x2` | Sidebar tab bar | Selects the Tools pane | `tap` | Always | – | Label `tr(Tools)` | – | T (`Tools => الأدوات`) | same | VERIFIED; relaunch NOT TESTED |
| Backup · `externaldrive.badge.icloud` / `externaldrive.badge.exclamationmark` | Sidebar toolbar, trailing | Opens `BackupView` sheet | `tap` | Always; icon turns orange when a backup is overdue | – | Label `Backup` | – | L | `SidebarView.swift:286-294,110-113,311-313` | VERIFIED source |
| Themes · `paintbrush` | Sidebar toolbar | Opens `ThemeView` sheet; applies a chosen theme on dismiss | `tap` | Always | – | Label `Themes` | – | L | `SidebarView.swift:295-301,314-321` | VERIFIED source |
| Settings · `gearshape` | Sidebar toolbar | Opens `SettingsView` sheet | `tap` | Always | – | Label `Settings` | ⌘, | L | `SidebarView.swift:302-310,322-324` | VERIFIED source |

### C. Now tab

| Element (label · SF Symbol) | Parent / location | Action → destination | Interactions | Visibility / enabled | Empty / error | A11y | Shortcut | Arabic / RTL | Source | Status |
|---|---|---|---|---|---|---|---|---|---|---|
| Search field · `magnifyingglass` + `⌘K` hint | Now, first section | Submit trims the query, sets `CommandCenter.prefill`, opens the palette | `tap`, keys, Return | Always | Empty query returns without action | Placeholder only; no label inspected | ⌘K hint (palette opens by shortcut, not this field) | T placeholder | `SidebarView.swift:675-687,736-741` | VERIFIED source |
| New Note · `square.and.pencil` | Now quick actions, 2×2 grid | Creates a lined note in no folder, switches to Notes, opens it | `tap` | Always | Creation failure silently returns | Label `tr` | – | T (`New Note` key not exact; see limitations) | `SidebarView.swift:689-710,743-747` | VERIFIED source |
| Today's Note · `calendar.badge.clock` | Now quick actions | Opens or creates the ISO-dated daily note with due tasks, switches to Notes | `tap` | Always | Returns if creation fails | Label `tr` | – | T | `SidebarView.swift:689-710,749-754`; `Storage/LibraryStore.swift:938-948` | VERIFIED source |
| Quick Capture · `bolt.badge.clock` | Now quick actions | Opens `QuickCaptureSheet` | `tap` | Always | – | Label `tr` | – | T | `SidebarView.swift:689-710`; `Views/StudyToolViews.swift:109-160` | VERIFIED source |
| New Task · `checklist` | Now quick actions | Opens the Planner (`open(.planner)`) | `tap` | Always | – | Label `tr` | – | T | `SidebarView.swift:689-710` | VERIFIED source; does not open a task editor directly |
| Pinned destination row · symbol from `symbol(for:)` | Now, Pinned section | Opens the pinned `LibraryScope` (sets Notes or Tools tab first) | `tap`; `LP` menu with Unpin | Only when at least one pin resolves | Broken/stale pin is omitted, raw ID kept | No explicit label beyond text | – | Mixed: title via `tr`, folder/collection names verbatim | `SidebarView.swift:121-152,570-587,771-831` | VERIFIED source; relaunch NOT TESTED |
| Active room summary · `door.left.hand.open` + Leave | Now, Room section | Leave clears `sidebarRoom` | `tap` Leave | Only while a room is active | – | Button `tr(Leave)` | – | V room name verbatim; T Room/Leave | `SidebarView.swift:588-599` | VERIFIED source |
| Continue note row · `doc.text` / `doc.richtext` / `pencil.and.scribble` | Now, Continue section | Opens the note (sets Notes tab) | `tap`; `drag` (note payload) | Section always present; up to 3 most recent | Empty section when there are no notes | No explicit label | – | V note title | `SidebarView.swift:560-562,600-615` | VERIFIED source |
| Metric tiles · `scope`, `checklist`, `doc` | Now, Today section | None; read-only values | – | Always, even at zero | Shows 0 values | Text only | – | T for `min focus` and `to do`; `pages` key missing | `SidebarView.swift:550-558,712-730` | VERIFIED source |
| Due tasks line + up to 3 task titles · `checklist` | Now, Today | None on the label; titles are plain text | – | Only when tasks are due | – | Text only | – | T pattern `{} tasks due` | `SidebarView.swift:541-544,618-627` | VERIFIED source; not tappable |
| Due cards line · `rectangle.on.rectangle.angled` | Now, Today | None | – | Only when cards are due | – | Text only | – | T pattern | `SidebarView.swift:537-539,628-632` | VERIFIED source; not tappable |
| Waiting thoughts · `tray.full` | Now, Today | Opens the Distraction Box sheet | `tap` | Only when distractions wait | – | Text only | – | T pattern | `SidebarView.swift:546-548,633-641` | VERIFIED source |
| Empty Today copy | Now, Today | None | – | Only when no tasks, cards or distractions | Text `Nothing is waiting. A good time to write.` | – | – | T | `SidebarView.swift:642-646` | VERIFIED source |
| Room row · `door.left.hand.open` (+ `checkmark` when active) | Now, Rooms section | Selects the room | `tap` | Always | – | No explicit label | – | V room name | `SidebarView.swift:648-664` | VERIFIED source |
| All Rooms · `square.grid.2x2` | Now, Rooms section | Clears the room | `tap` | Always | – | Label `tr` | – | T | `SidebarView.swift:665-669` | VERIFIED source |

### D. Notes tab

| Element (label · SF Symbol) | Parent / location | Action → destination | Interactions | Visibility / enabled | Empty / error | A11y | Shortcut | Arabic / RTL | Source | Status |
|---|---|---|---|---|---|---|---|---|---|---|
| Sync status row | Notes, Library section | Sync status / action (not inspected in detail) | Not inspected | Always | Not inspected | Not inspected | – | Not inspected | `Views/SyncViews.swift:148+`; `SidebarView.swift:166` | UNKNOWN action; presence VERIFIED |
| All Notes · `tray.full` | Notes, Library | Scope `.allNotes` | `tap` | Always | – | Row text | ⌘1 (palette) | L | `SidebarView.swift:167-168` | VERIFIED source |
| Unfiled · `tray` | Notes, Library | Scope `.unfiled` | `tap` | Always | – | Row text | – | L | `SidebarView.swift:169-170` | VERIFIED source |
| Favorites · `star` + count | Notes, Library | Scope `.favorites` | `tap` | Count shown only when > 0 | – | Row text | – | L | `SidebarView.swift:171-179` | VERIFIED source |
| Favorite note · `star.fill` | Notes, Library | Opens the note | `tap`; `drag` (note payload) | First 6 favorites | – | Note title | – | V title | `SidebarView.swift:182-191` | VERIFIED source |
| Quick Capture · `bolt.badge.clock` | Notes, Library | Opens `QuickCaptureSheet` | `tap` | Always | – | Row text | – | L (key missing) | `SidebarView.swift:192-196` | VERIFIED source |
| Today's Note · `calendar.badge.clock` | Notes, Library | Opens/creates the daily note | `tap` | Always | – | Row text | – | L | `SidebarView.swift:197-201` | VERIFIED source |
| Recently Deleted · `trash` + count | Notes, Library | Opens `RecentlyDeletedView` sheet | `tap` | Count shown when trash is non-empty | – | Row text | – | L | `SidebarView.swift:202-213,325-327` | VERIFIED source |
| To-Do task circle · `circle` (+ red alarm `exclamationmark.circle` when overdue) | Notes, To-Do section | Marks the task done | `tap` | Up to 7 incomplete due/undated tasks | Section hidden when none | No explicit label | – | V task title | `Views/ToDoList.swift:380-432` | VERIFIED source |
| To-Do quick add · `plus` + field | Notes, To-Do | Adds a task due today | keys (Return) | Always in the section | Empty submission adds nothing? (not inspected) | Placeholder only | – | L placeholder | `ToDoList.swift:405-412` | VERIFIED source; empty handling NOT TESTED |
| All Tasks · `checklist` | Notes, To-Do | Sets `plannerMode = To-Do` and scope `.planner` | `tap` | Always | – | Label | – | L | `ToDoList.swift:413-420` | VERIFIED source |
| Saved workspace row · split symbol | Notes, Workspaces | Reopens the saved pair | `tap`; `LP` menu Delete Workspace | Only when workspaces exist | – | Text only | – | V names | `Views/SplitWorkspace.swift:378-430` | VERIFIED source |
| Built-in collection row | Notes, Smart Collections | Scope `.builtIn(...)` | `tap` | Always | – | Label `tr(collection.title)` | – | T | `SidebarView.swift:218-222`; `Models/LibraryOrganize.swift:268-292` | VERIFIED source |
| Custom collection row · `sparkles.rectangle.stack` | Notes, Smart Collections | Scope `.collection(id)` | `tap`; `LP` Edit Rules / Delete Collection | When collections exist | – | Name | – | V name | `SidebarView.swift:223-239`; `Views/LibraryOrganizeViews.swift` | VERIFIED source |
| New Smart Collection · `plus` | Smart Collections header | Opens `CollectionEditor` | `tap` | Always | – | Label `New Smart Collection` | – | A | `SidebarView.swift:240-251,328-331` | VERIFIED source |
| Tag row · `number` | Notes, Tags | Scope `.tag(tag)` | `tap` | Only when tags exist **and** the room is not Lecture | Hidden under Lecture without an in-tab indicator | `#tag` text | – | V tag | `SidebarView.swift:253-260,496-498` | VERIFIED source |
| Folder disclosure · `chevron.right` / `chevron.down` | Notes, Folders | Collapse/expand children | `tap` | Only for folders with children | – | No explicit label | – | – | `SidebarView.swift:358-374` | VERIFIED source |
| Folder row · `folder.fill` + optional AI badge, `lock.fill` or count | Notes, Folders | Scope `.folder(id)` | `tap`; `LP` menu: Pin to Now, New Subfolder, Rename, Color, AI access, Lock/Unlock, Delete | Always when folders exist; count hidden when locked | – | Name `tr(folder.name)` | – | T name | `SidebarView.swift:355-467,500-505` | VERIFIED source; lock menu runtime NOT TESTED |
| New Folder · `plus` | Folders header | Prompts for a name and creates a folder | `tap` | Always | Empty name? (prompt behavior not inspected) | Label `New Folder` | – | A | `SidebarView.swift:266-277,469-480` | VERIFIED source |

### E. Tools tab

| Element (label · SF Symbol) | Parent / location | Action → destination | Interactions | Visibility / enabled | Empty / error | A11y | Shortcut | Arabic / RTL | Source | Status |
|---|---|---|---|---|---|---|---|---|---|---|
| Room chip · `All` / Study / Lecture / Create | Tools, Room section | Sets or clears `sidebarRoom` | `tap` | Always | – | Text only | – | T for All; V room names | `SidebarView.swift:835-849,865-877` | VERIFIED source |
| Tool row · e.g. `graduationcap`, `location.north.circle` | Tools, grouped sections | Navigates to the tool scope | `tap`; `LP` menu Pin to Now | Group shown per room; some rows hidden by Simple Mode | – | Label `tr(title)` | Some ⌘1…⌘9 via palette | T title | `SidebarView.swift:879-951` | VERIFIED source; destination runtime NOT TESTED |
| Distraction Box · `tray.full` + waiting count | Tools, Focus group | Opens the Distraction Box sheet | `tap` | Always in Focus group | Count shown only when > 0 | Label `tr` | – | T | `SidebarView.swift:901-915` | VERIFIED source |
| Focus Garden · `leaf` | Tools, Focus group | Opens the Focus Garden sheet | `tap` | Always in Focus group | – | Label `tr` | – | T | `SidebarView.swift:916-921` | VERIFIED source |

### F. Notes workspace

| Element (label · SF Symbol) | Parent / location | Action → destination | Interactions | Visibility / enabled | Empty / error | A11y | Shortcut | Arabic / RTL | Source | Status |
|---|---|---|---|---|---|---|---|---|---|---|
| Quick action cards · `square.and.pencil`, `square.and.arrow.down`, `doc.on.doc`, `calendar.badge.clock` | Notes grid, top | New note / import file / templates / daily note | `tap` | Only when no search is applied | – | Text labels | – | L | `Views/NotesGridView.swift:896-921` | VERIFIED source |
| Search field | Notes grid, navigation search | Filters the current scope after 180 ms; 3+ chars adds meaning results | keys | Always | Empty shows quick actions | Placeholder only | – | L prompt | `NotesGridView.swift:166-177` | VERIFIED source |
| Arrange menu | Notes grid toolbar | Chooses layout style (grid, rows, tree, shelf, timeline, shapes) | `tap` menu | Always | – | Label | – | L/T items | `NotesGridView.swift:429-465` | VERIFIED source |
| Note card/row | Notes grid | Opens the note | `tap`; `drag`; `LP` menu | Always when notes exist | – | Title | – | V title | `NotesGridView.swift:368-420` | VERIFIED source |
| Note context menu | Note card | Pin, favorite, lock, cover, open beside, rename, info, compose, bookmark, tags, move, slides, study, history, delete permanently, reminder, AI access, delete | `LP` / `RC` | Per-note | – | Menu labels | – | L | `NotesGridView.swift:466-612` | VERIFIED source; each action runtime NOT TESTED |
| Selection bar | Bottom overlay while selecting | Select all/none, move, delete | `tap` | While selection mode | – | Mixed labels | – | L | `NotesGridView.swift:621-705` | VERIFIED source |
| Empty state | Notes grid | None (message only) | – | When the scope/search has no notes | `No Notes` / `No Results` with description | Text | – | – | L | `NotesGridView.swift:109-114` | VERIFIED source |

### G. Editor top bar

All buttons are in `ToolbarItemGroup(placement: .topBarTrailing)`; several are disabled until the note metadata loads (`metadata == nil`).

| Element (label · SF Symbol) | Parent / location | Action → destination | Interactions | Visibility / enabled | Empty / error | A11y | Shortcut | Arabic / RTL | Source | Status |
|---|---|---|---|---|---|---|---|---|---|---|
| Focus / Focus Time · `scope` | Editor toolbar | Starts the focus session or reopens its panel | `tap` | Always; disabled? no | – | Label | – | T | `Views/NoteEditorView.swift:1456-1461` | VERIFIED source |
| Record · record button | Editor toolbar | Starts an audio recording | `tap` | Disabled before metadata loads | Error through AudioController/store | Label from `RecordButton` (not inspected) | – | Not inspected | `NoteEditorView.swift:1462-1463` | VERIFIED source; recording NOT TESTED |
| Recordings · `waveform` | Editor toolbar menu | Opens a recorded audio file | `tap` menu | Only when recordings exist | – | – | – | L | `NoteEditorView.swift:1464-1476` | VERIFIED source |
| Ask This Page · `sparkles` | Editor toolbar | Opens the Ask inspector | `tap` | Hidden by Simple Mode; disabled before metadata | Load error in inspector (not inspected) | Label | – | L | `NoteEditorView.swift:1478-1485,601-608` | VERIFIED source |
| Study with AI · `graduationcap` | Editor toolbar | Saves, then presents Study sheet for this note | `tap` | Hidden by Simple Mode; disabled before metadata; blocked during exam | – | Label | – | L | `NoteEditorView.swift:1487-1499,219-223` | VERIFIED source; AI runtime NOT TESTED |
| Overview · `map` | Editor toolbar | Toggles the page minimap | `tap` | Hidden by Simple Mode; disabled before metadata | – | Label | – | L | `NoteEditorView.swift:1501-1508,517-527` | VERIFIED source |
| Solve Math · `function` | Editor toolbar | Reads the page and opens live math | `tap` | Hidden by Simple Mode; disabled before metadata | Empty lines still opens the sheet? (not inspected) | Label | – | L | `NoteEditorView.swift:1510-1517,781-797,404-406` | VERIFIED source |
| Undo / Redo · `arrow.uturn.backward`, `arrow.uturn.forward` | Editor toolbar | Undo/redo canvas edits | `tap` | Disabled when nothing to undo/redo | – | Labels `Undo`, `Redo` | ⌘Z / ⇧⌘Z (canvas, hardware keyboard) | A | `NoteEditorView.swift:1519,1797-1817`; `Canvas/NoteCanvasHostView.swift:53-68` | VERIFIED source |
| Quick Export · `square.and.arrow.up` | Editor toolbar | Exports the note as PDF (all pages) and opens the share sheet | `tap` | Disabled while exporting or before metadata | Export failure message (not inspected) | Label | – | L | `NoteEditorView.swift:1521-1526,161-163,1737-1755` | VERIFIED source; export NOT TESTED |
| Export menu | Editor toolbar menu (items inside More, not separate) | Quick export, export options, slides | `tap` menu | Disabled before metadata | – | – | – | L | `NoteEditorView.swift:1528-1551` | VERIFIED source |
| More · `ellipsis.circle` | Editor toolbar menu | Chapters, notebook, insert/send pages, bookmark page, reading mode, stickies, timeline, confidence, macro, margin questions, exam, toolbar show/move, templates, add page, rename | `tap` menu | Disabled before metadata | – | Label `More` | – | L | `NoteEditorView.swift:1528-1673` | VERIFIED source; each item runtime NOT TESTED |
| Chapters & Bookmarks · `book` | Editor toolbar (PDF notes) | Opens the book panel | `tap` | Only when the note has a PDF file | – | Label | – | L | `NoteEditorView.swift:1675-1680,856-862` | VERIFIED source |
| Notebook · `book.pages` / `book.pages.fill` | Editor toolbar (PDF notes) | Toggles the notebook column | `tap` | Only with a PDF | – | Label | – | L | `NoteEditorView.swift:1681-1686,673-731` | VERIFIED source |
| Margin questions · `clock.badge.questionmark` + count | Editor toolbar | Opens margin questions | `tap` | Only when questions wait for this note; tinted orange | – | Label `Margin Questions` | – | Count only | `NoteEditorView.swift:1688-1697` | VERIFIED source |
| Focus Mode / End Focus · `scope` | Editor toolbar | Starts/ends an in-note focus mode (hides tools, opens companion) | `tap` | Always; tint green while active | – | Label | – | L | `NoteEditorView.swift:1699-1704,626-657` | VERIFIED source |
| Catch a Distraction · `tray.and.arrow.down` | Editor toolbar | Opens the catch sheet | `tap` | Only while the Flowmodoro timer works; tinted orange | – | Label | – | L | `NoteEditorView.swift:1706-1713` | VERIFIED source |
| Open Beside / Close Beside · `rectangle.split.2x1` / `rectangle.righthalf.inset.filled` | Editor toolbar | Picks a second note or closes it | `tap` | Disabled before metadata | Picker empty state not inspected | Label | – | L | `NoteEditorView.swift:1715-1724,388-391` | VERIFIED source; split runtime NOT TESTED |
| Pages · `sidebar.right` | Editor toolbar | Toggles the page sidebar | `tap` | Disabled before metadata | – | Label | – | L | `NoteEditorView.swift:1726-1731,115-129` | VERIFIED source |

### H. Drawing toolbar

Floating bar, dockable to any edge; layout becomes vertical on leading/trailing edges (`Views/DrawingToolbar.swift:9-62`).

| Element (label · SF Symbol) | Parent / location | Action → destination | Interactions | Visibility / enabled | Empty / error | A11y | Shortcut | Arabic / RTL | Source | Status |
|---|---|---|---|---|---|---|---|---|---|---|
| Grip | Toolbar tools row | Drags the toolbar to another edge/slot | `drag` | Always | – | Label `Move Toolbar`, hint `Drag to any edge of the screen.` | – | – | `DrawingToolbar.swift:840-859` | VERIFIED source |
| Undo / Redo · `arrow.uturn.backward`, `arrow.uturn.forward` | Toolbar tools row, always visible | Undo/redo canvas ink | `tap` | Disabled when unavailable | – | Labels | ⌘Z / ⇧⌘Z (hardware) | A | `DrawingToolbar.swift:144-159`; `Canvas/NoteCanvasHostView.swift:53-68` | VERIFIED source |
| Tool buttons · pen-family custom icons, `eraser`, `textformat`, `lasso`, `cursorarrow.rays` | Toolbar tools row | Selects a drawing tool; tapping the selected width tool opens the width popover | `tap` | All palette tools shown | – | Label `tr(tool.title)`, selected trait | – | T | `DrawingToolbar.swift:576-599`; `Canvas/ToolPalette.swift:4-45` | VERIFIED source; Pencil feel NOT TESTED |
| Insert · `plus.circle` | Toolbar actions | Menu of inserts (images, stickers, pages…; full list not inspected) | `tap` menu | Always | – | Label `Insert` | – | A | `DrawingToolbar.swift:163-168,1418-1453` | VERIFIED source; items NOT TESTED |
| Ruler · `ruler` | Toolbar actions | Toggles the ruler | `tap` | Always | – | Label `tr(Ruler)` | – | T | `DrawingToolbar.swift:169` | VERIFIED source |
| Snap shapes · `skew` | Toolbar actions | Toggles shape snapping | `tap` | Always | – | Label `tr` | – | T | `DrawingToolbar.swift:170` | VERIFIED source |
| Refine handwriting · `wand.and.stars` | Toolbar actions | Opens handwriting settings popover | `tap` | Always | – | Label `Refine Handwriting` | – | A | `DrawingToolbar.swift:171,1092-1113` | VERIFIED source |
| Draw with Finger · `hand.raised.slash` / `hand.draw` | Toolbar actions | Toggles finger drawing | `tap` | Always | – | Label `tr` | – | T | `DrawingToolbar.swift:172-176` | VERIFIED source |
| Customize toolbar · `gearshape` | Toolbar actions | Opens `ToolbarCustomizer` sheet | `tap` | Always | – | Label `Customize Toolbar` | – | A | `DrawingToolbar.swift:178-187`; `Views/ToolbarCustomizer.swift:5+` | VERIFIED source |
| Hide toolbar · `eye.slash` | Toolbar actions | Hides the drawing toolbar | `tap` | Always | – | Label `Hide Toolbar` | – | A | `DrawingToolbar.swift:188-191`; `NoteEditorView.swift:1393-1398` | VERIFIED source |
| Collapse / Expand · chevron | Toolbar actions | Collapses to a pill or expands | `tap` | Always | – | Labels | – | – | `DrawingToolbar.swift:122-140,192-197,861-878` | VERIFIED source |
| Color swatch · filled circle | Options row for pen tools and laser | Selects a color; `LP` offers Remove Color | `tap`, `LP` | Per tool | – | Label `Color` | – | A | `DrawingToolbar.swift:206-220,880-890` | VERIFIED source |
| Custom color picker | Options row | Chooses a custom color | `tap` system picker | Pen tools | – | Hidden label `Custom Color` | – | L | `DrawingToolbar.swift:221-226` | VERIFIED source |
| Palette menu · `swatchpalette` | Options row | Applies a saved palette or saves the current colors | `tap` menu | Pen tools | Name alert with empty-name behavior not inspected | Label `Color Palettes` | – | A | `DrawingToolbar.swift:318-347` | VERIFIED source |
| Width dots | Options row | Selects a width; the selected dot opens a width slider | `tap` | Per tool | – | Labels Thin/Medium/Thick | – | A | `DrawingToolbar.swift:655-684` | VERIFIED source |
| Width popover | Popover | Live preview, 20-level width, pressure toggle, neon toggle | `drag` slider, toggles | From a width dot | – | Mixed labels | – | Mixed | `DrawingToolbar.swift:680-835` | VERIFIED source |
| Highlighter panel · `circle.lefthalf.filled` | Options row | Opacity slider and straight-highlights toggle | `tap`, slider | Highlighter only | – | Label | – | T partial | `DrawingToolbar.swift:230-233,688-736` | VERIFIED source |
| Eraser mode picker / buttons | Options row | Pixel vs whole-stroke; highlighter-only | `tap` | Eraser only | – | Text labels | – | L | `DrawingToolbar.swift:235-239,498-526` | VERIFIED source |
| Back to Last Tool · `arrow.uturn.backward` | Options row | Toggles return-after-erase | `tap` | Eraser only | – | Label | – | A | `DrawingToolbar.swift:553-572` | VERIFIED source |
| Laser tail · `scribble` | Options row | Toggles the fading tail | `tap` | Laser only | – | Label `Laser Tail` | – | A | `DrawingToolbar.swift:244-253,530-550` | VERIFIED source |
| Text formatting controls | Options row when text is selected | Size, font, alignment, spacing, bold/italic/underline/strike, bullets, colors, AI rewrite, lock/order, delete, keyboard buttons | `tap` menus/buttons | Only for a selected text box | – | Mixed | – | Mixed | `DrawingToolbar.swift:255-281,349-494,942-991` | VERIFIED source; editing NOT TESTED |
| Pen presets | Tools row | Applies a saved pen; `plus.square.dashed` saves the current one; `LP` deletes | `tap`, `LP` | Presets when saved | – | Label from preset tool | – | Mixed | `DrawingToolbar.swift:286-315` | VERIFIED source |

### I. Command palette

| Element (label · SF Symbol) | Parent / location | Action → destination | Interactions | Visibility / enabled | Empty / error | A11y | Shortcut | Arabic / RTL | Source | Status |
|---|---|---|---|---|---|---|---|---|---|---|
| Command field · `command` | Palette top | Type a command, search or destination | keys, Return runs selection, ↑/↓ move, Esc closes | Always | Empty query shows the catalog's default items (not inspected) | Placeholder only | ↑ ↓ Esc Return | Bilingual placeholder literal | `Command/CommandPalette.swift:104-127` | VERIFIED source |
| Clear · `xmark.circle.fill` | Field trailing | Clears the query and ink | `tap` | Only when the query is not empty | – | Label `Clear` | – | A | `CommandPalette.swift:121-127` | VERIFIED source |
| Writing toggle · `applepencil.tip` | Field trailing | Shows/hides the handwriting pad | `tap` | Always | – | No label inspected | – | – | `CommandPalette.swift:128-140` | VERIFIED source |
| Result rows | Palette body | Runs the action, navigates, opens note or presents sheet | `tap`, keyboard selection | Per catalog | – | Item title | – | Mixed | `CommandPalette.swift:36-37,183-190`; `Command/CommandCenter.swift:183-189` | VERIFIED source; all commands NOT TESTED |
| Scrim | Behind the panel | Closes the palette | `tap` | Always | – | Hidden? not inspected | Esc | – | `CommandPalette.swift:39-41` | VERIFIED source |

### J. Command sheets

| Sheet | Presented from | Main content | Dismiss | Source | Status |
|---|---|---|---|---|---|
| Themes | Sidebar toolbar, command palette | `ThemeView` | Sheet gesture / Done (not inspected) | `Views/LibraryView.swift:306-309`; `SidebarView.swift:314-321` | VERIFIED presentation; runtime NOT TESTED |
| Note history | `CommandCenter.sheet = .history(note)` | `NoteHistoryView` | Sheet | `LibraryView.swift:310-311` | VERIFIED |
| Reminder editor | `.reminder(draft)` | `ReminderEditor` | Sheet | `LibraryView.swift:312-313` | VERIFIED |
| Concept card | `.concept(key)` | `ConceptCardView` | Sheet | `LibraryView.swift:314-315` | VERIFIED |
| Distraction Box | Now waiting button, Tools row, palette | `DistractionBoxView` | Sheet | `LibraryView.swift:316-318`; `SidebarView.swift:633-641,901-915` | VERIFIED |
| Catch a distraction | Editor toolbar, command | `DistractionCapture` | Sheet | `LibraryView.swift:319-320`; `NoteEditorView.swift:1706-1713` | VERIFIED |
| Focus Garden | Tools row, command | `FocusGardenView` | Sheet | `LibraryView.swift:321-322`; `SidebarView.swift:916-921` | VERIFIED |
| Quick Capture | Now/Notes/palette | `QuickCaptureSheet` | Cancel / auto-dismiss after save | `LibraryView.swift:323-325`; `StudyToolViews.swift:109-160` | VERIFIED |
| Today / Up Next | Command palette | `TodayDashboard` | Done | `LibraryView.swift:326-329`; `TodayDashboard.swift:6-119` | VERIFIED |