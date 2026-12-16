---
type: Reference
title: "Linear DNG and color reproduction"
description: "Identify a rendered Folio DNG and explain differences between Folio, Apple viewers and RawTherapee."
tags: [dng, color, raw, interoperability, tiff]
generated: { by: "codex/gpt-6", at: "2026-12-16T15:54:53Z" }
sources:
  - id: manual
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/Manual.md?plain=1#L363-L385"
    title: "docs/Manual.md lines 363–385"
  - id: guide
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/DeveloperGuide.md?plain=1#L361-L380"
    title: "docs/DeveloperGuide.md lines 361–380"
  - id: write
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioRender/LinearDNG.swift"
    title: "Sources/FolioRender/LinearDNG.swift"
  - id: source
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioRender/RenderSource.swift"
    title: "Sources/FolioRender/RenderSource.swift"
  - id: graph
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioRender/DevelopPipeline.swift"
    title: "Sources/FolioRender/DevelopPipeline.swift"
  - id: preview
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioImport/PreviewRenderer.swift"
    title: "Sources/FolioImport/PreviewRenderer.swift"
  - id: tests
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Tests/FolioRenderTests/LinearDNGTests.swift"
    title: "Tests/FolioRenderTests/LinearDNGTests.swift"
  - id: plan
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/TestManual.md?plain=1#L330-L333"
    title: "docs/TestManual.md lines 330–333"
---

A Folio DNG stores the [developed picture](../workflows/development.md) with exposure, white balance and crop applied. Keep the camera RAW for access to sensor data. The [export](../workflows/export.md) uses 16-bit linear Rec. 2020 and lossless compression regardless of the selected display profile.[^manual][^write]

# Recognizing the file

The TIFF structure carries a thumbnail and metadata in the first directory, with separate directories for 256-pixel lossless JPEG tiles and a JPEG preview. `RenderSource` distinguishes linear RAW from a finished picture using photometric interpretation 34892 and `ColorimetricReference` 1. This distinction matters when comparing a PureRAW DNG with a Folio export.[^write][^guide][^source]

# Why two readers disagree

| Reader | What to check |
| --- | --- |
| Folio | Finished pictures skip the decoder’s contrast boost and gamut mapping. The [preview path](../workflows/previews.md) also uses the pipeline for this case. [^graph][^preview] |
| Preview, Quick Look and Photos | The manual reports muted saturated colors. Folio leaves half a stop of headroom to reduce highlight reconstruction artifacts and records `BaselineExposure` 0.5. [^manual][^write][^guide] |
| RawTherapee | The manual reports an image half a stop darker and suggests +0.5 exposure. Folio stores real camera make and model in XMP to avoid triggering a camera-specific matrix via TIFF tags 271 and 272. [^manual][^guide] |

`LinearDNGTests` covers tile edges, metadata and strong colors. EXP-6 through EXP-8 compare reimport and other readers. The manual leaves Lightroom and Adobe Camera Raw results open.[^tests][^plan][^manual]

[^manual]: [docs/Manual.md lines 363–385](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/Manual.md?plain=1#L363-L385)
[^guide]: [docs/DeveloperGuide.md lines 361–380](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/DeveloperGuide.md?plain=1#L361-L380)
[^write]: [Sources/FolioRender/LinearDNG.swift](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioRender/LinearDNG.swift)
[^source]: [Sources/FolioRender/RenderSource.swift](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioRender/RenderSource.swift)
[^graph]: [Sources/FolioRender/DevelopPipeline.swift](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioRender/DevelopPipeline.swift)
[^preview]: [Sources/FolioImport/PreviewRenderer.swift](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioImport/PreviewRenderer.swift)
[^tests]: [Tests/FolioRenderTests/LinearDNGTests.swift](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Tests/FolioRenderTests/LinearDNGTests.swift)
[^plan]: [docs/TestManual.md lines 330–333](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/TestManual.md?plain=1#L330-L333)
