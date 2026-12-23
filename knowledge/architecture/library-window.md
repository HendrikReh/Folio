---
type: Architecture
title: "Selections, current results and undo"
description: "Trace which photos a command affects, how results stay current and where the window keeps its panels."
tags: [swiftui, appkit, selection, undo, observation]
generated: { by: "claude-code/claude-opus-5-6", at: "2026-12-23T23:20:09Z" }
sources:
  - id: window
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/Folio/LibraryWindow.swift"
    title: "Sources/Folio/LibraryWindow.swift"
  - id: model
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/Folio/AppModel.swift"
    title: "Sources/Folio/AppModel.swift"
  - id: changes
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/FolioCatalog/LibraryChange.swift"
    title: "Sources/FolioCatalog/LibraryChange.swift"
  - id: undo
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/Folio/AppModel+Undo.swift"
    title: "Sources/Folio/AppModel+Undo.swift"
  - id: tests
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Tests/FolioTests/WindowTests.swift"
    title: "Tests/FolioTests/WindowTests.swift"
  - id: manual
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/Manual.md?plain=1#L112-L236"
    title: "docs/Manual.md lines 112–236"
  - id: log
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/CHANGELOG.md?plain=1#L162-L179"
    title: "CHANGELOG.md lines 162–179"
  - id: layout
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/Folio/LibraryLayout.swift"
    title: "Sources/Folio/LibraryLayout.swift"
  - id: people
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/Folio/AppModel+People.swift#L26-L56"
    title: "Sources/Folio/AppModel+People.swift lines 26–56"
  - id: app-guide
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/DeveloperGuide.md?plain=1#L754-L851"
    title: "docs/DeveloperGuide.md lines 754–851"
  - id: concurrency
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/DeveloperGuide.md?plain=1#L707-L752"
    title: "docs/DeveloperGuide.md lines 707–752"
  - id: jobs
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/Folio/OutputJobs.swift"
    title: "Sources/Folio/OutputJobs.swift"
---

Since 0.10.0 Folio has one library window. `LibraryWindow` holds the sidebar choice, [filter](../catalog/filters.md), text being typed, selected IDs, focus, detail and grid snapshot. `AppModel` starts observations and dispatches commands. The grid and map use the selected IDs. The loupe and Develop use the focused ID.[^log][^window][^model]

# Which result is current?

1. Starting a query advances the generation. The window discards results from earlier generations, even after switching back to the same scope.[^window]
2. A new `GridSnapshot` can share its previous ID-to-position map only if every ID is still at the same position. A rating badge can change without rebuilding this map.[^window][^tests]
3. `isCurrent` also compares the search field with the applied text. This closes the interval while typing before the query starts. [Trash](../workflows/cleanup.md) requires both checks.[^window][^model][^tests]

# Following a change

Pressing `1` through `5` rates the targets, `0` clears stars, and `P`, `X` and `U` pick, reject and clear flags. `T` opens the [caption editor](../catalog/metadata.md) and `?` lists all shortcuts. The views handle these keys in `keyDown`, so typing them into the search field still works.[^manual][^app-guide]

For ratings, flags, [color labels](../catalog/metadata.md), quarter turns, pasted settings and resets, `LibraryChange.apply` reads prior values in the write transaction and returns an inverse keyed by the original IDs. Undo can restore a mix of edited and neutral photos after focus moves. `AppModel+Undo` registers the inverse and coordinates [rendering](../workflows/development.md) when needed.[^changes][^undo][^tests]

To reproduce a stale result, follow `trashRequiresCurrentScopeAndSettledSearch` in `WindowTests`. For the loupe, `loupeObservesCaptionSavesAndFollowsFocus` checks that changing focus drops the previous detail.[^tests]

# What follows the catalog

`AppModel.observeCatalog` starts the observations behind the sidebar, filter menus, timeline and grid. Simple ones go through `AppModel.observe`, which ends the previous observation, leaves out equal results and reports errors. The grid, the focused photo and sidecars have their own because they do more per result.[^model][^app-guide][^concurrency]

[Faces and name guesses](../workflows/people.md) are read only while the loupe is open. Moving the focus in the grid does not ask for them.[^people][^tests]

# Where the panels live

| Part | Where to look |
| --- | --- |
| Header, panel visibility and bottom bars | `LibraryLayout.swift`. `PanelKey` names the stored settings. The filmstrip has two: one for Grid, off at first, and one shared by Loupe and Develop. [^layout][^app-guide] |
| Panel sizes | `ResizablePanel` stores the preferred size. A narrow window limits it only temporarily. [^app-guide] |
| Title bar | `AppModel.scopeTitle` names the folder, collection, keyword or person. `scopeSubtitle` counts its photos and what the [filters](../catalog/filters.md) leave, then names the [catalog](../catalog/switching.md). [^model][^tests] |
| Sidebar | All sections share one list. Each row uses its `SidebarSelection` as ID, so a collection cannot take the place of the folder with the same number. [^app-guide] |
| Menus | `MenuCommands`. View changes what the window shows, Photo acts on the selected photos and Develop on their settings. [^app-guide] |

The filmstrip is a second, horizontal instance of the grid view. Both share one `GridSnapshot`, the selection and the thumbnail cache. The grid stays mounted behind Loupe, Develop and Map to keep its position, but VoiceOver cannot reach it there. A new view mode has to hide it too.[^app-guide]

# One catalog and one output job per run

Everything in `AppModel` belongs to the open catalog. [Switching](../catalog/switching.md) therefore starts Folio again.[^app-guide]

Export, smart previews and rebuilt thumbnails go through `OutputJob`. It runs one of them at a time, shows its progress and handles cancel and errors.[^jobs]

# When the rating is visible during import

A rating badge can update while [import](../workflows/import.md) is still running. `AppModel.startImport` returns an optional task. When it finishes, `importCompletion` can still be processing edits and `previewTask` can run separately. The [grid timing test](../playbooks/scale.md) measures the final badge first, then awaits each stage before checking counts and disposing of its catalog.[^model][^tests]

[^window]: [Sources/Folio/LibraryWindow.swift](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/Folio/LibraryWindow.swift)
[^model]: [Sources/Folio/AppModel.swift](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/Folio/AppModel.swift)
[^changes]: [Sources/FolioCatalog/LibraryChange.swift](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/FolioCatalog/LibraryChange.swift)
[^undo]: [Sources/Folio/AppModel+Undo.swift](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/Folio/AppModel+Undo.swift)
[^tests]: [Tests/FolioTests/WindowTests.swift](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Tests/FolioTests/WindowTests.swift)
[^manual]: [docs/Manual.md lines 112–236](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/Manual.md?plain=1#L112-L236)
[^log]: [CHANGELOG.md lines 162–179](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/CHANGELOG.md?plain=1#L162-L179)
[^layout]: [Sources/Folio/LibraryLayout.swift](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/Folio/LibraryLayout.swift)
[^people]: [Sources/Folio/AppModel+People.swift lines 26–56](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/Folio/AppModel+People.swift#L26-L56)
[^app-guide]: [docs/DeveloperGuide.md lines 754–851](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/DeveloperGuide.md?plain=1#L754-L851)
[^concurrency]: [docs/DeveloperGuide.md lines 707–752](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/DeveloperGuide.md?plain=1#L707-L752)
[^jobs]: [Sources/Folio/OutputJobs.swift](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/Folio/OutputJobs.swift)
