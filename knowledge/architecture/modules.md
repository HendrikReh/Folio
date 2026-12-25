---
type: Architecture
title: "Where a change belongs"
description: "Find the SwiftPM target that owns a feature and see how import and rendering share DNG checks."
resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Package.swift"
tags: [swiftpm, architecture, swift, macos, grdb]
generated: { by: "claude-code/claude-opus-5-6", at: "2026-12-25T13:32:33Z" }
sources:
  - id: package
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Package.swift"
    title: "Package.swift"
  - id: guide
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/DeveloperGuide.md?plain=1#L99-L139"
    title: "docs/DeveloperGuide.md lines 99–139"
  - id: rules
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/AGENTS.md"
    title: "AGENTS.md"
  - id: importer
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioImport/Importer.swift"
    title: "Sources/FolioImport/Importer.swift"
  - id: engine
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioRender/RenderEngine.swift"
    title: "Sources/FolioRender/RenderEngine.swift"
  - id: localization
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioCore/Localization.swift"
    title: "Sources/FolioCore/Localization.swift"
  - id: reading
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/DeveloperGuide.md?plain=1#L434-L493"
    title: "docs/DeveloperGuide.md lines 434–493"
  - id: input
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioRender/DNGInput.swift"
    title: "Sources/FolioRender/DNGInput.swift"
  - id: guide-sky
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/DeveloperGuide.md?plain=1#L704-L724"
    title: "docs/DeveloperGuide.md lines 704–724"
  - id: commit
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/DeveloperGuide.md?plain=1#L1085-L1102"
    title: "docs/DeveloperGuide.md lines 1085–1102"
---

Folio has two executables and four shared libraries. A useful way to place a change is to ask what it needs to know. A renderer can develop a file without opening a catalog. A query can find photos without decoding pixels. The two meet in `FolioImport` and the executables.[^package][^guide]

# Ownership

| Target | Responsibility | Start here |
| --- | --- | --- |
| `FolioCore` | Common value types, file formats, localization, preview paths and [picture work](picture-work.md) | `DevelopSettings`, `PreviewStore`, `VolumeLocator`, `L10n` [^guide] |
| `FolioCatalog` | GRDB records, migrations and SQL read models | [Catalog storage](../catalog/storage.md), [filters](../catalog/filters.md) and the [list shared by all catalogs](../catalog/switching.md) [^guide] |
| `FolioRender` | Core Image graph, [masks](../workflows/masks.md), RAW input and [linear DNG](../reference/dng.md) | `DNGInput`, `DevelopPipeline`, `RenderEngine`, `MaskCache` [^guide][^reading] |
| `FolioImport` | Connect the database to file operations | `Importer`, `EditRenderer`, `Exporter`, `SidecarWriter`, `ResultStacker`, `EditedCopyTracker`, `BatchResult` [^guide] |
| `Folio` | SwiftUI scenes, AppKit grid and loupe, menus and command dispatch | [Library window](library-window.md) [^guide][^rules] |
| `folio-cli` | ArgumentParser commands over shared operations | [CLI reference](../reference/cli.md) [^package][^rules] |

`FolioRender` is the only target with a resource. The sky model ships in `Folio_FolioRender.bundle`, which a packaged app or a standalone CLI has to bring along.[^package][^guide-sky]

Before each build of the app, the plugin `BuildCommit` writes the Git commit into a generated file for the [About window](../reference/status.md). It changes that file only when the commit or its state changed.[^package][^commit]

`DNGInput` lives in `FolioRender` so `ImageReader` in `FolioImport` and `RenderSource` in `FolioRender` share the same primary-image checks. Start there when a DNG imports from a thumbnail but fails at full resolution.[^package][^reading][^input]

# Examples

For a new [import](../workflows/import.md) field, inspect `ImageReader`, follow the value into `Importer.save`, then change persistence and queries in the catalog target. A change to pixels belongs in the [develop pipeline](../workflows/development.md). Keep the render and catalog targets independent.[^importer][^engine][^package]

For a visible message, use `L10n.text("Ordner", en: "Folders")` at the call site and `L10n.locale` for dates and numbers. This also applies to errors and CLI output. See [language and release checks](../playbooks/testing.md).[^localization][^rules]

[^package]: [Package.swift](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Package.swift)
[^guide]: [docs/DeveloperGuide.md lines 99–139](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/DeveloperGuide.md?plain=1#L99-L139)
[^rules]: [AGENTS.md](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/AGENTS.md)
[^importer]: [Sources/FolioImport/Importer.swift](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioImport/Importer.swift)
[^engine]: [Sources/FolioRender/RenderEngine.swift](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioRender/RenderEngine.swift)
[^localization]: [Sources/FolioCore/Localization.swift](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioCore/Localization.swift)
[^reading]: [docs/DeveloperGuide.md lines 434–493](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/DeveloperGuide.md?plain=1#L434-L493)
[^input]: [Sources/FolioRender/DNGInput.swift](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioRender/DNGInput.swift)
[^guide-sky]: [docs/DeveloperGuide.md lines 704–724](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/DeveloperGuide.md?plain=1#L704-L724)
[^commit]: [docs/DeveloperGuide.md lines 1085–1102](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/DeveloperGuide.md?plain=1#L1085-L1102)
