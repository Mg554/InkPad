# UX Assessment

This assessment separates code facts from interpretation. Everything is based on static source inspection; **no runtime behavior was tested**. See [known limitations](known-limitations.md) for all unverified areas.

## 1. Summary

The redesign creates a useful conceptual triad: a daily Now dashboard, a Notes library and a Tools catalog. The code confirms persisted tab/room/pin state and scope-based detail routing. The Notes tab is not fully room-filtered: Lecture hides Tags, while all current rooms have no folder IDs and no note/search filtering. The Now tab carries multiple sections in a narrow sidebar and the Tools tab exposes as many as 21 row actions in All mode before scroll. These are source-visible density facts; whether they feel overloaded requires real iPad observation.

**Priority decisions:** correct the Room-versus-library mental model before any visual treatment; test how the tab switches feel from an open note; simplify or progressively disclose Now/Tools only after observing actual sidebar width and empty content.

## 2. Verified UI facts

- Root UI is `NavigationSplitView`, with the sidebar and scope-dependent detail column (`Views/LibraryView.swift:250-273`).
- Sidebar contains three tabs: Now, Notes, Tools (`Views/SidebarView.swift:4-20,507-533`).
- Now includes search, 4 quick actions, optional pins, optional active-room summary, Continue (up to 3 recent notes), Today metrics plus conditional due data, and room selector (`SidebarView.swift:560-672`).
- Notes includes All Notes, Unfiled, Favorites/count and up to 6 favorite note shortcuts, Quick Capture, Today's Note, Recently Deleted, To-Do (up to 7 tasks), saved workspaces if present, smart collections, tags if any/visible, and folders (`SidebarView.swift:164-278`; `ToDoList.swift:380-432`; `SplitWorkspace.swift:378-430`).
- Tools rows are grouped Study, Make, Focus, Manage; three room configurations display group subsets (`SidebarView.swift:23-47,835-931`).
- Tool rows are pinnable via context menu; folder rows too. A pin section appears only when at least one resolvable pin exists (`SidebarView.swift:403-410,570-585,934-950`).
- Main workspace exposes its own quick actions, creating duplicate entry points for New Note, import and Daily Note (sidebar vs Notes grid) (`NotesGridView.swift:896-921`; `SidebarView.swift:689-695`).
- Built-in/custom Smart Collections and folders are in Notes; custom collections have edit/delete context actions, folder rows expose additional actions (`SidebarView.swift:218-278,403-467`).
- Notes grid has searchable scope results and contextual note actions; swipe actions were not found on note rows, while drag/drop is present (`NotesGridView.swift:166-177,368-420,466-612`).
- Settings, Themes, Backup are toolbar actions on sidebar; About shows bundle version and manually maintained build stamp (`SidebarView.swift:284-353`; `SettingsView.swift:288-337`).
- App language supports English/Arabic and sets layout direction globally; editor canvas explicitly forces left-to-right even in Arabic (`App/InkPadApp.swift:23-26`; `App/AppLanguage.swift:4-63`; `Views/NoteEditorView.swift:549-552`).

## 3. Sidebar assessment

**Code facts:** Tab state is AppStorage-backed. Scope changes auto-select Notes for library scopes and Tools for tool scopes. Opening a pinned item runs the same scope choice. Tab state defaults to Now, but scope defaults to `.allNotes`, so a new install may display a Notes detail while the sidebar tab says Now until route/scope changes; code alone does not establish first-render timing or perceived mismatch (`SidebarView.swift:100,119,483-493`; `LibraryView.swift:7-18`).

**UX observation:** Auto-sync can reduce stale-tab confusion, but a user who intentionally stays on Now may be moved away when opening a tool or note. Whether this feels predictable depends on whether the user's mental model is “three destinations” or “filters over a shared workspace.”

**Recommendation:** Test first-run and return/back flows on iPad. Treat tabs and scope changes as one navigation contract, not independent visuals. Preserve the two-step section stack swap until regression tests show it can be safely changed.

## 4. Now density assessment

Now has **6 fixed or commonly present section blocks**: search/actions, Continue, Today, Rooms, plus Pinned when nonempty and active Room when a room is selected. The Today card is always present; it always shows 3 metrics, even at zero. Due task rows are capped at 3; recent notes at 3; pins are uncapped; the room list has three modes plus All. If no notes exist, Continue's section remains empty. Today emits one empty-state sentence only when no due tasks/cards/distractions exist (`SidebarView.swift:560-672`).

**Overload assessment:** There is meaningful content density, especially with pins, active room and due items. Duplicate quick actions in Notes add route overlap but live in another tab. The density alone does not establish overload on a real iPad sidebar.

**Recommendation:** Before design work, try a short hierarchy exercise with actual iPad screenshots: quick actions and active work first; metrics and rooms lower or collapsible; pin count/order controlled. Keep the recommendation provisional until owner tests whether the Now sidebar is scrollable/accessible at the actual width. Do not remove empty-state info without checking zero-data cases.

## 5. Notes/library assessment

Notes contains a broad library hierarchy and currently has some duplication: favorites count + favorite note shortcuts, quick capture and today's note, then To-Do and saved workspaces before collections/tags/folders. Favorite shortcuts are capped at 6. Recent Deleted is a sheet. The note grid separately repeats create/import/template/daily note actions (`SidebarView.swift:165-217`; `NotesGridView.swift:896-921`).

Room filtering is not coherent with the descriptive brief: code only hides Tags under Lecture. Built-in folder filters are empty; folders therefore remain visible. Notes, collections, search results and pins are not room-filtered in the inspected paths (`SidebarView.swift:43-47,496-505`; `LibraryStore.swift:278-300`). A Room section is visible in Now and chips in Tools, not Notes.

**Risk (specific):** Lecture can hide Tags in Notes without any active-room indicator inside the Notes tab, so a user may believe tags disappeared. Folder visibility is not filtered by the current room definitions, and notes, search results, collections and pins remain unfiltered, so those do not vanish. Avoid describing Rooms as filtering library folders or notes until such filtering is actually implemented.

**Simple Mode discoverability (INFERRED, runtime NOT TESTED):** the Simple Mode toggle lives inside InkPad Insights › Study Toolkit settings (`InsightHubView.swift:286-297`), while Simple Mode hides the InkPad Insights row from the sidebar (`SidebarView.swift:861-863,879-930`). A user who enables it may struggle to find the way back; the command palette's `InkPad Insights` go-to entry and `⌘9` shortcut remain available (`Command/CommandCatalog.swift:100-130`), so disabling is possible, not impossible. Verify on device by enabling Simple Mode and trying to disable it without developer knowledge or direct command search.

## 6. Tools grouping assessment

All Rooms displays 4 + 7 + 4 + 6 = **21 row actions** across groups if counting Focus's sheet tools and all Manage entries; with Simple Mode, five advanced rows are hidden, leaving 16. Group rows scroll inside the sidebar list. The grouping communicates broad intent, but Manage combines reminders, expenses, bookmarks, calculator, chat and plugins. Study with AI and AI Chat share provider infrastructure but have distinct source-defined purposes: note-grounded study artifacts vs general chat (`Models/Library.swift:286-290`). Their conceptual overlap remains a user research question.

**Recommendation:** Keep high-frequency core study tools directly visible; consider More/Customize for advanced/rare tools only after knowing actual row reach and usage. Maintain a direct route (palette or favorites) if moving tools. Test Manage comprehension and whether owners can predict where a tool lives.

## 7. Rooms assessment

Study / Lecture / Create are string IDs with overlapping group membership, not separate data partitions. All Rooms clears the room. Rooms do **not** currently filter notes, search or pins. Every built-in room has `folderIDs: []`, so folders are **not** filtered by the current room definitions either; `visibleFolders` only filters when a room has non-empty folder IDs (`SidebarView.swift:43-47,500-505`; `LibraryStore.swift:278-300`). The only library-side effect is that **Lecture hides the Tags section** in Notes (`SidebarView.swift:496-498,253-260`), and no active-room label appears inside that tab. The code comments call rooms a filter over tools/folders, but behavior supports only tool groups plus the one tag exception.

**Recommendation:** Decide product semantics before changing UI. The least surprising current behavior may be to scope rooms to Tools only. If Notes content should filter, add a visible active-room indicator and explicit clear path, then define folder inheritance, notes, tags, collections, search, pins and empty-state behavior consistently. This recommendation is conditional on owner intent, not a code requirement.

## 8. Pinning assessment

Pins are persistent, ordered strings resolved into live scopes. They may be added from context menus, not through an always-visible touch control; unpin also uses context menu. No reorder interface was found. There is no empty pins placeholder, so the feature is not signposted until users discover a context menu.

**Recommendation:** Pinning is probably not discoverable enough for a touch-first iPad audience if context-menu-only; verify with first-time users. A visible “Pin to Now” affordance or edit mode would improve discoverability, but would alter UI and should be a later implementation decision. Confirm policy for stale pin cleanup and ordering before redesign.

## 9. Arabic/RTL assessment

App language sets RTL direction at the root and applies UIKit semantic direction. Editor canvas deliberately stays LTR; this is documented behavior. Most sidebar labels are literal strings subject to the Bundle hook; dynamically constructed titles use `tr` in some paths. Room names are passed as plain `String` values (`Text(verbatim:)`/`Text(title)`), so they bypass the localization lookup entirely even where the Arabic table has `Study` or `Create`; the Tools group title `Manage` and the room name `Lecture` have no exact table key either. The Now search placeholder's full literal also has no exact table key, though `TextField(tr(...))` calls translation.

**Recommendation:** RTL mechanism exists, but string coverage and truncation/expansion cannot be established statically. Run full Arabic screenshot walkthrough at real sidebar width: long group labels, room chips, zero/large numeric badges, context menus, icons/chevrons, command palette, editor boundary. Keep ink/canvas LTR as currently explicit.

## 10. iPad interaction assessment

The sidebar is SwiftUI `List` with horizontal room `ScrollView`, and the app package supports iPad portrait/landscape. Several feature screens use adaptive LazyVGrid. The editor supports toolbar edge docking, collapsible state, page sidebar, minimap, split note editing and keyboard commands. Source-wide targeted search found no general size-class/Stage Manager or Dynamic Type adaptation policy. Pointer, touch targets, hover, VoiceOver and real Pencil feel remain unverified.

**Needs runtime testing:** landscape vs portrait, 1/3 and narrow windows, Stage Manager, external keyboard, Apple Pencil with pressure, finger drawing preference, stylus-as-keyboard warning flow, VoiceOver, larger text, RTL, reduced motion/transparency.

## 11. Navigation consistency assessment

The sidebar tab selection and detail scope are separate state; routing helpers synchronize them, and `scope` changes have a second synchronization hook. The deferred open-note path prevents changing stacks with different path types. This creates a strong but nontrivial contract. Back behavior depends on NavigationStack and SplitView behavior, not verified here. Settings/backup/theme are sheets, tool pages live in detail, some features open CommandSheet, and editor features open sheets, inspector, popover or full-screen covers.

**Recommendation:** Any visual redesign that changes whether rows select a scope, open a sheet, or push a note needs interaction tests and destination mapping. Do not collapse all actions to one generic navigation handler without preserving distinctions.

## 12. Discoverability issues

- Context-menu-only pin/unpin.
- Features absent from global palette's fixed go-to list: Boards, Infinite Canvas, Web Research, Meeting Notes, Bookmarks.
- Quick Capture, Today's Note and New Note have multiple entry points, which can help speed but add duplicated affordances.
- Manage/Utilities has a heterogeneous set; discovery may depend on icon literacy and labels.
- Simple Mode setting is inside InsightHub's Study Toolkit settings, which may be hard to find unless the user visits that tool; once enabled it also hides the Insights row, so returning to the toggle may depend on the command palette route (INFERRED; runtime NOT TESTED).
- No active-room indicator in Notes, despite Lecture hiding Tags.

These are code-grounded entry-point facts; difficulty is inferred and needs user testing.

## 13. Redundant or ambiguous destinations

- Study with AI and AI Chat share AI providers but source descriptions distinguish note-grounded study from general chat.
- `Today / Up Next` dashboard is a command-sheet destination, distinct from Now's Today section.
- `Favorites` scope and favorite note shortcuts both appear in Notes.
- Sidebar Now quick actions duplicate Notes-grid create/import/daily note actions.
- Graph is a tool row and auto-syncs tab to Tools, but main detail branch appears in Notes' default NavigationStack. This may be a deliberate internal architecture workaround; test visible relationship.
- Focus/Focus Time/Flowmodoro/Focus Garden/Distraction Box are related but distinct interaction concepts; group semantics may need explanation.

## 14. Risky components for redesign

1. `LibraryView` scope/shownScope/path synchronization and stack identity (`LibraryView.swift:83-203,250-273`).
2. `SidebarView` combines routing, persisted state, rooms, pin IDs, filtering and many local actions (`SidebarView.swift:87-953`).
3. `NoteEditorView` owns extensive transient state and modal routing; editor save lifecycle delegates to EditorSession/CanvasController.
4. Store persistence schemas (`LibraryIndex`, `NoteMetadata`, `WorkspaceFile`) and backup/sync compatibility.
5. `Localizer` Bundle method hooks, app locale/direction and verbatim user-authored text.
6. AI Firewall: every text source and feature pathway must respect note/folder access.

## 15. Components safe to improve independently

Lower coupling candidates, subject to normal tests: isolated labels and empty-state copy; purely presentational theme tokens/cards; `PageNavigator` or room-chip visual hierarchy while retaining existing callbacks/state; `AboutView` presentation while retaining build stamp source; tool group section spacing. “Safe” here means lower coupling inferred from APIs, not proven safe at runtime. Arabic keys must be added alongside any new UI strings.

## 16. Runtime testing needed

- Real iPad first-run, note creation, save, reopen, back and tool switching.
- All sidebar tabs with All/each room, active-room affordance and pins.
- Tag/folder contents/search under each room, especially Lecture.
- Pin/unpin/deleting destination/relaunch.
- Settings, themes, backup, recently deleted, command palette, search and Quick Capture.
- Editor tools with Apple Pencil, finger, third-party stylus, keyboard, text boxes, image/PDF import, page reorder, undo/redo, export and autosave.
- Arabic, RTL menus, long labels, VoiceOver, Dynamic Type and accessibility contrast/targeting.
- Permissions/network/service states for audio, speech, reminders, AI and sync.
- Narrow windows, Stage Manager, reduced motion, theme Glass fallback, memory/performance.

## 17. Design recommendations

1. Before visual design, make a room behavior decision. Current code supports room-filtered tool groups and a Lecture-only tag hide, not filtered folders or notes.
2. Design Now around the highest-frequency workflow only if user/device testing confirms current vertical load is burdensome. Consider collapse/move controls rather than deleting metrics/sections; preserve useful empty state.
3. Make the active room visible in every affected surface, or ensure rooms affect Tools only. Avoid silent hiding.
4. Add a visible discovery route for pinning only after confirming owner wants pins to be prominent; decide ordering and stale-item policy.
5. Use progressive disclosure for advanced tools based on usage and screen-height tests. Ensure palette/search or Customize can still reach hidden tools.
6. Treat routing and persistence as non-visual contracts. Redesign section headers/spacing/cards independently, but preserve their actions and state write paths.
7. Validate Arabic translation coverage and long-label behavior before finalizing widths.

## 18. Open questions for the owner

1. Should Now be simplified before visual design starts? **INFERRED:** test density first; six common/conditional groups plus quick actions and metrics make simplification plausible, not proven necessary.
2. Should Rooms filter only Tools, or also Notes/folders/tags? **SUPPORTED BY CODE:** only tool groups are consistently filtered; Lecture hides Tags. Product intent is **UNKNOWN**; recommend Tools only unless a visible library-filter model is designed.
3. Is pinning discoverable enough for iPad users? **INFERRED:** context-menu-only entry suggests low discoverability; needs user test.
4. Should advanced tools move behind More/Customize? **INFERRED:** possible due to 21 All-mode rows; decide after usage and viewport testing.
5. Are three tabs enough? **NEEDS RUNTIME TESTING:** source alone cannot establish user mental model.
6. Does automatic tab switching help or confuse? **NEEDS RUNTIME TESTING:** source confirms behavior, not predictability.
7. Which sections should collapse by default? **INFERRED:** none can be chosen confidently without device screenshots/use data; consider Today details, Rooms, or advanced groups as test candidates.
8. Which parts are safe for visual redesign? **SUPPORTED BY CODE:** visual-only section/chip/card styling can be isolated if bindings/actions stay intact; verify Arabic and accessibility.
9. Which parts are risky? **SUPPORTED BY CODE:** `scope`/`shownScope`/`path`, room-tab sync, pin resolution and editor persistence.
10. What must be tested on a real iPad? **NEEDS RUNTIME TESTING:** Pencil/stylus/keyboard, back navigation, split layouts, Arabic RTL, Room/Tags interaction, pin discovery, autosave and permission-dependent flows.

## 19. Owner-facing direct answers

- **Should Now be simplified?** **INFERRED:** likely worth testing a reduced/collapsible version first; do not commit to removal based on code count alone.
- **Rooms?** **SUPPORTED BY CODE:** currently behave as tool-group filters, except Lecture also hides Tags. Decide whether to remove that exception or formally model a library filter.
- **Pinning?** **INFERRED:** discoverability is likely weak because only context menus add/remove pins; test with first-time iPad users.
- **Advanced tools?** **INFERRED:** consider More/Customize for rare advanced entries, but retain direct discovery routes.
- **Three tabs?** **NEEDS RUNTIME TESTING:** likely an adequate starting model, but cannot infer sufficiency from architecture.
- **Auto-switching?** **NEEDS RUNTIME TESTING:** code is consistent for listed scopes; graph/detail grouping and back behavior need testing.
- **Collapse by default?** **INFERRED:** test optional Today details / advanced tool groups; keep core actions visible.
- **Safe visual work?** **SUPPORTED BY CODE:** styling of independent rows/cards/chips with unchanged handlers and state contracts.
- **Risky work?** **SUPPORTED BY CODE:** navigation, persisted room/pins, editor state, files, localizer and AI access paths.
- **Real iPad tests?** **NEEDS RUNTIME TESTING:** Pencil pressure/feel, keyboard/stylus interactions, layout, RTL, context menus, autosave/relaunch, navigation and permissions.