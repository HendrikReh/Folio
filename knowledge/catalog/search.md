---
type: Data model
title: "Full-text search"
description: "Trace a search from typed terms to the folded FTS5 index, the keywords above a photo’s own and the update triggers."
tags: [search, sqlite, fts5, keywords]
generated: { by: "codex/gpt-6", at: "2026-12-29T17:30:00Z" }
sources:
  - id: index
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/Search.swift"
    title: "Sources/FolioCatalog/Search.swift"
  - id: catalog
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/Catalog.swift#L83-L93"
    title: "Sources/FolioCatalog/Catalog.swift lines 83–93"
  - id: manual
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L289-L309"
    title: "docs/Manual.md lines 289–309"
  - id: tests
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioCatalogTests/SearchTests.swift"
    title: "Tests/FolioCatalogTests/SearchTests.swift"
  - id: guide
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L230-L238"
    title: "docs/DeveloperGuide.md lines 230–238"
  - id: tree
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L273-L282"
    title: "docs/DeveloperGuide.md lines 273–282"
  - id: recipe
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L1128-L1139"
    title: "docs/DeveloperGuide.md lines 1128–1139"
  - id: changes
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/CHANGELOG.md?plain=1#L53-L72"
    title: "CHANGELOG.md lines 53–72"
---

Press ⌘F to search within the current [scope](filters.md). The search text for each asset joins filename, folder, camera make and model, lens, assigned keywords and the keywords above them, named people, title and description. `SearchText.fold` normalizes composition and ignores case, diacritics and width differences.[^manual][^index][^tests]

# Examples

| Query | Match |
| --- | --- |
| `island sony` | Both terms occur, possibly in different fields. [^manual][^index] |
| `"Kap Verde"` | The words occur together. [^manual] |
| `0042 -sony` | A substring such as `DSC00042.ARW` qualifies unless Sony also occurs. [^index][^tests] |
| `agypten` | Also finds Ägypten. [^manual] |

Selecting a parent [keyword](metadata.md) includes its descendants. Since [0.13.0](../reference/status.md) text search does the same: `places` finds a photo tagged only with `Places > Iceland`, and `-places` leaves it out. This also applies to a search text in a [smart collection](filters.md).[^tree][^manual][^changes]

# Updating the index

`assetSearch` is an FTS5 table with a trigram tokenizer and `rowid = asset.id`. Terms of at least three Unicode scalars use `MATCH`. Shorter terms use `instr` on the folded text. They still work, with a different cost on a [large catalog](../playbooks/scale.md).[^index][^tests]

`assetSearchSource` defines the text. Triggers refresh affected rows. A keyword with a new name or parent changes the text of every photo below it. The trigger `assetSearch_keywordChange` finds those photos through the view `keywordBelow`, because SQLite allows no `WITH` in a trigger. Each pool connection installs `folio_fold`, so direct writes from a plain SQLite shell can fail. When adding a searchable field, update the view and triggers and call `SearchIndex.rebuild` in a new [migration](storage.md). Compare an incremental update with a rebuild in `SearchTests`. The step `v19-search-keywords-above` rebuilds the index when 0.13.0 first opens a catalog. At 100,000 photos this takes a few seconds.[^index][^catalog][^guide][^recipe][^tests][^changes]

[^index]: [Sources/FolioCatalog/Search.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/Search.swift)
[^catalog]: [Sources/FolioCatalog/Catalog.swift lines 83–93](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/Catalog.swift#L83-L93)
[^manual]: [docs/Manual.md lines 289–309](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L289-L309)
[^tests]: [Tests/FolioCatalogTests/SearchTests.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioCatalogTests/SearchTests.swift)
[^guide]: [docs/DeveloperGuide.md lines 230–238](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L230-L238)
[^tree]: [docs/DeveloperGuide.md lines 273–282](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L273-L282)
[^recipe]: [docs/DeveloperGuide.md lines 1128–1139](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L1128-L1139)
[^changes]: [CHANGELOG.md lines 53–72](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/CHANGELOG.md?plain=1#L53-L72)
