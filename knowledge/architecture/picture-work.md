---
type: Architecture
title: "Why RAW rendering can stall"
description: "Explain how Folio keeps synchronous image decoding off Swift’s cooperative thread pool, limits concurrency and sets priorities."
tags: [concurrency, raw, dispatch, performance]
generated: { by: "claude-code/claude-opus-5-6", at: "2026-12-22T16:16:46Z" }
sources:
  - id: work
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/FolioCore/PictureWork.swift"
    title: "Sources/FolioCore/PictureWork.swift"
  - id: tests
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Tests/FolioCoreTests/PictureWorkTests.swift"
    title: "Tests/FolioCoreTests/PictureWorkTests.swift"
  - id: engine
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/FolioRender/RenderEngine.swift"
    title: "Sources/FolioRender/RenderEngine.swift"
  - id: importer
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/FolioImport/Importer.swift#L159-L167"
    title: "Sources/FolioImport/Importer.swift lines 159–167"
  - id: manual
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/TestManual.md?plain=1#L635-L652"
    title: "docs/TestManual.md lines 635–652"
  - id: concurrency
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/DeveloperGuide.md?plain=1#L707-L752"
    title: "docs/DeveloperGuide.md lines 707–752"
---

A RAW decoder can block its caller while waiting for work it submitted to Dispatch. If every Swift worker is blocked in that state, progress can stop. `Task.detached` still runs on the cooperative pool. Folio routes blocking picture work from asynchronous callers through `PictureWork.run`.[^work]

# Two limits with different jobs

* The shared gate admits 16 operations. Additional callers suspend in order without occupying a thread. Both throwing and nonthrowing paths release the slot. Dispatch threads are finite too.[^work][^tests]
* Background runs stay at `PictureWork.backgroundLimit`, at most four at a time. That covers [import](../workflows/import.md), [previews](../workflows/previews.md), thumbnails and analysis and leaves capacity for the loupe. Export and edit rendering take one photo after another. The import’s batch size controls database writes independently.[^work][^importer][^concurrency]

Use the shared helpers instead of a task group of your own. `PictureWork.map` returns all results in the order of the items. `PictureWork.forEach` reports each result as it finishes. Both start nothing more once cancelled.[^work][^concurrency]

# Why priority matters

`PictureWork` runs at `.utility` unless the caller asks for more. On a busy Mac other programs then crowd the work out. Pass `qos: .userInitiated` where someone waits for the result, as the loupe, grid, import and analysis do. With the low priority, importing 96 RAWs beside other busy programs took 40 seconds and more instead of 3.[^work][^importer][^concurrency]

`PictureWork.runUnlessCancelled` skips work whose task was cancelled before its turn came. The grid uses it for thumbnails of cells that were scrolled past.[^work][^concurrency]

# Interactive rendering

`DevelopSession` serializes frames on a dedicated queue and can reuse decoded data. `RenderEngine` requests `deferred: false` so drawing a large image repeatedly does not trigger a new render on the drawing thread.[^engine]

For a hang, take a process sample and inspect the blocked workers before changing parallelism. Check calls to `RenderEngine` and `PreviewRenderer` from asynchronous code. `PictureWorkTests` exercises the limit, the helpers, cancellation and the error path. See the [diagnostic playbook](../playbooks/troubleshooting.md).[^manual][^work][^tests]

[^work]: [Sources/FolioCore/PictureWork.swift](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/FolioCore/PictureWork.swift)
[^tests]: [Tests/FolioCoreTests/PictureWorkTests.swift](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Tests/FolioCoreTests/PictureWorkTests.swift)
[^engine]: [Sources/FolioRender/RenderEngine.swift](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/FolioRender/RenderEngine.swift)
[^importer]: [Sources/FolioImport/Importer.swift lines 159–167](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/FolioImport/Importer.swift#L159-L167)
[^manual]: [docs/TestManual.md lines 635–652](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/TestManual.md?plain=1#L635-L652)
[^concurrency]: [docs/DeveloperGuide.md lines 707–752](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/DeveloperGuide.md?plain=1#L707-L752)
