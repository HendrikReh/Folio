---
type: Workflow
title: "XMP writing and retries"
description: "Find the sidecar Folio uses and diagnose why a write remains pending after a pass."
tags: [xmp, sidecars, revisions, metadata, retry]
generated: { by: "codex/gpt-6", at: "2026-12-16T15:54:53Z" }
sources:
  - id: manual
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/Manual.md?plain=1#L443-L471"
    title: "docs/Manual.md lines 443–471"
  - id: reader
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioImport/ImageReader.swift#L223-L332"
    title: "Sources/FolioImport/ImageReader.swift lines 223–332"
  - id: queue
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioCatalog/Sidecars.swift#L84-L217"
    title: "Sources/FolioCatalog/Sidecars.swift lines 84–217"
  - id: writer
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioImport/SidecarWriter.swift"
    title: "Sources/FolioImport/SidecarWriter.swift"
  - id: jobs
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/Folio/OutputJobs.swift"
    title: "Sources/Folio/OutputJobs.swift"
  - id: command
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/folio-cli/SidecarCommands.swift"
    title: "Sources/folio-cli/SidecarCommands.swift"
  - id: people
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioImport/XMPPeople.swift#L144-L195"
    title: "Sources/FolioImport/XMPPeople.swift lines 144–195"
  - id: log
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/CHANGELOG.md?plain=1#L7-L22"
    title: "CHANGELOG.md lines 7–22"
---

Writing is off by default. Enabling it in Settings → Safekeeping queues photos with content to write. Turning it off leaves existing files in place. [Import](import.md) can still read metadata. A sidecar complements a [catalog backup](backups.md) because names alone cannot restore face positions.[^manual][^queue][^reader]

# Which file changes?

Folio looks for `name.ext.xmp` and `name.ext.XMP` first. RAWs also accept `name.xmp` and `name.XMP`. It updates the first match. A new RAW sidecar uses `name.xmp` and a new raster sidecar uses `name.ext.xmp`. An empty record with no existing file needs no write. An unreadable sidecar stays untouched.[^reader][^writer]

Folio merges rating, [keywords and captions](../catalog/metadata.md), flag, develop settings and [named people](people.md). `folio:people` tracks previously written names so the writer can remove its own obsolete entries while preserving unrelated names and regions.[^reader][^people][^manual]

# Why pending can outlive a successful pass

In the development build, triggers enqueue via `sidecarRequest`. The clock advances even for an already pending asset. One process holds the writer lock for the pass and checks the switch again before writing. Completion removes only a matching asset ID and revision. If a caption changed mid-write, the next revision remains queued.[^log][^queue][^writer]

# Recovering from errors

1. Inspect Activity or `folio-cli sidecars status`. Reconnect offline volumes. Check access to the original and the XMP file. The app allows one automatic error retry and checks again on mount.[^manual][^jobs][^writer]
2. After addressing the cause, use **Retry** or `folio-cli sidecars write` with the intended [catalog](../reference/cli.md). Use `--all` to queue every eligible photo. The command requires writing to be enabled and exits nonzero for failures, offline items or remaining requests.[^manual][^command]

[^manual]: [docs/Manual.md lines 443–471](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/Manual.md?plain=1#L443-L471)
[^reader]: [Sources/FolioImport/ImageReader.swift lines 223–332](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioImport/ImageReader.swift#L223-L332)
[^queue]: [Sources/FolioCatalog/Sidecars.swift lines 84–217](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioCatalog/Sidecars.swift#L84-L217)
[^writer]: [Sources/FolioImport/SidecarWriter.swift](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioImport/SidecarWriter.swift)
[^jobs]: [Sources/Folio/OutputJobs.swift](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/Folio/OutputJobs.swift)
[^command]: [Sources/folio-cli/SidecarCommands.swift](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/folio-cli/SidecarCommands.swift)
[^people]: [Sources/FolioImport/XMPPeople.swift lines 144–195](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioImport/XMPPeople.swift#L144-L195)
[^log]: [CHANGELOG.md lines 7–22](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/CHANGELOG.md?plain=1#L7-L22)
