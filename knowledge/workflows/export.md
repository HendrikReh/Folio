---
type: Workflow
title: "Export size, metadata and filenames"
description: "Choose output formats, protect source names in DNG files and understand offline export limits."
tags: [export, privacy, metadata, jpeg, heic, tiff, png, dng, rawtherapee]
generated: { by: "claude-code/claude-opus-5-6", at: "2026-12-29T17:30:00Z" }
sources:
  - id: private
    resource: "https://github.com/HendrikReh/Folio/blob/f605d0eed581a37bbe177d4448c8166d19b18f65/Sources/folio-cli/ExportCommands.swift"
    title: "Sources/folio-cli/ExportCommands.swift at f605d0e"
  - id: manual
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L775-L886"
    title: "docs/Manual.md lines 775–886"
  - id: exporter
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/Exporter.swift"
    title: "Sources/FolioImport/Exporter.swift"
  - id: guide
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L564-L575"
    title: "docs/DeveloperGuide.md lines 564–575"
  - id: offline
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L934-L944"
    title: "docs/Manual.md lines 934–944"
  - id: checks
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/TestManual.md?plain=1#L417-L439"
    title: "docs/TestManual.md lines 417–439"
  - id: cli
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/folio-cli/ExportCommands.swift"
    title: "Sources/folio-cli/ExportCommands.swift"
  - id: selection
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/folio-cli/FolioCLI.swift"
    title: "Sources/folio-cli/FolioCLI.swift"
  - id: input
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioRender/DNGInput.swift"
    title: "Sources/FolioRender/DNGInput.swift"
  - id: batch
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L1080-L1085"
    title: "docs/Manual.md lines 1080–1085"
---

Use ⇧⌘E for the selection. With nothing selected the app exports **every photo shown**. The [CLI](../reference/cli.md) requires a narrowing filter or `--all`. The exporter applies the photo’s [develop settings](development.md) to the original, falling back to a [smart preview](previews.md) when necessary. That fallback limits the long edge to 2560 pixels.[^manual][^cli][^selection][^exporter][^offline]

# Choosing an output

| Choice | Effect |
| --- | --- |
| JPEG or HEIC | Adjustable quality. HEIC stores keywords in XMP because it lacks an IPTC block. Since [0.13.0](../reference/status.md) Folio [opens each HEIC](previews.md) before it counts as exported. [^manual][^guide] |
| PNG | Profile choice of sRGB or Display P3. 8 bits per channel for the web or, since [0.12.0](../reference/status.md), 16 bits for further editing. [^manual][^guide] |
| TIFF | The same profile choice, always with 16 bits. [^manual][^guide] |
| [Linear DNG](../reference/dng.md) | A rendered, 16-bit linear Rec. 2020 picture. The profile selector does not apply. [^manual][^guide] |
| Size and sharpening | Choose original dimensions or a long edge. Output sharpening compensates for downscaling. [^manual] |

For a visual reference across applications, export a 16-bit TIFF with its profile and compare it in a color-managed viewer. If a Folio DNG looks darker in RawTherapee 5.13, start with Neutral and load the [optional partial profile](../reference/dng.md). For muted colors in Apple’s default RAW rendering, compare the full image and embedded thumbnail separately.[^manual][^checks]

# PNG with 16 bits

Choose PNG and set **Color depth** in the export dialog, or pass `--format png --png-depth 16` to the CLI. The default stays at 8 bits. The setting is `ExportOptions.pngDepth`, and `isDeep` decides for every format whether the picture is rendered with 16 bits. A 16-bit PNG holds the same picture as a TIFF without loss. At 18 megapixels it takes about 100 MB instead of 27. EXP-19 compares both depths.[^manual][^exporter][^cli][^checks]

# Controlling what travels

The metadata switch controls capture details, keywords, rating and captions. Within it, location and [people](people.md) have separate switches. Disabling location omits GPS and removes IPTC location fields. Disabling people omits named-person data. Review free text, keywords, filenames and watermarks separately because the settings address specific fields.[^exporter][^manual]

# Keeping the source name private in a DNG

Check two places. With metadata enabled and the original available, tag `OriginalRawFileName` can name the camera RAW. Re-exporting a DNG preserves a known camera name from that tag. A smart preview supplies none. The filename on disk follows its own template, which defaults to `{name}` in the CLI.[^manual][^exporter][^cli][^input]

Use `--format dng --private` to number files from 0001 and omit photo and catalog metadata and watermarks. Faces and places can still be recognizable. With `--no-metadata` alone, your chosen filenames and watermark remain.[^private] The location and people switches alone leave the filename settings intact. In EXP-10, compare the tag after a normal round trip and after this numbered export.[^manual][^checks][^cli][^exporter]

# Examples

To keep working on a developed photo in Affinity, use the [round trip to an image editor](editors.md) instead of an export. The template `{date}_{name}` can produce `2025-03-02_IMG_0042.jpg`. Other tokens include `{time}`, `{seq}` and `{rating}`. Folio cleans the name, writes a temporary file and renames it. If the export fails, the temporary file is removed. A HEIC that still cannot be opened after three attempts counts as failed too. A collision adds a suffix such as `-2`. Use EXP-3, EXP-4 and EXP-9 to check collisions, GPS omission and people on reimport. For DNG, use EXP-12 to check the [XMP packet and IPTC field type](../reference/dng.md) with ExifTool.[^manual][^exporter][^guide][^checks]

# Reduced, narrow and tiny DNGs

LibRaw 0.22.2 and RawTherapee 5.13 reject a [DNG](../reference/dng.md) with either side below 22 pixels. Folio keeps the requested size and can reopen it. For RawTherapee, export a 16-bit sRGB TIFF instead and leave off the DNG profile. EXP-14 through EXP-17 check reduced, narrow and tiny exports.[^manual][^checks]

For very small RAW output, check the [full frame after scaling](development.md) as well as the pixel dimensions. EXP-11 also exercises a mixed export. An unreachable original without a smart preview leaves successful files in place and makes the CLI return 1 after the summary.[^manual][^checks][^cli][^batch]

[^manual]: [docs/Manual.md lines 775–886](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L775-L886)
[^exporter]: [Sources/FolioImport/Exporter.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/Exporter.swift)
[^guide]: [docs/DeveloperGuide.md lines 564–575](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L564-L575)
[^offline]: [docs/Manual.md lines 934–944](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L934-L944)
[^checks]: [docs/TestManual.md lines 417–439](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/TestManual.md?plain=1#L417-L439)
[^cli]: [Sources/folio-cli/ExportCommands.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/folio-cli/ExportCommands.swift)
[^selection]: [Sources/folio-cli/FolioCLI.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/folio-cli/FolioCLI.swift)
[^input]: [Sources/FolioRender/DNGInput.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioRender/DNGInput.swift)
[^batch]: [docs/Manual.md lines 1080–1085](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L1080-L1085)
[^private]: [Sources/folio-cli/ExportCommands.swift at f605d0e](https://github.com/HendrikReh/Folio/blob/f605d0eed581a37bbe177d4448c8166d19b18f65/Sources/folio-cli/ExportCommands.swift)
