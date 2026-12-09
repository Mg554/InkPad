# Priority and Implementation Gates

This document defines severity, separates product decisions from engineering work, and sets the gate every future phase must pass. Nothing here is approved for implementation.

## Severity definitions

| Level | Definition | Typical examples in this discovery |
|---|---|---|
| **P0** | Core functionality, data integrity or a critical navigation blocker | No P0 was established by source review. A crash or data-loss bug found at runtime would be P0. |
| **P1** | Major usability problem | Tab/detail mismatch; Simple Mode hiding its own toggle's location; Lecture hiding tags with no indicator; stale pins that can never resolve |
| **P2** | Improvement with moderate impact | Uneven command-palette coverage; duplicated quick actions; broad Manage group; missing Arabic keys |
| **P3** | Visual polish | Sidebar hierarchy, card styling, Liquid Glass treatment |

Severity of the P1/P2 findings is `INFERRED` from source and the design brief; none has been reproduced at runtime.

## Product decisions versus engineering tasks

| Kind | Item | Depends on | Status |
|---|---|---|---|
| Product | Room scope (tools only vs library) | Owner | APPROVED (#1) |
| Product | Pin opens and tab switching | Owner | APPROVED (#2) |
| Product | Orphan pin policy | Owner | APPROVED (#3) |
| Product | Independent Notes/Tools state | Owner | APPROVED (#4) |
| Product | Quick Capture workflow | Owner | APPROVED (#5) |
| Product | Simple Mode: what it should hide and where its toggle lives | Owner | APPROVED (#6), then engineering |
| Product | Graph treated as a tool | Owner | APPROVED (#7) |
| Engineering | Missing Arabic table keys (`Lecture`, `Manage`, search placeholder, `pages`) | Wording review | Ready to queue |
| Engineering | Runtime test pass on iPad (navigation, Pencil, Arabic, persistence) | None | Ready to queue, needs device |
| Engineering | Accessibility audit (VoiceOver, Dynamic Type, target sizes) | None | Ready to queue |
| Engineering | Daily-note fallback made explicit | Decision 5 | Blocked on decision |
| Engineering | Prune or surface orphan pins | Decision 3 | Blocked on decision |
| Engineering | Tab/scope consistency | Decision 2 | Blocked on decision |
| Engineering | Native Liquid Glass adoption (if wanted) | Design approval | Not implemented today; blocked on design |

## Implementation gate

Only one approved phase runs at a time. A phase is not complete until it reports:

1. **Changed files** — exact paths.
2. **Reason for each change** — which contract or decision it serves.
3. **Before/after behavior** — including the state table for navigation changes.
4. **Build and test results** — simulator and device, with exact commands; Playgrounds/device if UI changed.
5. **Regression results** — from the checklist in [data-integrity-and-regression.md](data-integrity-and-regression.md).
6. **Remaining limitations** — new and old, with status labels.

No phase may be merged without an explicit owner approval of its product decision (if any) and its regression results.

## Proposed phase sequence (not approved)

| Phase | Content | Gate |
|---|---|---|
| 0 | Owner decisions 1-7 | **APPROVED** (see [product-decisions.md](product-decisions.md)) |
| 0.5 | Pre-implementation package: source mapping, dependencies, sequence, acceptance criteria, persistence changes | After Phase 0; no code until the owner approves the package |
| 1 | Arabic key coverage + docs corrections | Independent of decisions |
| 2 | Simple Mode discoverability | After decision 6 (cheapest P1 fix, touches only `simpleMode`) |
| 3 | Tab/scope consistency (including Graph classification) | After decisions 2 and 7 |
| 4 | Pin lifecycle + orphan policy | After decision 3 |
| 5 | Room filtering (if approved) | After decision 1 |
| 6 | Quick Capture refinement | After decision 5 |
| 7 | Visual redesign / Liquid Glass (if approved) | After design approval |

Phases 1-7 are proposals only; ordering may change after the owner approves the pre-implementation package. Simple Mode sits ahead of tab/scope because it is small and addresses a P1 discoverability problem.

## Phase report template

```markdown
## Phase N - <name>
Status: PROPOSED | APPROVED | DONE

Changed files:
- <path>

Reason:
- <decision or contract>

Before / after behavior:
- <state table or screenshot-free description>

Build and test results:
- <exact command> -> <result>

Regression results:
- <test> -> <pass/fail/not run>

Remaining limitations:
- <label> <description>
```

## Current gate status

- Phase 0: **DONE** — all seven decisions are APPROVED ([product-decisions.md](product-decisions.md)).
- Phase 0.5: **SUPERSEDED** by the owner's approved implementation brief, which set its own phases and gates.
- Implementation Phases 0-4 (brief): **DONE in code**; device and visual verification remain with the owner. See [implementation-status.md](implementation-status.md).
- No commit has been made in this session.