---
type: Workflow
title: "Export size, metadata and filenames"
description: "Choose export targets and formats, control embedded metadata and understand offline output limits."
tags: [export, privacy, metadata, jpeg, heic, tiff, png, dng]
generated: { by: "codex/gpt-6", at: "2026-12-16T15:54:53Z" }
sources:
  - id: manual
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/Manual.md?plain=1#L343-L389"
    title: "docs/Manual.md lines 343–389"
  - id: exporter
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioImport/Exporter.swift"
    title: "Sources/FolioImport/Exporter.swift"
  - id: guide
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/DeveloperGuide.md?plain=1#L349-L359"
    title: "docs/DeveloperGuide.md lines 349–359"
  - id: offline
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/Manual.md?plain=1#L431-L441"
    title: "docs/Manual.md lines 431–441"
  - id: checks
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/TestManual.md?plain=1#L321-L333"
    title: "docs/TestManual.md lines 321–333"
  - id: cli
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/folio-cli/ExportCommands.swift"
    title: "Sources/folio-cli/ExportCommands.swift"
  - id: selection
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/folio-cli/FolioCLI.swift"
    title: "Sources/folio-cli/FolioCLI.swift"
---

Use ⇧⌘E for the selection. With nothing selected the app exports **every photo shown**. The [CLI](../reference/cli.md) requires a narrowing filter or `--all`. The exporter applies the photo’s [develop settings](development.md) to the original, falling back to a [smart preview](previews.md) when necessary. That fallback limits the long edge to 2560 pixels.[^manual][^cli][^selection][^exporter][^offline]

# Choosing an output

| Choice | Effect |
| --- | --- |
| JPEG or HEIC | Adjustable quality. HEIC stores keywords in XMP because it lacks an IPTC block. [^manual][^guide] |
| PNG or TIFF | Both support the usual profile choice of sRGB or Display P3. TIFF uses 16-bit output. [^manual][^guide] |
| [Linear DNG](../reference/dng.md) | A rendered, 16-bit linear Rec. 2020 picture. The profile selector does not apply. [^guide] |
| Size and sharpening | Choose original dimensions or a long edge. Output sharpening compensates for downscaling. [^manual] |

# Controlling what travels

The metadata switch controls capture details, keywords, rating and captions. Within it, location and [people](people.md) have separate switches. Disabling location omits GPS and removes IPTC location fields. Disabling people omits named-person data. Review free text, keywords, filenames and watermarks separately because the settings address specific fields.[^exporter][^manual]

# Examples

The template `{date}_{name}` can produce `2025-03-02_IMG_0042.jpg`. Other tokens include `{time}`, `{seq}` and `{rating}`. Folio cleans the name, writes a temporary file and renames it. A collision adds a suffix such as `-2`. Use EXP-3, EXP-4 and EXP-9 to check collisions, GPS omission and people on reimport.[^manual][^exporter][^guide][^checks]

[^manual]: [docs/Manual.md lines 343–389](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/Manual.md?plain=1#L343-L389)
[^exporter]: [Sources/FolioImport/Exporter.swift](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioImport/Exporter.swift)
[^guide]: [docs/DeveloperGuide.md lines 349–359](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/DeveloperGuide.md?plain=1#L349-L359)
[^offline]: [docs/Manual.md lines 431–441](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/Manual.md?plain=1#L431-L441)
[^checks]: [docs/TestManual.md lines 321–333](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/TestManual.md?plain=1#L321-L333)
[^cli]: [Sources/folio-cli/ExportCommands.swift](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/folio-cli/ExportCommands.swift)
[^selection]: [Sources/folio-cli/FolioCLI.swift](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/folio-cli/FolioCLI.swift)
