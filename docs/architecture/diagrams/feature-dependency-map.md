```mermaid
flowchart TD
    A["LibraryView: scope/path routing"] --> B["SidebarView: rooms/tabs/pins"]
    A --> C["NoteEditorView"]
    A --> D["Tool destination views"]
    B --> E["LibraryScope"]
    B --> F["LibraryStore"]
    B --> G["WorkspaceStore"]
    B --> H["CommandCenter"]
    A --> H
    H --> D
    C --> F
    C --> G
    C --> I["EditorSession"]
    C --> J["ToolPalette"]
    I --> K["CanvasController / PencilKit"]
    I --> F
    D --> F
    D --> G
    D --> L["AISettings / AI providers where used"]
    D --> M["EventKit / Speech / PDFKit / WebKit as applicable"]
    F --> N["LibraryIndex / note files"]
    G --> O["WorkspaceFile"]
    F --> P["LibraryBackup"]
    G --> P
    Q["SyncEngine"] --> F
    Q --> G
    R["LanguageSettings / Localizer"] --> A
    R --> B
    R --> C
    R --> D
    S["ThemeSettings / Theme"] --> A
    S --> B
    S --> C
    S --> D
    T["AI Firewall: LibraryStore.mayUseAI / NoteTexts sources"] --> L
    F --> T
    U["Shared singletons: FocusSession, LivingNotes"] --> C
    U --> D

    subgraph Low["Lower coupling candidates (not fully isolated)"]
        direction LR
        L1["Calculator"]
        L2["Reminders"]
        L3["Plugins"]
        L4["Bookmarks"]
    end
    D --> L1
    D --> L2
    D --> L3
    D --> L4
    L2 --> M
    L4 --> G
    L1 -.-> NP["No persistence identified for Calculator"]

    classDef highRisk fill:#ffe1e1,stroke:#cc0000,stroke-width:2px,color:#111
    classDef noteLike fill:#fff8d6,stroke:#b58900,color:#111
    class A,G,T highRisk
    class NP noteLike
```

Red nodes are high-risk to redesign: `A` (`LibraryView` scope / `shownScope` / path routing), `G` (`WorkspaceStore`'s shared workspace schema) and `T` (AI Firewall / note-text access). They are styled rather than drawn as separate “risk” components, so they do not read as controllers of the system.

The lower-coupling group is a cautious candidate list based on narrower responsibilities: tool destination views reach each of them (`D → L1…L4`), Reminders delegates to EventKit (`L2 → M`), Bookmarks is a small jump list over the workspace (`L4 → G`), and no persistence was identified for Calculator (`L1 ⇢ NP`). Plugins is an enablement surface. None is proven independent at runtime.
