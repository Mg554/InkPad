# Product Decisions

**Decision Status: APPROVED**
**Scope: Seven product decisions before implementation**

The following decisions are approved by the product owner and supersede the advisory recommendations where applicable. They authorize product behavior design, not unrestricted code changes.

**Implementation:** these decisions were implemented in Phases 0-4 of the owner's implementation brief. See [implementation-status.md](implementation-status.md) for the exact code changes, the items that are now historical, and the remaining device/visual verification.

## Official Product Owner Decisions

### Decision 1 - Room Scope

**Approved: Option C - Tools + Explicit User-Controlled Library Filter**

Rooms filter their associated tool groups by default.

They must NOT automatically hide notes, folders, tags, collections or search results.

Library filtering is a separate, explicit user-controlled action.

Requirements:
- Provide an optional "Filter Library by Room" control.
- Show a clear active-filter indicator in Notes.
- Provide a one-action "Clear Filter" control.
- Never silently hide user content when switching rooms.
- Preserve the existing library navigation architecture.

### Decision 2 - Pinned Destinations and Tab Switching

**Approved: Option B - Preserve the Current Sidebar Tab**

Now, Notes and Tools represent sidebar browsing modes, independent of the currently opened main-workspace destination.

Opening a pinned destination must not automatically switch the active sidebar tab.

The same preservation rule applies to destinations opened from Now's Continue and other dashboard shortcuts.

Explicit tab selection by the user changes the sidebar browsing mode.

Do not create independent detail navigation stacks for each tab.

### Decision 3 - Orphaned Pins

**Approved: Option A - Preserve Unresolved Identifiers**

- Never automatically prune unresolved identifiers on launch.
- Do not silently delete persisted pin data.
- Continue omitting unresolved destinations from the regular pin list.
- Defer an explicit Manage Pins interface to a future phase.
- Any future cleanup must require an explicit user action.

Data preservation takes priority over automatic storage cleanup.

### Decision 4 - Notes and Tools State

**Approved: Option A - Shared Scope**

Keep the existing shared `LibraryScope` and navigation architecture.

Sidebar tab selection and main-workspace destination are separate states.

Do not introduce independent per-tab detail stacks or duplicate navigation paths.

Preserve existing Back behavior and the documented section-switch workaround.

### Decision 5 - Quick Capture

**Approved: Option A - Append to Today's Note**

Quick Capture remains a timestamped capture workflow that appends to Today's Note.

Do not introduce a dedicated Inbox note at this stage.

However:
- Remove silent fallback to a generic Daily Note.
- Preserve captured content when an operation fails.
- Present a clear recovery message with Retry and an explicit alternative save action.
- Never silently redirect content to an unexpected destination.

### Decision 6 - Simple Mode

**Approved: Option A - Move the Toggle to Main Settings, With Consistent Visibility Rules**

Keep one canonical Simple Mode setting.

Move its control to the main Settings interface.

Preserve the currently documented hide list:
- Five sidebar tools.
- Four editor toolbar actions.

Apply the visibility policy consistently across:
- Sidebar.
- Pinned Items.
- Command Palette.
- Keyboard shortcuts.

Simple Mode controls interface complexity, not feature availability or user-data access.

No hidden feature should become inaccessible as a result of this change.

### Decision 7 - Graph

**Approved: Option B - Treat Graph as a Notes / Library View**

Graph belongs conceptually to Notes because its navigation operates on notes and tags.

Move its entry point into the Notes experience.

Preserve:
- GraphView implementation.
- Note navigation.
- Tag navigation.
- Command Palette access.
- Pinning support.

Do not duplicate the Graph implementation or create a second independent graph state.

## Decision status

| # | Decision | Approved option | Current code matches? | Status |
|---|---|---|---|---|
| 1 | Room scope | C: tools + explicit library filter | **No.** No library-filter control exists, and Lecture currently hides the Tags section (`SidebarView.swift:496-498`), which the decision forbids automatically | APPROVED, change required |
| 2 | Pinned destinations and tab switching | B: preserve the sidebar tab | **No.** `SidebarView.open(_:)` sets the tab before navigating (`SidebarView.swift:761-769`), and `syncTab` re-maps on scope change (`483-493`) | APPROVED, change required |
| 3 | Orphaned pins | A: preserve unresolved identifiers | **Yes.** IDs are omitted from the list but never pruned (`SidebarView.swift:121-141`) | APPROVED, matches current |
| 4 | Notes and Tools state | A: shared scope | **Yes.** One shared `scope` binding (`LibraryView.swift:7-18,250-253`) | APPROVED, matches current |
| 5 | Quick Capture | A: append to Today's Note | **Partly.** It appends to the daily note, but falls back silently to a text note titled `Daily Note` (`StudyToolViews.swift:144-157`) | APPROVED, change required |
| 6 | Simple Mode | A: toggle in Settings, consistent visibility | **No.** Toggle lives in InkPad Insights (`InsightHubView.swift:286-297`), and pinned rows ignore `simpleMode` (`SidebarView.swift:121-152`) | APPROVED, change required |
| 7 | Graph | B: Notes/library view | **No.** Graph is listed in Tools › Make and mapped to the Tools tab (`SidebarView.swift:485-488,892`) | APPROVED, change required |

## Affected source files (initial map)

This is a preliminary map from the inspected code, not an approved plan.

| # | Affected files (initial) |
|---|---|
| 1 | `Views/SidebarView.swift` (room definitions, tag hiding, folder filtering, room UI); Notes surface for the filter indicator and Clear action (likely `Views/NotesGridView.swift` or the Notes tab in `SidebarView.swift`); Arabic table files. **New persisted filter state would be a persistence change** (see below). |
| 2 | `Views/SidebarView.swift` (`open`, `quickNewNote`, `openTodayNote`, `openNote`, `syncTab`, the `onChange(of: scope)` hook). |
| 3 | None required now. `Views/SidebarView.swift:121-141` already preserves IDs; a future Manage Pins screen would be new UI. |
| 4 | None required. |
| 5 | `Views/StudyToolViews.swift` (`QuickCaptureSheet.capture`); `Features/StudyFeatures.swift` (`QuickCapture`); recovery UI with Retry and an alternative save action; Arabic table files. |
| 6 | `Views/InsightHubView.swift` (remove toggle); `Views/SettingsView.swift` (add toggle); `Views/SidebarView.swift` (hide list and pinned-row policy); `Command/CommandCatalog.swift` (palette visibility); `Command/CommandPalette.swift` (`CommandShortcuts`); Arabic table files. |
| 7 | `Views/SidebarView.swift` (remove Graph from Tools row, adjust `syncTab`, add a Notes entry); `Views/LibraryView.swift` section mapping; pin support already exists (`PinnedDestination.from(.graph)`); palette entry stays. |

### Persistence changes (condition 5)

- Decision 1 may need **one new persisted key** for the explicit library filter (and possibly its "by room" state). Exact key names are not chosen here and must not be added without approval.
- Decisions 2, 3, 4, 5, 6 and 7 can reuse existing storage (`sidebarTab`, `sidebarPins`, `simpleMode`, daily-note content). Decision 6 keeps the same `simpleMode` key while moving the control.
- Existing keys must remain readable with their current defaults (`Views/SidebarView.swift:100-102`).

## Implementation conditions

> These decisions authorize product behavior design, not unrestricted code changes.
>
> Before implementation:
> 1. Map each decision to the affected source files.
> 2. Identify dependencies and regression risks.
> 3. Provide an implementation sequence.
> 4. Define acceptance criteria.
> 5. Identify any required persistence changes.
>
> Implement in small, independently testable phases.
>
> Preserve user data, `LibraryScope`, editor sessions and existing working behavior.
>
> Do not commit, push or publish without explicit authorization.
>
> All new user-facing strings must have Arabic translations.
>
> Maintain SwiftUI and Swift Playgrounds compatibility.

Where each condition currently stands:

| Condition | State in this documentation set |
|---|---|
| 1. Source-file mapping | Initial map above (preliminary). Full per-file mapping still to be confirmed before coding. |
| 2. Dependencies and regression risks | [data-integrity-and-regression.md](data-integrity-and-regression.md) (C1-C10) and [application architecture](application-architecture.md). |
| 3. Implementation sequence | Proposed phases in [priority-and-gates.md](priority-and-gates.md); not yet re-ordered for these decisions and not approved. |
| 4. Acceptance criteria | [behavior-contracts.md](behavior-contracts.md); needs reconciliation with the approved options (e.g. tabs preserved, Graph in Notes, Simple Mode consistency). |
| 5. Persistence changes | Only Decision 1 may need a new key; existing keys stay compatible ([data-and-persistence.md](data-and-persistence.md)). |

## Evidence behind each decision (current behavior, source-verified)

| # | Current behavior | Evidence |
|---|---|---|
| 1 | Rooms select tool groups; Lecture hides Tags; folders unfiltered (empty `folderIDs`); notes/search/pins unfiltered | `SidebarView.swift:43-47,496-505`; `LibraryStore.swift:278-300` |
| 2 | Opening a pin/tool note sets the tab; scope changes re-map the tab | `SidebarView.swift:483-493,743-769` |
| 3 | Pins are JSON strings resolved per render, never pruned | `SidebarView.swift:121-141` |
| 4 | One `scope` binding shared by sidebar and detail | `LibraryView.swift:7-18,250-253` |
| 5 | Quick Capture appends to the daily note, with a silent fallback | `StudyToolViews.swift:109-160`; `StudyFeatures.swift:66-80`; `LibraryStore.swift:938-948` |
| 6 | Toggle in Insights; 5 rows + 4 editor buttons hidden; pins exempt | `InsightHubView.swift:286-297`; `SidebarView.swift:861-863`; `NoteEditorView.swift:1478-1517` |
| 7 | Graph in Tools › Make; tab mapped to Tools; detail in the Notes fallback stack | `SidebarView.swift:485-488,892`; `LibraryView.swift:148-155` |

## Notes

- The earlier advisory option analysis was replaced by this approved record. Current-behavior evidence remains in [navigation-and-state.md](navigation-and-state.md), [known-limitations.md](known-limitations.md) and [data-and-persistence.md](data-and-persistence.md).
- No implementation is authorized by this file alone; the five conditions above must be completed first.
- Runtime behavior of every decision remains **NOT TESTED**.