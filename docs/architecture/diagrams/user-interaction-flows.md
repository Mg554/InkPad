# User Interaction Flows

Each Mermaid flow records the source path and state effect. Runtime behavior is **NOT TESTED** unless a flow says otherwise.

## 1. Creating a note

```mermaid
flowchart TD
    A["Tap New Note in Now quick actions"] --> B["SidebarView.quickNewNote"]
    B --> C["LibraryStore.createNote(in: nil, template: .lined)"]
    C --> D["Note directory written; library index updated"]
    D --> E["Sidebar path: select Notes tab, then NoteNavigation.openNote"]

    F["Tap New Note in Notes workspace quick actions"] --> G["NotesGridView.createNote(template)"]
    G --> H["LibraryStore.createNote(in: targetFolderID, template, theme paper)"]
    H --> I["Note directory written; library index updated"]
    I --> J["Notes grid path: openNote"]

    E --> K["LibraryView.open appends UUID to path"]
    J --> K
    K --> L["NoteEditorView loads through EditorSession"]
```

Evidence: `Views/SidebarView.swift:689-695,743-747`; `Views/NotesGridView.swift:896-921,954-961`; `Storage/LibraryStore.swift:801-823`; `Views/LibraryView.swift:31-62,148-168`; `Views/EditorSession.swift:54-75`. The two entry points use different handlers and different folder/paper arguments; they converge only at `LibraryStore.createNote` and the shared note-opening path.

## 2. Opening an existing note

```mermaid
flowchart TD
    A["Tap note row, Continue item, favorite or search hit"] --> B["openNote route"]
    B --> C{"LibraryStore.isUnlocked(noteID)?"}
    C -->|"yes"| D["LibraryView.open appends UUID to path"]
    C -->|"no"| E["NoteLock.authenticate: Face ID or passcode"]
    E -->|"unlocked"| F["store.unlockNote then open"]
    F --> D
    E -->|"failed"| G["Do not open; toast: 'Locked notes open with Face ID or the passcode.'"]
    E -->|"needs passcode"| H["Do not open; toast: 'Set a passcode on this iPad — locked notes open with Face ID or the passcode.'"]
    D --> I["NoteLockGate selects MarkdownNoteView or NoteEditorView"]
```

Evidence: `Views/LibraryView.swift:46-80,148-168`; `Views/NotesGridView.swift:368-420`; `Views/SidebarView.swift:600-614,743-759`; `Command/CommandCenter.swift:200-208`. Both toast literals are quoted verbatim from `LibraryView.swift:76,78`. The failure toast is source-verified (`CommandToast`); its screen-reader announcement is NOT TESTED.

## 3. Navigating between Now, Notes and Tools

```mermaid
flowchart TD
    A["Tap a tab button"] --> B["SidebarView.tabBar writes sidebarTab"]
    B --> C["Sidebar swaps the selected tab content"]
    D["Choose a scope row or tool action"] --> E["scope binding or CommandCenter.navigate"]
    E --> F["LibraryView.onChange(scope) calls switchSection"]
    F --> G["Clear path; temporarily remove old detail if section changes"]
    G --> H["Install new detail stack asynchronously"]
    H --> I["SidebarView.onChange(scope) calls syncTab"]
    I --> J{"Scope listed in syncTab?"}
    J -->|"tool scope"| K["sidebarTab = tools"]
    J -->|"library scope"| L["sidebarTab = notes"]
    J -->|"not listed"| M["Tab unchanged: possible stale tab"]
```

Evidence: `Views/SidebarView.swift:483-493,507-533,761-769`; `Views/LibraryView.swift:178-203,207-211,263-273`.

## 4. Opening a tool

```mermaid
flowchart TD
    A["Tap a Tools tab row"] --> B["SidebarView.open(scope)"]
    B --> C["Set sidebar tab to Tools"]
    C --> D["CommandCenter.navigate(scope)"]
    E["Choose a tool in the Command Palette"] --> F["CommandCatalog action calls center.navigate(scope)"]
    F --> D
    D --> G["LibraryView.scope changes; switchSection installs the tool detail"]
    G --> H["SidebarView.onChange(scope) calls syncTab"]
    H --> I["Tab reflects the scope after routing"]
```

Evidence: `Views/SidebarView.swift:934-951,761-769`; `Command/CommandCatalog.swift:100-130`; `Command/CommandCenter.swift:183-189`; `Views/LibraryView.swift:109-169,178-203`. Only the sidebar row sets the tab before navigating; the palette path relies on `syncTab` afterwards.

## 5. Pinning a destination

```mermaid
flowchart TD
    A["Long press or right click a folder or tool row"] --> B["Context menu: Pin to Now"]
    B --> C["PinnedDestination.from(scope) builds a stable string ID"]
    C --> D["Append ID and JSON encode into sidebarPins"]
    D --> E["Now resolves pins against current pinnable scopes"]
    E --> F["Pinned row appears if the scope still resolves"]
```

Evidence: `Views/SidebarView.swift:50-84,130-152,403-410,934-950,121-141,570-575`.

## 6. Unpinning a destination

```mermaid
flowchart TD
    A["Open a pinned row's context menu"] --> B["Tap Unpin"]
    B --> C["Remove the matching ID from decoded pins"]
    C --> D["Encode back into sidebarPins"]
    D --> E["Pinned section redraws, or hides when empty"]
```

Evidence: `Views/SidebarView.swift:576-584,121-141,570-587`.

## 7. Switching rooms

```mermaid
flowchart TD
    A["Tap Study, Lecture or Create in Now Rooms or a Tools room chip"] --> B["roomID = room.id"]
    B --> C["@AppStorage sidebarRoom persists the ID"]
    C --> D["activeRoom resolves from SidebarRoom.all"]
    D --> E["Tools tab: visible groups = room.groups"]
    E --> F{"room.id is lecture?"}
    F -->|"yes"| G["Notes tab hides the Tags section"]
    F -->|"no"| H["Notes shows Tags when any exist"]
    I["Notes, search results, collections and pins"] --> J["Remain unfiltered: no room check in LibraryStore.notes or search"]
    K["Folders"] --> L["Remain unfiltered: built-in rooms have folderIDs = []"]
```

Evidence: `Views/SidebarView.swift:43-47,496-505,648-670,835-858`; `Storage/LibraryStore.swift:278-300`.

## 8. Clearing the active room (All Rooms)

```mermaid
flowchart TD
    A["Tap All Rooms in Now or the All chip in Tools"] --> B["roomID = empty string"]
    B --> C["activeRoom resolves nil; sidebarRoom persists empty"]
    C --> D["Tools shows all groups: Study, Make, Focus, Manage"]
    C --> E["Lecture-only Tags suppression is removed"]
    C --> F["Now no longer shows the active-room summary section"]
```

Evidence: `Views/SidebarView.swift:120,588-599,648-670,835-849`.

## 9. Searching and opening a result

```mermaid
flowchart TD
    A["Type a query in the Now search field"] --> B["Transient searchText"]
    B --> C["Submit: trim and set CommandCenter.prefill"]
    C --> D["Present CommandPalette"]
    E["Type in the Notes searchable field"] --> F["Debounce 180 ms to appliedSearch"]
    F --> G["Filter the current scope with LibraryStore.matches"]
    G --> H["Tap a result; open note or PDF page"]
```

Evidence: `Views/SidebarView.swift:675-687,736-741`; `Views/NotesGridView.swift:47-55,109-125,166-177`; `Command/CommandCenter.swift:74-86`.

## 10. Opening the command palette

```mermaid
flowchart TD
    A["Press ⌘K, tap the floating command button, or three-finger swipe down"] --> B["CommandCenter.toggle or show"]
    B --> C["Set isPresented and optional prefill"]
    C --> D["LibraryView overlays CommandPalette"]
    D --> E["Choose a catalog action"]
    E --> F["navigate / openNote / present sheet / mutate store"]
```

Evidence: `Views/LibraryView.swift:275-297`; `Command/CommandPalette.swift:371-478`; `Command/CommandCenter.swift:155-189`.

## 11. Importing a file

```mermaid
flowchart TD
    A["Tap Import a File in the Notes grid"] --> B["Present DocumentPicker"]
    B --> C["Receive a temporary URL"]
    C --> D["LibraryStore.importPDF into the target folder"]
    D --> E["Copy into the note folder and create the note summary"]
    E --> F["For one file, open the imported note"]
    F --> G["Remove the temporary picker copy"]
```

Evidence: `Views/NotesGridView.swift:896-921,924-936`; `Storage/LibraryStore.swift:824-855`.

## 12. Editing and saving a note

```mermaid
flowchart TD
    A["Open NoteEditorView"] --> B["EditorSession.load via LibraryStore.loadContent"]
    B --> C["CanvasController / PencilKit displays the drawing"]
    C --> D["Canvas edit callback calls markEdited"]
    D --> E["Wait 2 seconds after edits stop"]
    E --> F["currentContent reads ink/elements and maps coordinates"]
    F --> G["LibraryStore.saveContent writes drawing.data and note.json"]
    G --> H["Refresh snapshot; thumbnail optional"]
```

Evidence: `Views/NoteEditorView.swift:240-259,469-477`; `Views/EditorSession.swift:54-75,437-453,478-527`; `Storage/LibraryStore.swift:1319-1325`.

## 13. Opening Today's Note

```mermaid
flowchart TD
    A["Tap Today's Note in the sidebar or Now"] --> B["Collect due tasks from WorkspaceStore"]
    B --> C["LibraryStore.dailyNote derives the ISO date title"]
    C --> D{"Existing Daily Notes entry?"}
    D -->|"yes"| E["Return the existing note"]
    D -->|"no"| F["Create the Daily Notes folder if missing; create from the daily template"]
    E --> G["Open the note and select the Notes tab"]
    F --> G
```

Evidence: `Views/SidebarView.swift:691-695,749-754`; `Storage/LibraryStore.swift:938-948`.

## 14. Opening Quick Capture

```mermaid
flowchart TD
    A["Tap Quick Capture in Now, Notes or the palette"] --> B["Set CommandCenter.sheet = quickCapture"]
    B --> C["LibraryView presents QuickCaptureSheet"]
    C --> D["Save reads handwriting, then appends typed and read words"]
    D --> E["Normal path: same LibraryStore daily note; fallback text note titled Daily Note only if dailyNote returns nil"]
    E --> F["QuickCapture.append uses LibraryStore.saveMarkdown"]
    F --> G["Green message, then dismiss after 350 ms"]
```

Evidence: `Views/SidebarView.swift:192-196,693-695`; `Views/LibraryView.swift:306-330`; `Views/StudyToolViews.swift:109-160`; `Features/StudyFeatures.swift:66-80`. The save path is now VERIFIED in source; runtime behavior is NOT TESTED. Quick Capture uses the normal daily-note path; the Daily Note title is a fallback, not the expected separate note path.

## 15. Opening a recently edited note

```mermaid
flowchart TD
    A["Tap a row under Continue"] --> B["SidebarView.openNote sets the Notes tab"]
    B --> C["NoteNavigation.openNote"]
    C --> D["LibraryView lock check and UUID path append"]
    D --> E["NoteLockGate selects the note view"]
```

Evidence: `Views/SidebarView.swift:560-614,756-759`; `Views/LibraryView.swift:31-62,148-168`.

## 16. Opening a pinned destination from Now

```mermaid
flowchart TD
    A["Tap a pin"] --> B["SidebarView.open(scope)"]
    B --> C{"LibraryScope case?"}
    C -->|"library, folder, tag or collection"| D["Set Notes tab"]
    C -->|"tool scope"| E["Set Tools tab"]
    D --> F["CommandCenter.navigate updates scope"]
    E --> F
    F --> G["LibraryView switches detail; sidebar syncs tab"]
```

Evidence: `Views/SidebarView.swift:570-575,761-769`; `Views/LibraryView.swift:207-211,289-292`.

## 17. Using Simple Mode

```mermaid
flowchart TD
    A["Toggle Simple Mode in InkPad Insights › Study Toolkit"] --> B["@AppStorage simpleMode becomes true"]
    B --> C["Sidebar omits advanced rows: Boards, InkPad Insights, Web Research, Meeting Notes, Plugins"]
    B --> D["Note editor omits Ask This Page, Study with AI, Overview and Solve Math"]
    B --> E["Other feature routes and palette entries are not globally disabled"]
    C --> F["The toggle now sits inside a tool hidden from the sidebar"]
    F --> G["Command Palette InkPad Insights entry and ⌘9 still route to .insights"]
    G --> H["Disabling remains possible; discoverability impact INFERRED; runtime NOT TESTED"]
```

Evidence: `Views/InsightHubView.swift:286-297`; `Views/SidebarView.swift:861-863,879-930`; `Views/NoteEditorView.swift:1478-1517`; `Command/CommandCatalog.swift:100-130`; `Command/CommandPalette.swift:434-478`.

Simple Mode is not impossible to disable: the command palette still has an InkPad Insights go-to entry and the ⌘9 shortcut. The concern is that a user may not discover those routes after the sidebar row disappears; whether they actually struggle is INFERRED, and runtime behavior is NOT TESTED. Suggested verification: enable Simple Mode on device, then try to disable it without developer knowledge or direct command search.
