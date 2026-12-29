---
type: Architecture
title: "Selections, current results and undo"
description: "Trace which photos a command affects, how results stay current, how large the tiles get and where the window keeps its panels."
tags: [swiftui, appkit, selection, undo, observation]
generated: { by: "claude-code/claude-opus-5-6", at: "2026-12-29T17:30:00Z" }
sources:
  - id: window
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/LibraryWindow.swift"
    title: "Sources/Folio/LibraryWindow.swift"
  - id: model
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/AppModel.swift"
    title: "Sources/Folio/AppModel.swift"
  - id: changes
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/LibraryChange.swift"
    title: "Sources/FolioCatalog/LibraryChange.swift"
  - id: undo
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/AppModel+Undo.swift"
    title: "Sources/Folio/AppModel+Undo.swift"
  - id: tests
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioTests/WindowTests.swift"
    title: "Tests/FolioTests/WindowTests.swift"
  - id: manual
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L222-L359"
    title: "docs/Manual.md lines 222–359"
  - id: log
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/CHANGELOG.md?plain=1#L309-L326"
    title: "CHANGELOG.md lines 309–326"
  - id: layout
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/LibraryLayout.swift"
    title: "Sources/Folio/LibraryLayout.swift"
  - id: people
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/AppModel+People.swift#L26-L56"
    title: "Sources/Folio/AppModel+People.swift lines 26–56"
  - id: app-guide
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L966-L1081"
    title: "docs/DeveloperGuide.md lines 966–1081"
  - id: concurrency
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L910-L964"
    title: "docs/DeveloperGuide.md lines 910–964"
  - id: jobs
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/OutputJobs.swift"
    title: "Sources/Folio/OutputJobs.swift"
  - id: command
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/PhotoCommand.swift#L13-L69"
    title: "Sources/Folio/PhotoCommand.swift lines 13–69"
  - id: menus
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/MenuCommands.swift"
    title: "Sources/Folio/MenuCommands.swift"
  - id: tiles
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/GridTiles.swift"
    title: "Sources/Folio/GridTiles.swift"
  - id: sidebar
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/CollectionsSection.swift#L55-L148"
    title: "Sources/Folio/CollectionsSection.swift lines 55–148"
  - id: import-guide
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L342-L351"
    title: "docs/DeveloperGuide.md lines 342–351"
  - id: output
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/AppModel+Output.swift#L239-L258"
    title: "Sources/Folio/AppModel+Output.swift lines 239–258"
---

Since 0.10.0 Folio has one library window. `LibraryWindow` holds the sidebar choice, [filter](../catalog/filters.md), text being typed, selected IDs, focus, detail and grid snapshot. `AppModel` starts observations and dispatches commands. The grid and map use the selected IDs. The loupe and Develop use the focused ID.[^log][^window][^model]

# Which result is current?

1. Starting a query advances the generation. The window discards results from earlier generations, even after switching back to the same scope.[^window]
2. A new `GridSnapshot` can share its previous ID-to-position map only if every ID is still at the same position. A rating badge can change without rebuilding this map.[^window][^tests]
3. `isCurrent` also compares the search field with the applied text. This closes the interval while typing before the query starts. [Excluding rejected photos](../workflows/cleanup.md) requires both checks.[^window][^model][^tests]

# Following a change

Pressing `1` through `5` rates the targets, `0` clears stars, and `P`, `X` and `U` pick, reject and clear flags. `T` opens the [caption editor](../catalog/metadata.md) and `?` lists all shortcuts. The views handle these keys in `keyDown`, so typing them into the search field still works.[^manual][^app-guide]

With **Photo › Auto Advance** on, the next photo follows each key that rates or flags. Without it, Caps Lock does the same while it is on. `PhotoCommand.keyCommand` then wraps the command in `.andNext`. The focus moves only if exactly one photo is selected.[^command][^model]

Quarter turns have ⌘ and are therefore ordinary menu shortcuts: ⌘[ turns left and ⌘] right. A German keyboard shows them as ⌘Ö and ⌘Ä.[^menus][^manual]

For ratings, flags, [color labels](../catalog/metadata.md), quarter turns, pasted settings, resets and the place of a [collection or group](../catalog/filters.md), `LibraryChange.apply` reads prior values in the write transaction and returns an inverse keyed by the original IDs. Undo can restore a mix of edited and neutral photos after focus moves. `AppModel+Undo` registers the inverse and coordinates [rendering](../workflows/development.md) when needed.[^changes][^undo][^tests]

To reproduce a stale result, follow `excludingRequiresCurrentScopeAndSettledSearch` in `WindowTests`. For the loupe, `loupeObservesCaptionSavesAndFollowsFocus` checks that changing focus drops the previous detail.[^tests]

# What follows the catalog

`AppModel.observeCatalog` starts the observations behind the sidebar, filter menus, timeline and grid. Simple ones go through `AppModel.observe`, which ends the previous observation, leaves out equal results and reports errors. The grid, the focused photo and sidecars have their own because they do more per result.[^model][^app-guide][^concurrency]

[Faces and name guesses](../workflows/people.md) are read only while the loupe is open. Moving the focus in the grid does not ask for them.[^people][^tests]

# How large a tile gets

`GridTiles` turns the slider and the visible area of the grid into a tile. Since [0.13.0](../reference/status.md) four photos fill the grid at the right end. That position is stored as `GridTiles.largest`, so it still shows 2 × 2 photos after the window changes its size.[^tiles][^app-guide]

A large tile first shows the 320 px thumbnail and then the [standard preview](../workflows/previews.md), reduced to 640, 1280 or 2560 px. If that preview is missing, `AppModel.makeGridPreview` makes it for tiles that stay in view. The filmstrip keeps to thumbnails.[^tiles][^model][^app-guide]

# Where the panels live

| Part | Where to look |
| --- | --- |
| Header, panel visibility and bottom bars | `LibraryLayout.swift`. `PanelKey` names the stored settings. The filmstrip has two: one for Grid, off at first, and one shared by Loupe and Develop. [^layout][^app-guide] |
| Panel sizes | `ResizablePanel` stores the preferred size. A narrow window limits it only temporarily. [^app-guide] |
| Title bar | `AppModel.scopeTitle` names the folder, collection, [group](../catalog/filters.md), keyword or person. `scopeSubtitle` counts its photos and what the [filters](../catalog/filters.md) leave, then names the [catalog](../catalog/switching.md). [^model][^tests] |
| Sidebar | All sections share one list. Each row uses its `SidebarSelection` as ID, so a collection cannot take the place of the folder with the same number. Groups of collections nest `DisclosureGroup`s, and `collapsedCollectionGroups` stores the folded ones for each catalog path. `CollectionDrop` lets each row take a dragged [collection or group](../catalog/filters.md). [^app-guide][^sidebar] |
| Import preview | `ImportPreview` holds the ticks and `ImportPreviewGrid` is an `NSCollectionView` of its own, because a folder can be as large as a library. See [choosing from a folder](../workflows/import.md). [^import-guide] |
| Menus | `MenuCommands`. View changes what the window shows, Photo acts on the selected photos and Develop on their settings. Each menu takes the language as its `id`. Without that, SwiftUI kept the old texts after a change of language. [^app-guide][^menus] |

The filmstrip is a second, horizontal instance of the grid view. Both share one `GridSnapshot`, the selection and the thumbnail cache. The grid stays mounted behind Loupe, Develop and Map to keep its position, but VoiceOver cannot reach it there. A new view mode has to hide it too.[^app-guide]

# One catalog per run, one job of a kind at a time

Everything in `AppModel` belongs to the open catalog. [Switching](../catalog/switching.md) therefore starts Folio again.[^app-guide]

An `OutputJob` runs one job at a time, shows its progress and handles cancel and errors. `AppModel` has two of them. `output` serves export, smart previews, rebuilt thumbnails and the [check for damage](../workflows/cleanup.md). `editing` opens photos in an [image editor](../workflows/editors.md), so a long export does not hold it up.[^jobs][^model][^output]

# When the rating is visible during import

A rating badge can update while [import](../workflows/import.md) is still running. `AppModel.startImport` returns an optional task. When it finishes, `importCompletion` can still be processing edits and `previewTask` can run separately. The [grid timing test](../playbooks/scale.md) measures the final badge first, then awaits each stage before checking counts and disposing of its catalog.[^model][^tests]

[^window]: [Sources/Folio/LibraryWindow.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/LibraryWindow.swift)
[^model]: [Sources/Folio/AppModel.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/AppModel.swift)
[^changes]: [Sources/FolioCatalog/LibraryChange.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/LibraryChange.swift)
[^undo]: [Sources/Folio/AppModel+Undo.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/AppModel+Undo.swift)
[^tests]: [Tests/FolioTests/WindowTests.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioTests/WindowTests.swift)
[^manual]: [docs/Manual.md lines 222–359](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L222-L359)
[^log]: [CHANGELOG.md lines 309–326](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/CHANGELOG.md?plain=1#L309-L326)
[^layout]: [Sources/Folio/LibraryLayout.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/LibraryLayout.swift)
[^people]: [Sources/Folio/AppModel+People.swift lines 26–56](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/AppModel+People.swift#L26-L56)
[^app-guide]: [docs/DeveloperGuide.md lines 966–1081](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L966-L1081)
[^concurrency]: [docs/DeveloperGuide.md lines 910–964](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L910-L964)
[^jobs]: [Sources/Folio/OutputJobs.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/OutputJobs.swift)
[^command]: [Sources/Folio/PhotoCommand.swift lines 13–69](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/PhotoCommand.swift#L13-L69)
[^menus]: [Sources/Folio/MenuCommands.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/MenuCommands.swift)
[^tiles]: [Sources/Folio/GridTiles.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/GridTiles.swift)
[^sidebar]: [Sources/Folio/CollectionsSection.swift lines 55–148](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/CollectionsSection.swift#L55-L148)
[^import-guide]: [docs/DeveloperGuide.md lines 342–351](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L342-L351)
[^output]: [Sources/Folio/AppModel+Output.swift lines 239–258](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/AppModel+Output.swift#L239-L258)
