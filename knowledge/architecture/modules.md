---
type: Architecture
title: "Where a change belongs"
description: "Find the SwiftPM target that owns a feature and see how import and rendering share DNG checks."
resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Package.swift"
tags: [swiftpm, architecture, swift, macos, grdb]
generated: { by: "claude-code/claude-opus-5-6", at: "2026-12-29T17:30:00Z" }
sources:
  - id: package
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Package.swift"
    title: "Package.swift"
  - id: guide
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L99-L139"
    title: "docs/DeveloperGuide.md lines 99–139"
  - id: rules
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/AGENTS.md"
    title: "AGENTS.md"
  - id: importer
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/Importer.swift"
    title: "Sources/FolioImport/Importer.swift"
  - id: engine
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioRender/RenderEngine.swift"
    title: "Sources/FolioRender/RenderEngine.swift"
  - id: localization
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCore/Localization.swift"
    title: "Sources/FolioCore/Localization.swift"
  - id: reading
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L577-L636"
    title: "docs/DeveloperGuide.md lines 577–636"
  - id: input
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioRender/DNGInput.swift"
    title: "Sources/FolioRender/DNGInput.swift"
  - id: guide-sky
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L850-L870"
    title: "docs/DeveloperGuide.md lines 850–870"
  - id: commit
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L1281-L1298"
    title: "docs/DeveloperGuide.md lines 1281–1298"
  - id: checker
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/OriginalChecker.swift"
    title: "Sources/FolioImport/OriginalChecker.swift"
---

Folio has two executables and four shared libraries. A useful way to place a change is to ask what it needs to know. A renderer can develop a file without opening a catalog. A query can find photos without decoding pixels. The two meet in `FolioImport` and the executables.[^package][^guide]

# Ownership

| Target | Responsibility | Start here |
| --- | --- | --- |
| `FolioCore` | Common value types, file formats, localization, preview paths and [picture work](picture-work.md) | `DevelopSettings`, `PreviewStore`, `VolumeLocator`, `L10n` [^guide] |
| `FolioCatalog` | GRDB records, migrations and SQL read models | [Catalog storage](../catalog/storage.md), [filters](../catalog/filters.md) and the [list shared by all catalogs](../catalog/switching.md) [^guide] |
| `FolioRender` | Core Image graph, [masks](../workflows/masks.md), RAW input and [linear DNG](../reference/dng.md) | `DNGInput`, `DevelopPipeline`, `RenderEngine`, `MaskCache`, `OriginalCheck` [^guide][^reading] |
| `FolioImport` | Connect the database to file operations | `Importer`, `ImportCandidates`, `PhotoCopier`, `OriginalChecker`, `EditRenderer`, `Exporter`, `SidecarWriter`, `ResultStacker`, `EditedCopyTracker`, `BatchResult` [^guide] |
| `Folio` | SwiftUI scenes, AppKit grid and loupe, menus and command dispatch | [Library window](library-window.md) [^guide][^rules] |
| `folio-cli` | ArgumentParser commands over shared operations | [CLI reference](../reference/cli.md) [^package][^rules] |

`FolioRender` is the only target with a resource. The sky model ships in `Folio_FolioRender.bundle`, which a packaged app or a standalone CLI has to bring along.[^package][^guide-sky]

Before each build of the app, the plugin `BuildCommit` writes the Git commit into a generated file for the [About window](../reference/status.md). It changes that file only when the commit or its state changed.[^package][^commit]

`DNGInput` lives in `FolioRender` so `ImageReader` in `FolioImport` and `RenderSource` in `FolioRender` share the same primary-image checks. Start there when a DNG imports from a thumbnail but fails at full resolution.[^package][^reading][^input]

# Examples

For a new [import](../workflows/import.md) field, inspect `ImageReader`, follow the value into `Importer.save`, then change persistence and queries in the catalog target. A change to pixels belongs in the [develop pipeline](../workflows/development.md). Keep the render and catalog targets independent. The [check for damage](../workflows/cleanup.md) shows the split: `OriginalCheck` in `FolioRender` reads a file, `OriginalChecker` in `FolioImport` writes the result into the catalog.[^importer][^engine][^checker][^package]

For a visible message, use `L10n.text("Ordner", en: "Folders")` at the call site and `L10n.locale` for dates and numbers. This also applies to errors and CLI output. See [language and release checks](../playbooks/testing.md).[^localization][^rules]

[^package]: [Package.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Package.swift)
[^guide]: [docs/DeveloperGuide.md lines 99–139](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L99-L139)
[^rules]: [AGENTS.md](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/AGENTS.md)
[^importer]: [Sources/FolioImport/Importer.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/Importer.swift)
[^engine]: [Sources/FolioRender/RenderEngine.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioRender/RenderEngine.swift)
[^localization]: [Sources/FolioCore/Localization.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCore/Localization.swift)
[^reading]: [docs/DeveloperGuide.md lines 577–636](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L577-L636)
[^input]: [Sources/FolioRender/DNGInput.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioRender/DNGInput.swift)
[^guide-sky]: [docs/DeveloperGuide.md lines 850–870](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L850-L870)
[^commit]: [docs/DeveloperGuide.md lines 1281–1298](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L1281-L1298)
[^checker]: [Sources/FolioImport/OriginalChecker.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/OriginalChecker.swift)
