---
type: Workflow
title: "XMP writing and retries"
description: "Find the sidecar Folio uses and diagnose why a write remains pending after a pass."
tags: [xmp, sidecars, revisions, metadata, retry, dng]
generated: { by: "claude-code/claude-opus-5-6", at: "2026-12-22T16:18:14Z" }
sources:
  - id: manual
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/Manual.md?plain=1#L680-L708"
    title: "docs/Manual.md lines 680–708"
  - id: reader
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioImport/ImageReader.swift#L250-L359"
    title: "Sources/FolioImport/ImageReader.swift lines 250–359"
  - id: queue
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioCatalog/Sidecars.swift#L84-L217"
    title: "Sources/FolioCatalog/Sidecars.swift lines 84–217"
  - id: writer
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioImport/SidecarWriter.swift"
    title: "Sources/FolioImport/SidecarWriter.swift"
  - id: jobs
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/Folio/OutputJobs.swift"
    title: "Sources/Folio/OutputJobs.swift"
  - id: command
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/folio-cli/SidecarCommands.swift"
    title: "Sources/folio-cli/SidecarCommands.swift"
  - id: people
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioImport/XMPPeople.swift#L144-L195"
    title: "Sources/FolioImport/XMPPeople.swift lines 144–195"
  - id: log
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/CHANGELOG.md?plain=1#L124-L141"
    title: "CHANGELOG.md lines 124–141"
  - id: input
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioRender/DNGInput.swift"
    title: "Sources/FolioRender/DNGInput.swift"
  - id: cases
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Tests/FolioImportTests/DNGRegressionTests.swift#L295-L330"
    title: "Tests/FolioImportTests/DNGRegressionTests.swift lines 295–330"
  - id: rating
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioImport/ImageReader.swift#L142-L150"
    title: "Sources/FolioImport/ImageReader.swift lines 142–150"
---

Writing is off by default. Enabling it in Settings → Safekeeping queues photos with content to write. Turning it off leaves existing files in place. [Import](import.md) can still read metadata. A sidecar complements a [catalog backup](backups.md) because names alone cannot restore face positions.[^manual][^queue][^reader]

# Which file changes?

Folio looks for `name.ext.xmp` and `name.ext.XMP` first. RAWs also accept `name.xmp` and `name.XMP`. It updates the first match. A new RAW sidecar uses `name.xmp` and a new raster sidecar uses `name.ext.xmp`. An empty record with no existing file needs no write. An unreadable sidecar stays untouched.[^reader][^writer]

Folio merges rating, [keywords and captions](../catalog/metadata.md), flag, develop settings and [named people](people.md). [Color labels](../catalog/metadata.md) stay in the catalog. `folio:people` tracks previously written names so the writer can remove its own obsolete entries while preserving unrelated names and regions.[^reader][^people][^manual]

For example, a [DNG with a TIFF suffix](../reference/dng.md) such as `frame.tif` uses the RAW convention. If `frame.tif.xmp` already exists, it wins. With no existing sidecar, Folio creates `frame.xmp` for this DNG and `frame.tif.xmp` for an ordinary TIFF. A malformed `xmp:Rating` is ignored on read, so it cannot interrupt import of the other files.[^reader][^input][^cases][^rating]

# Why pending can outlive a successful pass

Triggers enqueue via `sidecarRequest`. The clock advances even for an already pending asset. One process holds the writer lock for the pass and checks the switch again before writing. Completion removes only a matching asset ID and revision. If a caption changed mid-write, the next revision remains queued.[^log][^queue][^writer]

# Recovering from errors

1. Inspect Activity or `folio-cli sidecars status`. Reconnect offline volumes. Check access to the original and the XMP file. The app allows one automatic error retry and checks again on mount.[^manual][^jobs][^writer]
2. After addressing the cause, use **Retry** or `folio-cli sidecars write` with the intended [catalog](../reference/cli.md). Use `--all` to queue every eligible photo. The command requires writing to be enabled and exits nonzero for failures, offline items or remaining requests.[^manual][^command]

[^manual]: [docs/Manual.md lines 680–708](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/Manual.md?plain=1#L680-L708)
[^reader]: [Sources/FolioImport/ImageReader.swift lines 250–359](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioImport/ImageReader.swift#L250-L359)
[^queue]: [Sources/FolioCatalog/Sidecars.swift lines 84–217](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioCatalog/Sidecars.swift#L84-L217)
[^writer]: [Sources/FolioImport/SidecarWriter.swift](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioImport/SidecarWriter.swift)
[^jobs]: [Sources/Folio/OutputJobs.swift](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/Folio/OutputJobs.swift)
[^command]: [Sources/folio-cli/SidecarCommands.swift](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/folio-cli/SidecarCommands.swift)
[^people]: [Sources/FolioImport/XMPPeople.swift lines 144–195](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioImport/XMPPeople.swift#L144-L195)
[^log]: [CHANGELOG.md lines 124–141](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/CHANGELOG.md?plain=1#L124-L141)
[^input]: [Sources/FolioRender/DNGInput.swift](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioRender/DNGInput.swift)
[^cases]: [Tests/FolioImportTests/DNGRegressionTests.swift lines 295–330](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Tests/FolioImportTests/DNGRegressionTests.swift#L295-L330)
[^rating]: [Sources/FolioImport/ImageReader.swift lines 142–150](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioImport/ImageReader.swift#L142-L150)
