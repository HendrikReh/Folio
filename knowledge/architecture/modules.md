---
type: Architecture
title: "Where a change belongs"
description: "Find the SwiftPM target that owns a feature and see how import and rendering share DNG checks."
resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Package.swift"
tags: [swiftpm, architecture, swift, macos, grdb]
generated: { by: "codex/gpt-6", at: "2026-12-16T18:28:28Z" }
sources:
  - id: package
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Package.swift"
    title: "Package.swift"
  - id: guide
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/DeveloperGuide.md?plain=1#L102-L140"
    title: "docs/DeveloperGuide.md lines 102–140"
  - id: rules
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/AGENTS.md"
    title: "AGENTS.md"
  - id: importer
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioImport/Importer.swift"
    title: "Sources/FolioImport/Importer.swift"
  - id: engine
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioRender/RenderEngine.swift"
    title: "Sources/FolioRender/RenderEngine.swift"
  - id: localization
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioCore/Localization.swift"
    title: "Sources/FolioCore/Localization.swift"
  - id: reading
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/DeveloperGuide.md?plain=1#L361-L386"
    title: "docs/DeveloperGuide.md lines 361–386"
  - id: input
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioRender/DNGInput.swift"
    title: "Sources/FolioRender/DNGInput.swift"
---

Folio has two executables and four shared libraries. A useful way to place a change is to ask what it needs to know. A renderer can develop a file without opening a catalog. A query can find photos without decoding pixels. The two meet in `FolioImport` and the executables.[^package][^guide]

# Ownership

| Target | Responsibility | Start here |
| --- | --- | --- |
| `FolioCore` | Common value types, file formats, localization, preview paths and [picture work](picture-work.md) | `DevelopSettings`, `PreviewStore`, `L10n` [^guide] |
| `FolioCatalog` | GRDB records, migrations and SQL read models | [Catalog storage](../catalog/storage.md) and [filters](../catalog/filters.md) [^guide] |
| `FolioRender` | Core Image graph, RAW input and [linear DNG](../reference/dng.md) | `DNGInput`, `DevelopPipeline`, `RenderEngine` [^guide][^reading] |
| `FolioImport` | Connect the database to file operations | `Importer`, `EditRenderer`, `Exporter`, `SidecarWriter` [^guide] |
| `Folio` | SwiftUI scenes, AppKit grid and loupe, command dispatch | [Library window](library-window.md) [^rules] |
| `folio-cli` | ArgumentParser commands over shared operations | [CLI reference](../reference/cli.md) [^package][^rules] |

`DNGInput` lives in `FolioRender` so `ImageReader` in `FolioImport` and `RenderSource` in `FolioRender` share the same primary-image checks. Start there when a DNG imports from a thumbnail but fails at full resolution.[^package][^reading][^input]

# Examples

For a new [import](../workflows/import.md) field, inspect `ImageReader`, follow the value into `Importer.save`, then change persistence and queries in the catalog target. A change to pixels belongs in the [develop pipeline](../workflows/development.md). Keep the render and catalog targets independent.[^importer][^engine][^package]

For a visible message, use `L10n.text("Ordner", en: "Folders")` at the call site and `L10n.locale` for dates and numbers. This also applies to errors and CLI output. See [language and release checks](../playbooks/testing.md).[^localization][^rules]

[^package]: [Package.swift](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Package.swift)
[^guide]: [docs/DeveloperGuide.md lines 102–140](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/DeveloperGuide.md?plain=1#L102-L140)
[^rules]: [AGENTS.md](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/AGENTS.md)
[^importer]: [Sources/FolioImport/Importer.swift](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioImport/Importer.swift)
[^engine]: [Sources/FolioRender/RenderEngine.swift](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioRender/RenderEngine.swift)
[^localization]: [Sources/FolioCore/Localization.swift](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioCore/Localization.swift)
[^reading]: [docs/DeveloperGuide.md lines 361–386](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/DeveloperGuide.md?plain=1#L361-L386)
[^input]: [Sources/FolioRender/DNGInput.swift](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioRender/DNGInput.swift)
