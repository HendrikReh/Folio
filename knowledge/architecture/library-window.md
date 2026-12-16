---
type: Architecture
title: "Selections, current results and undo"
description: "Trace which photos a command affects when the selection, search or displayed grid changes."
tags: [swiftui, appkit, selection, undo, observation]
generated: { by: "codex/gpt-6", at: "2026-12-16T18:28:28Z" }
sources:
  - id: window
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/Folio/LibraryWindow.swift"
    title: "Sources/Folio/LibraryWindow.swift"
  - id: model
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/Folio/AppModel.swift"
    title: "Sources/Folio/AppModel.swift"
  - id: changes
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioCatalog/LibraryChange.swift"
    title: "Sources/FolioCatalog/LibraryChange.swift"
  - id: undo
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/Folio/AppModel+Undo.swift"
    title: "Sources/Folio/AppModel+Undo.swift"
  - id: tests
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Tests/FolioTests/WindowTests.swift"
    title: "Tests/FolioTests/WindowTests.swift"
  - id: manual
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/Manual.md?plain=1#L93-L153"
    title: "docs/Manual.md lines 93–153"
  - id: log
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/CHANGELOG.md?plain=1#L7-L22"
    title: "CHANGELOG.md lines 7–22"
---

The development build has one library window. `LibraryWindow` holds the sidebar choice, [filter](../catalog/filters.md), text being typed, selected IDs, focus, detail and grid snapshot. `AppModel` starts observations and dispatches commands. The grid and map use the selected IDs. The loupe and Develop use the focused ID.[^log][^window][^model]

# Which result is current?

1. Starting a query advances the generation. The window discards results from earlier generations, even after switching back to the same scope.[^window]
2. A new `GridSnapshot` can share its previous ID-to-position map only if every ID is still at the same position. A rating badge can change without rebuilding this map.[^window][^tests]
3. `isCurrent` also compares the search field with the applied text. This closes the interval while typing before the query starts. [Trash](../workflows/cleanup.md) requires both checks.[^window][^model][^tests]

# Following a change

Pressing `1` through `5` rates the targets, `0` clears stars, and `P`, `X` and `U` pick, reject and clear flags. `T` opens the [caption editor](../catalog/metadata.md).[^manual]

For ratings, flags, pasted settings and resets, `LibraryChange.apply` reads prior values in the write transaction and returns an inverse keyed by the original IDs. Undo can restore a mix of edited and neutral photos after focus moves. `AppModel+Undo` registers the inverse and coordinates [rendering](../workflows/development.md) when needed.[^changes][^undo][^tests]

To reproduce a stale result, follow `trashRequiresCurrentScopeAndSettledSearch` in `WindowTests`. For the loupe, `loupeObservesCaptionSavesAndFollowsFocus` checks that changing focus drops the previous detail.[^tests]

# When the rating is visible during import

A rating badge can update while [import](../workflows/import.md) is still running. `AppModel.startImport` returns an optional task. When it finishes, `importCompletion` can still be processing edits and `previewTask` can run separately. The [grid timing test](../playbooks/scale.md) measures the final badge first, then awaits each stage before checking counts and disposing of its catalog.[^model][^tests]

[^window]: [Sources/Folio/LibraryWindow.swift](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/Folio/LibraryWindow.swift)
[^model]: [Sources/Folio/AppModel.swift](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/Folio/AppModel.swift)
[^changes]: [Sources/FolioCatalog/LibraryChange.swift](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioCatalog/LibraryChange.swift)
[^undo]: [Sources/Folio/AppModel+Undo.swift](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/Folio/AppModel+Undo.swift)
[^tests]: [Tests/FolioTests/WindowTests.swift](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Tests/FolioTests/WindowTests.swift)
[^manual]: [docs/Manual.md lines 93–153](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/Manual.md?plain=1#L93-L153)
[^log]: [CHANGELOG.md lines 7–22](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/CHANGELOG.md?plain=1#L7-L22)
