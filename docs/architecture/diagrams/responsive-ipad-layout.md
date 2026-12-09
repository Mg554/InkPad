```mermaid
flowchart TB
    A["iPad-only app package: portrait and landscape"] --> B["NavigationSplitView: sidebar plus detail"]
    B --> C["Sidebar List: Now / Notes / Tools"]
    B --> D["Detail workspace"]
    D --> V["Column visibility: path nonempty → detailOnly; path empty → automatic"]
    D --> E["Notes grid: adaptive columns"]
    D --> F["Several feature screens: adaptive LazyVGrid"]
    D --> G["Editor ink canvas: forced left-to-right"]
    G --> H["Drawing toolbar: docks top/bottom/leading/trailing; horizontal or vertical"]
    H --> I["ViewThatFits then scrolls the tool stack"]
    D --> J["Editor page sidebar, minimap, optional notebook or split note"]

    A --> L["Direction and language"]
    L --> L1["App-wide locale and layout direction: English LTR / Arabic RTL"]
    L1 --> G

    A --> K["Supported in source"]
    K --> K1["iOS 17 deployment target"]
    K --> K2["Custom glass-like backdrop: MeshGradient on iOS 18+, linear-gradient fallback"]
    K2 --> K3["Material cards and surfaces: regularMaterial / ultraThinMaterial"]
    K --> K4["Reduced Motion read in SceneryView"]

    A --> NIM["NOT IMPLEMENTED in inspected source"]
    NIM --> N1["Native Liquid Glass: no .glassEffect() or GlassEffectContainer found"]

    A --> NT["NOT TESTED at runtime"]
    NT --> T1["Stage Manager and narrow-window behavior"]
    NT --> T2["Dynamic Type: no explicit policy found in targeted source search; runtime layout NOT TESTED"]
    NT --> T3["VoiceOver, pointer hover, focus order and target sizes"]
    NT --> T4["Reduced transparency handling"]
    NT --> T5["Arabic text expansion, clipping and sidebar layout"]
    NT --> T6["Apple Pencil pressure and finger/stylus arbitration"]
```

Column visibility evidence: `LibraryView.swift:221-224` sets `columnVisibility = path.isEmpty ? .automatic : .detailOnly`, so opening a note gives the editor the full width and returning to the library restores the automatic split.

Native Liquid Glass is classified as **NOT IMPLEMENTED** in the inspected source (no `.glassEffect()` or `GlassEffectContainer` was found), not merely untested. The existing glass-like look is custom: `GlassBlend` uses `MeshGradient` behind an iOS 18 availability check with a linear-gradient fallback (`Theme.swift:352-384`), and cards use material surfaces. Dynamic Type is not claimed to be globally unsupported: SwiftUI may still provide default behavior, but no explicit policy was found in the targeted source search, and runtime layout is NOT TESTED.
