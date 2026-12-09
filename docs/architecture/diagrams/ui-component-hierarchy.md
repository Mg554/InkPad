```mermaid
flowchart TB
    A["InkPadApp"] --> B["LibraryView"]
    A -->|"owns and injects"| S1["LibraryStore"]
    A -->|"owns and injects"| S2["WorkspaceStore"]
    A -->|"owns and injects"| S3["ToolPalette"]
    S1 -.->|"observed"| B
    S2 -.->|"observed"| B
    S3 -.->|"observed"| ND
    S1 -.->|"observed"| D
    S2 -.->|"observed"| D
    S1 -.->|"observed"| ND
    S2 -.->|"observed"| ND

    B --> C["NavigationSplitView"]
    C --> D["SidebarView"]
    D --> E["Sidebar tab bar"]
    D --> F["Now tab: search, actions, pins, Continue, Today, Rooms"]
    D --> G["Notes tab: library, To-Do, collections, tags, folders"]
    D --> H["Tools tab rows: room selector and grouped tools"]

    C --> I["Main workspace detail"]
    I --> J["NotesGridView"]
    I --> ND["NavigationStack destination: NoteEditorView / MarkdownNoteView"]
    J -.->|"opens note UUID through navigation"| ND
    ND --> L["DrawingToolbar"]
    ND --> M["PageNavigator / PageSidebar / PageMinimapView"]
    ND --> N["Floating controls and editor overlays"]
    I --> U["Tool destination views"]
    H -.->|"selects LibraryScope or CommandSheet"| I

    B --> CL["Command launchers: ⌘K / FloatingCommandButton / ThreeFingerSwipe"]
    CL -->|"presents"| O["CommandPalette overlay"]
    B --> Q["CommandSheet modal routes"]
    Q --> SH["Sheet-only tools: Distraction Box / Focus Garden / Quick Capture"]

    ND --> R["Editor sheets, popovers, inspector and full-screen covers"]
    D --> S["Backup / Themes / Settings / Recently Deleted sheets"]
    S --> T["SettingsView → AboutView"]
```

Ownership notes: `NoteEditorView` is reached as a `NavigationStack` destination of the main workspace detail (opened by a note UUID), not as a child of `NotesGridView` (`LibraryView.swift:148-168`). The ⌘K shortcut, floating command button and three-finger swipe are launchers owned by the root view that present the palette; the palette is not their parent (`LibraryView.swift:275-297`; `CommandPalette.swift:371-478`). Tools tab rows select a `LibraryScope` (or a `CommandSheet`), and the resulting tool views are installed by the main workspace detail (`SidebarView.swift:835-953`; `LibraryView.swift:109-146,307-330`).
