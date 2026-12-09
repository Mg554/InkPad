```mermaid
stateDiagram-v2
    state "LibraryView root" as Root
    state "Sidebar tabs" as Tabs {
        state "Now" as Now
        state "Notes" as NotesTab
        state "Tools" as Tools
        [*] --> Now
        Now --> NotesTab: select tab or open library scope
        Now --> Tools: open tool scope
        NotesTab --> Now: select tab
        NotesTab --> Tools: open tool scope
        Tools --> NotesTab: open note, folder, tag or collection
        Tools --> Now: select tab
        Now --> Now: unmapped scope, syncTab no-op
        NotesTab --> NotesTab: unmapped scope, tab unchanged
        Tools --> Tools: unmapped scope, possible stale tab
    }
    state "Detail routing" as Detail {
        state "Notes section stack" as NotesScope
        state "Tool section stack" as ToolScope
        state "Note open in path" as NotePath
        state "Two-step section swap" as DetailSwap
        state "Graph: tab Tools, detail in Notes fallback (visible effect NOT TESTED)" as GraphSplit
        [*] --> NotesScope
        NotesScope --> ToolScope: scope changes to tool destination
        ToolScope --> NotesScope: scope changes to library destination
        NotesScope --> NotePath: open note UUID
        NotePath --> NotesScope: back or path cleared
        ToolScope --> DetailSwap: cross-section identity
        DetailSwap --> ToolScope: install new stack after async turn
        DetailSwap --> NotePath: deferred noteAfterSwitch opens after swap
        NotesScope --> GraphSplit: open graph
        ToolScope --> GraphSplit: open graph from a Tools row or the palette
        GraphSplit --> NotesScope: back or another scope
    }
    state "Prefs: sidebarTab now, sidebarRoom empty, sidebarPins []" as Prefs
    state "Transient: CommandCenter sheet, local sheets, split visibility" as Presentation
    state "Simple Mode" as SimpleMode {
        state "Off" as SimpleOff
        state "On" as SimpleOn
        SimpleOff --> SimpleOn: InsightHub toggle
        SimpleOn --> SimpleOff: InsightHub toggle
    }
    state "Launch and restoration" as Launch {
        state "First run: sidebarTab = now, scope = allNotes" as FirstRun
        state "Relaunch: read sidebarTab / sidebarRoom / sidebarPins" as Relaunch
        [*] --> FirstRun
        [*] --> Relaunch
    }
    state "Face ID or passcode gate" as LockedGate
    state "Back navigation" as Back
    [*] --> Root
    Root --> Tabs
    Root --> Detail
    FirstRun --> Tabs: possible Now tab with All Notes detail (visible effect NOT TESTED)
    Relaunch --> Tabs: AppStorage values restored in source; runtime restoration NOT TESTED
    Prefs --> Tabs: room selects tool groups in Tools; Lecture hides the Tags section in Notes
    Detail --> Presentation: command or feature action
    SimpleMode --> Tabs: hide advanced tool rows
    SimpleMode --> Detail: hide selected editor toolbar actions
    NotePath --> LockedGate: locked note requires authentication
    LockedGate --> NotePath: unlock success
    LockedGate --> NotesScope: cancel or fail
    Detail --> Back: NavigationStack pop or path cleared
    Back --> Tabs
```

Annotations: `SidebarView.syncTab` has a default no-op, so any scope the switch does not list leaves the previous tab in place (`SidebarView.swift:483-493`). `Graph` is mapped as Tools there, but `LibraryView.detail` installs `GraphView` in the Notes fallback `NavigationStack` (`LibraryView.swift:148-155`); the visible effect is NOT TESTED. `noteAfterSwitch` opens a requested note only after the section swap completes (`LibraryView.swift:199-203`). On a fresh install `sidebarTab` defaults to `now` while `LibraryView.scope` defaults to `.allNotes` (`SidebarView.swift:100`; `LibraryView.swift:8`), so the first render may pair the Now tab with an All Notes detail; this is NOT TESTED on device. AppStorage-based relaunch restoration is VERIFIED in source, but restoration across an actual relaunch is NOT TESTED. The active room does not filter the detail column: it selects tool groups in Tools and hides Tags in Notes (`SidebarView.swift:496-505,835-858`).
