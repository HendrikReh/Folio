---
type: Workflow
title: "Import and reimport"
description: "Trace how photos are chosen, copied and read, why a repeated import skips unchanged files and what happens after an original changes."
tags: [import, copying, memory-card, apple-photos, keywords, exif, xmp, volumes, thumbnails, dng]
generated: { by: "claude-code/claude-opus-5-6", at: "2026-12-29T17:30:00Z" }
sources:
  - id: candidates
    resource: "https://github.com/HendrikReh/Folio/blob/f605d0eed581a37bbe177d4448c8166d19b18f65/Sources/FolioImport/ImportCandidates.swift"
    title: "Sources/FolioImport/ImportCandidates.swift at f605d0e"
  - id: scan
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/Scanner.swift"
    title: "Sources/FolioImport/Scanner.swift"
  - id: work
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/Importer.swift"
    title: "Sources/FolioImport/Importer.swift"
  - id: reader
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/ImageReader.swift"
    title: "Sources/FolioImport/ImageReader.swift"
  - id: date
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCore/ExifDate.swift"
    title: "Sources/FolioCore/ExifDate.swift"
  - id: app
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/AppModel.swift#L1369-L1503"
    title: "Sources/Folio/AppModel.swift lines 1369–1503"
  - id: manual
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L59-L220"
    title: "docs/Manual.md lines 59–220"
  - id: guide
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L335-L351"
    title: "docs/DeveloperGuide.md lines 335–351"
  - id: reading
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L577-L636"
    title: "docs/DeveloperGuide.md lines 577–636"
  - id: cases
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioImportTests/DNGRegressionTests.swift"
    title: "Tests/FolioImportTests/DNGRegressionTests.swift"
  - id: input
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioRender/DNGInput.swift"
    title: "Sources/FolioRender/DNGInput.swift"
  - id: concurrency
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L910-L964"
    title: "docs/DeveloperGuide.md lines 910–964"
  - id: opening
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/AppModel+Opening.swift"
    title: "Sources/Folio/AppModel+Opening.swift"
  - id: stacker
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/ResultStacker.swift"
    title: "Sources/FolioImport/ResultStacker.swift"
  - id: checks
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/TestManual.md?plain=1#L265-L284"
    title: "docs/TestManual.md lines 265–284"
  - id: candidates
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/ImportCandidates.swift"
    title: "Sources/FolioImport/ImportCandidates.swift"
  - id: command
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/folio-cli/ImportCommands.swift#L10-L126"
    title: "Sources/folio-cli/ImportCommands.swift lines 10–126"
  - id: flows
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L422-L473"
    title: "docs/DeveloperGuide.md lines 422–473"
  - id: copier
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/PhotoCopier.swift"
    title: "Sources/FolioImport/PhotoCopier.swift"
  - id: copying
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L353-L396"
    title: "docs/DeveloperGuide.md lines 353–396"
  - id: known
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/KnownContent.swift"
    title: "Sources/FolioCatalog/KnownContent.swift"
  - id: pattern
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/NamePattern.swift"
    title: "Sources/FolioImport/NamePattern.swift"
  - id: photos
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/ApplePhotos.swift"
    title: "Sources/FolioImport/ApplePhotos.swift"
  - id: photosguide
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L398-L420"
    title: "docs/DeveloperGuide.md lines 398–420"
  - id: check
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioRender/OriginalCheck.swift"
    title: "Sources/FolioRender/OriginalCheck.swift"
---

Press ⇧⌘I or click **+ Import** and select photos, folders or both. Folio only reads the originals. It adds them where they are or, since [0.13.0](../reference/status.md), first copies them into a folder of yours.[^manual][^work]

| Where the photos come from | What Folio calls | Choice before the import |
| --- | --- | --- |
| Single photos in the dialog | `Importer.addSelection` | None, except on a memory card. [^app][^work] |
| Folders or a memory card in the dialog | `addFiles` or, for copies, `addCopies` | The import preview. [^app][^work] |
| Apple Photos | `addCopies` | The macOS picker, then the preview. [^app][^photosguide] |
| Photos and folders opened with Folio | `addSelection` | None. [^opening] |
| `folio-cli import` | `addFolder`, or `addCopies` with `--copy-to` | None. [^command] |

`Scanner.scan` walks supported regular files recursively, skipping hidden entries, packages and `.folio` trees. It counts overlapping paths once. The collectors of [external results](stacks.md) and [edited copies](editors.md) hand `addFiles` an explicit list. See [recognized formats](../reference/cameras.md).[^scan][^work][^guide]

# Choosing from a folder

`ImportCandidates.find` compares the photos with the catalog and only reads. **Cancel** therefore leaves neither a photo nor an empty folder behind.[^candidates][^guide]

| Mark in the preview | Meaning | Ticked at first |
| --- | --- | --- |
| None | The photo is new. | Yes [^candidates] |
| Changed | The file is another one than Folio read. | Yes, and Folio reads it again. [^candidates][^manual] |
| In the catalog | Folio already has it. | No. Only a copy can bring it in again. [^candidates][^manual] |
| Excluded | You [took it out of the catalog](cleanup.md). | No. “All” passes it over, so tick it yourself. [^candidates][^manual] |

Keywords in the field at the bottom go to every photo this import reads, besides those from its file. `Places > Iceland` creates a [path](../catalog/metadata.md). The batch that saves the photos also assigns the keywords, so an interrupted import leaves no photo without them. Photos skipped as unchanged do not get them. The [CLI](../reference/cli.md) takes the same text with `--keywords`.[^manual][^flows][^work]

# Copying the photos first

For a memory card the preview has **Copy** chosen already. That is a removable medium or a volume with a `DCIM` folder at its root. `PhotoCopier` groups a RAW, the JPEG of the same name and their XMP files into one shot that shares folder and name.[^copier][^copying]

1. `KnownContent` uses size and the beginning and end of the file to find candidates. Folio confirms a copy only after comparing every byte with a separate, reachable catalog file outside the card. An offline drive or a difference in the middle leaves the photo suggested for copying unless it was excluded.[^candidates]
2. Each copy is written as `Folio-<UUID>.partial`, read back and compared by SHA-256 with what was read from the source. A copy that differs is discarded and reported.[^copier][^copying]
3. Only then does it get its name. Folio never replaces a file. If another photo has that name, the whole shot gets a number, such as `IMG_0001-2`.[^copier][^manual]
4. After every 64 photos the copies go through the same import as other files.[^work][^copying]

Subfolders follow the day by the camera’s clock: `2019/2019-09-29`, only `2019-09-29`, or none. **Rename** fills a `NamePattern` from your text and `{name}`, `{date}`, `{time}` and `{seq}`. `{date}_Iceland_{seq}` gives `2019-09-29_Iceland_0001.CR2`. The number goes on after the highest one in the folder. Folio does not note the old name.[^manual][^pattern][^copying]

**Cancel**, a full disk or a card pulled out ends the run. What is copied by then is in the catalog, and the same import copies the rest. Folio never empties the card, and it does not copy videos.[^manual][^work]

**File › Copy from Apple Photos …** loads the unedited originals of the photos you pick, from iCloud if necessary, into a temporary folder. From there they are copied like the photos of a folder. Albums, titles and keywords stay in Apple Photos. The command needs the packaged app, because macOS refuses access to a build started with `swift run`.[^manual][^photos][^photosguide]

# Why repeating an import works

Folio groups files by directory, resolves [volume and folder identity](../catalog/storage.md) and looks up known names. A matching size with a modification time difference under one second skips the file before reading metadata. Repeat an interrupted import to pick up remaining files. Changing **only the XMP file** will leave this test satisfied.[^work][^reader]

[Excluded photos](cleanup.md) stay out when their folder is added again. `ExcludedFile.covers` goes by size and date or, with another date, by the partial hash. Another photo under the old name comes in. A file you tick or open yourself comes back, and saving it deletes the note.[^work][^flows]

By default, each batch holds 64 files. Up to four [picture operations](../architecture/picture-work.md) read metadata, compute the partial hash and make thumbnails concurrently, at a priority that keeps an import moving on a busy Mac. A transaction saves successful results in filename order. Per-file failures count separately, in the order of the files, and the first 50 messages are retained. After **Cancel** at the bottom of the window, Folio finishes only the files it is working on and keeps what is already in the catalog.[^work][^app][^concurrency]

# Photos opened from outside, and results of a RAW developer

Since [0.12.0](../reference/status.md) the packaged app also takes photos and folders through **Open With** in the Finder or from another program such as DxO PureRAW. `AppModel.open` imports them like any other selection.[^opening]

After the last batch, `ResultStacker` pairs results of a RAW developer with their RAW, whichever of the two came first. The summary names how many were stacked and how many fit several RAWs. `addFiles` does this for photos from the preview and leaves it out for the collectors, which know which original a file belongs to. See [how a result finds its RAW](stacks.md).[^work][^stacker]

# When a preview looks fine but the file is not

Folio checks the [primary DNG image](../reference/dng.md) even for a file named `.tif` or `.tiff`. Missing strips or tiles count as a file failure, as do linear encodings that macOS cannot develop: uncompressed 8-bit data, 24- or 32-bit floating point, and Float16 compressed with Deflate but without a predictor. A malformed XMP rating is ignored and the photo can still import. The batch continues, and the [CLI](../reference/cli.md) returns 1 after the summary if any file failed. A batch of unchanged files succeeds.[^reader][^reading][^cases]

A RAW that lacks its end still comes in, because what is left of it may be all there is. `OriginalCheck` compares the length of the file with what its directories point to. The summary counts it as damaged, Activity says how much is missing at least, and the photo appears under [Damaged Files](cleanup.md). This alone does not change the exit status of the CLI.[^check][^flows][^command]

# What survives

| Input | Effect |
| --- | --- |
| Capture date | Pair `DateTimeOriginal` with its EXIF offset. If ImageIO omits `OffsetTimeOriginal`, Folio checks the DNG’s EXIF directory for a valid offset. Without an offset it uses local time. Without a capture date it uses the file modification time. [^reader][^input][^date][^work] |
| Embedded data and [sidecar](sidecars.md) | Combine keyword lists with those typed for this import. Prefer a valid sidecar rating and available sidecar text, then apply the catalog’s [fill rules](../catalog/metadata.md). Adopt compatible face regions. [^reader][^work] |
| GPS position | Exactly 0°/0° counts as no place. Canon cameras write it without reception. [^reader][^flows] |
| Changed original | Keep the asset UUID, refresh metadata and thumbnail, remove standard, full and smart copies, mark existing edits stale, forget prior photo analysis and check again whether the file is complete. [^work] |
| Changed TIFF of an [image editor](editors.md) | As above, but take only the picture and its size. Capture time, rating and text stay as they are in Folio. [^work] |

`finishImport` refreshes thumbnails, coordinates edit rendering with analysis, then starts [preview work](previews.md) and analysis. Manual checks IMP-1 through IMP-16 cover restart, metadata, unchanged originals, orientation, the preview, cards, names, Apple Photos and cut-off files.[^app][^checks]

[^scan]: [Sources/FolioImport/Scanner.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/Scanner.swift)
[^work]: [Sources/FolioImport/Importer.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/Importer.swift)
[^reader]: [Sources/FolioImport/ImageReader.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/ImageReader.swift)
[^date]: [Sources/FolioCore/ExifDate.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCore/ExifDate.swift)
[^app]: [Sources/Folio/AppModel.swift lines 1369–1503](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/AppModel.swift#L1369-L1503)
[^manual]: [docs/Manual.md lines 59–220](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L59-L220)
[^guide]: [docs/DeveloperGuide.md lines 335–351](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L335-L351)
[^reading]: [docs/DeveloperGuide.md lines 577–636](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L577-L636)
[^cases]: [Tests/FolioImportTests/DNGRegressionTests.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioImportTests/DNGRegressionTests.swift)
[^input]: [Sources/FolioRender/DNGInput.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioRender/DNGInput.swift)
[^concurrency]: [docs/DeveloperGuide.md lines 910–964](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L910-L964)
[^opening]: [Sources/Folio/AppModel+Opening.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/AppModel+Opening.swift)
[^stacker]: [Sources/FolioImport/ResultStacker.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/ResultStacker.swift)
[^checks]: [docs/TestManual.md lines 265–284](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/TestManual.md?plain=1#L265-L284)
[^candidates]: [Sources/FolioImport/ImportCandidates.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/ImportCandidates.swift)
[^command]: [Sources/folio-cli/ImportCommands.swift lines 10–126](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/folio-cli/ImportCommands.swift#L10-L126)
[^flows]: [docs/DeveloperGuide.md lines 422–473](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L422-L473)
[^copier]: [Sources/FolioImport/PhotoCopier.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/PhotoCopier.swift)
[^copying]: [docs/DeveloperGuide.md lines 353–396](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L353-L396)
[^known]: [Sources/FolioCatalog/KnownContent.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/KnownContent.swift)
[^pattern]: [Sources/FolioImport/NamePattern.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/NamePattern.swift)
[^photos]: [Sources/FolioImport/ApplePhotos.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/ApplePhotos.swift)
[^photosguide]: [docs/DeveloperGuide.md lines 398–420](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L398-L420)
[^check]: [Sources/FolioRender/OriginalCheck.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioRender/OriginalCheck.swift)
[^candidates]: [Sources/FolioImport/ImportCandidates.swift at f605d0e](https://github.com/HendrikReh/Folio/blob/f605d0eed581a37bbe177d4448c8166d19b18f65/Sources/FolioImport/ImportCandidates.swift)
