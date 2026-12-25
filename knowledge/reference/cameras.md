---
type: Reference
title: "Camera formats and orientation"
description: "Tell extension recognition apart from tested RAW decoding, orientation recovery and embedded preview quality."
tags: [raw, cr2, cr3, arw, orientation, imageio, dng, tiff]
generated: { by: "codex/gpt-6", at: "2026-12-16T18:28:28Z" }
sources:
  - id: formats
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioCore/SupportedFormats.swift"
    title: "Sources/FolioCore/SupportedFormats.swift"
  - id: orientation
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioRender/CameraOrientation.swift"
    title: "Sources/FolioRender/CameraOrientation.swift"
  - id: renderer
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioImport/PreviewRenderer.swift"
    title: "Sources/FolioImport/PreviewRenderer.swift"
  - id: raw
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioRender/RenderSource.swift"
    title: "Sources/FolioRender/RenderSource.swift"
  - id: manual
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/TestManual.md?plain=1#L541-L575"
    title: "docs/TestManual.md lines 541–575"
  - id: status
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/README.md"
    title: "README.md"
  - id: tests
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Tests/FolioImportTests/RawSampleTests.swift"
    title: "Tests/FolioImportTests/RawSampleTests.swift"
  - id: input
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioRender/DNGInput.swift"
    title: "Sources/FolioRender/DNGInput.swift"
---

[Import](../workflows/import.md) recognizes RAW extensions `arw`, `cr2`, `cr3`, `dng`, `nef`, `orf`, `raf` and `rw2`, plus `heic`, `jpeg`, `jpg`, `png`, `tif` and `tiff`. It lowercases the extension. Recognition alone says little about a specific camera’s decoding or orientation.[^formats][^manual]

For `.tif` and `.tiff`, check the first TIFF directory for `DNGVersion`. A [DNG with a TIFF suffix](dng.md) takes the RAW path for decoding and can carry Canon’s orientation notes. Ordinary TIFFs still use the raster path. A thumbnail alone cannot prove that the RAW pixels are present.[^input][^raw][^orientation]

# Portraits and proportions

* A Canon with auto-rotation disabled may label a portrait upright. For CR2 and associated DNGs, `CameraOrientation` consults Canon’s camera information when the normal orientation is missing or 1. DNG maker notes may survive in `DNGPrivateData`. The fallback excludes CR3 and JPEG.[^orientation]
* The ImageIO path applies `upright` and the RAW path sets the decoder orientation. Compare grid, loupe, Develop and [export](../workflows/export.md) to spot a missing correction.[^orientation][^raw][^tests]
* A Sony ARW sample contained a squeezed 16:9 preview for a 3:2 frame. `PreviewRenderer.fitted` tries another decode if embedded dimensions are below 80% of the wanted long edge or the proportions disagree.[^renderer][^manual]

# Evidence for a new camera

The README reports development checks with four RAWs from the EOS-1D X, 5D Mark III and ILCE-7M2 and four PureRAW 4 DNGs. It records gaps for the EOS-1D X Mark II and CR3. These are documented sample results, with no guarantee for another body or firmware.[^status]

In a [test catalog](../playbooks/setup.md), try bright and dark scenes in both orientations. For Canon, include left and right portraits with auto-rotation off. Inspect thumbnails, a full [preview](../workflows/previews.md) at 100%, as-shot white balance and exported dimensions. Compare any [DNG](dng.md) derived from the same original.[^manual][^tests]

[^formats]: [Sources/FolioCore/SupportedFormats.swift](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioCore/SupportedFormats.swift)
[^orientation]: [Sources/FolioRender/CameraOrientation.swift](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioRender/CameraOrientation.swift)
[^renderer]: [Sources/FolioImport/PreviewRenderer.swift](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioImport/PreviewRenderer.swift)
[^raw]: [Sources/FolioRender/RenderSource.swift](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioRender/RenderSource.swift)
[^manual]: [docs/TestManual.md lines 541–575](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/TestManual.md?plain=1#L541-L575)
[^status]: [README.md](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/README.md)
[^tests]: [Tests/FolioImportTests/RawSampleTests.swift](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Tests/FolioImportTests/RawSampleTests.swift)
[^input]: [Sources/FolioRender/DNGInput.swift](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioRender/DNGInput.swift)
