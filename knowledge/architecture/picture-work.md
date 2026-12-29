---
type: Architecture
title: "Why RAW rendering can stall"
description: "Explain how Folio keeps synchronous image decoding off Swift’s cooperative thread pool, limits concurrency and sets priorities."
tags: [concurrency, raw, dispatch, performance]
generated: { by: "claude-code/claude-opus-5-6", at: "2026-12-29T17:30:00Z" }
sources:
  - id: work
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCore/PictureWork.swift"
    title: "Sources/FolioCore/PictureWork.swift"
  - id: tests
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioCoreTests/PictureWorkTests.swift"
    title: "Tests/FolioCoreTests/PictureWorkTests.swift"
  - id: engine
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioRender/RenderEngine.swift"
    title: "Sources/FolioRender/RenderEngine.swift"
  - id: importer
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/Importer.swift#L393-L401"
    title: "Sources/FolioImport/Importer.swift lines 393–401"
  - id: manual
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/TestManual.md?plain=1#L670-L687"
    title: "docs/TestManual.md lines 670–687"
  - id: concurrency
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L910-L964"
    title: "docs/DeveloperGuide.md lines 910–964"
  - id: nap
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/EditedCopyFollower.swift#L3-L15"
    title: "Sources/Folio/EditedCopyFollower.swift lines 3–15"
  - id: checker
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/OriginalChecker.swift"
    title: "Sources/FolioImport/OriginalChecker.swift"
  - id: preview
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L342-L351"
    title: "docs/DeveloperGuide.md lines 342–351"
  - id: heic
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/HEICFile.swift"
    title: "Sources/FolioImport/HEICFile.swift"
---

A RAW decoder can block its caller while waiting for work it submitted to Dispatch. If every Swift worker is blocked in that state, progress can stop. `Task.detached` still runs on the cooperative pool. Folio routes blocking picture work from asynchronous callers through `PictureWork.run`.[^work]

# Two limits with different jobs

* The shared gate admits 16 operations. Additional callers suspend in order without occupying a thread. Both throwing and nonthrowing paths release the slot. Dispatch threads are finite too.[^work][^tests]
* Background runs stay at `PictureWork.backgroundLimit`, at most four at a time. That covers [import](../workflows/import.md), [previews](../workflows/previews.md), thumbnails, analysis and the [check of originals](../workflows/cleanup.md) and leaves capacity for the loupe. Export, edit rendering and copying take one photo after another. The import preview has a gate of its own that makes six thumbnails at once. The import’s batch size controls database writes independently.[^work][^importer][^checker][^concurrency][^preview]

Use the shared helpers instead of a task group of your own. `PictureWork.map` returns all results in the order of the items. `PictureWork.forEach` reports each result as it finishes. Both start nothing more once cancelled.[^work][^concurrency]

# Why priority matters

`PictureWork` runs at `.utility` unless the caller asks for more. On a busy Mac other programs then crowd the work out. Pass `qos: .userInitiated` where someone waits for the result, as the loupe, grid, import, analysis and the check of originals do. With the low priority, importing 96 RAWs beside other busy programs took 40 seconds and more instead of 3.[^work][^importer][^concurrency]

`PictureWork.runUnlessCancelled` skips work whose task was cancelled before its turn came. The grid uses it for thumbnails of cells that were scrolled past.[^work][^concurrency]

Priority does not help while other windows cover Folio. App Nap then slows the whole process, whatever `qos` says. `AppNapPause` holds it off, but so far only for photos on their way to and from an [image editor](../workflows/editors.md). Import, previews and export behind another window still slow down.[^nap][^concurrency]

# A success that is none

ImageIO can report that it wrote a HEIC and leave a file it cannot decode. It then hands out an image of the right size without pixels. Since [0.13.0](../reference/status.md) `HEICFile.write` therefore reads the pixels of every thumbnail, preview and exported HEIC and [encodes the picture again](../workflows/previews.md) if they are missing.[^heic][^concurrency]

# Interactive rendering

`DevelopSession` serializes frames on a dedicated queue and can reuse decoded data. `RenderEngine` requests `deferred: false` so drawing a large image repeatedly does not trigger a new render on the drawing thread.[^engine]

For a hang, take a process sample and inspect the blocked workers before changing parallelism. Check calls to `RenderEngine` and `PreviewRenderer` from asynchronous code. `PictureWorkTests` exercises the limit, the helpers, cancellation and the error path. See the [diagnostic playbook](../playbooks/troubleshooting.md).[^manual][^work][^tests]

[^work]: [Sources/FolioCore/PictureWork.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCore/PictureWork.swift)
[^tests]: [Tests/FolioCoreTests/PictureWorkTests.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioCoreTests/PictureWorkTests.swift)
[^engine]: [Sources/FolioRender/RenderEngine.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioRender/RenderEngine.swift)
[^importer]: [Sources/FolioImport/Importer.swift lines 393–401](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/Importer.swift#L393-L401)
[^manual]: [docs/TestManual.md lines 670–687](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/TestManual.md?plain=1#L670-L687)
[^concurrency]: [docs/DeveloperGuide.md lines 910–964](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L910-L964)
[^nap]: [Sources/Folio/EditedCopyFollower.swift lines 3–15](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/EditedCopyFollower.swift#L3-L15)
[^checker]: [Sources/FolioImport/OriginalChecker.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/OriginalChecker.swift)
[^preview]: [docs/DeveloperGuide.md lines 342–351](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L342-L351)
[^heic]: [Sources/FolioImport/HEICFile.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/HEICFile.swift)
