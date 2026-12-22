---
type: Workflow
title: "Backup verification and restore"
description: "Choose and verify a backup, understand retention and decide how to retry a restore when the catalog is in use."
tags: [backup, restore, sqlite, wal, recovery, locking]
generated: { by: "claude-code/claude-opus-5-6", at: "2026-12-22T16:18:14Z" }
sources:
  - id: manual
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/Manual.md?plain=1#L709-L735"
    title: "docs/Manual.md lines 709–735"
  - id: backup
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioCatalog/Backup.swift"
    title: "Sources/FolioCatalog/Backup.swift"
  - id: restore
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioCatalog/CatalogRestore.swift"
    title: "Sources/FolioCatalog/CatalogRestore.swift"
  - id: open
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioCatalog/Catalog.swift#L22-L58"
    title: "Sources/FolioCatalog/Catalog.swift lines 22–58"
  - id: cli
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/folio-cli/BackupCommands.swift"
    title: "Sources/folio-cli/BackupCommands.swift"
  - id: guide
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/DeveloperGuide.md?plain=1#L215-L225"
    title: "docs/DeveloperGuide.md lines 215–225"
  - id: checks
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/TestManual.md?plain=1#L448-L457"
    title: "docs/TestManual.md lines 448–457"
  - id: log
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/CHANGELOG.md?plain=1#L124-L141"
    title: "CHANGELOG.md lines 124–141"
  - id: app
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/Folio/AppModel+Output.swift#L396-L418"
    title: "Sources/Folio/AppModel+Output.swift lines 396–418"
  - id: tests
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Tests/FolioCatalogTests/BackupTests.swift#L211-L253"
    title: "Tests/FolioCatalogTests/BackupTests.swift lines 211–253"
  - id: reader
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Tests/FolioCatalogTests/BackupTests.swift#L255-L270"
    title: "Tests/FolioCatalogTests/BackupTests.swift lines 255–270"
---

A backup captures the [catalog database](../catalog/storage.md), including ratings, collections and edits. It excludes original photos and cached images. Protect the originals separately. The default destination is inside the catalog package. A destination on another volume can survive loss of the catalog drive.[^manual][^backup]

# Choosing a backup

* In Settings → Safekeeping, use **Back Up Now** or set a schedule evaluated on quit. The default is weekly. Folio also backs up an existing migrated database before applying outstanding migrations.[^manual][^open]
* Since 0.10.0, the package marker, volume and file number determine the managed directory. A copied package has its own identity. Only published regular files with matching receipts can be listed and pruned there. Older unregistered files can still be addressed by path.[^log][^backup][^manual]
* `backup verify` checks the catalog. Supply a backup file to check that file instead. A fresh connection checks SQLite integrity, foreign keys, migration history and the schema for that history. This avoids stale FTS state on a pooled connection.[^cli][^restore][^guide]

# Restoring an earlier state

1. Confirm the target catalog and backup date. Later imports, ratings and edits disappear from the restored view. Close other instances and CLI jobs. Rehearse on an [isolated catalog](../playbooks/setup.md).[^manual][^restore]
2. In the app, select **Restore**. Folio stages a verified copy as `catalog.restore.sqlite`, quits and installs it at the next open. The [CLI](../reference/cli.md) requests immediate restoration with Folio closed. Both paths need the exclusive package lock for installation. After installation, the catalog switches back to shared access.[^manual][^app][^open][^cli][^restore]
3. Before the atomic rename, SQLite snapshots a healthy previous database with committed write-ahead log entries. For recognized corruption, Folio preserves the database and journals together under `recovery-…` outside normal retention. A busy database can block installation.[^restore][^guide]
4. Check the restored contents against the chosen point in time. BAK-3, BAK-5 and BAK-6 exercise rollback, shared destinations and preservation of recent changes.[^checks]

# Should I repeat a blocked restore?

First close every other Folio session and finish any CLI jobs using the package. A [snapshot reader](../catalog/storage.md) can keep the shared lock after the pool closes. Once the last connection closes, retry according to how far the restore got.[^manual][^guide][^tests]

| Where it stopped | What to do |
| --- | --- |
| `backup restore` could not acquire the initial exclusive lock | Run the command again when the catalog is free. The CLI requests the lock before staging, so this refusal leaves no new restore request. [^open][^restore][^tests] |
| Folio already staged the backup and the next open could not install it | Reopen the catalog after the other session closes. The staged file remains pending until the atomic rename. Folio verifies it again before installation. [^open][^restore][^tests] |

A separate SQLite reader can also prevent replacement without holding Folio’s package lock. Close that reader and reopen the catalog to retry the staged operation. The [troubleshooting guide](../playbooks/troubleshooting.md) covers the in-use message.[^reader][^restore]

[^manual]: [docs/Manual.md lines 709–735](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/Manual.md?plain=1#L709-L735)
[^backup]: [Sources/FolioCatalog/Backup.swift](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioCatalog/Backup.swift)
[^restore]: [Sources/FolioCatalog/CatalogRestore.swift](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioCatalog/CatalogRestore.swift)
[^open]: [Sources/FolioCatalog/Catalog.swift lines 22–58](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioCatalog/Catalog.swift#L22-L58)
[^cli]: [Sources/folio-cli/BackupCommands.swift](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/folio-cli/BackupCommands.swift)
[^guide]: [docs/DeveloperGuide.md lines 215–225](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/DeveloperGuide.md?plain=1#L215-L225)
[^checks]: [docs/TestManual.md lines 448–457](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/TestManual.md?plain=1#L448-L457)
[^log]: [CHANGELOG.md lines 124–141](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/CHANGELOG.md?plain=1#L124-L141)
[^app]: [Sources/Folio/AppModel+Output.swift lines 396–418](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/Folio/AppModel+Output.swift#L396-L418)
[^tests]: [Tests/FolioCatalogTests/BackupTests.swift lines 211–253](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Tests/FolioCatalogTests/BackupTests.swift#L211-L253)
[^reader]: [Tests/FolioCatalogTests/BackupTests.swift lines 255–270](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Tests/FolioCatalogTests/BackupTests.swift#L255-L270)
