---
type: Workflow
title: "Round trip to an image editor"
description: "Follow a developed photo as a TIFF into Affinity and back, and find out why a saved change does not show in Folio."
tags: [affinity, editor, tiff, stacks, external, fsevents]
generated: { by: "claude-code/claude-opus-5-6", at: "2026-12-25T13:29:33Z" }
sources:
  - id: manual
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L661-L723"
    title: "docs/Manual.md lines 661–723"
  - id: guide
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L782-L796"
    title: "docs/DeveloperGuide.md lines 782–796"
  - id: external
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/External.swift#L5-L139"
    title: "Sources/FolioCatalog/External.swift lines 5–139"
  - id: send
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/ExternalSender.swift"
    title: "Sources/FolioImport/ExternalSender.swift"
  - id: copies
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/EditedCopies.swift"
    title: "Sources/FolioImport/EditedCopies.swift"
  - id: record
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/EditedCopies.swift"
    title: "Sources/FolioCatalog/EditedCopies.swift"
  - id: stack
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/Stacks.swift"
    title: "Sources/FolioCatalog/Stacks.swift"
  - id: importer
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/Importer.swift#L447-L555"
    title: "Sources/FolioImport/Importer.swift lines 447–555"
  - id: editing
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/AppModel+Editing.swift"
    title: "Sources/Folio/AppModel+Editing.swift"
  - id: threshold
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/AppModel+External.swift#L12-L16"
    title: "Sources/Folio/AppModel+External.swift lines 12–16"
  - id: follower
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/EditedCopyFollower.swift"
    title: "Sources/Folio/EditedCopyFollower.swift"
  - id: mount
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/ContentView.swift#L56-L58"
    title: "Sources/Folio/ContentView.swift lines 56–58"
  - id: reload
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/DevelopModel.swift#L233-L238"
    title: "Sources/Folio/DevelopModel.swift lines 233–238"
  - id: command
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/folio-cli/ExternalCommands.swift#L149-L187"
    title: "Sources/folio-cli/ExternalCommands.swift lines 149–187"
  - id: trouble
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L1137-L1163"
    title: "docs/Manual.md lines 1137–1163"
  - id: gaps
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L1432-L1510"
    title: "docs/DeveloperGuide.md lines 1432–1510"
  - id: checks
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/TestManual.md?plain=1#L380-L399"
    title: "docs/TestManual.md lines 380–399"
  - id: tests
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioImportTests/EditedCopyTests.swift"
    title: "Tests/FolioImportTests/EditedCopyTests.swift"
  - id: apptests
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioTests/EditorTests.swift"
    title: "Tests/FolioTests/EditorTests.swift"
---

Since [0.12.0](../reference/status.md), **Photo › Edit In** can open the developed photo in Affinity or another image editor. Folio writes a TIFF, stacks it on the photo and opens it. Every later save into that file shows in Folio. A [RAW developer](stacks.md) works the other way round: it gets the original and writes a file of its own.[^manual][^guide]

# Setting up an editor

`ExternalDeveloper.input` holds what an app gets, `original` or `developed`. Folio enters an installed Affinity once and does not bring it back after you remove it. For an app you add yourself, `ImageEditor` recognizes Affinity, Photoshop and Pixelmator Pro by their bundle identifiers and lets them start as image editors. Any other app starts as a RAW developer. Change **Gets** in Settings → External Developers if that is wrong. The list applies to [every catalog on the Mac](../catalog/switching.md).[^external][^send][^manual]

# From the photo to the TIFF

1. Folio checks that the app is installed before it writes anything. Each original has to be reachable. A [smart preview](previews.md) does not stand in for it, because 2560 pixels are too few to go on working with.[^send]
2. `EditedCopyMaker` renders the photo through the [exporter](export.md) in full size, with 16 bits and in Display P3. The file is called `…-Edit.tif`, or `…-Edit-2.tif` if the name is taken. A name the catalog still has for a missing file counts as taken too. New files lie beside the original unless the settings say otherwise.[^copies][^manual]
3. Folio imports the TIFF, and `EditedCopy.record` notes it in the table `editedCopy` and puts it on top of the stack. The TIFF takes over the capture time and, like any result, rating, flag, color label, title, description and keywords.[^copies][^record][^stack]
4. Once all TIFFs are written, Folio opens them. There is no handoff to wait for, so nothing expires.[^send][^guide]

More than ten photos ask first. Cancelling keeps the copies that are done. In the grid, loupe and Develop the TIFF takes the place of the photo it was made from.[^threshold][^editing]

**Edit In** for such a TIFF opens the file itself, with its layers. For the photo below it, Folio writes another copy.[^send][^manual]

# What happens at each save

`EditedCopyTracker.refresh` compares the size and modification time of every edited copy with its file and has `Importer` read the changed ones again. Only the picture and its size come from the file. Capture time, rating, keywords, title and description stay as they are in Folio.[^copies][^importer]

The loupe sees the new file through `PhotoDetail.fileStamp`. In [Develop](development.md), settings, zoom and undo stay. What you develop in Folio lies on top of the TIFF, and the editor does not see it.[^guide][^editing][^reload][^manual]

`EditedCopyFollower` watches the folders of all edited copies. It looks when a catalog opens, when a volume is mounted and two seconds after a change. While it works it [holds App Nap off](../architecture/picture-work.md), because the editor usually covers Folio’s window. The [CLI](../reference/cli.md) looks once with every `external collect`.[^follower][^mount][^guide][^command]

# Why a save does not show

| Observation | Cause |
| --- | --- |
| The file was saved under another name or as an Affinity document | Folio follows only the file it wrote. In Affinity choose **Save with layers**. [^manual] |
| The file was renamed in the Finder | Folio looks for the old name. [^gaps] |
| Folio was closed or the volume was away | Folio reads the file at the next start or after the mount. [^manual][^tests] |
| The file changed a moment ago | Folio waits until it is two seconds old. For one minute, a file it cannot read counts as unfinished. After that it is an error. [^copies] |
| Folio still shows the old picture | **Photo › Collect Results** looks at the files again. [^trouble] |

Each TIFF of a 24-megapixel photo takes about 145 MB, with layers more.[^manual]

# Checking a change

EXT-1 and EXT-6 through EXT-10 cover the round trip by hand. Only Affinity 3.2.3 has been tried. For the automated part, run the suites below. They start no app and play the editor themselves.[^checks][^gaps][^tests][^apptests]

```bash
swift test --disable-automatic-resolution --filter 'EditedCopyTests|EditorTests'
```

[^manual]: [docs/Manual.md lines 661–723](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L661-L723)
[^guide]: [docs/DeveloperGuide.md lines 782–796](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L782-L796)
[^external]: [Sources/FolioCatalog/External.swift lines 5–139](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/External.swift#L5-L139)
[^send]: [Sources/FolioImport/ExternalSender.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/ExternalSender.swift)
[^copies]: [Sources/FolioImport/EditedCopies.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/EditedCopies.swift)
[^record]: [Sources/FolioCatalog/EditedCopies.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/EditedCopies.swift)
[^stack]: [Sources/FolioCatalog/Stacks.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/Stacks.swift)
[^importer]: [Sources/FolioImport/Importer.swift lines 447–555](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/Importer.swift#L447-L555)
[^editing]: [Sources/Folio/AppModel+Editing.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/AppModel+Editing.swift)
[^threshold]: [Sources/Folio/AppModel+External.swift lines 12–16](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/AppModel+External.swift#L12-L16)
[^follower]: [Sources/Folio/EditedCopyFollower.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/EditedCopyFollower.swift)
[^mount]: [Sources/Folio/ContentView.swift lines 56–58](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/ContentView.swift#L56-L58)
[^reload]: [Sources/Folio/DevelopModel.swift lines 233–238](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/DevelopModel.swift#L233-L238)
[^command]: [Sources/folio-cli/ExternalCommands.swift lines 149–187](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/folio-cli/ExternalCommands.swift#L149-L187)
[^trouble]: [docs/Manual.md lines 1137–1163](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L1137-L1163)
[^gaps]: [docs/DeveloperGuide.md lines 1432–1510](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L1432-L1510)
[^checks]: [docs/TestManual.md lines 380–399](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/TestManual.md?plain=1#L380-L399)
[^tests]: [Tests/FolioImportTests/EditedCopyTests.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioImportTests/EditedCopyTests.swift)
[^apptests]: [Tests/FolioTests/EditorTests.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioTests/EditorTests.swift)
