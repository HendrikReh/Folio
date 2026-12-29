---
type: Workflow
title: "Stacks and external developers"
description: "Follow an original into an external RAW developer, or a result into Folio, and determine why it did or did not join its stack."
tags: [external, pureraw, stacks, handoff, finder]
generated: { by: "claude-code/claude-opus-5-6", at: "2026-12-29T17:30:00Z" }
sources:
  - id: manual
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L661-L723"
    title: "docs/Manual.md lines 661–723"
  - id: keys
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L426-L432"
    title: "docs/Manual.md lines 426–432"
  - id: external
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/External.swift"
    title: "Sources/FolioCatalog/External.swift"
  - id: send
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/ExternalSender.swift"
    title: "Sources/FolioImport/ExternalSender.swift"
  - id: collect
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/ExternalCollector.swift"
    title: "Sources/FolioImport/ExternalCollector.swift"
  - id: stack
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/Stacks.swift"
    title: "Sources/FolioCatalog/Stacks.swift"
  - id: checks
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/TestManual.md?plain=1#L380-L399"
    title: "docs/TestManual.md lines 380–399"
  - id: command
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/folio-cli/ExternalCommands.swift#L85-L147"
    title: "Sources/folio-cli/ExternalCommands.swift lines 85–147"
  - id: reading
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L577-L636"
    title: "docs/DeveloperGuide.md lines 577–636"
  - id: opening
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/AppModel+Opening.swift"
    title: "Sources/Folio/AppModel+Opening.swift"
  - id: stacker
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/ResultStacker.swift"
    title: "Sources/FolioImport/ResultStacker.swift"
  - id: flows
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L753-L780"
    title: "docs/DeveloperGuide.md lines 753–780"
  - id: bundle
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/scripts/release.py#L122-L128"
    title: "scripts/release.py lines 122–128"
  - id: stacktests
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioImportTests/ResultStackerTests.swift"
    title: "Tests/FolioImportTests/ResultStackerTests.swift"
  - id: opentests
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioTests/OpeningTests.swift"
    title: "Tests/FolioTests/OpeningTests.swift"
  - id: renaming
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L387-L388"
    title: "docs/DeveloperGuide.md lines 387–388"
---

Use ⌘G to group selected photos, ⇧⌘G to dissolve stacks and S to toggle expansion. When the cover fails a [filter](../catalog/filters.md), the first matching member can represent the stack. Grouping existing stacks brings along their members.[^keys][^stack]

# Sending a photo

Configure the application in Settings → External Developers. **Gets** separates RAW developers, which get the original, from [image editors](editors.md), which get a TIFF of the developed photo. This page follows the RAW developers. For them, also set the result directory and file types. The list applies to [all catalogs on the Mac](../catalog/switching.md). A catalog still waiting for results of a developer you removed keeps it until then.[^manual][^external]

**Edit In** goes back to the photo at the start of the chain. For a TIFF made from a PureRAW DNG that is the RAW. The sender opens the application with the files and records the handoff in the catalog. An unanswered handoff lasts seven days. The first result leaves ten minutes for another output.[^external][^send]

To inspect a proposed handoff from the [CLI](../reference/cli.md), use `external list` to identify the developer and add `--dry-run` to `external send`. Narrow the selection with `--picked`, `--min-rating` or `--search`. The dry run prints matching filenames and a count, then returns before the sender can launch the external app. It does not check whether every original is reachable. Without `--developer` the command takes the only RAW developer in the list. An image editor has to be named.[^command]

# Results that arrive without a handoff

Since [0.12.0](../reference/status.md) a result also finds its RAW when nobody sent the RAW from Folio:

* **From PureRAW.** Choose **Export to application** there and pick Folio. `AppModel.open` queues the files until a catalog is open and no import runs. Folio then imports them, goes to their folder and selects them. If you are in Develop, it only imports.[^manual][^opening]
* **From the Finder.** Use **Open With** for photos and folders. The packaged app declares the photo types with the rank `Alternate`, so the default app stays the same. A build started with `swift run` has no bundle and is not offered.[^flows][^bundle]
* **With any import.** `Importer.addFolder` and `addSelection` end with `ResultStacker`, which looks in both directions: a new result finds a RAW in the catalog and a new RAW finds its results.[^flows][^stacker]
* **For what is already there.** **Photo › Find Older Results** and `external collect --all` go through the whole catalog and the result directories.[^manual][^collect]

Three things have to agree. The file’s TIFF tag `Software` names DxO PureRAW or a RAW developer from the list, the name extends the RAW’s name, and the capture times match. Name and time alone would also fit a camera JPEG or an export. Folio’s own exports name Folio.[^stacker][^flows]

# Why a result may be skipped

1. After a handoff, the collector checks the directory, allowed extension and modification time against the handoff, with two seconds of tolerance. It skips the original itself and copies for an image editor, and by default waits five seconds after the last modification.[^collect]
2. The result stem must equal the original stem or extend it after a separator. `IMG_1234-DxO` matches `IMG_1234`, while `IMG_12345` does not. For DNG results the collector reads the [capture offset](import.md) through `ImageReader`. When both capture dates exist, they must agree within two seconds, allowing quarter-hour offsets up to 14 hours.[^collect][^reading]
3. The longest matching stem wins. Among equal stems a RAW comes before the camera’s JPEG. Without a handoff, a RAW in the same folder or the one above then comes before a copy elsewhere. If several are still left, the result stays ambiguous and Folio says so.[^collect][^stacker]
4. Beside the originals, `external collect --all` takes only files that name their developer, because a camera JPEG can look like a result.[^collect]
5. A result you [excluded from the catalog](cleanup.md) is not collected again.[^collect]
6. A photo with a `derivedFromId` is left alone. A stack you dissolved therefore stays dissolved.[^stacker]

The collector [imports](import.md) matched files explicitly. `PhotoStack.attach` sets `derivedFromId`, puts the result on top and fills missing rating, flag, color label, title, description and keywords. Develop settings stay with the RAW. The summary counts every file Folio could not read.[^collect][^stack][^manual]

When you [copy photos under new names](import.md), a result copied along with its RAW keeps its addition. `IMG_1-DxO.dng` becomes `Iceland_0001-DxO.dng`, so it still finds the RAW by its name.[^renaming]

# Checking a change

Use EXT-1 through EXT-4 with a real developer to check the end-to-end handoff and EXT-5 for the shared list. EXT-11 through EXT-16 cover opening from PureRAW and the Finder and need a packaged app. For the automated part, run the suites below.[^checks][^stacktests][^opentests]

```bash
swift test --disable-automatic-resolution --filter 'ResultStackerTests|OpeningTests'
```

[^manual]: [docs/Manual.md lines 661–723](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L661-L723)
[^keys]: [docs/Manual.md lines 426–432](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L426-L432)
[^external]: [Sources/FolioCatalog/External.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/External.swift)
[^send]: [Sources/FolioImport/ExternalSender.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/ExternalSender.swift)
[^collect]: [Sources/FolioImport/ExternalCollector.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/ExternalCollector.swift)
[^stack]: [Sources/FolioCatalog/Stacks.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/Stacks.swift)
[^checks]: [docs/TestManual.md lines 380–399](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/TestManual.md?plain=1#L380-L399)
[^command]: [Sources/folio-cli/ExternalCommands.swift lines 85–147](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/folio-cli/ExternalCommands.swift#L85-L147)
[^reading]: [docs/DeveloperGuide.md lines 577–636](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L577-L636)
[^opening]: [Sources/Folio/AppModel+Opening.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/AppModel+Opening.swift)
[^stacker]: [Sources/FolioImport/ResultStacker.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/ResultStacker.swift)
[^flows]: [docs/DeveloperGuide.md lines 753–780](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L753-L780)
[^bundle]: [scripts/release.py lines 122–128](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/scripts/release.py#L122-L128)
[^stacktests]: [Tests/FolioImportTests/ResultStackerTests.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioImportTests/ResultStackerTests.swift)
[^opentests]: [Tests/FolioTests/OpeningTests.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioTests/OpeningTests.swift)
[^renaming]: [docs/DeveloperGuide.md lines 387–388](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L387-L388)
