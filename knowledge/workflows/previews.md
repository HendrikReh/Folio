---
type: Workflow
title: "Previews and offline work"
description: "Choose the right preview before disconnecting a volume and diagnose a missing or stale image."
tags: [heic, cache, offline, previews, thumbnails]
generated: { by: "codex/gpt-6", at: "2026-12-16T18:28:28Z" }
sources:
  - id: manual
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/Manual.md?plain=1#L406-L457"
    title: "docs/Manual.md lines 406–457"
  - id: store
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioCore/PreviewStore.swift"
    title: "Sources/FolioCore/PreviewStore.swift"
  - id: requests
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioCatalog/PreviewRequests.swift"
    title: "Sources/FolioCatalog/PreviewRequests.swift"
  - id: generator
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioImport/PreviewGenerator.swift"
    title: "Sources/FolioImport/PreviewGenerator.swift"
  - id: smart
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioImport/SmartPreviews.swift"
    title: "Sources/FolioImport/SmartPreviews.swift"
  - id: rebuild
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioImport/ThumbnailRebuilder.swift"
    title: "Sources/FolioImport/ThumbnailRebuilder.swift"
  - id: app
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/Folio/AppModel+Output.swift#L245-L283"
    title: "Sources/Folio/AppModel+Output.swift lines 245–283"
  - id: guide
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/DeveloperGuide.md?plain=1#L316-L348"
    title: "docs/DeveloperGuide.md lines 316–348"
  - id: checks
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/TestManual.md?plain=1#L348-L364"
    title: "docs/TestManual.md lines 348–364"
  - id: render
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioImport/PreviewRenderer.swift"
    title: "Sources/FolioImport/PreviewRenderer.swift"
  - id: reader
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioImport/ImageReader.swift"
    title: "Sources/FolioImport/ImageReader.swift"
  - id: input
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioRender/DNGInput.swift"
    title: "Sources/FolioRender/DNGInput.swift"
  - id: cases
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Tests/FolioImportTests/DNGRegressionTests.swift#L156-L181"
    title: "Tests/FolioImportTests/DNGRegressionTests.swift lines 156–181"
---

Before disconnecting a drive, choose **Make Smart Previews** for photos you plan to [develop](development.md) or [export](export.md). A standard preview has the same long-edge limit but serves the loupe. You can still search, rate and tag photos with the catalog alone.[^manual][^smart]

# What exists on disk?

`PreviewStore` splits the asset UUID into two directory prefixes under `previews/`. Check for the HEIC file itself. A `previewRequest` row records the largest pending level for an asset. A full request includes standard.[^store][^requests][^manual][^guide]

| Directory | Long edge | Purpose and retention |
| --- | --- | --- |
| `thumb` | 320 px | Grid image made during [import](import.md). Cache limits spare it. [^manual][^store] |
| `standard` | 2560 px | Fitted loupe. Least recently used files go first under the byte limit. [^manual][^store] |
| `full` | Original resolution | 100% loupe. Age since last use controls eviction. [^manual][^store] |
| `smart` | 2560 px | On-demand copy of the undeveloped picture. Exempt from normal cache eviction. Offline export is limited by this copy. [^manual][^smart] |

# A visible preview and an unreadable DNG

A cached thumbnail can outlive a change to the original. When reading the original, `PreviewRenderer` opens it through `ImageReader`, which checks the [primary DNG image](../reference/dng.md) even if an embedded preview is intact. Check the original before rebuilding previews if Folio reports invalid image data.[^store][^render][^reader][^input][^cases]

# When work stops

An interrupted generator can resume queued work. Offline requests wait. Completed and failed attempts leave the queue. Reaching the run’s standard-byte limit or the free-space safeguard clears remaining requests. After freeing space, request those previews again.[^generator][^guide]

For a stale grid image, reconnect the original and choose **Make Thumbnails Again**. Developed photos reuse their settings. A corrected [orientation](../reference/cameras.md) invalidates larger and smart copies. The app clears its memory cache and increments `thumbnailGeneration` because the filename can stay the same. VOR-4, VOR-8 and VOR-11 exercise offline editing, visible refresh and cached 100% viewing.[^rebuild][^guide][^app][^checks]

[^manual]: [docs/Manual.md lines 406–457](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/Manual.md?plain=1#L406-L457)
[^store]: [Sources/FolioCore/PreviewStore.swift](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioCore/PreviewStore.swift)
[^requests]: [Sources/FolioCatalog/PreviewRequests.swift](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioCatalog/PreviewRequests.swift)
[^generator]: [Sources/FolioImport/PreviewGenerator.swift](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioImport/PreviewGenerator.swift)
[^smart]: [Sources/FolioImport/SmartPreviews.swift](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioImport/SmartPreviews.swift)
[^rebuild]: [Sources/FolioImport/ThumbnailRebuilder.swift](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioImport/ThumbnailRebuilder.swift)
[^app]: [Sources/Folio/AppModel+Output.swift lines 245–283](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/Folio/AppModel+Output.swift#L245-L283)
[^guide]: [docs/DeveloperGuide.md lines 316–348](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/DeveloperGuide.md?plain=1#L316-L348)
[^checks]: [docs/TestManual.md lines 348–364](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/TestManual.md?plain=1#L348-L364)
[^render]: [Sources/FolioImport/PreviewRenderer.swift](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioImport/PreviewRenderer.swift)
[^reader]: [Sources/FolioImport/ImageReader.swift](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioImport/ImageReader.swift)
[^input]: [Sources/FolioRender/DNGInput.swift](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioRender/DNGInput.swift)
[^cases]: [Tests/FolioImportTests/DNGRegressionTests.swift lines 156–181](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Tests/FolioImportTests/DNGRegressionTests.swift#L156-L181)
