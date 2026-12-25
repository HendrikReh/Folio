---
type: Architecture
title: "Why RAW rendering can stall"
description: "Explain how Folio keeps synchronous image decoding off Swift’s cooperative thread pool, limits concurrency and sets priorities."
tags: [concurrency, raw, dispatch, performance]
generated: { by: "claude-code/claude-opus-5-6", at: "2026-12-25T13:32:33Z" }
sources:
  - id: work
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioCore/PictureWork.swift"
    title: "Sources/FolioCore/PictureWork.swift"
  - id: tests
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Tests/FolioCoreTests/PictureWorkTests.swift"
    title: "Tests/FolioCoreTests/PictureWorkTests.swift"
  - id: engine
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioRender/RenderEngine.swift"
    title: "Sources/FolioRender/RenderEngine.swift"
  - id: importer
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioImport/Importer.swift#L190-L198"
    title: "Sources/FolioImport/Importer.swift lines 190–198"
  - id: manual
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/TestManual.md?plain=1#L655-L672"
    title: "docs/TestManual.md lines 655–672"
  - id: concurrency
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/DeveloperGuide.md?plain=1#L764-L812"
    title: "docs/DeveloperGuide.md lines 764–812"
  - id: nap
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/Folio/EditedCopyFollower.swift#L3-L15"
    title: "Sources/Folio/EditedCopyFollower.swift lines 3–15"
---

A RAW decoder can block its caller while waiting for work it submitted to Dispatch. If every Swift worker is blocked in that state, progress can stop. `Task.detached` still runs on the cooperative pool. Folio routes blocking picture work from asynchronous callers through `PictureWork.run`.[^work]

# Two limits with different jobs

* The shared gate admits 16 operations. Additional callers suspend in order without occupying a thread. Both throwing and nonthrowing paths release the slot. Dispatch threads are finite too.[^work][^tests]
* Background runs stay at `PictureWork.backgroundLimit`, at most four at a time. That covers [import](../workflows/import.md), [previews](../workflows/previews.md), thumbnails and analysis and leaves capacity for the loupe. Export and edit rendering take one photo after another. The import’s batch size controls database writes independently.[^work][^importer][^concurrency]

Use the shared helpers instead of a task group of your own. `PictureWork.map` returns all results in the order of the items. `PictureWork.forEach` reports each result as it finishes. Both start nothing more once cancelled.[^work][^concurrency]

# Why priority matters

`PictureWork` runs at `.utility` unless the caller asks for more. On a busy Mac other programs then crowd the work out. Pass `qos: .userInitiated` where someone waits for the result, as the loupe, grid, import and analysis do. With the low priority, importing 96 RAWs beside other busy programs took 40 seconds and more instead of 3.[^work][^importer][^concurrency]

`PictureWork.runUnlessCancelled` skips work whose task was cancelled before its turn came. The grid uses it for thumbnails of cells that were scrolled past.[^work][^concurrency]

Priority does not help while other windows cover Folio. App Nap then slows the whole process, whatever `qos` says. `AppNapPause` holds it off, but so far only for photos on their way to and from an [image editor](../workflows/editors.md). Import, previews and export behind another window still slow down.[^nap][^concurrency]

# Interactive rendering

`DevelopSession` serializes frames on a dedicated queue and can reuse decoded data. `RenderEngine` requests `deferred: false` so drawing a large image repeatedly does not trigger a new render on the drawing thread.[^engine]

For a hang, take a process sample and inspect the blocked workers before changing parallelism. Check calls to `RenderEngine` and `PreviewRenderer` from asynchronous code. `PictureWorkTests` exercises the limit, the helpers, cancellation and the error path. See the [diagnostic playbook](../playbooks/troubleshooting.md).[^manual][^work][^tests]

[^work]: [Sources/FolioCore/PictureWork.swift](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioCore/PictureWork.swift)
[^tests]: [Tests/FolioCoreTests/PictureWorkTests.swift](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Tests/FolioCoreTests/PictureWorkTests.swift)
[^engine]: [Sources/FolioRender/RenderEngine.swift](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioRender/RenderEngine.swift)
[^importer]: [Sources/FolioImport/Importer.swift lines 190–198](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioImport/Importer.swift#L190-L198)
[^manual]: [docs/TestManual.md lines 655–672](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/TestManual.md?plain=1#L655-L672)
[^concurrency]: [docs/DeveloperGuide.md lines 764–812](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/DeveloperGuide.md?plain=1#L764-L812)
[^nap]: [Sources/Folio/EditedCopyFollower.swift lines 3–15](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/Folio/EditedCopyFollower.swift#L3-L15)
