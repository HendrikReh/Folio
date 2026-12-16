---
type: Workflow
title: "Import and reimport"
description: "Trace folder scanning, unchanged-file skips, metadata precedence and invalidation after an original changes."
tags: [import, exif, xmp, volumes, thumbnails, dng]
generated: { by: "codex/gpt-6", at: "2026-12-16T18:28:28Z" }
sources:
  - id: scan
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioImport/Scanner.swift"
    title: "Sources/FolioImport/Scanner.swift"
  - id: work
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioImport/Importer.swift"
    title: "Sources/FolioImport/Importer.swift"
  - id: reader
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioImport/ImageReader.swift"
    title: "Sources/FolioImport/ImageReader.swift"
  - id: date
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioCore/ExifDate.swift"
    title: "Sources/FolioCore/ExifDate.swift"
  - id: app
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/Folio/AppModel.swift#L1262-L1276"
    title: "Sources/Folio/AppModel.swift lines 1262–1276"
  - id: manual
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/TestManual.md?plain=1#L221-L231"
    title: "docs/TestManual.md lines 221–231"
  - id: guide
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/DeveloperGuide.md?plain=1#L35-L54"
    title: "docs/DeveloperGuide.md lines 35–54"
  - id: reading
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/DeveloperGuide.md?plain=1#L361-L386"
    title: "docs/DeveloperGuide.md lines 361–386"
  - id: cases
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Tests/FolioImportTests/DNGRegressionTests.swift"
    title: "Tests/FolioImportTests/DNGRegressionTests.swift"
  - id: input
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioRender/DNGInput.swift"
    title: "Sources/FolioRender/DNGInput.swift"
---

Adding a folder indexes originals in place. `Scanner.scan` walks supported regular files recursively, skipping hidden entries, packages and `.folio` trees. `Importer.addFiles` accepts an explicit list for [external results](stacks.md) and selected test fixtures. See [recognized formats](../reference/cameras.md).[^scan][^work][^guide]

# Why repeating an import works

Folio groups files by directory, resolves [volume and folder identity](../catalog/storage.md) and looks up known names. A matching size with a modification time difference under one second skips the file before reading metadata. Repeat an interrupted import to pick up remaining files. Changing **only the XMP file** will leave this test satisfied.[^work][^reader]

By default, each batch holds 64 files. Up to four [picture operations](../architecture/picture-work.md) read metadata, compute the partial hash and make thumbnails concurrently. A transaction saves successful results in filename order. Per-file failures count separately and the first 50 messages are retained.[^work]

# When a preview looks fine but import fails

Folio checks the [primary DNG image](../reference/dng.md) even for a file named `.tif` or `.tiff`. Missing strips or tiles count as a file failure, as does unsupported uncompressed 8-bit linear data. A malformed XMP rating is ignored and the photo can still import. The batch continues, and the [CLI](../reference/cli.md) returns 1 after the summary if any file failed. A batch of unchanged files succeeds.[^reader][^reading][^cases]

# What survives

| Input | Effect |
| --- | --- |
| Capture date | Pair `DateTimeOriginal` with its EXIF offset. If ImageIO omits `OffsetTimeOriginal`, Folio checks the DNG’s EXIF directory for a valid offset. Without an offset it uses local time. Without a capture date it uses the file modification time. [^reader][^input][^date][^work] |
| Embedded data and [sidecar](sidecars.md) | Combine keyword lists. Prefer a valid sidecar rating and available sidecar text, then apply the catalog’s [fill rules](../catalog/metadata.md). Adopt compatible face regions. [^reader][^work] |
| Changed original | Keep the asset UUID, refresh metadata and thumbnail, remove standard, full and smart copies, mark existing edits stale and forget prior photo analysis. [^work] |

`finishImport` refreshes thumbnails, coordinates edit rendering with analysis, then starts [preview work](previews.md) and analysis. Manual checks IMP-1 through IMP-7 cover restart, metadata, unchanged originals and orientation.[^app][^manual]

[^scan]: [Sources/FolioImport/Scanner.swift](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioImport/Scanner.swift)
[^work]: [Sources/FolioImport/Importer.swift](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioImport/Importer.swift)
[^reader]: [Sources/FolioImport/ImageReader.swift](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioImport/ImageReader.swift)
[^date]: [Sources/FolioCore/ExifDate.swift](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioCore/ExifDate.swift)
[^app]: [Sources/Folio/AppModel.swift lines 1262–1276](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/Folio/AppModel.swift#L1262-L1276)
[^manual]: [docs/TestManual.md lines 221–231](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/TestManual.md?plain=1#L221-L231)
[^guide]: [docs/DeveloperGuide.md lines 35–54](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/DeveloperGuide.md?plain=1#L35-L54)
[^reading]: [docs/DeveloperGuide.md lines 361–386](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/DeveloperGuide.md?plain=1#L361-L386)
[^cases]: [Tests/FolioImportTests/DNGRegressionTests.swift](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Tests/FolioImportTests/DNGRegressionTests.swift)
[^input]: [Sources/FolioRender/DNGInput.swift](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioRender/DNGInput.swift)
