---
type: Workflow
title: "Stacks and external developers"
description: "Follow an original into an external RAW developer and determine why a result did or did not join its stack."
tags: [external, pureraw, stacks, handoff]
generated: { by: "claude-code/claude-opus-5-6", at: "2026-12-23T23:20:09Z" }
sources:
  - id: manual
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/Manual.md?plain=1#L476-L494"
    title: "docs/Manual.md lines 476–494"
  - id: keys
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/Manual.md?plain=1#L272-L278"
    title: "docs/Manual.md lines 272–278"
  - id: external
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/FolioCatalog/External.swift"
    title: "Sources/FolioCatalog/External.swift"
  - id: send
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/FolioImport/ExternalSender.swift"
    title: "Sources/FolioImport/ExternalSender.swift"
  - id: collect
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/FolioImport/ExternalCollector.swift"
    title: "Sources/FolioImport/ExternalCollector.swift"
  - id: stack
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/FolioCatalog/Stacks.swift"
    title: "Sources/FolioCatalog/Stacks.swift"
  - id: checks
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/TestManual.md?plain=1#L359-L367"
    title: "docs/TestManual.md lines 359–367"
  - id: command
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/folio-cli/ExternalCommands.swift#L78-L137"
    title: "Sources/folio-cli/ExternalCommands.swift lines 78–137"
  - id: reading
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/DeveloperGuide.md?plain=1#L416-L475"
    title: "docs/DeveloperGuide.md lines 416–475"
---

Use ⌘G to group selected photos, ⇧⌘G to dissolve stacks and S to toggle expansion. When the cover fails a [filter](../catalog/filters.md), the first matching member can represent the stack. Grouping existing stacks brings along their members.[^keys][^stack]

# Sending a photo

Configure the application, result directory and file types in Settings → External Developers. The list applies to [all catalogs on the Mac](../catalog/switching.md). A catalog still waiting for results of a developer you removed keeps it until then. **Edit In** resolves a derived photo to its original. The sender opens the application with the files and records the handoff in the catalog. An unanswered handoff lasts seven days. The first result leaves ten minutes for another output.[^manual][^external][^send]

To inspect a proposed handoff from the [CLI](../reference/cli.md), use `external list` to identify the developer and add `--dry-run` to `external send`. Narrow the selection with `--picked`, `--min-rating` or `--search`. The dry run prints matching filenames and a count, then returns before the sender can launch the external app. It does not check whether every original is reachable.[^command]

# Why a result may be skipped

1. The collector checks the directory, allowed extension and modification time against the handoff, with two seconds of tolerance. It skips the original itself and by default waits five seconds after the last modification.[^collect]
2. The result stem must equal the original stem or extend it after a separator. `IMG_1234-DxO` matches `IMG_1234`, while `IMG_12345` does not. For DNG results the collector reads the [capture offset](import.md) through `ImageReader`. When both capture dates exist, they must agree within two seconds, allowing quarter-hour offsets up to 14 hours.[^collect][^reading]
3. The longest matching stem wins. A tie across originals stays ambiguous. The broader [CLI](../reference/cli.md) collection pass skips developers that write beside the originals because a camera JPEG can look like a result.[^collect]

The collector [imports](import.md) matched files explicitly. `PhotoStack.attach` sets `derivedFromId`, puts the result on top and fills missing rating, flag and keywords. The summary counts every file Folio could not read. Use EXT-1 through EXT-4 with a real developer to check the end-to-end handoff and EXT-5 for the shared list.[^collect][^stack][^checks]

[^manual]: [docs/Manual.md lines 476–494](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/Manual.md?plain=1#L476-L494)
[^keys]: [docs/Manual.md lines 272–278](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/Manual.md?plain=1#L272-L278)
[^external]: [Sources/FolioCatalog/External.swift](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/FolioCatalog/External.swift)
[^send]: [Sources/FolioImport/ExternalSender.swift](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/FolioImport/ExternalSender.swift)
[^collect]: [Sources/FolioImport/ExternalCollector.swift](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/FolioImport/ExternalCollector.swift)
[^stack]: [Sources/FolioCatalog/Stacks.swift](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/FolioCatalog/Stacks.swift)
[^checks]: [docs/TestManual.md lines 359–367](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/TestManual.md?plain=1#L359-L367)
[^command]: [Sources/folio-cli/ExternalCommands.swift lines 78–137](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/folio-cli/ExternalCommands.swift#L78-L137)
[^reading]: [docs/DeveloperGuide.md lines 416–475](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/DeveloperGuide.md?plain=1#L416-L475)
