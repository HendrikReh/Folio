---
type: Architecture
title: "Selections, current results and undo"
description: "Trace which photos a command affects, how results stay current and where the window keeps its panels."
tags: [swiftui, appkit, selection, undo, observation]
generated: { by: "claude-code/claude-opus-5-6", at: "2026-12-22T16:16:46Z" }
sources:
  - id: window
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/Folio/LibraryWindow.swift"
    title: "Sources/Folio/LibraryWindow.swift"
  - id: model
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/Folio/AppModel.swift"
    title: "Sources/Folio/AppModel.swift"
  - id: changes
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioCatalog/LibraryChange.swift"
    title: "Sources/FolioCatalog/LibraryChange.swift"
  - id: undo
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/Folio/AppModel+Undo.swift"
    title: "Sources/Folio/AppModel+Undo.swift"
  - id: tests
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Tests/FolioTests/WindowTests.swift"
    title: "Tests/FolioTests/WindowTests.swift"
  - id: manual
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/Manual.md?plain=1#L112-L214"
    title: "docs/Manual.md lines 112–214"
  - id: log
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/CHANGELOG.md?plain=1#L124-L141"
    title: "CHANGELOG.md lines 124–141"
  - id: layout
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/Folio/LibraryLayout.swift"
    title: "Sources/Folio/LibraryLayout.swift"
  - id: people
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/Folio/AppModel+People.swift#L26-L57"
    title: "Sources/Folio/AppModel+People.swift lines 26–57"
  - id: app-guide
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/DeveloperGuide.md?plain=1#L709-L784"
    title: "docs/DeveloperGuide.md lines 709–784"
  - id: concurrency
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/DeveloperGuide.md?plain=1#L662-L707"
    title: "docs/DeveloperGuide.md lines 662–707"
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
| Title bar | `AppModel.scopeTitle` names the folder, collection, keyword or person. `scopeSubtitle` counts its photos and what the [filters](../catalog/filters.md) leave. [^model][^tests] |
| Menus | `MenuCommands`. View changes what the window shows, Photo acts on the selected photos and Develop on their settings. [^app-guide] |

The filmstrip is a second, horizontal instance of the grid view. Both share one `GridSnapshot`, the selection and the thumbnail cache.[^app-guide]

# When the rating is visible during import

A rating badge can update while [import](../workflows/import.md) is still running. `AppModel.startImport` returns an optional task. When it finishes, `importCompletion` can still be processing edits and `previewTask` can run separately. The [grid timing test](../playbooks/scale.md) measures the final badge first, then awaits each stage before checking counts and disposing of its catalog.[^model][^tests]

[^window]: [Sources/Folio/LibraryWindow.swift](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/Folio/LibraryWindow.swift)
[^model]: [Sources/Folio/AppModel.swift](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/Folio/AppModel.swift)
[^changes]: [Sources/FolioCatalog/LibraryChange.swift](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioCatalog/LibraryChange.swift)
[^undo]: [Sources/Folio/AppModel+Undo.swift](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/Folio/AppModel+Undo.swift)
[^tests]: [Tests/FolioTests/WindowTests.swift](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Tests/FolioTests/WindowTests.swift)
[^manual]: [docs/Manual.md lines 112–214](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/Manual.md?plain=1#L112-L214)
[^log]: [CHANGELOG.md lines 124–141](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/CHANGELOG.md?plain=1#L124-L141)
[^layout]: [Sources/Folio/LibraryLayout.swift](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/Folio/LibraryLayout.swift)
[^people]: [Sources/Folio/AppModel+People.swift lines 26–57](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/Folio/AppModel+People.swift#L26-L57)
[^app-guide]: [docs/DeveloperGuide.md lines 709–784](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/DeveloperGuide.md?plain=1#L709-L784)
[^concurrency]: [docs/DeveloperGuide.md lines 662–707](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/DeveloperGuide.md?plain=1#L662-L707)
