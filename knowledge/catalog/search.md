---
type: Data model
title: "Full-text search"
description: "Trace a search from typed terms to the folded FTS5 index and its update triggers."
tags: [search, sqlite, fts5, keywords]
generated: { by: "codex/gpt-6", at: "2026-12-16T15:54:53Z" }
sources:
  - id: index
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/FolioCatalog/Search.swift"
    title: "Sources/FolioCatalog/Search.swift"
  - id: catalog
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/FolioCatalog/Catalog.swift#L83-L93"
    title: "Sources/FolioCatalog/Catalog.swift lines 83–93"
  - id: manual
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/Manual.md?plain=1#L173-L193"
    title: "docs/Manual.md lines 173–193"
  - id: tests
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Tests/FolioCatalogTests/SearchTests.swift"
    title: "Tests/FolioCatalogTests/SearchTests.swift"
  - id: guide
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/DeveloperGuide.md?plain=1#L209-L214"
    title: "docs/DeveloperGuide.md lines 209–214"
  - id: tree
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/DeveloperGuide.md?plain=1#L248-L257"
    title: "docs/DeveloperGuide.md lines 248–257"
  - id: recipe
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/DeveloperGuide.md?plain=1#L897-L908"
    title: "docs/DeveloperGuide.md lines 897–908"
---

Press ⌘F to search within the current [scope](filters.md). The search text for each asset joins filename, folder, camera make and model, lens, assigned keywords, named people, title and description. `SearchText.fold` normalizes composition and ignores case, diacritics and width differences.[^manual][^index][^tests]

# Examples

| Query | Match |
| --- | --- |
| `island sony` | Both terms occur, possibly in different fields. [^manual][^index] |
| `"Kap Verde"` | The words occur together. [^manual] |
| `0042 -sony` | A substring such as `DSC00042.ARW` qualifies unless Sony also occurs. [^index][^tests] |
| `agypten` | Also finds Ägypten. [^manual] |

Selecting a parent [keyword](metadata.md) includes its descendants. Text search indexes assigned names. A photo tagged only with a child may therefore be missing when you type the parent’s name.[^tree][^index]

# Updating the index

`assetSearch` is an FTS5 table with a trigram tokenizer and `rowid = asset.id`. Terms of at least three Unicode scalars use `MATCH`. Shorter terms use `instr` on the folded text. They still work, with a different cost on a [large catalog](../playbooks/scale.md).[^index][^tests]

`assetSearchSource` defines the text. Triggers refresh affected rows. Each pool connection installs `folio_fold`, so direct writes from a plain SQLite shell can fail. When adding a searchable field, update the view and triggers and call `SearchIndex.rebuild` in a new [migration](storage.md). Compare an incremental update with a rebuild in `SearchTests`.[^index][^catalog][^guide][^recipe][^tests]

[^index]: [Sources/FolioCatalog/Search.swift](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/FolioCatalog/Search.swift)
[^catalog]: [Sources/FolioCatalog/Catalog.swift lines 83–93](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/FolioCatalog/Catalog.swift#L83-L93)
[^manual]: [docs/Manual.md lines 173–193](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/Manual.md?plain=1#L173-L193)
[^tests]: [Tests/FolioCatalogTests/SearchTests.swift](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Tests/FolioCatalogTests/SearchTests.swift)
[^guide]: [docs/DeveloperGuide.md lines 209–214](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/DeveloperGuide.md?plain=1#L209-L214)
[^tree]: [docs/DeveloperGuide.md lines 248–257](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/DeveloperGuide.md?plain=1#L248-L257)
[^recipe]: [docs/DeveloperGuide.md lines 897–908](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/DeveloperGuide.md?plain=1#L897-L908)
