---
type: Architecture
title: "Where a change belongs"
description: "Find the SwiftPM target that owns a feature and the boundary where database and image work meet."
resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Package.swift"
tags: [swiftpm, architecture, swift, macos, grdb]
generated: { by: "codex/gpt-6", at: "2026-12-16T15:54:53Z" }
sources:
  - id: package
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Package.swift"
    title: "Package.swift"
  - id: guide
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/DeveloperGuide.md?plain=1#L102-L140"
    title: "docs/DeveloperGuide.md lines 102–140"
  - id: rules
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/AGENTS.md"
    title: "AGENTS.md"
  - id: importer
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioImport/Importer.swift"
    title: "Sources/FolioImport/Importer.swift"
  - id: engine
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioRender/RenderEngine.swift"
    title: "Sources/FolioRender/RenderEngine.swift"
  - id: localization
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioCore/Localization.swift"
    title: "Sources/FolioCore/Localization.swift"
---

Folio has two executables and four shared libraries. A useful way to place a change is to ask what it needs to know. A renderer can develop a file without opening a catalog. A query can find photos without decoding pixels. The two meet in `FolioImport` and the executables.[^package][^guide]

# Ownership

| Target | Responsibility | Start here |
| --- | --- | --- |
| `FolioCore` | Common value types, file formats, localization, preview paths and [picture work](picture-work.md) | `DevelopSettings`, `PreviewStore`, `L10n` [^guide] |
| `FolioCatalog` | GRDB records, migrations and SQL read models | [Catalog storage](../catalog/storage.md) and [filters](../catalog/filters.md) [^guide] |
| `FolioRender` | Core Image graph, RAW input and [linear DNG](../reference/dng.md) | `DevelopPipeline`, `RenderEngine` [^guide] |
| `FolioImport` | Connect the database to file operations | `Importer`, `EditRenderer`, `Exporter`, `SidecarWriter` [^guide] |
| `Folio` | SwiftUI scenes, AppKit grid and loupe, command dispatch | [Library window](library-window.md) [^rules] |
| `folio-cli` | ArgumentParser commands over shared operations | [CLI reference](../reference/cli.md) [^package][^rules] |

# Examples

For a new [import](../workflows/import.md) field, inspect `ImageReader`, follow the value into `Importer.save`, then change persistence and queries in the catalog target. A change to pixels belongs in the [develop pipeline](../workflows/development.md). Keep the render and catalog targets independent.[^importer][^engine][^package]

For a visible message, use `L10n.text("Ordner", en: "Folders")` at the call site and `L10n.locale` for dates and numbers. This also applies to errors and CLI output. See [language and release checks](../playbooks/testing.md).[^localization][^rules]

[^package]: [Package.swift](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Package.swift)
[^guide]: [docs/DeveloperGuide.md lines 102–140](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/DeveloperGuide.md?plain=1#L102-L140)
[^rules]: [AGENTS.md](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/AGENTS.md)
[^importer]: [Sources/FolioImport/Importer.swift](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioImport/Importer.swift)
[^engine]: [Sources/FolioRender/RenderEngine.swift](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioRender/RenderEngine.swift)
[^localization]: [Sources/FolioCore/Localization.swift](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioCore/Localization.swift)
