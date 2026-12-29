---
type: Data model
title: "Catalog package and photo identity"
description: "Trace photo identity from volume to asset and see which SQLite connections keep the catalog locked."
tags: [sqlite, grdb, schema, migrations, volumes, locking, snapshots]
generated: { by: "claude-code/claude-opus-5-6", at: "2026-12-29T17:30:00Z" }
sources:
  - id: schema
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/Catalog.swift"
    title: "Sources/FolioCatalog/Catalog.swift"
  - id: paths
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCore/VolumeLocator.swift"
    title: "Sources/FolioCore/VolumeLocator.swift"
  - id: reader
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/Queries.swift"
    title: "Sources/FolioCatalog/Queries.swift"
  - id: guide
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L141-L264"
    title: "docs/DeveloperGuide.md lines 141–264"
  - id: lookup
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/AssetLookup.swift"
    title: "Sources/FolioCatalog/AssetLookup.swift"
  - id: preview
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCore/PreviewStore.swift"
    title: "Sources/FolioCore/PreviewStore.swift"
  - id: agent
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/AGENTS.md"
    title: "AGENTS.md"
  - id: lock
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/CatalogRestore.swift#L7-L50"
    title: "Sources/FolioCatalog/CatalogRestore.swift lines 7–50"
  - id: lifetime
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioCatalogTests/BackupTests.swift#L224-L254"
    title: "Tests/FolioCatalogTests/BackupTests.swift lines 224–254"
  - id: pr8
    resource: "https://github.com/HendrikReh/Folio/pull/8"
    title: "PR #8 – release the catalog lock when the last SQLite connection closes"
  - id: groups
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/CollectionGroups.swift"
    title: "Sources/FolioCatalog/CollectionGroups.swift"
  - id: excluded
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/ExcludedFile.swift"
    title: "Sources/FolioCatalog/ExcludedFile.swift"
  - id: damage
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/Damage.swift"
    title: "Sources/FolioCatalog/Damage.swift"
---

A catalog, at first `~/Pictures/Folio/Folio.folio`, is a package containing `catalog.sqlite` and [preview files](../workflows/previews.md). The database stores references to originals. `VolumeLocator` resolves the stored volume UUID against mounted volumes and appends the relative path. The mount point can change. A missing volume prevents resolution. Folio can keep [several catalogs](switching.md).[^schema][^paths][^guide]

# Opening or making a catalog

| Call | What it does |
| --- | --- |
| `Catalog.init(url:)` | Opens the catalog or makes an empty one. It also takes an empty or foreign database for a new catalog. [^schema] |
| `Catalog.open(existing:)` | Checks first and never makes a catalog. Use it wherever a catalog has to be there. [^schema] |
| `Catalog.check` | Reads the list of applied migrations and changes nothing. It refuses a missing, foreign or damaged catalog. A staged backup passes. [^schema] |
| `Catalog.create(at:)` | Makes an empty catalog and refuses a name that is taken. [^schema] |

# Schema

| Record | Identity and relationship |
| --- | --- |
| `volume` | Unique volume UUID, display name and last seen time. [^schema] |
| `folder` | A path relative to the root, unique within a volume. [^schema] |
| `file` | A filename within its folder, size, modification time and partial hash for [duplicate candidates](../workflows/cleanup.md). `damage` names what a [check of the original](../workflows/cleanup.md) found and is empty for an intact or unchecked file. [^schema][^damage] |
| `excludedFile` | A photo [taken out of the catalog](../workflows/cleanup.md): folder, name, size, date and partial hash. It goes with its folder. [^excluded] |
| `asset` | A unique file reference, integer ID for joins, distinct UUID for [CLI lookup](../reference/cli.md) and preview paths, capture time, dimensions, orientation, rating, flag and color label. [^schema][^lookup][^preview] |
| `exif` | At most one row per asset, keyed by `assetId`, with camera, lens, exposure and GPS fields. [^schema] |
| `editedCopy` | One row per TIFF that Folio wrote for an [image editor](../workflows/editors.md), keyed by `assetId`. [^schema][^guide] |
| `collectionGroup` | A name and the group it is in. `collection.groupId` puts a collection into a [group](filters.md). [^groups][^guide] |

The chain `volume → folder → file → asset → exif` cascades on deletion. Resolving a bare filename can yield several assets across folders. Do not substitute a volume UUID for an asset UUID.[^schema][^lookup]

# What holds the catalog lock?

Folio and `folio-cli` can open the same package under shared locks on `.catalog.lock`. Installing a [backup](../workflows/backups.md) requires exclusive access, even within one process. Since [0.10.0](../reference/status.md), the last open SQLite connection for a Folio session keeps that session’s lock alive.[^schema][^lock][^guide]

| What is still open? | Can a restore acquire the exclusive lock? |
| --- | --- |
| The GRDB pool after its `Catalog` has gone out of scope | No. The writer holds a reference while the pool can open readers. [^schema][^lifetime] |
| A snapshot reader after `pool.close()` | No. The snapshot owns a separate SQLite connection. [^lifetime] |
| No connections, but the closed pool and snapshot objects still exist | Yes, if no other session holds the lock. Restore can start immediately. [^lifetime][^guide] |

`Catalog` keeps `access` alive while it constructs the pool. The GRDB `prepareDatabase` closure captures it weakly because GRDB can keep the configuration after closing connections. For each new connection, `CatalogLock.holdUntilClose` registers the private SQLite function `_folio_catalog_lock`. Its destructor releases that connection’s reference. Releasing the final reference unlocks the file with `flock(…, LOCK_UN)` and then closes its descriptor. Closing alone is not enough: a program being started holds a copy of the descriptor for a moment, and the lock with it.[^schema][^lock][^agent][^guide]

The nonblocking lock request retries an interrupted call (`EINTR`). A conflicting lock (`EWOULDBLOCK`) raises `CatalogError.catalogInUse` immediately. PR #8 removed the wait for a busy lock. The [regression test](../playbooks/testing.md) checks both refusal and immediate reuse.[^lock][^pr8][^lifetime]

# Changing storage

Add a migration after the existing steps. The schema reaches `v22-damaged-files`. Version 0.13.0 added four steps:

| Step | What it does |
| --- | --- |
| `v19-search-keywords-above` | Rebuilds the [search index](search.md) with the keywords above a photo’s own. [^schema] |
| `v20-excluded-files` | Creates the table `excludedFile`. [^schema][^excluded] |
| `v21-places-without-reception` | Clears positions of exactly 0°/0° from the [map](analysis.md). [^schema] |
| `v22-damaged-files` | Adds `file.damage` and an index over the damaged files. [^schema][^damage] |

Opening an already migrated database with outstanding steps creates a [pre-migration backup](../workflows/backups.md) before applying them.[^schema][^agent]

`Records.swift` defines persistence. `Queries.swift` defines read models. Keep `GridPhoto.columns` and positional `init(row:)` aligned when changing a grid field. These rows feed the [window snapshot](../architecture/library-window.md) after writes.[^reader][^guide]

A record with `volumeUUID`, `folderPath` and `fileName` conforms to `LocatedFile`, which gives its `relativePath`. Pass a long list of IDs through `ids.forEachChunk`. SQLite takes 32,766 values per statement, and a selection can be the whole catalog.[^guide]

[^schema]: [Sources/FolioCatalog/Catalog.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/Catalog.swift)
[^paths]: [Sources/FolioCore/VolumeLocator.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCore/VolumeLocator.swift)
[^reader]: [Sources/FolioCatalog/Queries.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/Queries.swift)
[^guide]: [docs/DeveloperGuide.md lines 141–264](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L141-L264)
[^lookup]: [Sources/FolioCatalog/AssetLookup.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/AssetLookup.swift)
[^preview]: [Sources/FolioCore/PreviewStore.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCore/PreviewStore.swift)
[^agent]: [AGENTS.md](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/AGENTS.md)
[^lock]: [Sources/FolioCatalog/CatalogRestore.swift lines 7–50](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/CatalogRestore.swift#L7-L50)
[^lifetime]: [Tests/FolioCatalogTests/BackupTests.swift lines 224–254](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioCatalogTests/BackupTests.swift#L224-L254)
[^pr8]: [PR #8 – release the catalog lock when the last SQLite connection closes](https://github.com/HendrikReh/Folio/pull/8)
[^groups]: [Sources/FolioCatalog/CollectionGroups.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/CollectionGroups.swift)
[^excluded]: [Sources/FolioCatalog/ExcludedFile.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/ExcludedFile.swift)
[^damage]: [Sources/FolioCatalog/Damage.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/Damage.swift)
