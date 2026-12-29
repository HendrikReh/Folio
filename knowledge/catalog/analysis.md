---
type: Data model
title: "Map clusters and image similarity"
description: "Separate GPS-based map filtering from local Vision analysis and interpret missing analysis results."
tags: [map, gps, vision, similarity, analysis]
generated: { by: "codex/gpt-6", at: "2026-12-29T17:30:00Z" }
sources:
  - id: catalog
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/Analysis.swift"
    title: "Sources/FolioCatalog/Analysis.swift"
  - id: worker
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/PhotoAnalyzer.swift"
    title: "Sources/FolioImport/PhotoAnalyzer.swift"
  - id: app
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/AppModel+Insight.swift#L92-L151"
    title: "Sources/Folio/AppModel+Insight.swift lines 92–151"
  - id: filter
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/PhotoFilter.swift#L255-L258"
    title: "Sources/FolioCatalog/PhotoFilter.swift lines 255–258"
  - id: tests
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioCatalogTests/AnalysisTests.swift"
    title: "Tests/FolioCatalogTests/AnalysisTests.swift"
  - id: manual
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L725-L773"
    title: "docs/Manual.md lines 725–773"
  - id: position
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L444-L448"
    title: "docs/DeveloperGuide.md lines 444–448"
  - id: schema
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/Catalog.swift#L349-L356"
    title: "Sources/FolioCatalog/Catalog.swift lines 349–356"
---

The map uses catalog coordinates. Similarity uses feature vectors computed on the Mac. A photo can appear on the map before it has ever been analyzed. A photo without GPS can still be compared visually.[^catalog][^worker][^manual]

# Selecting a place

Press `M` in the grid or loupe. `GeoPoint.fetch` selects photos with both coordinates, dropping the current area from the [filter](filters.md). `GeoCluster.make` groups nearby points. Choosing a mark applies its geographic bounds and returns to the grid. Cameras such as Canon’s write 0°/0° when they have no GPS reception. Since [0.13.0](../reference/status.md) [import](../workflows/import.md) treats exactly this position as no place, and `v21-places-without-reception` clears it in older catalogs. The catalog tests check that the resulting area selects exactly the members counted by the mark.[^manual][^catalog][^app][^tests][^position][^schema]

# Finding related photographs

1. Enable image analysis in Settings. `PhotoAnalyzer` uses a thumbnail for the whole-photo Vision print. [Face detection](../workflows/people.md) can use a larger preview.[^manual][^worker]
2. `PhotoAnalysis` packs the vector into one byte per element and compares by cosine. The default minimum of 0.7 was chosen using a small sample. It is a similarity cutoff, with no calibrated probability of a match.[^catalog]
3. On success, Show Similar Photos clears the previous scope and filters by the reference ID plus matching IDs across the catalog. An unanalyzed reference instead prompts more analysis.[^app]

# Interpreting empty results

An absent `analysis` row matches neither value of the face-presence filter. An unreadable thumbnail can produce a completed row with zero faces and no print. Check [preview availability](../workflows/previews.md) before interpreting that count as evidence about the picture.[^filter][^worker][^catalog]

[^catalog]: [Sources/FolioCatalog/Analysis.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/Analysis.swift)
[^worker]: [Sources/FolioImport/PhotoAnalyzer.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/PhotoAnalyzer.swift)
[^app]: [Sources/Folio/AppModel+Insight.swift lines 92–151](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/AppModel+Insight.swift#L92-L151)
[^filter]: [Sources/FolioCatalog/PhotoFilter.swift lines 255–258](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/PhotoFilter.swift#L255-L258)
[^tests]: [Tests/FolioCatalogTests/AnalysisTests.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioCatalogTests/AnalysisTests.swift)
[^manual]: [docs/Manual.md lines 725–773](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L725-L773)
[^position]: [docs/DeveloperGuide.md lines 444–448](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L444-L448)
[^schema]: [Sources/FolioCatalog/Catalog.swift lines 349–356](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/Catalog.swift#L349-L356)
