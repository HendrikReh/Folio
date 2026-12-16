---
type: Data model
title: "Catalog package and photo identity"
description: "Distinguish a file’s location, an asset’s database ID and the UUID used for previews and CLI lookup."
tags: [sqlite, grdb, schema, migrations, volumes]
generated: { by: "codex/gpt-6", at: "2026-12-16T15:54:53Z" }
sources:
  - id: schema
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioCatalog/Catalog.swift"
    title: "Sources/FolioCatalog/Catalog.swift"
  - id: paths
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioCore/VolumeLocator.swift"
    title: "Sources/FolioCore/VolumeLocator.swift"
  - id: reader
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioCatalog/Queries.swift"
    title: "Sources/FolioCatalog/Queries.swift"
  - id: guide
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/DeveloperGuide.md?plain=1#L144-L224"
    title: "docs/DeveloperGuide.md lines 144–224"
  - id: lookup
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioCatalog/AssetLookup.swift"
    title: "Sources/FolioCatalog/AssetLookup.swift"
  - id: preview
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioCore/PreviewStore.swift"
    title: "Sources/FolioCore/PreviewStore.swift"
  - id: agent
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/AGENTS.md"
    title: "AGENTS.md"
---

The default catalog at `~/Pictures/Folio/Folio.folio` is a package containing `catalog.sqlite` and [preview files](../workflows/previews.md). The database stores references to originals. `VolumeLocator` resolves the stored volume UUID against mounted volumes and appends the relative path. The mount point can change. A missing volume prevents resolution.[^schema][^paths][^guide]

# Schema

| Record | Identity and relationship |
| --- | --- |
| `volume` | Unique volume UUID, display name and last seen time. [^schema] |
| `folder` | A path relative to the root, unique within a volume. [^schema] |
| `file` | A filename within its folder, size, modification time and partial hash for [duplicate candidates](../workflows/cleanup.md). [^schema] |
| `asset` | A unique file reference, integer ID for joins, distinct UUID for [CLI lookup](../reference/cli.md) and preview paths, capture time, dimensions, orientation, rating and flag. [^schema][^lookup][^preview] |
| `exif` | At most one row per asset, keyed by `assetId`, with camera, lens, exposure and GPS fields. [^schema] |

The chain `volume → folder → file → asset → exif` cascades on deletion. Resolving a bare filename can yield several assets across folders. Do not substitute a volume UUID for an asset UUID.[^schema][^lookup]

# Changing storage

Add a migration after the existing steps. The development schema reaches `v15-sidecar-regions`. Opening an already migrated database with outstanding steps creates a [pre-migration backup](../workflows/backups.md) before applying them.[^schema][^agent]

`Records.swift` defines persistence. `Queries.swift` defines read models. Keep `GridPhoto.columns` and positional `init(row:)` aligned when changing a grid field. These rows feed the [window snapshot](../architecture/library-window.md) after writes.[^reader][^guide]

[^schema]: [Sources/FolioCatalog/Catalog.swift](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioCatalog/Catalog.swift)
[^paths]: [Sources/FolioCore/VolumeLocator.swift](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioCore/VolumeLocator.swift)
[^reader]: [Sources/FolioCatalog/Queries.swift](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioCatalog/Queries.swift)
[^guide]: [docs/DeveloperGuide.md lines 144–224](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/DeveloperGuide.md?plain=1#L144-L224)
[^lookup]: [Sources/FolioCatalog/AssetLookup.swift](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioCatalog/AssetLookup.swift)
[^preview]: [Sources/FolioCore/PreviewStore.swift](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioCore/PreviewStore.swift)
[^agent]: [AGENTS.md](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/AGENTS.md)
