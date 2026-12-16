---
type: Workflow
title: "Non-destructive development"
description: "Follow a control change through settings, image rendering, undo and preview regeneration."
tags: [core-image, settings, masks, edits, crop]
generated: { by: "codex/gpt-6", at: "2026-12-16T15:54:53Z" }
sources:
  - id: model
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/Folio/DevelopModel.swift"
    title: "Sources/Folio/DevelopModel.swift"
  - id: settings
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioCore/DevelopSettings.swift"
    title: "Sources/FolioCore/DevelopSettings.swift"
  - id: edit
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioCatalog/Develop.swift"
    title: "Sources/FolioCatalog/Develop.swift"
  - id: renderer
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioImport/EditRenderer.swift"
    title: "Sources/FolioImport/EditRenderer.swift"
  - id: graph
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioRender/DevelopPipeline.swift"
    title: "Sources/FolioRender/DevelopPipeline.swift"
  - id: guide
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/DeveloperGuide.md?plain=1#L422-L459"
    title: "docs/DeveloperGuide.md lines 422–459"
  - id: brush
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioRender/BrushMask.swift"
    title: "Sources/FolioRender/BrushMask.swift"
  - id: checks
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/TestManual.md?plain=1#L275-L294"
    title: "docs/TestManual.md lines 275–294"
---

Press `D` to open Develop. A drag can call `DevelopModel.change` many times for fast drafts. `commit` saves the change as one undo step. The catalog stores versioned `DevelopSettings` JSON per edited asset. Default values can be absent, so new fields need decoding defaults for old edits and [sidecars](sidecars.md).[^checks][^model][^settings][^edit]

# Rendering order

1. Decode the original or [smart preview](previews.md). RAW decoding can apply white balance, exposure and noise reduction inside `CIRAWFilter`. Raster input and some [linear DNG](../reference/dng.md) files use later filters.[^guide][^graph]
2. Adjust highlights and shadows. A cached color cube combines whites, blacks, contrast, curves, HSL, vibrance and saturation. Apply local masks, then sharpen.[^guide][^graph]
3. Turn, straighten and crop. Geometry uses the scaled source frame so a rounded-up decoder dimension cannot add a pixel to the requested [export](export.md) size.[^guide][^graph]

# What moves with the photo?

A brush stroke records points on the upright image before crop and turns. `Crop.sourcePoint` maps a displayed point back to that space. Option erases. ENT-14 through ENT-16 check painting, stroke undo and alignment after a crop. Pasting settings keeps the receiving photo’s geometry, and presets omit the crop.[^settings][^brush][^checks][^edit]

# Why the grid can lag

A difference between `updatedAt` and `renderedAt` marks pending work. `EditRenderer` makes a thumbnail and standard preview from one render and discards the obsolete full preview. A reset first records neutral settings so the worker can restore the original appearance. `markRendered` removes the neutral row once its timestamps agree.[^edit][^renderer]

An offline volume with no stand-in leaves the job pending. A missing file on a mounted volume without a stand-in or a render error counts as failed and advances the job. Inspect the error before expecting a retry. For hangs, check the [picture work queues](../architecture/picture-work.md).[^renderer]

[^model]: [Sources/Folio/DevelopModel.swift](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/Folio/DevelopModel.swift)
[^settings]: [Sources/FolioCore/DevelopSettings.swift](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioCore/DevelopSettings.swift)
[^edit]: [Sources/FolioCatalog/Develop.swift](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioCatalog/Develop.swift)
[^renderer]: [Sources/FolioImport/EditRenderer.swift](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioImport/EditRenderer.swift)
[^graph]: [Sources/FolioRender/DevelopPipeline.swift](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioRender/DevelopPipeline.swift)
[^guide]: [docs/DeveloperGuide.md lines 422–459](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/DeveloperGuide.md?plain=1#L422-L459)
[^brush]: [Sources/FolioRender/BrushMask.swift](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioRender/BrushMask.swift)
[^checks]: [docs/TestManual.md lines 275–294](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/TestManual.md?plain=1#L275-L294)
