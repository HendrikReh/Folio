---
type: Reference
title: "DNG input, export and color reproduction"
description: "Check a DNG’s primary image, trace capture time and filename metadata, and compare colors across viewers."
tags: [dng, color, raw, interoperability, tiff, xmp, iptc, exif]
generated: { by: "codex/gpt-6", at: "2026-12-16T18:28:28Z" }
sources:
  - id: manual
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/Manual.md?plain=1#L371-L401"
    title: "docs/Manual.md lines 371–401"
  - id: guide
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/DeveloperGuide.md?plain=1#L388-L407"
    title: "docs/DeveloperGuide.md lines 388–407"
  - id: write
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioRender/LinearDNG.swift"
    title: "Sources/FolioRender/LinearDNG.swift"
  - id: source
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioRender/RenderSource.swift"
    title: "Sources/FolioRender/RenderSource.swift"
  - id: graph
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioRender/DevelopPipeline.swift"
    title: "Sources/FolioRender/DevelopPipeline.swift"
  - id: preview
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioImport/PreviewRenderer.swift"
    title: "Sources/FolioImport/PreviewRenderer.swift"
  - id: tests
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Tests/FolioRenderTests/LinearDNGTests.swift"
    title: "Tests/FolioRenderTests/LinearDNGTests.swift"
  - id: plan
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/TestManual.md?plain=1#L340-L346"
    title: "docs/TestManual.md lines 340–346"
  - id: input
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioRender/DNGInput.swift"
    title: "Sources/FolioRender/DNGInput.swift"
  - id: reading
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/DeveloperGuide.md?plain=1#L361-L386"
    title: "docs/DeveloperGuide.md lines 361–386"
  - id: reader
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioImport/ImageReader.swift"
    title: "Sources/FolioImport/ImageReader.swift"
  - id: checks
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Tests/FolioImportTests/DNGRegressionTests.swift"
    title: "Tests/FolioImportTests/DNGRegressionTests.swift"
  - id: importing
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/Manual.md?plain=1#L85-L91"
    title: "docs/Manual.md lines 85–91"
  - id: exporter
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioImport/Exporter.swift#L288-L320"
    title: "Sources/FolioImport/Exporter.swift lines 288–320"
  - id: pr5
    resource: "https://github.com/HendrikReh/Folio/pull/5"
    title: "PR #5 – XMP packet and IPTC field in DNG exports"
---

A Folio DNG stores the [developed picture](../workflows/development.md) with exposure, white balance and crop applied. Keep the camera RAW for access to sensor data. The [export](../workflows/export.md) uses 16-bit linear Rec. 2020 and lossless compression regardless of the selected display profile.[^manual][^write]

# How Folio chooses the image

The [development checkout](status.md) after 0.9.3 uses `DNGInput.read` in both `ImageReader` during [import](../workflows/import.md) and `RenderSource` during rendering. The first TIFF image file directory (IFD0) can hold a perfectly readable thumbnail even when the full-resolution image is missing.[^input][^reading][^reader][^source]

1. Look for a four-byte `DNGVersion` (50706) in IFD0. Without it a `.dng` fails, while an ordinary `.tif` or `.tiff` follows the raster path. With it, a TIFF suffix still gets the DNG decoder. `RenderSource.rawFilter` passes the mapped data with a DNG type hint to select the primary image.[^input][^source]
2. Find the full-resolution color filter array (CFA, 32803) or LinearRaw (34892) image in IFD0 or a subdirectory. The reader maps the file and limits how much field data it copies, so directories can occur late in the file.[^input][^reading]
3. Check strip or tile counts against the dimensions and planes, check byte ranges against the file, and check minimum sizes for uncompressed pixels. These checks catch missing tiles before a preview can hide the damage. Decoding the compressed payload can still fail later.[^input][^reading][^checks]

**Unsupported uncompressed 8-bit linear DNG** means the primary image contains unsigned, uncompressed 8-bit LinearRaw samples. Core Image can return a white picture for this encoding. Ask the original developer for a 16-bit linear DNG if available. An 8-bit thumbnail or lossy JPEG encoding alone does not trigger this error.[^input][^importing][^checks]

# Recognizing a Folio export

The TIFF structure carries a thumbnail and metadata in the first directory, with separate directories for 256-pixel lossless JPEG tiles and a JPEG preview. For a linear RAW, `DNGInput` identifies a finished picture by `ColorimetricReference` 1. This distinction matters when comparing a PureRAW DNG with a Folio export.[^write][^guide][^input]

# Metadata on a round trip

With metadata enabled, `LinearDNG` preserves an available `OffsetTimeOriginal` beside `DateTimeOriginal`. A known camera RAW filename can go into `OriginalRawFileName` (50827). Re-export reads the original name from the input DNG and rejects paths, raster names and prior DNG filenames. A smart preview supplies no original name. See [export privacy](../workflows/export.md) for the separate output filename setting.[^manual][^input][^exporter][^write]

# What ExifTool should find

Two fields in the first directory explain the metadata warnings that PR #5 addressed. Serialization errors fail the export.[^manual][^reading][^write][^pr5]

| TIFF tag | How the writer encodes it |
| --- | --- |
| 700, XMP | Both standalone XMP and XMP merged with camera data go through `xmpField`. The UTF-8 packet has one pair of `xpacket` markers. The TIFF `BYTE` count includes both markers. [^write][^reading] |
| 33723, IPTC | Preserve the byte order of the IPTC Information Interchange Model (IIM) records. Pad the end of the block with up to three zero bytes. The TIFF `LONG` count equals the padded length divided by four. [^write][^reading] |

The [regression suite](../playbooks/testing.md) checks both XMP paths and every IPTC padding length. EXP-10 checks source names. EXP-12 checks a rating and the keyword `Küste & Meer` with ExifTool and on reimport.[^checks][^plan]

# Why two readers disagree

| Reader | What to check |
| --- | --- |
| Folio | Finished pictures skip the decoder’s contrast boost and gamut mapping. The [preview path](../workflows/previews.md) also uses the pipeline for this case. [^graph][^preview] |
| Preview, Quick Look and Photos | The manual reports muted saturated colors. Folio leaves half a stop of headroom to reduce highlight reconstruction artifacts and records `BaselineExposure` 0.5. [^manual][^write][^guide] |
| RawTherapee | The manual reports an image half a stop darker and suggests +0.5 exposure. Folio stores real camera make and model in XMP to avoid triggering a camera-specific matrix via TIFF tags 271 and 272. [^manual][^guide] |

`LinearDNGTests` covers tile edges, metadata and strong colors. EXP-6 through EXP-8 compare reimport and other readers. The manual leaves Lightroom and Adobe Camera Raw results open.[^tests][^plan][^manual]

[^manual]: [docs/Manual.md lines 371–401](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/Manual.md?plain=1#L371-L401)
[^guide]: [docs/DeveloperGuide.md lines 388–407](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/DeveloperGuide.md?plain=1#L388-L407)
[^write]: [Sources/FolioRender/LinearDNG.swift](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioRender/LinearDNG.swift)
[^source]: [Sources/FolioRender/RenderSource.swift](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioRender/RenderSource.swift)
[^graph]: [Sources/FolioRender/DevelopPipeline.swift](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioRender/DevelopPipeline.swift)
[^preview]: [Sources/FolioImport/PreviewRenderer.swift](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioImport/PreviewRenderer.swift)
[^tests]: [Tests/FolioRenderTests/LinearDNGTests.swift](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Tests/FolioRenderTests/LinearDNGTests.swift)
[^plan]: [docs/TestManual.md lines 340–346](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/TestManual.md?plain=1#L340-L346)
[^input]: [Sources/FolioRender/DNGInput.swift](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioRender/DNGInput.swift)
[^reading]: [docs/DeveloperGuide.md lines 361–386](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/DeveloperGuide.md?plain=1#L361-L386)
[^reader]: [Sources/FolioImport/ImageReader.swift](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioImport/ImageReader.swift)
[^checks]: [Tests/FolioImportTests/DNGRegressionTests.swift](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Tests/FolioImportTests/DNGRegressionTests.swift)
[^importing]: [docs/Manual.md lines 85–91](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/Manual.md?plain=1#L85-L91)
[^exporter]: [Sources/FolioImport/Exporter.swift lines 288–320](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioImport/Exporter.swift#L288-L320)
[^pr5]: [PR #5 – XMP packet and IPTC field in DNG exports](https://github.com/HendrikReh/Folio/pull/5)
