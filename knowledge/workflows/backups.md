---
type: Workflow
title: "Backup verification and restore"
description: "Choose and verify a backup, understand retention and decide how to retry a restore when the catalog is in use."
tags: [backup, restore, sqlite, wal, recovery, locking]
generated: { by: "claude-code/claude-opus-5-6", at: "2026-12-23T23:20:09Z" }
sources:
  - id: manual
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L975-L1009"
    title: "docs/Manual.md lines 975–1009"
  - id: backup
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/Backup.swift"
    title: "Sources/FolioCatalog/Backup.swift"
  - id: restore
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/CatalogRestore.swift"
    title: "Sources/FolioCatalog/CatalogRestore.swift"
  - id: open
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/Catalog.swift#L66-L104"
    title: "Sources/FolioCatalog/Catalog.swift lines 66–104"
  - id: cli
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/folio-cli/BackupCommands.swift"
    title: "Sources/folio-cli/BackupCommands.swift"
  - id: guide
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L250-L264"
    title: "docs/DeveloperGuide.md lines 250–264"
  - id: checks
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/TestManual.md?plain=1#L488-L497"
    title: "docs/TestManual.md lines 488–497"
  - id: log
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/CHANGELOG.md?plain=1#L309-L326"
    title: "CHANGELOG.md lines 309–326"
  - id: app
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/AppModel+Output.swift#L372-L394"
    title: "Sources/Folio/AppModel+Output.swift lines 372–394"
  - id: tests
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioCatalogTests/BackupTests.swift#L212-L254"
    title: "Tests/FolioCatalogTests/BackupTests.swift lines 212–254"
  - id: reader
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioCatalogTests/BackupTests.swift#L284-L299"
    title: "Tests/FolioCatalogTests/BackupTests.swift lines 284–299"
---

A backup captures the [catalog database](../catalog/storage.md), including ratings, collections and edits. It also holds a copy of the [presets and external developers](../catalog/switching.md) shared by all catalogs. It excludes original photos and cached images. Protect the originals separately. The default destination is inside the catalog package. A destination on another volume can survive loss of the catalog drive.[^manual][^backup]

# Choosing a backup

* In Settings → Safekeeping, use **Back Up Now** or set a schedule evaluated on quit. The default is weekly. Folio also backs up an existing migrated database before applying outstanding migrations.[^manual][^open]
* Since 0.10.0, the package marker, volume and file number determine the managed directory. A copied package has its own identity. Only published regular files with matching receipts can be listed and pruned there. Older unregistered files can still be addressed by path.[^log][^backup][^manual]
* `backup verify` checks the catalog. Supply a backup file to check that file instead. A fresh connection checks SQLite integrity, foreign keys, migration history and the schema for that history. This avoids stale FTS state on a pooled connection.[^cli][^restore][^guide]

# Restoring an earlier state

1. Confirm the target catalog and backup date. Later imports, ratings and edits disappear from the restored view. Close other instances and CLI jobs. Rehearse on an [isolated catalog](../playbooks/setup.md).[^manual][^restore]
2. In the app, select **Restore**. Folio stages a verified copy as `catalog.restore.sqlite`, quits and installs it at the next open. The [CLI](../reference/cli.md) requests immediate restoration with Folio closed. Both paths need the exclusive package lock for installation. After installation, the catalog switches back to shared access.[^manual][^app][^open][^cli][^restore]
3. Before the atomic rename, SQLite snapshots a healthy previous database with committed write-ahead log entries. For recognized corruption, Folio preserves the database and journals together under `recovery-…` outside normal retention. A busy database can block installation.[^restore][^guide]
4. Presets saved since the backup stay, and those only the backup has come back. External developers stay as they are now.[^manual]
5. Check the restored contents against the chosen point in time. BAK-3, BAK-5 and BAK-6 exercise rollback, shared destinations and preservation of recent changes.[^checks]

# When the catalog no longer opens

The app cannot show the backups of a damaged catalog. Quit Folio and run `folio-cli backup restore <file> --catalog <catalog>`. Unless you chose another folder, the files are in `backups` inside the catalog package. In Finder, right-click the catalog and choose **Show Package Contents**. Folio keeps the damaged database there too.[^manual]

# Should I repeat a blocked restore?

First close every other Folio session and finish any CLI jobs using the package. A [snapshot reader](../catalog/storage.md) can keep the shared lock after the pool closes. Once the last connection closes, retry according to how far the restore got.[^manual][^guide][^tests]

| Where it stopped | What to do |
| --- | --- |
| `backup restore` could not acquire the initial exclusive lock | Run the command again when the catalog is free. The CLI requests the lock before staging, so this refusal leaves no new restore request. [^open][^restore][^tests] |
| Folio already staged the backup and the next open could not install it | Reopen the catalog after the other session closes. The staged file remains pending until the atomic rename. Folio verifies it again before installation. [^open][^restore][^tests] |

A separate SQLite reader can also prevent replacement without holding Folio’s package lock. Close that reader and reopen the catalog to retry the staged operation. The [troubleshooting guide](../playbooks/troubleshooting.md) covers the in-use message.[^reader][^restore]

[^manual]: [docs/Manual.md lines 975–1009](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L975-L1009)
[^backup]: [Sources/FolioCatalog/Backup.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/Backup.swift)
[^restore]: [Sources/FolioCatalog/CatalogRestore.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/CatalogRestore.swift)
[^open]: [Sources/FolioCatalog/Catalog.swift lines 66–104](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/Catalog.swift#L66-L104)
[^cli]: [Sources/folio-cli/BackupCommands.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/folio-cli/BackupCommands.swift)
[^guide]: [docs/DeveloperGuide.md lines 250–264](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L250-L264)
[^checks]: [docs/TestManual.md lines 488–497](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/TestManual.md?plain=1#L488-L497)
[^log]: [CHANGELOG.md lines 309–326](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/CHANGELOG.md?plain=1#L309-L326)
[^app]: [Sources/Folio/AppModel+Output.swift lines 372–394](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/AppModel+Output.swift#L372-L394)
[^tests]: [Tests/FolioCatalogTests/BackupTests.swift lines 212–254](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioCatalogTests/BackupTests.swift#L212-L254)
[^reader]: [Tests/FolioCatalogTests/BackupTests.swift lines 284–299](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioCatalogTests/BackupTests.swift#L284-L299)
