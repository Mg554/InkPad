# Navigation and State

> **Update:** this document describes the discovery-time code. The implementation brief later changed the tab model (no automatic tab switching), removed the Lecture tag hiding, moved Graph into Notes and applied Simple Mode to pins, palette and shortcuts. See [implementation-status.md](implementation-status.md) for the current behavior; the state analysis below remains the evidence for why those areas are coupled.

## Ownership map

| State | Owner and representation | Persistence | Evidence / status |
|---|---|---|---|
| Selected library scope | `LibraryView.@State scope: LibraryScope?`, bound into `SidebarView` | Not persisted in inspected root code | `Views/LibraryView.swift:7-18,250-253`; VERIFIED source, relaunch NOT TESTED |
| Displayed section | `LibraryView.@State shownScope` plus `section(of:)` string identity | Transient | `LibraryView.swift:10-12,83-105,263-273`; VERIFIED |
| Open note stack | `LibraryView.@State path: [UUID]` | Transient | `LibraryView.swift:15,148-168`; VERIFIED |
| Sidebar tab | `SidebarView.@AppStorage("sidebarTab")`, raw string, default `now` | UserDefaults through AppStorage | `SidebarView.swift:100,119,507-533`; VERIFIED source, relaunch NOT TESTED |
| Room | `SidebarView.@AppStorage("sidebarRoom")`, raw String, default empty meaning All | UserDefaults through AppStorage | `SidebarView.swift:101,120,648-670,835-858`; VERIFIED source |
| Pins | `SidebarView.@AppStorage("sidebarPins")`, JSON string array, default `[]` | UserDefaults through AppStorage; updated by `setPins` | `SidebarView.swift:102,121-141`; VERIFIED source, relaunch NOT TESTED |
| Note path open after section switch | `noteAfterSwitch: UUID?` | Transient | `LibraryView.swift:17,46-62,199-203`; VERIFIED |
| Column visibility | `NavigationSplitViewVisibility` state; path controls automatic/detailOnly | Transient | `LibraryView.swift:18,221-224`; VERIFIED |
| Sheets | `CommandCenter.sheet: CommandSheet?` and local `@State` flags/item values | Transient | `CommandCenter.swift:38-72`; `LibraryView.swift:294-330`; VERIFIED |
| Tool palette presentation | `CommandCenter.isPresented`, prefill, note-specific commands; palette recent commands use UserDefaults | Mixed transient/persistent | `CommandCenter.swift:74-81,149-200`; VERIFIED source |
| Simple Mode | `@AppStorage("simpleMode")` in sidebar, editor, Insights | UserDefaults | `SidebarView.swift:108,861-863`; `NoteEditorView.swift:29,1478-1517`; `InsightHubView.swift:42,294`; VERIFIED |

## Root routing

1. `InkPadApp.WindowGroup` presents `LibraryView` and injects global stores/environment (`App/InkPadApp.swift:18-32`).
2. `LibraryView` initializes `scope` and `shownScope` to `.allNotes`, empty note path, and automatic split visibility (`Views/LibraryView.swift:7-18`).
3. Sidebar selection or `CommandCenter.navigate` updates the root `scope`; `onChange(of: scope)` calls `switchSection()` (`LibraryView.swift:207-211,289-292`).
4. `switchSection()` clears `path`. If section identity differs, it temporarily removes old detail, installs the new detail on a later main-queue turn, then opens any deferred note (`LibraryView.swift:178-203,263-273`).
5. A note opens via `open(_:)`, which first checks lock state; when coming from selected tool scopes it queues note ID, switches to `.allNotes`, then places the UUID on the Notes stack after section switch (`LibraryView.swift:46-62`).
6. When path is nonempty, `columnVisibility` becomes `.detailOnly`, giving the editor full width; when empty, visibility is automatic (`LibraryView.swift:221-224`).

### Sidebar auto-sync behavior

`SidebarView.onChange(of: scope)` invokes `syncTab(to:)` (`Views/SidebarView.swift:333-334`). It maps specific tool scopes to Tools and notes/folders/tags/collections to Notes (`SidebarView.swift:483-493`). `SidebarView.open(_:)` chooses a tab based on scope, then calls `CommandCenter.shared.navigate(scope)` (`SidebarView.swift:761-769`). Note-opening helpers switch to Notes (`SidebarView.swift:743-759`).

**Pinned destination from Now:** `open(item.scope)` follows the same selection logic, so a supported note/library scope selects Notes and a tool scope selects Tools before routing (`SidebarView.swift:570-575,761-769`). This is VERIFIED from code; visible transition/predictability NOT TESTED.

**Consistency edge case:** `syncTab` includes `.graph` as Tools, whereas the required “note/folder/tag” group is Notes; graph is a tool scope and is displayed in `LibraryView`'s Notes fallback stack by `detail` (`SidebarView.swift:485-488`; `LibraryView.swift:148-155`). Since the graph is a dedicated workspace view, this split is intentional or at least strongly implied, but UI tab/detail experience is NOT TESTED. `syncTab` has a default no-op, so any future scope not listed leaves the prior tab unchanged (VERIFIED source).

## Rooms: source-confirmed effect

- Definitions: Study contains groups Study + Focus; Lecture contains Study + Make; Create contains Make + Manage. All currently have `folderIDs: []` (`Views/SidebarView.swift:23-47`).
- Tools tab shows a horizontal selector; active room selects the group's list (`SidebarView.swift:835-858`).
- In Notes tab, `showsTags` is false only for `lecture` (`SidebarView.swift:496-498,253-260`). This is a real tag-visibility filter.
- `visibleFolders` calls `store.folderTree`, then applies folder-ID filtering only if active room has non-empty `folderIDs` (`SidebarView.swift:500-505`). All built-in rooms have empty folder IDs, so none currently filters folders.
- No filter is applied to `LibraryStore.notes(in:)`, note search, custom/built-in collections, or the Now pinned list in the inspected code. Rooms therefore do not filter notes or search results (VERIFIED static path; no runtime validation).
- The active room appears in Now as a Room section with a Leave button, and in Tools as a selected chip (`SidebarView.swift:588-599,835-849`). Notes has no room indicator. Thus Lecture can hide the Tags section from Notes without an explanation in that tab; folders and notes remain visible under all currently defined room IDs.
- `All Rooms` clears room by writing empty string. In Tools this appears as “All” chip; Now displays “All Rooms” (`SidebarView.swift:648-670,835-849`).

## Pinning lifecycle

- Pin targets the data model can represent: all/unfiled/favorites, folder, tag, custom collection, and the explicit tool scope list (`PinnedDestination.from`, `SidebarView.swift:50-84,143-152`). The only UI entry points found are the folder row and tool row context menus, so tags and collections cannot be pinned from the interface even though `pinnableScopes()` includes collections. Built-in collections, note records, and sheet-only destinations have no `PinnedDestination` case or list entry.
- Entry: context menu on folder row and on `toolRow` offers “Pin to Now”; there is no direct visible pin button (`SidebarView.swift:403-410,934-950`).
- Resolution: stored string IDs are decoded, then matched against the currently pinnable scope list (`SidebarView.swift:121-127`). Missing/deleted folder or collection IDs disappear from the rendered `pinned` computed property; stored raw ID is not explicitly pruned. This can leave stale values in `sidebarPins` (INFERRED from resolver; no cleanup seen).
- Unpin entry is a context menu on each pinned item; it removes matching ID and persists JSON (`SidebarView.swift:576-584,130-141`).
- Order is array append order, so new pins append; no reorder UI was found. Empty pins section is hidden (`SidebarView.swift:570`).
- Runtime discoverability, pointer/hover and hardware-keyboard pinning are NOT TESTED; no keyboard pin action was found in the cited pin code.

## Search and command palette routing

- Now search is a local transient field; submit trims query, places it in `CommandCenter.prefill` and presents the palette (`SidebarView.swift:675-687,736-741`). It does not show inline results.
- Command Anywhere has a floating button, `⌘K` shortcut, and three-finger swipe integration (`LibraryView.swift:275-297`; `Command/CommandPalette.swift:371-432`).
- Palette actions use `CommandCatalog` and optional editor-specific registration; go-to items call `center.navigate(scope)`, note/folder/tag results route via center closures (`Command/CommandCatalog.swift:100-130`; `Command/CommandCenter.swift:84-86,175-189`).
- Notes-grid `.searchable` uses a separate `searchText` and delayed `appliedSearch`, applying `LibraryStore.matches` to current scope; longer searches can add semantic `MeaningResults` (`Views/NotesGridView.swift:47-55,109-125,166-177`).
- Palette has fixed go-to tool entries and settings destinations. It does not enumerate every sidebar tool: for example Boards, Bookmarks, Web Research, Meeting Notes, and Infinite Canvas do not appear in the inspected `goToItems` list. Editor-local actions exist when note commands are registered (`Views/NoteEditorView.swift:864-1028`).

## Simple Mode

The single setting is changed under InsightHub's Study Toolkit settings (`Views/InsightHubView.swift:286-297`). It hides sidebar advanced tools: Boards, InkPad Insights, Web Research, Meeting Notes, Plugins (`SidebarView.swift:861-863,879-930`). In `NoteEditorView`, it hides Ask This Page, Study with AI, Overview, and Solve Math toolbar buttons (`NoteEditorView.swift:1478-1517`). It does not hide whole tool groups and does not appear to remove direct command palette entries. It does not restrict all advanced feature routes. Runtime verification is required.

## Persistence keys requested explicitly

| Key | Stored value / default | Read/write source | Can become invalid? | Status |
|---|---|---|---|---|
| `sidebarTab` | String raw value, default `now`; invalid raw falls back to `.now` | `SidebarView.swift:100,119,511`, sync `483-493` | Raw invalid value falls back; new tabs need mapping/translation | Source verified; actual launch restoration NOT TESTED |
| `sidebarRoom` | String ID, default empty means All; unknown ID makes `activeRoom == nil` | `SidebarView.swift:101,120,595,651,666,840-844` | Yes, room ID can become orphaned if definitions change; treated as no active room | Source verified; relaunch NOT TESTED |
| `sidebarPins` | JSON string of `[String]`, default `[]` | `SidebarView.swift:102,121-141` | Yes. Removed folders/collections are not resolved, and stale IDs remain stored; malformed JSON falls back to empty | Source verified; relaunch NOT TESTED |

For transition diagrams and references see [state machine](diagrams/navigation-state-machine.md) and [interaction flows](diagrams/user-interaction-flows.md).

## Investigated: Now selected while the workspace shows All Notes

**Observation source:** the owner-supplied iPad screenshot described in the addendum. I have not viewed it (this session's model has no image input), so the visible combination is treated as owner-reported evidence; the code explanation below is independently verified.

**State trace (`VERIFIED` source):**

| Step | Code reference | Effect |
|---|---|---|
| Sidebar tab starts as Now | `SidebarView.swift:100,119` | `sidebarTab = "now"` (AppStorage default) |
| Detail scope starts as All Notes | `LibraryView.swift:8,11` | `scope = .allNotes`, `shownScope = .allNotes` |
| Detail renders the notes grid | `LibraryView.swift:148-168` | `NotesGridView(scope: .allNotes)` inside a `NavigationStack` |
| Tab sync runs only when scope changes | `SidebarView.swift:334` | `syncTab(to:)` is never called at launch |
| Tapping a tab writes the tab only | `SidebarView.swift:507-533` | `tabRaw = item.rawValue`; no scope mutation |
| Tab-change handler is empty | `SidebarView.swift:333` | `onChange(of: tabRaw) { }` |

**Assessment:** this is not a data bug, a crash, or a temporary loading state. It is a deliberately decoupled two-state model: `sidebarTab` selects which sidebar pane is visible, while `scope` selects the detail destination; synchronization is one-way from scope to tab. It persists until the scope changes. Whether the decoupling is intentional or unfinished is `INFERRED` from the empty `onChange` handler and the absence of any tab-to-scope write; the user-visible inconvenience is `NOT TESTED` beyond the reported screenshot.

**Current transition table (`VERIFIED` source, runtime not exercised):**

| Event | `sidebarTab` | `scope` | `shownScope` | Detail | `path` |
|---|---|---|---|---|---|
| Fresh launch | now | allNotes | allNotes | Notes grid | [] |
| Tap Notes tab | notes | allNotes | allNotes | Notes grid | [] |
| Tap Now tab | now | allNotes | allNotes | Notes grid | [] |
| Tap a folder row | notes (sync) | folder(id) | folder(id) | Folder's notes | [] |
| Open a note | notes | folder(id) | folder(id) | Note editor | [note] |
| Tap Now while a note is open | now | folder(id) | folder(id) | Note editor | [note] |
| Open a tool from the palette | tools (sync) | tool | tool | Tool view | [] cleared |
| Tap Notes tab while a tool is open | notes | tool | tool | Tool view | [] |

**Expected transitions if the pair were made consistent (not implemented):** tapping a tab would either change the detail to a matching destination, or the tab would be visually presented as a sidebar filter that does not claim to describe the detail. The approved choice is recorded in [product-decisions.md](product-decisions.md#decision-4---notes-and-tools-state): tabs are browsing modes and the shared scope stays (Option A); Decision 2 additionally says opening a pinned destination must not switch the tab.