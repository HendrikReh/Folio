---
type: Workflow
title: "Import and reimport"
description: "Trace what gets scanned, unchanged-file skips, metadata precedence and invalidation after an original changes."
tags: [import, exif, xmp, volumes, thumbnails, dng]
generated: { by: "claude-code/claude-opus-5-6", at: "2026-12-25T13:29:56Z" }
sources:
  - id: scan
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioImport/Scanner.swift"
    title: "Sources/FolioImport/Scanner.swift"
  - id: work
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioImport/Importer.swift"
    title: "Sources/FolioImport/Importer.swift"
  - id: reader
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioImport/ImageReader.swift"
    title: "Sources/FolioImport/ImageReader.swift"
  - id: date
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioCore/ExifDate.swift"
    title: "Sources/FolioCore/ExifDate.swift"
  - id: app
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/Folio/AppModel.swift#L1376-L1389"
    title: "Sources/Folio/AppModel.swift lines 1376–1389"
  - id: manual
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/TestManual.md?plain=1#L265-L276"
    title: "docs/TestManual.md lines 265–276"
  - id: guide
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/DeveloperGuide.md?plain=1#L32-L56"
    title: "docs/DeveloperGuide.md lines 32–56"
  - id: reading
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/DeveloperGuide.md?plain=1#L434-L493"
    title: "docs/DeveloperGuide.md lines 434–493"
  - id: cases
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Tests/FolioImportTests/DNGRegressionTests.swift"
    title: "Tests/FolioImportTests/DNGRegressionTests.swift"
  - id: input
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioRender/DNGInput.swift"
    title: "Sources/FolioRender/DNGInput.swift"
  - id: concurrency
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/DeveloperGuide.md?plain=1#L764-L812"
    title: "docs/DeveloperGuide.md lines 764–812"
  - id: opening
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/Folio/AppModel+Opening.swift"
    title: "Sources/Folio/AppModel+Opening.swift"
  - id: stacker
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioImport/ResultStacker.swift"
    title: "Sources/FolioImport/ResultStacker.swift"
---

Press ⇧⌘I or click **+ Import** and select photos, folders or both. Folio indexes the originals in place. `Importer.addSelection` scans only the selected folders recursively and counts overlapping paths once. The CLI uses `addFolder`. For folders, `Scanner.scan` walks supported regular files recursively, skipping hidden entries, packages and `.folio` trees. `Importer.addFiles` accepts an explicit list for [external results](stacks.md), [edited copies](editors.md) and selected test fixtures. See [recognized formats](../reference/cameras.md).[^scan][^work][^guide]

# Why repeating an import works

Folio groups files by directory, resolves [volume and folder identity](../catalog/storage.md) and looks up known names. A matching size with a modification time difference under one second skips the file before reading metadata. Repeat an interrupted import to pick up remaining files. Changing **only the XMP file** will leave this test satisfied.[^work][^reader]

By default, each batch holds 64 files. Up to four [picture operations](../architecture/picture-work.md) read metadata, compute the partial hash and make thumbnails concurrently, at a priority that keeps an import moving on a busy Mac. A transaction saves successful results in filename order. Per-file failures count separately, in the order of the files, and the first 50 messages are retained. After a cancel, Folio finishes only the files it is working on.[^work][^concurrency]

# Photos opened from outside, and results of a RAW developer

Since [0.12.0](../reference/status.md) the packaged app also takes photos and folders through **Open With** in the Finder or from another program such as DxO PureRAW. `AppModel.open` imports them like any other selection.[^opening]

After the last batch, `ResultStacker` pairs results of a RAW developer with their RAW, whichever of the two came first. The summary names how many were stacked and how many fit several RAWs. `addFiles` leaves this out because its callers know which original a file belongs to. See [how a result finds its RAW](stacks.md).[^work][^stacker]

# When a preview looks fine but import fails

Folio checks the [primary DNG image](../reference/dng.md) even for a file named `.tif` or `.tiff`. Missing strips or tiles count as a file failure, as do linear encodings that macOS cannot develop: uncompressed 8-bit data, 24- or 32-bit floating point, and Float16 compressed with Deflate but without a predictor. A malformed XMP rating is ignored and the photo can still import. The batch continues, and the [CLI](../reference/cli.md) returns 1 after the summary if any file failed. A batch of unchanged files succeeds.[^reader][^reading][^cases]

# What survives

| Input | Effect |
| --- | --- |
| Capture date | Pair `DateTimeOriginal` with its EXIF offset. If ImageIO omits `OffsetTimeOriginal`, Folio checks the DNG’s EXIF directory for a valid offset. Without an offset it uses local time. Without a capture date it uses the file modification time. [^reader][^input][^date][^work] |
| Embedded data and [sidecar](sidecars.md) | Combine keyword lists. Prefer a valid sidecar rating and available sidecar text, then apply the catalog’s [fill rules](../catalog/metadata.md). Adopt compatible face regions. [^reader][^work] |
| Changed original | Keep the asset UUID, refresh metadata and thumbnail, remove standard, full and smart copies, mark existing edits stale and forget prior photo analysis. [^work] |
| Changed TIFF of an [image editor](editors.md) | As above, but take only the picture and its size. Capture time, rating and text stay as they are in Folio. [^work] |

`finishImport` refreshes thumbnails, coordinates edit rendering with analysis, then starts [preview work](previews.md) and analysis. Manual checks IMP-1 through IMP-8 cover restart, mixed selections, metadata, unchanged originals and orientation.[^app][^manual]

[^scan]: [Sources/FolioImport/Scanner.swift](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioImport/Scanner.swift)
[^work]: [Sources/FolioImport/Importer.swift](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioImport/Importer.swift)
[^reader]: [Sources/FolioImport/ImageReader.swift](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioImport/ImageReader.swift)
[^date]: [Sources/FolioCore/ExifDate.swift](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioCore/ExifDate.swift)
[^app]: [Sources/Folio/AppModel.swift lines 1376–1389](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/Folio/AppModel.swift#L1376-L1389)
[^manual]: [docs/TestManual.md lines 265–276](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/TestManual.md?plain=1#L265-L276)
[^guide]: [docs/DeveloperGuide.md lines 32–56](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/DeveloperGuide.md?plain=1#L32-L56)
[^reading]: [docs/DeveloperGuide.md lines 434–493](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/DeveloperGuide.md?plain=1#L434-L493)
[^cases]: [Tests/FolioImportTests/DNGRegressionTests.swift](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Tests/FolioImportTests/DNGRegressionTests.swift)
[^input]: [Sources/FolioRender/DNGInput.swift](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioRender/DNGInput.swift)
[^concurrency]: [docs/DeveloperGuide.md lines 764–812](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/DeveloperGuide.md?plain=1#L764-L812)
[^opening]: [Sources/Folio/AppModel+Opening.swift](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/Folio/AppModel+Opening.swift)
[^stacker]: [Sources/FolioImport/ResultStacker.swift](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioImport/ResultStacker.swift)
