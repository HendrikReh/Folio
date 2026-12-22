---
type: Workflow
title: "Non-destructive development"
description: "Follow a control change through settings, image rendering, undo and preview regeneration."
tags: [core-image, settings, masks, edits, crop, raw, scaling]
generated: { by: "claude-code/claude-opus-5-6", at: "2026-12-22T16:18:14Z" }
sources:
  - id: model
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/Folio/DevelopModel.swift"
    title: "Sources/Folio/DevelopModel.swift"
  - id: settings
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioCore/DevelopSettings.swift"
    title: "Sources/FolioCore/DevelopSettings.swift"
  - id: edit
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioCatalog/Develop.swift"
    title: "Sources/FolioCatalog/Develop.swift"
  - id: renderer
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioImport/EditRenderer.swift"
    title: "Sources/FolioImport/EditRenderer.swift"
  - id: graph
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioRender/DevelopPipeline.swift"
    title: "Sources/FolioRender/DevelopPipeline.swift"
  - id: guide
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/DeveloperGuide.md?plain=1#L565-L603"
    title: "docs/DeveloperGuide.md lines 565–603"
  - id: brush
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioRender/BrushMask.swift"
    title: "Sources/FolioRender/BrushMask.swift"
  - id: checks
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/TestManual.md?plain=1#L325-L351"
    title: "docs/TestManual.md lines 325–351"
  - id: reading
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/DeveloperGuide.md?plain=1#L376-L435"
    title: "docs/DeveloperGuide.md lines 376–435"
  - id: fixture
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Tests/Fixtures/DNG/README.md"
    title: "Tests/Fixtures/DNG/README.md"
  - id: tiny
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Tests/FolioImportTests/DNGRegressionTests.swift#L438-L461"
    title: "Tests/FolioImportTests/DNGRegressionTests.swift lines 438–461"
  - id: plan
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/TestManual.md?plain=1#L391-L392"
    title: "docs/TestManual.md lines 391–392"
  - id: sections
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/Folio/DevelopSection.swift"
    title: "Sources/Folio/DevelopSection.swift"
---

Press `D` to open Develop. A drag can call `DevelopModel.change` many times for fast drafts. `commit` saves the change as one undo step. A double-click resets one slider, and the arrow in a section heading resets only that section.[^checks][^sections] The catalog stores versioned `DevelopSettings` JSON per edited asset. Default values can be absent, so new fields need decoding defaults for old edits and [sidecars](sidecars.md).[^checks][^model][^settings][^edit]

# Rendering order

1. Decode the original or [smart preview](previews.md). RAW decoding can apply white balance, exposure and noise reduction inside `CIRAWFilter`. Raster input and some [linear DNG](../reference/dng.md) files use later filters. When a linear DNG is reduced, Folio resamples the whole frame here, which avoids dark edges.[^guide][^graph]
2. Adjust highlights and shadows. A cached color cube combines whites, blacks, contrast, curves, HSL, vibrance and saturation. The global [black-and-white mix](masks.md) follows, then the [local masks](masks.md), then sharpening.[^guide][^graph]
3. Turn, straighten and crop. Geometry uses the scaled source frame so a rounded-up decoder dimension cannot add a pixel to the requested [export](export.md) size.[^guide][^graph]

# Why a tiny RAW export needs two scaling steps

The RAW decoder stops at 1% of the source size. For a 6144-pixel long edge, a 32-pixel target falls below that limit. `DevelopPipeline` scales the entire decoded frame the rest of the way before masks, rotation and crop. Trimming the larger image to 32 pixels would lose the corners.[^graph][^reading][^fixture]

The [DNG regression suite](../playbooks/testing.md) checks both the output size and corner colors at 32, 61, 62 and 64 pixels, first upright and then with a quarter turn. EXP-11 checks all four corners through the CLI.[^tiny][^plan]

# What moves with the photo?

A brush stroke records points on the upright image before crop and turns. `Crop.sourcePoint` maps a displayed point back to that space. Option erases. ENT-14 through ENT-16 check painting, stroke undo and alignment after a crop. Pasting settings keeps the receiving photo’s geometry, and presets omit the crop.[^settings][^brush][^checks][^edit]

# Why the grid can lag

A difference between `updatedAt` and `renderedAt` marks pending work. `EditRenderer` makes a thumbnail and standard preview from one render and discards the obsolete full preview. A reset first records neutral settings so the worker can restore the original appearance. `markRendered` removes the neutral row once its timestamps agree.[^edit][^renderer]

An offline volume with no stand-in leaves the job pending. A missing file on a mounted volume without a stand-in or a render error counts as failed and advances the job. Inspect the error before expecting a retry. For hangs, check the [picture work queues](../architecture/picture-work.md).[^renderer]

[^model]: [Sources/Folio/DevelopModel.swift](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/Folio/DevelopModel.swift)
[^settings]: [Sources/FolioCore/DevelopSettings.swift](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioCore/DevelopSettings.swift)
[^edit]: [Sources/FolioCatalog/Develop.swift](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioCatalog/Develop.swift)
[^renderer]: [Sources/FolioImport/EditRenderer.swift](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioImport/EditRenderer.swift)
[^graph]: [Sources/FolioRender/DevelopPipeline.swift](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioRender/DevelopPipeline.swift)
[^guide]: [docs/DeveloperGuide.md lines 565–603](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/DeveloperGuide.md?plain=1#L565-L603)
[^brush]: [Sources/FolioRender/BrushMask.swift](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioRender/BrushMask.swift)
[^checks]: [docs/TestManual.md lines 325–351](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/TestManual.md?plain=1#L325-L351)
[^reading]: [docs/DeveloperGuide.md lines 376–435](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/DeveloperGuide.md?plain=1#L376-L435)
[^fixture]: [Tests/Fixtures/DNG/README.md](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Tests/Fixtures/DNG/README.md)
[^tiny]: [Tests/FolioImportTests/DNGRegressionTests.swift lines 438–461](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Tests/FolioImportTests/DNGRegressionTests.swift#L438-L461)
[^plan]: [docs/TestManual.md lines 391–392](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/TestManual.md?plain=1#L391-L392)
[^sections]: [Sources/Folio/DevelopSection.swift](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/Folio/DevelopSection.swift)
