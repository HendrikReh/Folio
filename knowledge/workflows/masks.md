---
type: Workflow
title: "Masks and black and white"
description: "Trace how Folio builds a selection, combines masks and mixes black and white, and why a mask can come out empty."
tags: [masks, luminosity, sky, brush, monochrome, core-image, core-ml]
generated: { by: "claude-code/claude-opus-5-6", at: "2026-12-23T23:20:09Z" }
sources:
  - id: manual
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/Manual.md?plain=1#L297-L474"
    title: "docs/Manual.md lines 297–474"
  - id: guide
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/DeveloperGuide.md?plain=1#L647-L705"
    title: "docs/DeveloperGuide.md lines 647–705"
  - id: graph
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/FolioRender/DevelopPipeline.swift"
    title: "Sources/FolioRender/DevelopPipeline.swift"
  - id: selection
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/FolioRender/Selection.swift"
    title: "Sources/FolioRender/Selection.swift"
  - id: sky
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/FolioRender/SkyMask.swift"
    title: "Sources/FolioRender/SkyMask.swift"
  - id: tools
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/FolioCore/TonalTools.swift"
    title: "Sources/FolioCore/TonalTools.swift"
  - id: model
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/Folio/DevelopModel.swift#L191-L217"
    title: "Sources/Folio/DevelopModel.swift lines 191–217"
  - id: brush
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/FolioRender/BrushMask.swift"
    title: "Sources/FolioRender/BrushMask.swift"
  - id: tiff
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/FolioRender/MaskTIFF.swift"
    title: "Sources/FolioRender/MaskTIFF.swift"
  - id: checks
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/TestManual.md?plain=1#L330-L357"
    title: "docs/TestManual.md lines 330–357"
  - id: tests
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Tests/FolioRenderTests/TonalToolsTests.swift"
    title: "Tests/FolioRenderTests/TonalToolsTests.swift"
  - id: skytests
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Tests/FolioRenderTests/SkyMaskTests.swift"
    title: "Tests/FolioRenderTests/SkyMaskTests.swift"
  - id: lumtests
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Tests/FolioRenderTests/LuminosityMaskTests.swift"
    title: "Tests/FolioRenderTests/LuminosityMaskTests.swift"
  - id: cache
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/FolioRender/MaskCache.swift"
    title: "Sources/FolioRender/MaskCache.swift"
  - id: status
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/README.md?plain=1#L156-L184"
    title: "README.md lines 156–184"
---

Open **Develop › Local Adjustments** to limit a change to part of a photo. The gradient, subject and brush masks are joined by luminosity masks since 0.10.0 and by **Select Sky** since [0.11.0](../reference/status.md). The settings live in the photo’s `DevelopSettings`, so [undo, presets and sidecars](development.md) carry them.[^manual][^guide]

# What a selection measures

`DevelopPipeline.finish` keeps two frames after the global color table and before any local edit. `color` is the graded photo. `base` adds the global black-and-white mix. Every mask reads these frames, so one local adjustment never shifts the selection of the next.[^graph][^guide]

| Source | Reads |
| --- | --- |
| Luminance, edges, texture | `base`, including the global mix [^selection] |
| Luminance before B&W, color channels, saturation, vibrance, hue | `color`, so a hue can still be picked in a monochrome photo [^selection][^guide] |

**Lights**, **Darks** and **Midtones** take a level from 1 to 5. With L as the encoded luminance and n = 2^(level − 1), Lights is Lⁿ and Darks is (1 − L)ⁿ. Midtones is what both leave over, so it widens as the level rises. **Zone** and **Range** select around a center or between two limits instead.[^guide][^graph][^lumtests]

# Combining masks

A mask can intersect, add, subtract or take the difference with one **earlier** mask in the list. The renderer goes through the list once, so links cannot form a circle. Hiding a mask with the eye turns off its adjustment and keeps its selection available to later masks.[^graph][^tools][^guide]

Example: to brighten only the light part of a face, add a Subject mask, hide it with the eye, add a Lights mask and intersect it with the first.[^manual]

# How Folio finds the sky

1. `DevelopModel.selectSky` asks `SkyMask` through [picture work](../architecture/picture-work.md) before it adds a mask. If no sky is found, Folio says so and leaves the photo unedited.[^model][^sky]
2. `SkyMask` decodes the photo with neutral settings at up to 1536 pixels, so exposure or a monochrome mix cannot move the selection. Vision first rules out likely indoor scenes. A bundled Core ML model then predicts the mask, and Core Image fits it to the edges of the photo.[^sky][^guide]
3. One sky detection runs at a time. `MaskCache` keeps the last twelve results in memory, keyed by path, size and modification time. “No sky” is kept too, a failed search is not. Subject masks have a cache of their own with the same rules. The catalog stores only the settings, so a pasted sky mask is detected again on each photo.[^sky][^cache][^guide]

Detection needs no network. The model travels in `Folio_FolioRender.bundle`. A manually assembled app needs that bundle in `Contents/Resources`, a standalone CLI beside the executable.[^guide][^sky]

# Why a mask has no effect

| Observation | Cause |
| --- | --- |
| A sky mask does nothing, even inverted | No sky was detected in this photo. An absent selection stays empty. [^graph][^sky][^skytests] |
| A mask linked to a sky or subject mask does nothing | The earlier mask found nothing here, so the combination is skipped. [^graph] |
| “Sky selection unavailable” or a failed render | The model bundle is missing or the model failed. This is an error, not an empty result. [^sky][^guide] |
| An older version shows a different picture | Versions before 0.10.0 may ignore or misread the newer masks and mixes. Version 0.10.1 can read a sky mask as a gradient. Open photos with sky masks in 0.11.0 or later. [^manual][^status] |

# Black and white

The global mixer and a mask’s **Local Black & White** store the same `Monochrome` settings. The eight color corrections come first, then the channel weights, which always total 100%. Strength moves between the neutral mix and the current one, and brightness follows as a separate gain. Split toning leaves pure black and white untouched.[^tools][^guide]

**Use Source Color** starts a local adjustment from `color` instead of the monochrome result. That brings color back inside the selection.[^graph][^manual]

# Previews that stay out of the export

The grayscale and magenta overlay views belong to the Develop session. The [export](export.md) always shows the adjusted photo. **Save Mask as TIFF…** writes the selection itself as one 16-bit gray channel with the photo’s crop and rotation.[^guide][^tiff][^manual]

Brush opacity limits a whole stroke, flow builds up within it and hardness sets the solid part of the tip.[^guide][^brush]

ENT-17 through ENT-23 cover these tools by hand. For the automated part, run the suites below.[^checks][^tests][^skytests]

```bash
swift test --disable-automatic-resolution --filter 'LuminosityMaskTests|TonalToolsTests|SkyMaskTests'
```

[^manual]: [docs/Manual.md lines 297–474](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/Manual.md?plain=1#L297-L474)
[^guide]: [docs/DeveloperGuide.md lines 647–705](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/DeveloperGuide.md?plain=1#L647-L705)
[^graph]: [Sources/FolioRender/DevelopPipeline.swift](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/FolioRender/DevelopPipeline.swift)
[^selection]: [Sources/FolioRender/Selection.swift](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/FolioRender/Selection.swift)
[^sky]: [Sources/FolioRender/SkyMask.swift](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/FolioRender/SkyMask.swift)
[^tools]: [Sources/FolioCore/TonalTools.swift](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/FolioCore/TonalTools.swift)
[^model]: [Sources/Folio/DevelopModel.swift lines 191–217](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/Folio/DevelopModel.swift#L191-L217)
[^brush]: [Sources/FolioRender/BrushMask.swift](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/FolioRender/BrushMask.swift)
[^tiff]: [Sources/FolioRender/MaskTIFF.swift](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/FolioRender/MaskTIFF.swift)
[^checks]: [docs/TestManual.md lines 330–357](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/TestManual.md?plain=1#L330-L357)
[^tests]: [Tests/FolioRenderTests/TonalToolsTests.swift](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Tests/FolioRenderTests/TonalToolsTests.swift)
[^skytests]: [Tests/FolioRenderTests/SkyMaskTests.swift](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Tests/FolioRenderTests/SkyMaskTests.swift)
[^lumtests]: [Tests/FolioRenderTests/LuminosityMaskTests.swift](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Tests/FolioRenderTests/LuminosityMaskTests.swift)
[^cache]: [Sources/FolioRender/MaskCache.swift](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/FolioRender/MaskCache.swift)
[^status]: [README.md lines 156–184](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/README.md?plain=1#L156-L184)
