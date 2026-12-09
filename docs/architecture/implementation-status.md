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
| 4 | Visual first pass: Now density, pins, motion, glass, width left open | DONE in part | Visual review pending |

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

## Still open

- **Device verification:** full navigation matrix, Room and Simple Mode acceptance, backup restore, sync, locked notes (owner).
- **Visual review:** sidebar width, glass treatment, tab motion, Arabic RTL, long labels, Stage Manager (owner/designer).
- **Phase 4 items left open:** sidebar width in portrait/landscape, duplicate Quick Actions, safe-area handling, global "no empty section" rule outside Now.
- **Risk:** `.glassEffect` requires an SDK that exposes it. It builds with Xcode 26.5; Swift Playgrounds availability is unverified.
- **Not done:** `⌘` shortcut policy for hidden tools, a Manage Pins interface, and any persisted draft for Quick Capture across termination.
- **No commit** was made: the owner has not authorized one in this session.