---
type: Workflow
title: "Backup verification and restore"
description: "Choose a database backup, understand retention and follow a restore through the package lock and recovery copy."
tags: [backup, restore, sqlite, wal, recovery]
generated: { by: "codex/gpt-6", at: "2026-12-16T15:54:53Z" }
sources:
  - id: manual
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/Manual.md?plain=1#L488-L514"
    title: "docs/Manual.md lines 488–514"
  - id: backup
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioCatalog/Backup.swift"
    title: "Sources/FolioCatalog/Backup.swift"
  - id: restore
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioCatalog/CatalogRestore.swift"
    title: "Sources/FolioCatalog/CatalogRestore.swift"
  - id: open
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioCatalog/Catalog.swift#L22-L55"
    title: "Sources/FolioCatalog/Catalog.swift lines 22–55"
  - id: cli
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/folio-cli/BackupCommands.swift"
    title: "Sources/folio-cli/BackupCommands.swift"
  - id: guide
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/DeveloperGuide.md?plain=1#L195-L222"
    title: "docs/DeveloperGuide.md lines 195–222"
  - id: checks
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/TestManual.md?plain=1#L379-L388"
    title: "docs/TestManual.md lines 379–388"
  - id: log
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/CHANGELOG.md?plain=1#L7-L22"
    title: "CHANGELOG.md lines 7–22"
---

A backup captures the [catalog database](../catalog/storage.md), including ratings, collections and edits. It excludes original photos and cached images. Protect the originals separately. The default destination is inside the catalog package. A destination on another volume can survive loss of the catalog drive.[^manual][^backup]

# Choosing a backup

* In Settings → Safekeeping, use **Back Up Now** or set a schedule evaluated on quit. The default is weekly. Folio also backs up an existing migrated database before applying outstanding migrations.[^manual][^open]
* In the development build, the package marker, volume and file number determine the managed directory. A copied package has its own identity. Only published regular files with matching receipts can be listed and pruned there. Older unregistered files can still be addressed by path.[^log][^backup][^manual]
* `backup verify` checks the catalog. Supply a backup file to check that file instead. A fresh connection checks SQLite integrity, foreign keys, migration history and the schema for that history. This avoids stale FTS state on a pooled connection.[^cli][^restore][^guide]

# Restoring an earlier state

1. Confirm the target catalog and backup date. Later imports, ratings and edits disappear from the restored view. Close other instances and CLI jobs. Rehearse on an [isolated catalog](../playbooks/setup.md).[^manual][^restore]
2. In the app, select **Restore**. Folio stages a checked snapshot, quits and installs it at next open. The [CLI](../reference/cli.md) restores immediately with Folio closed. Installation requires an exclusive package lock.[^manual][^open][^cli][^restore]
3. Before the atomic rename, SQLite snapshots a healthy previous database with committed write-ahead log entries. For recognized corruption, Folio preserves the database and journals together under `recovery-…` outside normal retention. A busy database can block installation.[^restore][^guide]
4. Check the restored contents against the chosen point in time. BAK-3, BAK-5 and BAK-6 exercise rollback, shared destinations and preservation of recent changes.[^checks]

[^manual]: [docs/Manual.md lines 488–514](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/Manual.md?plain=1#L488-L514)
[^backup]: [Sources/FolioCatalog/Backup.swift](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioCatalog/Backup.swift)
[^restore]: [Sources/FolioCatalog/CatalogRestore.swift](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioCatalog/CatalogRestore.swift)
[^open]: [Sources/FolioCatalog/Catalog.swift lines 22–55](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioCatalog/Catalog.swift#L22-L55)
[^cli]: [Sources/folio-cli/BackupCommands.swift](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/folio-cli/BackupCommands.swift)
[^guide]: [docs/DeveloperGuide.md lines 195–222](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/DeveloperGuide.md?plain=1#L195-L222)
[^checks]: [docs/TestManual.md lines 379–388](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/TestManual.md?plain=1#L379-L388)
[^log]: [CHANGELOG.md lines 7–22](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/CHANGELOG.md?plain=1#L7-L22)
