```mermaid
flowchart LR
    A["InkPadApp"] -->|"owns and injects"| B["LibraryStore"]
    A -->|"owns and injects"| C["ToolPalette"]
    A -->|"owns and injects"| D["WorkspaceStore"]
    A -->|"WindowGroup root"| E["LibraryView"]
    E --> F["NavigationSplitView"]
    F --> G["SidebarView: Now / Notes / Tools"]
    F --> H["Main detail by LibraryScope"]
    H --> I["NotesGridView / NoteEditorView / MarkdownNoteView"]
    I --> J["EditorSession"]
    J --> K["CanvasController / PencilKit"]
    H --> L["Feature tool views"]
    E --> M["CommandCenter / CommandPalette"]
    M -->|"navigate(scope)"| E
    E -.->|"onChange(scope) → SidebarView.syncTab"| G
    B --> N["Documents/InkPad/library.json + notes/"]
    D --> O["Documents/InkPad/workspace.json + decks/"]
    B --> P["LibraryBackup / LibraryIndex"]
    D --> P
    E --> Q["ThemeSettings / LanguageSettings"]
    Q --> R["Theme backgrounds and Arabic localization"]
    E --> S["SettingsView / AboutView"]
    S --> T["InkPadBuild stamp"]
    A --> U["SyncEngine"]
    U --> V["User-selected Files folder"]
```
