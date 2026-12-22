---
type: Architecture
title: "Why RAW rendering can stall"
description: "Explain how Folio keeps synchronous image decoding off Swift’s cooperative thread pool, limits concurrency and sets priorities."
tags: [concurrency, raw, dispatch, performance]
generated: { by: "claude-code/claude-opus-5-6", at: "2026-12-22T16:16:46Z" }
sources:
  - id: work
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioCore/PictureWork.swift"
    title: "Sources/FolioCore/PictureWork.swift"
  - id: tests
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Tests/FolioCoreTests/PictureWorkTests.swift"
    title: "Tests/FolioCoreTests/PictureWorkTests.swift"
  - id: engine
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioRender/RenderEngine.swift"
    title: "Sources/FolioRender/RenderEngine.swift"
  - id: importer
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioImport/Importer.swift#L166-L175"
    title: "Sources/FolioImport/Importer.swift lines 166–175"
  - id: manual
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/TestManual.md?plain=1#L612-L630"
    title: "docs/TestManual.md lines 612–630"
  - id: concurrency
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/DeveloperGuide.md?plain=1#L662-L707"
    title: "docs/DeveloperGuide.md lines 662–707"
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

[^work]: [Sources/FolioCore/PictureWork.swift](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioCore/PictureWork.swift)
[^tests]: [Tests/FolioCoreTests/PictureWorkTests.swift](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Tests/FolioCoreTests/PictureWorkTests.swift)
[^engine]: [Sources/FolioRender/RenderEngine.swift](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioRender/RenderEngine.swift)
[^importer]: [Sources/FolioImport/Importer.swift lines 166–175](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioImport/Importer.swift#L166-L175)
[^manual]: [docs/TestManual.md lines 612–630](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/TestManual.md?plain=1#L612-L630)
[^concurrency]: [docs/DeveloperGuide.md lines 662–707](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/DeveloperGuide.md?plain=1#L662-L707)
