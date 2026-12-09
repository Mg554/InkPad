# InkPad Architecture Discovery

**Scope:** read-only source inspection of the current `main` checkout, with special attention to sidebar commit `2d1f5c5` (`feat: reorganize sidebar into Now, Notes and Tools with rooms`). The `.craft/sidebar-design-brief.md` was treated as context, not evidence. No app code or behavior was changed. No runtime was launched, so runtime claims are labeled **NOT TESTED**.

## Start here

- Designers: start with [UX assessment](ux-assessment.md), then [navigation and state](navigation-and-state.md) and [component inventory](component-inventory.md).
- Developers: start with [application architecture](application-architecture.md), then [data and persistence](data-and-persistence.md), [feature registry](feature-registry.md), and the diagram index below.
- Before changing sidebar routing, read the sidebar and navigation sections together. They share persisted tab state, a `LibraryScope` binding, `CommandCenter`, and a separate `shownScope`/navigation path.
- Before any code change, read [behavior contracts](behavior-contracts.md), [product decisions](product-decisions.md) and [priority and gates](priority-and-gates.md).

## Screenshot scope

Source-code discovery and these architecture documents do not depend on screenshots. Screenshots are supplementary evidence for visual and runtime UX only; they are never a substitute for the source mapping or the Mermaid diagrams. The one owner-supplied screenshot referenced in this set (Now tab with All Notes) is treated as reported evidence and explained from code in [navigation and state](navigation-and-state.md#investigated-now-selected-while-the-workspace-shows-all-notes).

## Documents

| Document | Purpose |
|---|---|
| [Application architecture](application-architecture.md) | App root, composition, editor, tools, services, main code facts and evidence. |
| [Component inventory](component-inventory.md) | UI component ownership, visible areas, state, dependencies, persistence, implementation status. |
| [Feature registry](feature-registry.md) | Tool-by-tool entry, destination, services, room/Simple Mode/pinning/palette behavior. |
| [Navigation and state](navigation-and-state.md) | Root routing, sidebar synchronization, rooms, pins, flows and state transitions. |
| [Data and persistence](data-and-persistence.md) | Library/workspace stores, note files, UserDefaults, derived/transient state. |
| [Known limitations](known-limitations.md) | Source-supported gaps and runtime checks still required. |
| [UX assessment](ux-assessment.md) | Separate code facts, UX implications, recommendations and owner decisions. |
| [Behavior contracts](behavior-contracts.md) | Expected vs current behavior, discrepancies and acceptance criteria for eight core features. |
| [Product decisions](product-decisions.md) | Alternatives and trade-offs for the five open choices; each is OWNER DECISION REQUIRED. |
| [Data integrity and regression](data-integrity-and-regression.md) | Data surfaces at risk, per-change preservation requirements and regression tests. |
| [Priority and gates](priority-and-gates.md) | P0-P3 definitions, product vs engineering tasks, and the phase approval gate. |
| [Diagram validation](diagram-validation.md) | Render results and per-diagram node-to-source mapping, with inferred edges listed separately. |
| [Implementation status](implementation-status.md) | What the owner-approved implementation brief changed, which older statements are now historical, and what remains unverified. |

## Diagrams

- [Application architecture](diagrams/application-architecture.md)
- [UI component hierarchy](diagrams/ui-component-hierarchy.md)
- [Navigation state machine](diagrams/navigation-state-machine.md)
- [User interaction flows](diagrams/user-interaction-flows.md) (a Markdown file holding one Mermaid flow per workflow)
- [Data and persistence](diagrams/data-and-persistence.md)
- [Feature dependency map](diagrams/feature-dependency-map.md)
- [Responsive iPad layout](diagrams/responsive-ipad-layout.md)

## Terminology (English / Arabic)

| English | Arabic |
|---|---|
| Now | الآن |
| Notes | الملاحظات |
| Tools | الأدوات |
| Rooms | الغرف |
| Study | دراسة |
| Lecture | محاضرة |
| Create | إنشاء |
| All Rooms | كل الغرف |
| Pin to Now | ثبّت في الآن |
| Pinned | المثبّتة |
| Continue | تابع |
| Today | اليوم |
| Quick Capture | التقاط سريع |
| Simple Mode | الوضع البسيط |
| More | المزيد |
| Customize | تخصيص |

These are the intended bilingual UI terms for design discussion. Current source rendering differs in places: room names are shown as plain strings (not localized), and some exact keys are missing (see [known limitations](known-limitations.md)).

## Evidence conventions

File references are repository-relative and include line ranges where read. `VERIFIED` means the cited source directly expresses the claim; it does not mean runtime operation was exercised. `INFERRED` means the code strongly suggests behavior but does not establish it end to end. `NOT IMPLEMENTED` means no implementation was found in the inspected code. `NOT TESTED` means runtime or device behavior needs exercising. `UNKNOWN` means evidence was insufficient. Code-derived findings do not establish that the UI is usable, accessible, or correct at runtime.

## Coverage and limitations

The app root, navigation, sidebar, note editor, core stores, persistence paths, tool entry points, localization mechanism, command palette, settings/About, and representative feature implementations were inspected. The repository has 243 Swift files and roughly 71,874 Swift source lines. It was not practical to fully read every implementation line of every tool in this discovery pass; the registry records confirmed entry/implementation evidence and calls out areas requiring focused runtime or code review. No target documentation file existed before this work. The supplied prompt attachment was read from its read-only saved path. Subagent attempts failed due free-tier rate limits; discovery continued directly.

**Unverified:** all runtime interactions, Apple Pencil feel/pressure, VoiceOver and Dynamic Type behavior, narrow-window behavior, Arabic rendering on device, sync/backup recovery, persistence across actual relaunch, and error paths. No files outside `docs/architecture/` were intentionally modified.