# Implementation Status

Record of the owner-approved implementation brief (Phases 0-4), as implemented in the working tree on 7-8 December 2026. It is the current-truth companion to the discovery documents: where an older document describes the pre-implementation behavior, this file wins.

Runtime is **NOT TESTED** unless stated. The only runtime evidence so far is a simulator smoke test (English and Arabic launches) and successful installs/launches on the owner's iPad. The owner confirmed Phases 0-3 on device; Phase 4 visual checks are pending.

## Phase summary

| Phase | Content | Code | Device |
|---|---|---|---|
| 0.1 | Arabic sidebar strings, RTL-safe folder rows | DONE | Owner-confirmed; RTL visuals NOT TESTED |
| 0.2 | Pin lookup `O(pins × scopes)` → `O(scopes + pins)` | DONE | Owner-confirmed |
| 0.3 | Five palette entries; comments on three silent switches | DONE | Owner-confirmed |
| 0.4 | Simple Mode toggle in Settings (same key) | DONE | Owner-confirmed |
| 0.5 | Build stamp `5 · 7 Dec 2026` | DONE | Package still reports `0.2.0 (4)` |
| 1 | D2 tab preservation, D4 shared scope, D7 Graph in Notes | DONE | Owner-confirmed |
| 2 | D1 rooms never hide library content, D6 Simple Mode consistency | DONE | Owner-confirmed |
| 3 | D5 Quick Capture safety + sidebar app name removed | DONE | Owner-confirmed |
| 4 | Visual first pass: Now density, pins, motion, glass | DONE in part | Visual review pending |
| 4b | Sidebar column width, Quick Actions merge, safe-area pass, empty-section rule | DONE in code | Device/visual verification pending |

## Statements that are now historical

These statements in the discovery documents described the pre-implementation code and no longer hold:

| Old statement | Where | Now |
|---|---|---|
| `syncTab` maps scope to tab; tab auto-switches | navigation-and-state, diagrams | `syncTab` is deleted. Only an explicit tab tap changes `sidebarTab` (`SidebarView.swift`). |
| Lecture hides the Tags section | navigation-and-state, known-limitations, UX assessment, rooms diagram | Tags show in every room. `showsTags` is deleted. |
| Graph is a Tools › Make row mapped to the Tools tab | feature registry, sidebar notes, diagrams | Graph is a Notes › Library row; `section(of:)` maps it explicitly to `notes`. `GraphView`, palette entry and pinning are unchanged. |
| Room selector and active-room summary live in Now | sidebar inventory, diagrams | Both are removed from Now. Tools keeps the chips and a badge with a Clear (×) action. |
| Pinned list is unbounded with no empty state | component inventory | Max six with Show all / Show Less, a hint when empty, and Move Up / Move Down in the context menu. |
| Simple Mode only hides 5 sidebar rows and 4 editor buttons | known-limitations | It also filters pinned destinations, palette entries and the ⌘9 Insights shortcut, all from `SimpleModePolicy.hiddenScopes`. Settings is never hidden. |
| Quick Capture falls back to a text note titled `Daily Note` | navigation-and-state, known-limitations | The fallback is removed. Failure keeps the words and offers Retry or an explicit destination picker. |
| Sidebar shows the app name `InkPad` | UI element registry | The `navigationTitle` was removed. |
| Build stamp is `4 · 4 Dec 2026` | About rows | `5 · 7 Dec 2026`. |

## Verified in source after implementation

- `sidebarTab` is written only by the tab bar (`SidebarView.swift`).
- Rooms never hide notes, folders, tags, collections, search results or pins; `folderIDs` remains dormant and untouched.
- Simple Mode applies to the sidebar rows, pinned rows, palette and ⌘9 shortcut through one policy type (`Models/SimpleModePolicy.swift`), and to the four editor buttons as before.
- Stored pin IDs are never pruned; Simple Mode filtering happens at render time only.
- Quick Capture no longer creates a note on the failure path; it keeps the text and ink and shows Retry and a text-note destination picker.
- The two-step section swap and `noteAfterSwitch` were not modified.

## Phase 4b — remaining visual items (code-complete, verification pending)

Implemented after the first Phase 4 pass; all four items are code-complete and await device/visual verification by the owner.

1. **Sidebar column width:** `SidebarView` in `LibraryView.splitView` carries `.navigationSplitViewColumnWidth(min: 280, ideal: 320, max: 360)`. Container-relative; no device-model checks; the system clamps it in Split View, Stage Manager and narrow windows, in LTR and RTL.
2. **Duplicate Quick Actions:** the canonical section is Now's quick-actions grid in the sidebar. "Import a File" and "Find a Template" were the only actions the workspace card row had that Now lacked, so they were merged into Now (with `DocumentPicker` and `TemplateGallery` sheets and the same `importPDFs` logic, `into: nil`). "New Note" and "Daily Note" duplicated Now's "New Note" and "Today's Note" (same `dailyNote` action; Now's task filter is a superset) and were dropped with the card row. The workspace keeps its "New" toolbar menu (templates, text notes, import) — a menu, not a Quick Actions section. `QuickActionCard`, `QuickActionLabel` and `openDailyNote` were removed as dead code. No accessibility identifiers or keyboard shortcuts existed on the removed cards; destinations are preserved.
3. **Safe areas:** audited tab bar (VStack layout, container-relative padding), pinned/Continue/Today/Up Next (list rows), `selectionBar` (already `.padding(.bottom, 16)`), FocusPill (24), CommandToast (30), floating controls (`FloatingPlacement` fractions clamped 4–96%), and `ThemeBackground` (`.ignoresSafeArea()` on a hit-testing-disabled background only — intentional bleed, no controls there). One fix: `OrganizeBanner` had no bottom padding and could sit under the Home indicator; it now matches the Focus pill's 24 pt. No fixed device-specific constants were added; RTL introduces no physical-direction assumptions (chevrons already flip; room chips scroll horizontally and mirror automatically).
4. **No empty section, extended to Notes and Tools:**
   - To-Do: `SidebarToDo` now renders `EmptyView` when no task is open or due — header, quick-add and "All Tasks" disappear together; task adding remains in the Planner (Tools › Planner, ⌘3).
   - Workspaces and Tags were already conditional on non-empty data.
   - Folders: deliberately **not** hidden when empty. The header's plus button is the only user-facing folder-creation entry point (every other `createFolder` caller is automatic: Daily Notes, Smart Notes, Thinking, organize groups, PDF parts), so hiding the section would make folders uncreatable. The section always contains a visible eligible control.
   - Smart Collections and Library are structural (fixed rows) and never empty.
   - Tools: audited — the Room section always renders chips, and every group keeps at least two non-advanced rows even in Simple Mode (Study 2, Make 5, Focus 4, Manage 5), so no Tools section can render empty.
   - Tab-level: each tab always keeps at least one non-empty section; the workspace's `ContentUnavailableView` empty states are preserved.
   - Visibility is based on the final filtered data each section already renders (`shown`, `allTags`, `workspaces`, `visibleFolders`, `pinned` with the Simple Mode filter). Locked notes stay listed (gated on open) — existing intentional behavior, unchanged.

## Still open

- **Device verification:** full navigation matrix, Room and Simple Mode acceptance, backup restore, sync, locked notes (owner).
- **Visual review:** sidebar width, glass treatment, tab motion, Arabic RTL, long labels, Stage Manager (owner/designer).
- **Phase 4b items:** code-complete (column width, Quick Actions merge, safe-area pass, empty-section rule); device and visual verification pending.
- **Risk:** `.glassEffect` requires an SDK that exposes it. It builds with Xcode 26.5; Swift Playgrounds availability is unverified.
- **Not done:** `⌘` shortcut policy for hidden tools, a Manage Pins interface, and any persisted draft for Quick Capture across termination.
- **No commit** was made: the owner has not authorized one in this session.