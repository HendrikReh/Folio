---
type: Workflow
title: "Stacks and external developers"
description: "Follow an original into an external RAW developer and determine why a result did or did not join its stack."
tags: [external, pureraw, stacks, handoff]
generated: { by: "codex/gpt-6", at: "2026-12-16T15:54:53Z" }
sources:
  - id: manual
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/Manual.md?plain=1#L275-L292"
    title: "docs/Manual.md lines 275–292"
  - id: keys
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/Manual.md?plain=1#L182-L190"
    title: "docs/Manual.md lines 182–190"
  - id: external
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioCatalog/External.swift"
    title: "Sources/FolioCatalog/External.swift"
  - id: send
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioImport/ExternalSender.swift"
    title: "Sources/FolioImport/ExternalSender.swift"
  - id: collect
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioImport/ExternalCollector.swift"
    title: "Sources/FolioImport/ExternalCollector.swift"
  - id: stack
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioCatalog/Stacks.swift"
    title: "Sources/FolioCatalog/Stacks.swift"
  - id: checks
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/TestManual.md?plain=1#L296-L303"
    title: "docs/TestManual.md lines 296–303"
---

Use ⌘G to group selected photos, ⇧⌘G to dissolve stacks and S to toggle expansion. When the cover fails a [filter](../catalog/filters.md), the first matching member can represent the stack. Grouping existing stacks brings along their members.[^keys][^stack]

# Sending a photo

Configure the application, result directory and file types in Settings → External Developers. **Edit In** resolves a derived photo to its original. The sender opens the application with the files and records the handoff in the catalog. An unanswered handoff lasts seven days. The first result leaves ten minutes for another output.[^manual][^external][^send]

# Why a result may be skipped

1. The collector checks the directory, allowed extension and modification time against the handoff, with two seconds of tolerance. It skips the original itself and by default waits five seconds after the last modification.[^collect]
2. The result stem must equal the original stem or extend it after a separator. `IMG_1234-DxO` matches `IMG_1234`, while `IMG_12345` does not. When both capture dates exist, they must agree within two seconds, allowing quarter-hour offsets up to 14 hours.[^collect]
3. The longest matching stem wins. A tie across originals stays ambiguous. The broader [CLI](../reference/cli.md) collection pass skips developers that write beside the originals because a camera JPEG can look like a result.[^collect]

The collector [imports](import.md) matched files explicitly. `PhotoStack.attach` sets `derivedFromId`, puts the result on top and fills missing rating, flag and keywords. Use EXT-1 through EXT-4 with a real developer to check the end-to-end handoff.[^collect][^stack][^checks]

[^manual]: [docs/Manual.md lines 275–292](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/Manual.md?plain=1#L275-L292)
[^keys]: [docs/Manual.md lines 182–190](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/Manual.md?plain=1#L182-L190)
[^external]: [Sources/FolioCatalog/External.swift](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioCatalog/External.swift)
[^send]: [Sources/FolioImport/ExternalSender.swift](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioImport/ExternalSender.swift)
[^collect]: [Sources/FolioImport/ExternalCollector.swift](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioImport/ExternalCollector.swift)
[^stack]: [Sources/FolioCatalog/Stacks.swift](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioCatalog/Stacks.swift)
[^checks]: [docs/TestManual.md lines 296–303](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/TestManual.md?plain=1#L296-L303)
