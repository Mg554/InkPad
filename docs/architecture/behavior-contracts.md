# Feature Behavior Contracts

Each contract states what the product appears to intend, what the code actually does, where they diverge, and what would count as correct. Nothing here authorizes implementation. Runtime behavior is **NOT TESTED** unless a line says otherwise.

Status labels: `VERIFIED` in source, `INFERRED`, `NOT IMPLEMENTED`, `NOT TESTED`, `UNKNOWN`.

---

## 1. Rooms / Work Modes

**Intent (from source comments and design brief):** a room narrows what is in reach: `SidebarRoom` is documented as "a named filter over the tools and folders in reach" (`SidebarView.swift:23-24`), and the brief says rooms filter tool groups and folder/tag visibility without deleting anything.

**Current behavior (`VERIFIED` source):**
- Rooms are three fixed IDs: `study` (Study + Focus groups), `lecture` (Study + Make), `create` (Make + Manage), all with `folderIDs: []` (`SidebarView.swift:43-47`).
- Tools tab shows only the room's groups (`SidebarView.swift:857-859`).
- Notes hides the Tags section only when the room is `lecture` (`SidebarView.swift:496-498,253-260`).
- Folders are filtered only when a room has non-empty `folderIDs`; none does (`SidebarView.swift:500-505`).
- Notes, collections, search results and pins are not room-filtered (`LibraryStore.swift:278-300`).
- Active room state lives only in the sidebar (`@AppStorage("sidebarRoom")`, `SidebarView.swift:101,120`); no other view reads it (source-wide grep).
- There is no active-room indicator inside the Notes tab.

**Discrepancies:**
1. Rooms are described as filtering folders and tags, but only the Lecture tag exception is implemented; folder filtering is dormant data structure.
2. Hiding tags under Lecture has no in-context explanation.
3. Room is persisted but not surfaced where it affects content.

**Acceptance criteria (for a future decision):**
- Given any room is active, a user can see which room is active in every surface the room affects.
- Given a room hides any library content, the hiding rule is either visible or the content is not hidden.
- Given the room changes, no note, folder, tag, collection, pin or search result is deleted; filtering only.
- Given All Rooms is chosen, all tool groups and all library sections are visible again.

**Evidence:** `SidebarView.swift:23-47,101,120,253-260,496-505,648-670,835-858`; `LibraryStore.swift:278-300`.

---

## 2. Pinning and Unpinning

**Intent:** pin frequently used destinations to the Now tab; pins survive relaunch (design brief).

**Current behavior (`VERIFIED` source):**
- `sidebarPins` is a JSON `[String]` in AppStorage (`SidebarView.swift:102`).
- Pin targets resolve through `PinnedDestination.from`: all, unfiled, favorites, tag, folder, collection, and a fixed list of tool scopes; other scopes return nil (`SidebarView.swift:50-84`).
- UI entry points exist only as context menus on folder rows and tool rows (`SidebarView.swift:403-410,934-950`). Tags and collections are representable but not pinnable from the UI.
- Unpin is a context menu on the pinned row (`SidebarView.swift:576-584`).
- Stored IDs are matched against the current pinnable scope list on every render; unresolved IDs are omitted but not removed from storage (`SidebarView.swift:121-127`).
- Order is append order; no reorder UI exists.

**Discrepancies / risks:**
1. Discoverability: no visible affordance; context-menu only. `INFERRED` UX impact.
2. Orphan policy: stale IDs persist silently. `INFERRED` from the resolver (no cleanup call found).
3. No pinning entry from the command palette.

**Acceptance criteria:**
- Given a user pins a folder or tool, it appears in Now immediately and after relaunch.
- Given a pinned folder or collection is deleted, the pin is either removed from storage or clearly reported; no stale ID remains indefinitely without an approved policy.
- Given a pin cannot resolve, Now shows no broken row and does not crash.
- Given a user wants to unpin, the action is reachable without knowing a hidden gesture.
- Given pins exist, ordering is deterministic.

**Evidence:** `SidebarView.swift:50-84,102,121-152,403-410,570-587,934-950`.

---

## 3. Automatic Tab Synchronization

**Intent:** opening a tool switches to Tools; opening a note/folder/tag switches to Notes, so Back stays predictable (design brief).

**Current behavior (`VERIFIED` source):**
- `syncTab(to:)` runs on `scope` change and maps listed tool scopes to Tools and listed library scopes to Notes; unlisted scopes do nothing (`SidebarView.swift:334,483-493`).
- `SidebarView.open(_:)` sets the tab before `CommandCenter.navigate(scope)` (`SidebarView.swift:761-769`).
- Tapping a tab writes `sidebarTab` only; it does not change `scope`. The `onChange(of: tabRaw)` handler is empty (`SidebarView.swift:333,507-533`).
- Opening a note sets the Notes tab first (`SidebarView.swift:743-759`).
- Graph maps to Tools, but `LibraryView.detail` shows `GraphView` inside the Notes fallback stack (`LibraryView.swift:148-155`).

**Discrepancy:** the sync is one-way (scope → tab). The tab and the detail can disagree, most visibly on first launch (`sidebarTab` defaults `now`, `scope` defaults `.allNotes`), and whenever the user taps a tab without selecting a row. This is a state-model inconsistency from the user's perspective, though it follows directly from the two independent states.

**Acceptance criteria:**
- Given a scope change, the active tab always reflects the section being displayed (including Graph).
- Given a tab tap, either the detail changes to match the tab or the tab is clearly a non-destructive filter with an unchanged detail.
- Given a relaunch, the tab and the visible detail are a pair the user can explain.
- Given an unlisted future scope, the tab does not silently stay stale (test or explicit fallback).

**Evidence:** `SidebarView.swift:100,119,333-334,483-493,507-533,743-769`; `LibraryView.swift:7-18,148-155`; `CommandCatalog.swift:100-130`.

---

## 4. Quick Capture versus Today's Note

**Intent:** Today's Note opens the day's note; Quick Capture captures a thought without asking for a title.

**Current behavior (`VERIFIED` source):**
- Today's Note: `openTodayNote()` → `store.dailyNote(tasks: dueTaskTitles)` → ISO date title inside the `Daily Notes` folder; returns the existing note if present (`SidebarView.swift:749-754`; `LibraryStore.swift:938-948`).
- Quick Capture: `QuickCapture.dailyNote(in:)` = `store.dailyNote(for: Date(), tasks: [])`; appends typed and recognized handwriting with a timestamp via `QuickCapture.append` → `saveMarkdown` (`Features/StudyFeatures.swift:66-80`; `StudyToolViews.swift:109-160`).
- The `tasks:` argument only feeds the extra task list when the daily note is first created; title, folder and existing lookup are identical.
- Fallback: if `dailyNote` returns nil, Quick Capture creates a text note titled `Daily Note` in no folder (`StudyToolViews.swift:144-157`).

**Discrepancy:** none in the normal path: both lead to the same note. The initial task handling differs (Today's Note seeds due tasks on first creation; Quick Capture seeds none), and the failure fallback could produce a second note. Whether this is observable in practice is `NOT TESTED`.

**Acceptance criteria:**
- Given the daily note exists, Quick Capture appends to it and Today's Note opens it.
- Given the daily note does not exist, the first of either action creates exactly one daily note, and the other reuses it.
- Given note creation fails, the fallback is either removed or clearly indicated to the user.
- Given due tasks exist, the task list appears only once, when the daily note is first created.

**Evidence:** `SidebarView.swift:749-754`; `LibraryStore.swift:938-948`; `StudyFeatures.swift:66-80`; `StudyToolViews.swift:109-160`.

---

## 5. Simple Mode

**Intent:** a calmer interface for the core study workflow.

**Current behavior (`VERIFIED` source):**
- Stored as `@AppStorage("simpleMode")`; the only toggle is in InkPad Insights › Study Toolkit (`InsightHubView.swift:286-297`).
- Hides sidebar rows: Boards, InkPad Insights, Web Research, Meeting Notes, Plugins (`SidebarView.swift:861-863,879-930`).
- Hides editor toolbar buttons: Ask This Page, Study with AI, Overview, Solve Math (`NoteEditorView.swift:1478-1517`).
- Does not hide whole groups, does not remove palette entries, and is not a global route guard.

**Discrepancy:** enabling Simple Mode hides the place where it is disabled; the command palette's InkPad Insights entry and `⌘9` remain as routes. Discoverability impact is `INFERRED`; runtime behavior `NOT TESTED`.

**Acceptance criteria:**
- Given Simple Mode is on, the user can reach its toggle without developer knowledge.
- Given Simple Mode is on, core study actions (write, pages, export, search) remain available.
- Given Simple Mode is off, all previously hidden controls return.
- Given the command palette is open, its entries are either intentionally unaffected or consistently filtered.
- Given a destination is hidden by Simple Mode in the Tools tab, its Now pin is either intentionally kept or intentionally hidden. Current source keeps it (`pinnableScopes()` ignores `simpleMode`, `SidebarView.swift:121-152`); the choice is documented.

**Evidence:** `InsightHubView.swift:286-297`; `SidebarView.swift:108,861-863,879-930`; `NoteEditorView.swift:29,1478-1517`; `CommandCatalog.swift:100-130`.

---

## 6. Search and Command Palette

**Intent:** one place to type a command, a search or a destination (palette comment, `CommandPalette.swift:4-5`), plus per-library search.

**Current behavior (`VERIFIED` source):**
- Now search is a text field; Submit sets `CommandCenter.prefill` and opens the palette. It shows no inline results (`SidebarView.swift:675-687,736-741`).
- Notes grid `.searchable` debounces 180 ms and filters the current scope with `LibraryStore.matches`; 3+ characters also show meaning results (`NotesGridView.swift:47-55,109-125,166-177`).
- Palette goes to a fixed list of destinations (All Notes, Reminders, Planner, Expenses, Mind Maps, Study, Graph, Flowmodoro, Slides, Unfiled, PDF, GPS, Insights) plus AI Chat, Calculator, Plugins; folder and tag rows are generated from the store (`CommandCatalog.swift:100-149`).
- Semantic search in the palette runs after 500 ms for queries of 4+ characters (`CommandPalette.swift:78-97`).
- Boards, Infinite Canvas, Web Research, Meeting Notes and Bookmarks have no fixed go-to entry.

**Discrepancies:** Now "search" opens a command palette instead of showing results; palette coverage is uneven across tools; two different search thresholds (3 vs 4 characters) exist in two surfaces.

**Acceptance criteria:**
- Given a query in Now search, the user can tell whether they are searching notes or running a command.
- Given a tool exists in the sidebar, it is reachable from the palette or a documented alternative.
- Given Arabic input, searching a note by its Arabic text/tag works.
- Given no results, an explicit empty state is shown.

**Evidence:** `SidebarView.swift:675-687,736-741`; `NotesGridView.swift:47-55,166-177`; `CommandCatalog.swift:100-149`; `CommandPalette.swift:78-97`.

---

## 7. Folder and Tag Visibility

**Intent:** folders and tags are filters over the library; locked or AI-restricted content is marked.

**Current behavior (`VERIFIED` source):**
- Tags section is shown only when tags exist and the room is not Lecture (`SidebarView.swift:253-260,496-498`).
- Folder tree is expanded by default (`collapsed` starts empty) and filtered only by dormant room `folderIDs` (`SidebarView.swift:94,115-117,500-505`).
- Folder rows show AI access badges and a lock icon; locked folders require Face ID before their notes show (`SidebarView.swift:381-400`; `LibraryView.swift:153`; `NoteLock.swift`).
- Counts are hidden for locked folders (`SidebarView.swift:386-400`).

**Discrepancies:** tags can disappear with no explanation under Lecture; folder counts and lock state are visible but the room filter is not.

**Acceptance criteria:**
- Given a room is active, any hidden folder or tag is explained by a visible indicator.
- Given a folder is locked, its notes are not visible before authentication.
- Given a folder has no notes, no misleading count is shown.
- Given Arabic mode, folder names display correctly in both directions.

**Evidence:** `SidebarView.swift:94,115-117,253-260,381-400,496-505`; `LibraryView.swift:153`; `LibraryStore.swift:518-650`.

---

## 8. Navigation and Back Behavior

**Intent:** keep Back predictable while switching between notes and tools (design brief), and avoid the documented SwiftUI path-type crash.

**Current behavior (`VERIFIED` source):**
- `NavigationSplitView` with sidebar + detail; `scope` and `shownScope` are separate; `switchSection()` clears the path and, when the section identity changes, removes the old detail for one update before installing the new one (`LibraryView.swift:178-203,250-273`).
- `path: [UUID]` drives note destinations inside the Notes section; opening a note from a tool scope defers it through `noteAfterSwitch` (`LibraryView.swift:46-62,199-203`).
- `columnVisibility` becomes `.detailOnly` when the path is non-empty, else `.automatic` (`LibraryView.swift:221-224`).
- Back pops the path; changing scope clears the path.
- The documented reason for the two-step swap is a `comparisonTypeMismatch` crash when different path types replace each other.

**Discrepancies:** none established statically, but the sequence is timing-sensitive (async main-queue turns) and `NOT TESTED` on device. Changing scope from an open note closes the note.

**Acceptance criteria:**
- Given a note is open, Back returns to the notes list of the same scope.
- Given a note is open and a tool is opened, the app does not crash and the tool is shown.
- Given a tool is open, opening a note from the palette shows the note.
- Given repeated rapid scope changes, no blank detail is left permanently.
- Given Arabic RTL, Back and split behavior are unchanged.

**Evidence:** `LibraryView.swift:46-62,148-203,221-224,250-273`.

---

## Cross-contract notes

- All eight contracts depend on `LibraryScope`, `SidebarView` and `LibraryView` state; changes to one can affect others.
- None of these contracts was exercised at runtime in this discovery.
- Product choices behind these contracts are listed in [product-decisions.md](product-decisions.md):

| Contract | Open decision |
|---|---|
| 1 Rooms | 1 |
| 2 Pinning | 3 |
| 3 Tab sync, 8 Navigation | 2 and 7 |
| 4 Quick Capture | 5 |
| 5 Simple Mode | 6 |
| 6 Search, 7 Folders and tags | No open decision |
