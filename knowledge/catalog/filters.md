---
type: Data model
title: "Filters, collections and the timeline"
description: "Explain why the grid, sidebar counts, map and monthly timeline can show different totals."
tags: [filters, timeline, collections, scope]
generated: { by: "codex/gpt-6", at: "2026-12-16T15:54:53Z" }
sources:
  - id: filter
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioCatalog/PhotoFilter.swift"
    title: "Sources/FolioCatalog/PhotoFilter.swift"
  - id: collection
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioCatalog/Collections.swift#L98-L145"
    title: "Sources/FolioCatalog/Collections.swift lines 98–145"
  - id: tests
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Tests/FolioCatalogTests/CollectionTests.swift"
    title: "Tests/FolioCatalogTests/CollectionTests.swift"
  - id: app
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/Folio/AppModel.swift#L504-L537"
    title: "Sources/Folio/AppModel.swift lines 504–537"
  - id: manual
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/Manual.md?plain=1#L112-L133"
    title: "docs/Manual.md lines 112–133"
  - id: guide
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/DeveloperGuide.md?plain=1#L249-L263"
    title: "docs/DeveloperGuide.md lines 249–263"
  - id: map
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioCatalog/Analysis.swift#L30-L51"
    title: "Sources/FolioCatalog/Analysis.swift lines 30–51"
  - id: plan
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/TestManual.md?plain=1#L240-L241"
    title: "docs/TestManual.md lines 240–241"
---

`PhotoFilter` combines conditions with AND. The sidebar sets the scope using `folderId`, `collectionId` or nested `within` rules. [Search text](search.md), camera, lens, minimum rating, flag and the time range can narrow it further. Reset clears the additional constraints while preserving scope.[^filter][^app][^manual]

# Manual and smart membership

A manual collection selects explicit `collectionAsset` memberships. A smart collection stores a serialized filter in `ruleJSON`. Displaying it wraps that filter in `within`, so changing a menu does not rewrite the saved rule. When a rule is unreadable, Folio falls back to the collection’s empty membership. New filter fields must decode with defaults so old rules remain readable.[^collection][^filter][^tests]

# Which constraints apply?

| View | What it asks for |
| --- | --- |
| Grid | The full intersection, including [keyword descendants](metadata.md) and any matching asset IDs. [^filter] |
| Filter menus | Facets for the scope, allowing another choice. [^filter][^tests] |
| Timeline | The filter without the active capture range. Months use SQLite local time and `TimelineBucket.calendar`. A date interval includes its lower bound and excludes its upper bound. [^filter][^guide] |
| [Map](analysis.md) | Photos with coordinates, leaving out the current area selection. [^map] |

# Examples

Selecting a folder, a camera and March narrows the grid to all three. Other months for that camera in the folder remain visible on the timeline. Check `facetsAndTimelineFollowTheCollection` and manual checks FIN-4 and FIN-5 when changing this behavior.[^filter][^tests][^manual][^plan]

[^filter]: [Sources/FolioCatalog/PhotoFilter.swift](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioCatalog/PhotoFilter.swift)
[^collection]: [Sources/FolioCatalog/Collections.swift lines 98–145](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioCatalog/Collections.swift#L98-L145)
[^tests]: [Tests/FolioCatalogTests/CollectionTests.swift](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Tests/FolioCatalogTests/CollectionTests.swift)
[^app]: [Sources/Folio/AppModel.swift lines 504–537](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/Folio/AppModel.swift#L504-L537)
[^manual]: [docs/Manual.md lines 112–133](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/Manual.md?plain=1#L112-L133)
[^guide]: [docs/DeveloperGuide.md lines 249–263](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/DeveloperGuide.md?plain=1#L249-L263)
[^map]: [Sources/FolioCatalog/Analysis.swift lines 30–51](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioCatalog/Analysis.swift#L30-L51)
[^plan]: [docs/TestManual.md lines 240–241](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/TestManual.md?plain=1#L240-L241)
