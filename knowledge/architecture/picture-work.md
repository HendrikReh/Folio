---
type: Architecture
title: "Why RAW rendering can stall"
description: "Explain how Folio keeps synchronous image decoding off Swift’s cooperative thread pool and limits concurrency."
tags: [concurrency, raw, dispatch, performance]
generated: { by: "codex/gpt-6", at: "2026-12-16T15:54:53Z" }
sources:
  - id: work
    resource: "https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Sources/FolioCore/PictureWork.swift"
    title: "Sources/FolioCore/PictureWork.swift"
  - id: tests
    resource: "https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Tests/FolioCoreTests/PictureWorkTests.swift"
    title: "Tests/FolioCoreTests/PictureWorkTests.swift"
  - id: engine
    resource: "https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Sources/FolioRender/RenderEngine.swift"
    title: "Sources/FolioRender/RenderEngine.swift"
  - id: importer
    resource: "https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Sources/FolioImport/Importer.swift#L136-L157"
    title: "Sources/FolioImport/Importer.swift lines 136–157"
  - id: manual
    resource: "https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/docs/TestManual.md?plain=1#L549-L567"
    title: "docs/TestManual.md lines 549–567"
---

A RAW decoder can block its caller while waiting for work it submitted to Dispatch. If every Swift worker is blocked in that state, progress can stop. `Task.detached` still runs on the cooperative pool. Folio routes blocking picture work from asynchronous callers through `PictureWork.run`.[^work]

# Two limits with different jobs

* The shared gate admits 16 operations. Additional callers suspend in order without occupying a thread. Both throwing and nonthrowing paths release the slot. Dispatch threads are finite too.[^work][^tests]
* [Import](../workflows/import.md) feeds at most four files at a time into the gate. That leaves capacity for interactive work and [export](../workflows/export.md). The batch size controls database writes independently.[^importer]

# Interactive rendering

`DevelopSession` serializes frames on a dedicated queue and can reuse decoded data. `RenderEngine` requests `deferred: false` so drawing a large image repeatedly does not trigger a new render on the drawing thread.[^engine]

For a hang, take a process sample and inspect the blocked workers before changing parallelism. Check calls to `RenderEngine` and `PreviewRenderer` from asynchronous code. `PictureWorkTests` exercises the limit and the error path. See the [diagnostic playbook](../playbooks/troubleshooting.md).[^manual][^work][^tests]

[^work]: [Sources/FolioCore/PictureWork.swift](https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Sources/FolioCore/PictureWork.swift)
[^tests]: [Tests/FolioCoreTests/PictureWorkTests.swift](https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Tests/FolioCoreTests/PictureWorkTests.swift)
[^engine]: [Sources/FolioRender/RenderEngine.swift](https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Sources/FolioRender/RenderEngine.swift)
[^importer]: [Sources/FolioImport/Importer.swift lines 136–157](https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Sources/FolioImport/Importer.swift#L136-L157)
[^manual]: [docs/TestManual.md lines 549–567](https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/docs/TestManual.md?plain=1#L549-L567)
