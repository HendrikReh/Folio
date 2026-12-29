---
type: Workflow
title: "Previews and offline work"
description: "Choose the right preview before disconnecting a volume and diagnose a missing or stale image."
tags: [heic, cache, offline, previews, thumbnails]
generated: { by: "claude-code/claude-opus-5-6", at: "2026-12-29T17:30:00Z" }
sources:
  - id: manual
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L888-L944"
    title: "docs/Manual.md lines 888–944"
  - id: store
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCore/PreviewStore.swift"
    title: "Sources/FolioCore/PreviewStore.swift"
  - id: requests
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/PreviewRequests.swift"
    title: "Sources/FolioCatalog/PreviewRequests.swift"
  - id: generator
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/PreviewGenerator.swift"
    title: "Sources/FolioImport/PreviewGenerator.swift"
  - id: smart
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/SmartPreviews.swift"
    title: "Sources/FolioImport/SmartPreviews.swift"
  - id: rebuild
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/ThumbnailRebuilder.swift"
    title: "Sources/FolioImport/ThumbnailRebuilder.swift"
  - id: app
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/AppModel+Output.swift#L198-L235"
    title: "Sources/Folio/AppModel+Output.swift lines 198–235"
  - id: guide
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L499-L562"
    title: "docs/DeveloperGuide.md lines 499–562"
  - id: checks
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/TestManual.md?plain=1#L457-L473"
    title: "docs/TestManual.md lines 457–473"
  - id: render
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/PreviewRenderer.swift"
    title: "Sources/FolioImport/PreviewRenderer.swift"
  - id: reader
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/ImageReader.swift"
    title: "Sources/FolioImport/ImageReader.swift"
  - id: input
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioRender/DNGInput.swift"
    title: "Sources/FolioRender/DNGInput.swift"
  - id: cases
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioImportTests/DNGRegressionTests.swift#L341-L366"
    title: "Tests/FolioImportTests/DNGRegressionTests.swift lines 341–366"
  - id: concurrency
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L910-L964"
    title: "docs/DeveloperGuide.md lines 910–964"
  - id: jobs
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/OutputJobs.swift"
    title: "Sources/Folio/OutputJobs.swift"
  - id: catalogs
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L267-L287"
    title: "docs/Manual.md lines 267–287"
  - id: heic
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/HEICFile.swift"
    title: "Sources/FolioImport/HEICFile.swift"
  - id: publishing
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L956-L964"
    title: "docs/DeveloperGuide.md lines 956–964"
---

Before disconnecting a drive, choose **Photo › Previews › Make Smart Previews** for photos you plan to [develop](development.md) or [export](export.md). A standard preview has the same long-edge limit but serves the loupe. You can still search, rate and tag photos with the catalog alone.[^manual][^smart]

# What exists on disk?

`PreviewStore` splits the asset UUID into two directory prefixes under `previews/`. Check for the HEIC file itself. A `previewRequest` row records the largest pending level for an asset. A full request includes standard.[^store][^requests][^manual][^guide]

| Directory | Long edge | Purpose and retention |
| --- | --- | --- |
| `thumb` | 320 px | Grid image made during [import](import.md) from the embedded preview. If that is 160 px or smaller or has other proportions than the picture, Folio decodes the picture. Cache limits spare it. [^manual][^store][^reader] |
| `standard` | 2560 px | Fitted loupe and [large tiles in the grid](../architecture/library-window.md). Least recently used files go first under the byte limit. [^manual][^store] |
| `full` | Original resolution | 100% loupe. Age since last use controls eviction. [^manual][^store] |
| `smart` | 2560 px | On-demand copy of the undeveloped picture. Exempt from normal cache eviction. Offline export is limited by this copy. [^manual][^smart] |

# A visible preview and an unreadable DNG

A cached thumbnail can outlive a change to the original. When reading the original, `PreviewRenderer` opens it through `ImageReader`, which checks the [primary DNG image](../reference/dng.md) even if an embedded preview is intact. Check the original before rebuilding previews if Folio reports invalid image data.[^store][^render][^reader][^input][^cases]

# A preview that cannot be opened

Since [0.13.0](../reference/status.md) `HEICFile.write` decodes each thumbnail, preview and smart preview before the file gets its name. If that fails, it has the picture encoded again, three times at most. The macOS 27.3 encoder once reported success for one of 69,597 thumbnails that its own decoder could not read. [Export](export.md) uses the same check. Folio does not look for such files from older versions.[^heic][^render][^publishing]

# When work stops

An interrupted generator can resume queued work. Offline requests wait without holding up photos on connected volumes. The generator, smart previews and rebuilt thumbnails each work on up to four photos at once. In the app, export, smart previews and rebuilt thumbnails take turns: only one of them runs at a time. Completed and failed attempts leave the queue. Reaching the run’s standard-byte limit or the free-space safeguard clears remaining requests. After freeing space, request those previews again. The limits apply to every [catalog](../catalog/switching.md), but each catalog’s previews are counted separately.[^generator][^smart][^guide][^concurrency][^jobs][^catalogs]

For a stale grid image, reconnect the original and choose **Photo › Previews › Make Thumbnails Again**. This also replaces the soft 160 px thumbnails that 0.12.0 or earlier kept of some JPEGs, mostly in 4:3. Developed photos reuse their settings. A corrected [orientation](../reference/cameras.md), or corrected dimensions of an older [small DNG](../reference/dng.md), invalidates larger and smart copies. The app clears its memory cache and increments `thumbnailGeneration` because the filename can stay the same. VOR-4, VOR-8 and VOR-11 exercise offline editing, visible refresh and cached 100% viewing.[^rebuild][^guide][^app][^checks]

[^manual]: [docs/Manual.md lines 888–944](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L888-L944)
[^store]: [Sources/FolioCore/PreviewStore.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCore/PreviewStore.swift)
[^requests]: [Sources/FolioCatalog/PreviewRequests.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/PreviewRequests.swift)
[^generator]: [Sources/FolioImport/PreviewGenerator.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/PreviewGenerator.swift)
[^smart]: [Sources/FolioImport/SmartPreviews.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/SmartPreviews.swift)
[^rebuild]: [Sources/FolioImport/ThumbnailRebuilder.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/ThumbnailRebuilder.swift)
[^app]: [Sources/Folio/AppModel+Output.swift lines 198–235](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/AppModel+Output.swift#L198-L235)
[^guide]: [docs/DeveloperGuide.md lines 499–562](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L499-L562)
[^checks]: [docs/TestManual.md lines 457–473](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/TestManual.md?plain=1#L457-L473)
[^render]: [Sources/FolioImport/PreviewRenderer.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/PreviewRenderer.swift)
[^reader]: [Sources/FolioImport/ImageReader.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/ImageReader.swift)
[^input]: [Sources/FolioRender/DNGInput.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioRender/DNGInput.swift)
[^cases]: [Tests/FolioImportTests/DNGRegressionTests.swift lines 341–366](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioImportTests/DNGRegressionTests.swift#L341-L366)
[^concurrency]: [docs/DeveloperGuide.md lines 910–964](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L910-L964)
[^jobs]: [Sources/Folio/OutputJobs.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/OutputJobs.swift)
[^catalogs]: [docs/Manual.md lines 267–287](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L267-L287)
[^heic]: [Sources/FolioImport/HEICFile.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/HEICFile.swift)
[^publishing]: [docs/DeveloperGuide.md lines 956–964](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L956-L964)
