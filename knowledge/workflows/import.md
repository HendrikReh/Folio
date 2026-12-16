---
type: Workflow
title: "Import and reimport"
description: "Trace folder scanning, unchanged-file skips, metadata precedence and invalidation after an original changes."
tags: [import, exif, xmp, volumes, thumbnails]
generated: { by: "codex/gpt-6", at: "2026-12-16T15:54:53Z" }
sources:
  - id: scan
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioImport/Scanner.swift"
    title: "Sources/FolioImport/Scanner.swift"
  - id: work
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioImport/Importer.swift"
    title: "Sources/FolioImport/Importer.swift"
  - id: reader
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioImport/ImageReader.swift"
    title: "Sources/FolioImport/ImageReader.swift"
  - id: date
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioCore/ExifDate.swift"
    title: "Sources/FolioCore/ExifDate.swift"
  - id: app
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/Folio/AppModel.swift#L1259-L1273"
    title: "Sources/Folio/AppModel.swift lines 1259–1273"
  - id: manual
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/TestManual.md?plain=1#L211-L221"
    title: "docs/TestManual.md lines 211–221"
  - id: guide
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/DeveloperGuide.md?plain=1#L35-L54"
    title: "docs/DeveloperGuide.md lines 35–54"
---

Adding a folder indexes originals in place. `Scanner.scan` walks supported regular files recursively, skipping hidden entries, packages and `.folio` trees. `Importer.addFiles` accepts an explicit list for [external results](stacks.md) and selected test fixtures. See [recognized formats](../reference/cameras.md).[^scan][^work][^guide]

# Why repeating an import works

Folio groups files by directory, resolves [volume and folder identity](../catalog/storage.md) and looks up known names. A matching size with a modification time difference under one second skips the file before reading metadata. Repeat an interrupted import to pick up remaining files. Changing **only the XMP file** will leave this test satisfied.[^work][^reader]

By default, each batch holds 64 files. Up to four [picture operations](../architecture/picture-work.md) read metadata, compute the partial hash and make thumbnails concurrently. A transaction saves successful results in filename order. Per-file failures count separately and the first 50 messages are retained.[^work]

# What survives

| Input | Effect |
| --- | --- |
| Capture date | EXIF offset when available, otherwise local time. File modification time supplies a missing date. [^date][^work] |
| Embedded data and [sidecar](sidecars.md) | Combine keyword lists. Prefer sidecar rating and text when supplied, then apply the catalog’s [fill rules](../catalog/metadata.md). Adopt compatible face regions. [^reader][^work] |
| Changed original | Keep the asset UUID, refresh metadata and thumbnail, remove standard, full and smart copies, mark existing edits stale and forget prior photo analysis. [^work] |

`finishImport` refreshes thumbnails, coordinates edit rendering with analysis, then starts [preview work](previews.md) and analysis. Manual checks IMP-1 through IMP-7 cover restart, metadata, unchanged originals and orientation.[^app][^manual]

[^scan]: [Sources/FolioImport/Scanner.swift](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioImport/Scanner.swift)
[^work]: [Sources/FolioImport/Importer.swift](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioImport/Importer.swift)
[^reader]: [Sources/FolioImport/ImageReader.swift](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioImport/ImageReader.swift)
[^date]: [Sources/FolioCore/ExifDate.swift](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioCore/ExifDate.swift)
[^app]: [Sources/Folio/AppModel.swift lines 1259–1273](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/Folio/AppModel.swift#L1259-L1273)
[^manual]: [docs/TestManual.md lines 211–221](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/TestManual.md?plain=1#L211-L221)
[^guide]: [docs/DeveloperGuide.md lines 35–54](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/DeveloperGuide.md?plain=1#L35-L54)
