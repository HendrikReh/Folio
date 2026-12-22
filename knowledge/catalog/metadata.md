---
type: Data model
title: "Keywords, ratings, color labels and captions"
description: "Trace keyword hierarchy, color labels, whole-star XMP ratings and the values import can fill without replacing existing work."
tags: [metadata, captions, keywords, rating, flags, xmp]
generated: { by: "claude-code/claude-opus-5-6", at: "2026-12-22T16:16:46Z" }
sources:
  - id: keywords
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioCatalog/Keywords.swift"
    title: "Sources/FolioCatalog/Keywords.swift"
  - id: captions
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioCatalog/Captions.swift"
    title: "Sources/FolioCatalog/Captions.swift"
  - id: manual
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/Manual.md?plain=1#L172-L252"
    title: "docs/Manual.md lines 172–252"
  - id: tests
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Tests/FolioCatalogTests/KeywordTreeTests.swift"
    title: "Tests/FolioCatalogTests/KeywordTreeTests.swift"
  - id: importer
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioImport/Importer.swift#L177-L303"
    title: "Sources/FolioImport/Importer.swift lines 177–303"
  - id: filter
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioCatalog/PhotoFilter.swift#L4-L14"
    title: "Sources/FolioCatalog/PhotoFilter.swift lines 4–14"
  - id: guide
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/DeveloperGuide.md?plain=1#L233-L243"
    title: "docs/DeveloperGuide.md lines 233–243"
  - id: search
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioCatalog/Search.swift#L181-L189"
    title: "Sources/FolioCatalog/Search.swift lines 181–189"
  - id: rating
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioImport/ImageReader.swift#L124-L150"
    title: "Sources/FolioImport/ImageReader.swift lines 124–150"
  - id: samples
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Tests/FolioImportTests/DNGRegressionTests.swift#L33-L52"
    title: "Tests/FolioImportTests/DNGRegressionTests.swift lines 33–52"
  - id: reading
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/DeveloperGuide.md?plain=1#L376-L435"
    title: "docs/DeveloperGuide.md lines 376–435"
  - id: schema
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioCatalog/Catalog.swift#L270-L275"
    title: "Sources/FolioCatalog/Catalog.swift lines 270–275"
---

Ratings, flags, title and description belong to each asset. The grid applies a change to the selection, while the loupe edits the current photo. Stars run from 0 to 5. Flag values are rejected (−1), unflagged (0) and picked (1).[^manual][^filter]

# Color labels

Red, blue, yellow, green and cyan are stored in `asset.colorLabel`, with 0 for no label. They are independent of flags, stars and edits, work in [filters](filters.md) and smart collections and can be undone. Folio leaves them out of [XMP](../workflows/sidecars.md) and exported files, so only a [catalog backup](../workflows/backups.md) preserves them.[^manual][^filter][^schema]

# Mixed selections

Press `T` to edit captions. Leaving a mixed field alone preserves each photo’s value. Clearing a field removes it from all targets. Folio joins title lines with spaces, preserves line breaks inside a description and stores empty text as SQL `NULL`. `CaptionSummary` tracks differences for the two fields independently.[^manual][^captions]

# Keyword identity

Enter `Places > Iceland` to create a path. A name has one place in the tree. Folio collapses whitespace, composes Unicode and lowercases for comparison. Umlauts still matter here, even though [text search](search.md) folds them away. Import can place a new or parentless keyword without moving an established branch.[^keywords][^guide][^search]

Renaming to an existing name merges branches. Deletion promotes the children. Reparenting refuses cycles. [Filters](filters.md) include descendants, and `Keyword.forFile` emits paths and flat names including ancestors for [XMP](../workflows/sidecars.md).[^keywords][^tests][^guide]

# Reading ratings from files

For embedded and sidecar `xmp:Rating`, `ImageReader.rating` parses the number, requires an exact integer conversion and then accepts only 1 through 5. Thus `4.0` gives four stars. Folio ignores `3.5`, `NaN`, `inf` and `1e90` and continues the batch. Neither 0 nor −1 supplies a star rating. An embedded IPTC star rating can still supply a value when embedded XMP has none.[^rating][^samples][^reading]

# On reimport

[Import](../workflows/import.md) adds keywords. Incoming stars and flags fill zero values, captions fill null fields and non-neutral settings can fill an absent edit. Sidecar text takes precedence over embedded text before those checks. A user-cleared field can therefore receive a value on a later read of a changed file.[^importer][^captions]

[^keywords]: [Sources/FolioCatalog/Keywords.swift](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioCatalog/Keywords.swift)
[^captions]: [Sources/FolioCatalog/Captions.swift](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioCatalog/Captions.swift)
[^manual]: [docs/Manual.md lines 172–252](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/Manual.md?plain=1#L172-L252)
[^tests]: [Tests/FolioCatalogTests/KeywordTreeTests.swift](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Tests/FolioCatalogTests/KeywordTreeTests.swift)
[^importer]: [Sources/FolioImport/Importer.swift lines 177–303](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioImport/Importer.swift#L177-L303)
[^filter]: [Sources/FolioCatalog/PhotoFilter.swift lines 4–14](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioCatalog/PhotoFilter.swift#L4-L14)
[^guide]: [docs/DeveloperGuide.md lines 233–243](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/DeveloperGuide.md?plain=1#L233-L243)
[^search]: [Sources/FolioCatalog/Search.swift lines 181–189](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioCatalog/Search.swift#L181-L189)
[^rating]: [Sources/FolioImport/ImageReader.swift lines 124–150](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioImport/ImageReader.swift#L124-L150)
[^samples]: [Tests/FolioImportTests/DNGRegressionTests.swift lines 33–52](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Tests/FolioImportTests/DNGRegressionTests.swift#L33-L52)
[^reading]: [docs/DeveloperGuide.md lines 376–435](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/DeveloperGuide.md?plain=1#L376-L435)
[^schema]: [Sources/FolioCatalog/Catalog.swift lines 270–275](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioCatalog/Catalog.swift#L270-L275)
