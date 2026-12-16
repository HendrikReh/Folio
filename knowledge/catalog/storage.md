---
type: Data model
title: "Catalog package and photo identity"
description: "Trace photo identity from volume to asset and see which SQLite connections keep the catalog locked."
tags: [sqlite, grdb, schema, migrations, volumes, locking, snapshots]
generated: { by: "codex/gpt-6", at: "2026-12-16T19:09:02Z" }
sources:
  - id: schema
    resource: "https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Sources/FolioCatalog/Catalog.swift"
    title: "Sources/FolioCatalog/Catalog.swift"
  - id: paths
    resource: "https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Sources/FolioCore/VolumeLocator.swift"
    title: "Sources/FolioCore/VolumeLocator.swift"
  - id: reader
    resource: "https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Sources/FolioCatalog/Queries.swift"
    title: "Sources/FolioCatalog/Queries.swift"
  - id: guide
    resource: "https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/docs/DeveloperGuide.md?plain=1#L144-L227"
    title: "docs/DeveloperGuide.md lines 144–227"
  - id: lookup
    resource: "https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Sources/FolioCatalog/AssetLookup.swift"
    title: "Sources/FolioCatalog/AssetLookup.swift"
  - id: preview
    resource: "https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Sources/FolioCore/PreviewStore.swift"
    title: "Sources/FolioCore/PreviewStore.swift"
  - id: agent
    resource: "https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/AGENTS.md"
    title: "AGENTS.md"
  - id: lock
    resource: "https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Sources/FolioCatalog/CatalogRestore.swift#L7-L45"
    title: "Sources/FolioCatalog/CatalogRestore.swift lines 7–45"
  - id: lifetime
    resource: "https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Tests/FolioCatalogTests/BackupTests.swift#L223-L253"
    title: "Tests/FolioCatalogTests/BackupTests.swift lines 223–253"
  - id: pr8
    resource: "https://github.com/HendrikReh/Folio/pull/8"
    title: "PR #8 – release the catalog lock when the last SQLite connection closes"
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

# What holds the catalog lock?

Folio and `folio-cli` can open the same package under shared locks on `.catalog.lock`. Installing a [backup](../workflows/backups.md) requires exclusive access, even within one process. In the [development build](../reference/status.md) after 0.9.3, the last open SQLite connection for a Folio session keeps that session’s lock alive.[^schema][^lock][^guide]

| What is still open? | Can a restore acquire the exclusive lock? |
| --- | --- |
| The GRDB pool after its `Catalog` has gone out of scope | No. The writer holds a reference while the pool can open readers. [^schema][^lifetime] |
| A snapshot reader after `pool.close()` | No. The snapshot owns a separate SQLite connection. [^lifetime] |
| No connections, but the closed pool and snapshot objects still exist | Yes, if no other session holds the lock. Restore can start immediately. [^lifetime][^guide] |

`Catalog` keeps `access` alive while it constructs the pool. The GRDB `prepareDatabase` closure captures it weakly because GRDB can keep the configuration after closing connections. For each new connection, `CatalogLock.holdUntilClose` registers the private SQLite function `_folio_catalog_lock`. Its destructor releases that connection’s reference. Releasing the final reference closes the lock’s file descriptor.[^schema][^lock][^agent]

The nonblocking lock request retries an interrupted call (`EINTR`). A conflicting lock (`EWOULDBLOCK`) raises `CatalogError.catalogInUse` immediately. PR #8 removed the wait for a busy lock. The [regression test](../playbooks/testing.md) checks both refusal and immediate reuse.[^lock][^pr8][^lifetime]

# Changing storage

Add a migration after the existing steps. The development schema reaches `v15-sidecar-regions`. Opening an already migrated database with outstanding steps creates a [pre-migration backup](../workflows/backups.md) before applying them.[^schema][^agent]

`Records.swift` defines persistence. `Queries.swift` defines read models. Keep `GridPhoto.columns` and positional `init(row:)` aligned when changing a grid field. These rows feed the [window snapshot](../architecture/library-window.md) after writes.[^reader][^guide]

[^schema]: [Sources/FolioCatalog/Catalog.swift](https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Sources/FolioCatalog/Catalog.swift)
[^paths]: [Sources/FolioCore/VolumeLocator.swift](https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Sources/FolioCore/VolumeLocator.swift)
[^reader]: [Sources/FolioCatalog/Queries.swift](https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Sources/FolioCatalog/Queries.swift)
[^guide]: [docs/DeveloperGuide.md lines 144–227](https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/docs/DeveloperGuide.md?plain=1#L144-L227)
[^lookup]: [Sources/FolioCatalog/AssetLookup.swift](https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Sources/FolioCatalog/AssetLookup.swift)
[^preview]: [Sources/FolioCore/PreviewStore.swift](https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Sources/FolioCore/PreviewStore.swift)
[^agent]: [AGENTS.md](https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/AGENTS.md)
[^lock]: [Sources/FolioCatalog/CatalogRestore.swift lines 7–45](https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Sources/FolioCatalog/CatalogRestore.swift#L7-L45)
[^lifetime]: [Tests/FolioCatalogTests/BackupTests.swift lines 223–253](https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Tests/FolioCatalogTests/BackupTests.swift#L223-L253)
[^pr8]: [PR #8 – release the catalog lock when the last SQLite connection closes](https://github.com/HendrikReh/Folio/pull/8)
