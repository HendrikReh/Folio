---
type: Workflow
title: "Export size, metadata and filenames"
description: "Choose output formats, protect source names in DNG files and understand offline export limits."
tags: [export, privacy, metadata, jpeg, heic, tiff, png, dng, rawtherapee]
generated: { by: "codex/gpt-6", at: "2026-12-16T19:09:02Z" }
sources:
  - id: manual
    resource: "https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/docs/Manual.md?plain=1#L351-L423"
    title: "docs/Manual.md lines 351–423"
  - id: exporter
    resource: "https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Sources/FolioImport/Exporter.swift"
    title: "Sources/FolioImport/Exporter.swift"
  - id: guide
    resource: "https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/docs/DeveloperGuide.md?plain=1#L352-L362"
    title: "docs/DeveloperGuide.md lines 352–362"
  - id: offline
    resource: "https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/docs/Manual.md?plain=1#L465-L475"
    title: "docs/Manual.md lines 465–475"
  - id: checks
    resource: "https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/docs/TestManual.md?plain=1#L330-L346"
    title: "docs/TestManual.md lines 330–346"
  - id: cli
    resource: "https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Sources/folio-cli/ExportCommands.swift"
    title: "Sources/folio-cli/ExportCommands.swift"
  - id: selection
    resource: "https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Sources/folio-cli/FolioCLI.swift"
    title: "Sources/folio-cli/FolioCLI.swift"
  - id: input
    resource: "https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Sources/FolioRender/DNGInput.swift"
    title: "Sources/FolioRender/DNGInput.swift"
  - id: batch
    resource: "https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/docs/Manual.md?plain=1#L592-L597"
    title: "docs/Manual.md lines 592–597"
---

Use ⇧⌘E for the selection. With nothing selected the app exports **every photo shown**. The [CLI](../reference/cli.md) requires a narrowing filter or `--all`. The exporter applies the photo’s [develop settings](development.md) to the original, falling back to a [smart preview](previews.md) when necessary. That fallback limits the long edge to 2560 pixels.[^manual][^cli][^selection][^exporter][^offline]

# Choosing an output

| Choice | Effect |
| --- | --- |
| JPEG or HEIC | Adjustable quality. HEIC stores keywords in XMP because it lacks an IPTC block. [^manual][^guide] |
| PNG or TIFF | Both support the usual profile choice of sRGB or Display P3. TIFF uses 16-bit output. [^manual][^guide] |
| [Linear DNG](../reference/dng.md) | A rendered, 16-bit linear Rec. 2020 picture. The profile selector does not apply. [^manual][^guide] |
| Size and sharpening | Choose original dimensions or a long edge. Output sharpening compensates for downscaling. [^manual] |

For a visual reference across applications, export a 16-bit TIFF with its profile and compare it in a color-managed viewer. If a Folio DNG looks darker in RawTherapee 5.13, start with Neutral and load the [optional partial profile](../reference/dng.md). For muted colors in Apple’s default RAW rendering, compare the full image and embedded thumbnail separately.[^manual][^checks]

# Controlling what travels

The metadata switch controls capture details, keywords, rating and captions. Within it, location and [people](people.md) have separate switches. Disabling location omits GPS and removes IPTC location fields. Disabling people omits named-person data. Review free text, keywords, filenames and watermarks separately because the settings address specific fields.[^exporter][^manual]

# Keeping the source name private in a DNG

Check two places. With metadata enabled and the original available, tag `OriginalRawFileName` can name the camera RAW. Re-exporting a DNG preserves a known camera name from that tag. A smart preview supplies none. The filename on disk follows its own template, which defaults to `{name}` in the CLI.[^manual][^exporter][^cli][^input]

Use `--format dng --no-metadata --name '{seq}'` to omit source metadata and number the files. The location and people switches alone leave the filename settings intact. In EXP-10, compare the tag after a normal round trip and after this numbered export.[^manual][^checks][^cli][^exporter]

# Examples

The template `{date}_{name}` can produce `2025-03-02_IMG_0042.jpg`. Other tokens include `{time}`, `{seq}` and `{rating}`. Folio cleans the name, writes a temporary file and renames it. A collision adds a suffix such as `-2`. Use EXP-3, EXP-4 and EXP-9 to check collisions, GPS omission and people on reimport. For DNG, use EXP-12 to check the [XMP packet and IPTC field type](../reference/dng.md) with ExifTool.[^manual][^exporter][^guide][^checks]

For very small RAW output, check the [full frame after scaling](development.md) as well as the pixel dimensions. EXP-11 also exercises a mixed export. An unreachable original without a smart preview leaves successful files in place and makes the CLI return 1 after the summary.[^manual][^checks][^cli][^batch]

[^manual]: [docs/Manual.md lines 351–423](https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/docs/Manual.md?plain=1#L351-L423)
[^exporter]: [Sources/FolioImport/Exporter.swift](https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Sources/FolioImport/Exporter.swift)
[^guide]: [docs/DeveloperGuide.md lines 352–362](https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/docs/DeveloperGuide.md?plain=1#L352-L362)
[^offline]: [docs/Manual.md lines 465–475](https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/docs/Manual.md?plain=1#L465-L475)
[^checks]: [docs/TestManual.md lines 330–346](https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/docs/TestManual.md?plain=1#L330-L346)
[^cli]: [Sources/folio-cli/ExportCommands.swift](https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Sources/folio-cli/ExportCommands.swift)
[^selection]: [Sources/folio-cli/FolioCLI.swift](https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Sources/folio-cli/FolioCLI.swift)
[^input]: [Sources/FolioRender/DNGInput.swift](https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Sources/FolioRender/DNGInput.swift)
[^batch]: [docs/Manual.md lines 592–597](https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/docs/Manual.md?plain=1#L592-L597)
