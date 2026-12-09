```mermaid
flowchart LR
    A["InkPadApp"] --> B["LibraryStore: MainActor observable"]
    A --> C["WorkspaceStore: MainActor observable"]
    A --> D["ToolPalette / ThemeSettings / LanguageSettings"]
    A --> LV["UI owners: LibraryView / SidebarView / CommandCenter"]

    subgraph Files["Persistent files under Documents/InkPad"]
        direction TB
        E["library.json: folders, note summaries, templates, trash, collections"]
        F["notes/{id}/note.json: NoteMetadata"]
        G["notes/{id}/drawing.data: PKDrawing"]
        H["notes/{id}/note.md, document PDF, images, audio"]
        I["Derived caches: thumbnail, OCR text/hits, text index"]
        J["workspace.json: tasks, expenses, study, focus and tool models"]
        K["decks/{id}/images"]
    end
    B --> E
    B --> F
    B --> G
    B --> H
    B --> I
    C --> J
    C --> K

    subgraph Prefs["Persistent preferences: AppStorage / UserDefaults"]
        direction TB
        UD["UserDefaults / AppStorage"]
        P1["sidebarTab: String, default now"]
        P2["sidebarRoom: String, default empty = All Rooms"]
        P3["sidebarPins: JSON array string, default []"]
        P4["simpleMode"]
        P5["appLanguage"]
        P6["themeRecipe / appearance"]
        UD --> P1
        UD --> P2
        UD --> P3
        UD --> P4
        UD --> P5
        UD --> P6
    end
    D --> UD
    A --> AI["AISettings"]
    AI --> KC["Keychain: AI API credentials"]

    subgraph Transient["Transient UI state: in memory only"]
        direction TB
        TS["In-memory view and command state"]
        T1["LibraryView scope"]
        T2["shownScope"]
        T3["path: [UUID]"]
        T4["noteAfterSwitch"]
        T5["CommandCenter isPresented / sheet / toast"]
        T6["SidebarView collapsed folders / local searchText"]
        TS --> T1
        TS --> T2
        TS --> T3
        TS --> T4
        TS --> T5
        TS --> T6
    end
    LV --> TS

    M["EditorSession"] -->|"currentContent and delayed autosave"| B
    M --> N["CanvasController / live PencilKit state"]
    N -->|"drawing and elements"| M

    B --> O["LibraryBackup ZIP"]
    C --> O
    O -->|"restore creates safety copies"| P["Safety copies outside the library"]
    Q["SyncEngine"] --> B
    Q --> C
    Q --> R["User-selected Files folder: InkPad Sync"]

    B -->|"decode failure or load error on library.json"| RB["LibraryStore.isReadOnly = true: writes refused"]
    C -->|"decode failure or load error on workspace.json"| RC["WorkspaceStore.isReadOnly = true: writes refused"]

    classDef derived fill:#e8f0ff,stroke:#4a6fa5,stroke-width:2px,color:#111
    class I derived
```

`isReadOnly` is the literal property name in both stores (`LibraryStore.swift:84`; `WorkspaceStore.swift:38`), set from the load error paths (`LibraryStore.swift:1363-1366`; `WorkspaceStore.swift:719-723`). Blue with a heavier border marks the derived caches that can be rebuilt; plain nodes are persistent source files.
