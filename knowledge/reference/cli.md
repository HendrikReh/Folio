---
type: Reference
title: "Command-line reference"
description: "Find all 13 commands, their selection rules and how to handle ambiguous names, partial failures and blocked restores."
resource: "https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Sources/folio-cli/FolioCLI.swift"
tags: [cli, argument-parser, automation, uuid, export, backups, locking]
generated: { by: "codex/gpt-6", at: "2026-12-16T19:09:02Z" }
sources:
  - id: root
    resource: "https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Sources/folio-cli/FolioCLI.swift"
    title: "Sources/folio-cli/FolioCLI.swift"
  - id: manual
    resource: "https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/docs/Manual.md?plain=1#L582-L632"
    title: "docs/Manual.md lines 582–632"
  - id: lookup
    resource: "https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Sources/FolioCatalog/AssetLookup.swift"
    title: "Sources/FolioCatalog/AssetLookup.swift"
  - id: photo
    resource: "https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Sources/folio-cli/PhotoCommands.swift"
    title: "Sources/folio-cli/PhotoCommands.swift"
  - id: external
    resource: "https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Sources/folio-cli/ExternalCommands.swift"
    title: "Sources/folio-cli/ExternalCommands.swift"
  - id: tests
    resource: "https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Tests/cli-regression.py"
    title: "Tests/cli-regression.py"
  - id: guide
    resource: "https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/AGENTS.md"
    title: "AGENTS.md"
  - id: xmp
    resource: "https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Sources/folio-cli/SidecarCommands.swift"
    title: "Sources/folio-cli/SidecarCommands.swift"
  - id: build
    resource: "https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/docs/DeveloperGuide.md?plain=1#L60-L94"
    title: "docs/DeveloperGuide.md lines 60–94"
  - id: examples
    resource: "https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/README.md?plain=1#L171-L197"
    title: "README.md lines 171–197"
  - id: importcmd
    resource: "https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Sources/folio-cli/ImportCommands.swift#L21-L34"
    title: "Sources/folio-cli/ImportCommands.swift lines 21–34"
  - id: exportcmd
    resource: "https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Sources/folio-cli/ExportCommands.swift#L36-L77"
    title: "Sources/folio-cli/ExportCommands.swift lines 36–77"
  - id: cases
    resource: "https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Tests/FolioImportTests/DNGRegressionTests.swift#L350-L385"
    title: "Tests/FolioImportTests/DNGRegressionTests.swift lines 350–385"
  - id: backup
    resource: "https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Sources/folio-cli/BackupCommands.swift"
    title: "Sources/folio-cli/BackupCommands.swift"
  - id: open
    resource: "https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Sources/FolioCatalog/Catalog.swift#L22-L48"
    title: "Sources/FolioCatalog/Catalog.swift lines 22–48"
  - id: restore
    resource: "https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Sources/FolioCatalog/CatalogRestore.swift#L109-L131"
    title: "Sources/FolioCatalog/CatalogRestore.swift lines 109–131"
  - id: locktests
    resource: "https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Tests/FolioCatalogTests/BackupTests.swift#L211-L253"
    title: "Tests/FolioCatalogTests/BackupTests.swift lines 211–253"
  - id: message
    resource: "https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Sources/FolioCatalog/Catalog.swift#L319-L323"
    title: "Sources/FolioCatalog/Catalog.swift lines 319–323"
---

Run `swift run -c release folio-cli` followed by a command, or use the built executable. Pass `--catalog` after the command and any subcommand on each invocation to work with an [isolated package](../playbooks/setup.md). The app’s `FOLIO_CATALOG` variable does not select a CLI database. `FOLIO_LANGUAGE=en` or `de` selects output language.[^root][^manual][^build][^guide]

# Command map

| Invocation after `folio-cli` | Scope and purpose |
| --- | --- |
| `import <folder>`, `stats` | [Add a folder](../workflows/import.md) or inspect the catalog and cache counts. [^root][^guide] |
| `previews --level standard` or `full` | Queue the catalog for [viewing previews](../workflows/previews.md). [^guide] |
| `thumbnails`, `smart`, `export --to <folder>` | Rebuild thumbnails, create offline copies or [export](../workflows/export.md) the specified selection. [^root][^manual] |
| `external list`, `external send`, `external collect` | List, send or collect [external results](../workflows/stacks.md). Send needs a filter. Use `--dry-run` to inspect the selection. Collect accepts `--all`. [^external] |
| `analyze [--again]`, `similar <photo>` | Run [analysis](../catalog/analysis.md) or compare one photo. `--threshold` is a percentage and `--limit` bounds the list. [^photo] |
| `people list`, `people faces <photo>`, `people name <photo> <n> <name>`, `people suggest <name>` | List people, inspect numbered faces, [name a face](../workflows/people.md) or review suggestions. [^photo] |
| `caption <photo>` | Show text or set `--title` and/or `--description`. An empty value clears that field. [^photo] |
| `sidecars status`, `on`, `off`, `write [--all]` | Inspect or change [XMP writing](../workflows/sidecars.md). Enabling starts a write pass. [^xmp] |
| `backup create`, `list`, `verify [file]`, `restore <file>` | Manage [database backups](../workflows/backups.md). Close Folio before restoring. [^guide][^manual][^examples] |

# Selection and exit status

`export`, `smart` and `thumbnails` require a narrowing `--search`, `--min-rating`, `--picked` or explicit `--all`. Combining filters intersects them. `--all` permits a broad request and does not erase supplied filters.[^root][^manual]

For `<photo>`, use a unique filename or the asset UUID. On ambiguity, choose the UUID from the first column next to the correct volume and path. The development build resolves the photo inside the transaction. It refuses ambiguous edits and signals partial failures with a nonzero exit status. Check that status even when a summary reports successes.[^lookup][^photo][^manual][^tests]

For `import` and `export`, read the summary **and** the exit status. Folio finishes a batch even after a per-file failure. A successful output can coexist with status 1.[^manual][^importcmd][^exportcmd][^cases]

| Outcome | Exit status |
| --- | --- |
| All files imported or skipped as unchanged | 0 [^manual][^importcmd] |
| All exports succeeded, including any from smart previews | 0 [^manual][^exportcmd] |
| At least one file failed, including an unreachable export without a smart preview | 1 [^manual][^cases] |

# When a restore reports that the catalog is in use

Quit Folio and finish other `folio-cli` jobs using that package. `backup restore` asks for the exclusive [catalog lock](../catalog/storage.md) before staging the backup. If that first lock request fails, the command leaves no new pending restore. Run it again after the last connection closes. For a backup that the app already staged, follow the [restore retry steps](../workflows/backups.md).[^backup][^open][^restore][^locktests][^message]

# Examples

Keep the `catalog` and `output` variables from the [setup example](../playbooks/setup.md) in the same shell. These commands create standard previews, export all the test photos as JPEGs without location or people fields and inspect the sidecar switch.[^examples][^root][^xmp]

```bash
swift run folio-cli previews --catalog "$catalog" --level standard
swift run folio-cli export --catalog "$catalog" --all --to "$output" \
  --long-edge 2048 --no-location --no-people
swift run folio-cli sidecars status --catalog "$catalog"
```

To export only picked photos as [DNG](dng.md) files with numbered names and source metadata omitted, mark the photos as picked first.[^manual][^exportcmd]

```bash
swift run folio-cli export --catalog "$catalog" --picked --to "$output" \
  --format dng --no-metadata --name '{seq}'
```

For a handoff, check `external list` and supply `--developer` with a unique matching name if several are configured. With one developer, preview the matching filenames and count without launching it.[^external][^guide]

```bash
swift run folio-cli external list --catalog "$catalog"
swift run folio-cli external send --catalog "$catalog" --picked --dry-run
```

`backup verify` without a file checks the **live catalog**. To verify the new backup, append the quoted path that `backup create` prints to the last command.[^examples][^backup]

```bash
swift run folio-cli backup create --catalog "$catalog"
swift run folio-cli backup verify --catalog "$catalog"
```

[^root]: [Sources/folio-cli/FolioCLI.swift](https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Sources/folio-cli/FolioCLI.swift)
[^manual]: [docs/Manual.md lines 582–632](https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/docs/Manual.md?plain=1#L582-L632)
[^lookup]: [Sources/FolioCatalog/AssetLookup.swift](https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Sources/FolioCatalog/AssetLookup.swift)
[^photo]: [Sources/folio-cli/PhotoCommands.swift](https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Sources/folio-cli/PhotoCommands.swift)
[^external]: [Sources/folio-cli/ExternalCommands.swift](https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Sources/folio-cli/ExternalCommands.swift)
[^tests]: [Tests/cli-regression.py](https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Tests/cli-regression.py)
[^guide]: [AGENTS.md](https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/AGENTS.md)
[^xmp]: [Sources/folio-cli/SidecarCommands.swift](https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Sources/folio-cli/SidecarCommands.swift)
[^build]: [docs/DeveloperGuide.md lines 60–94](https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/docs/DeveloperGuide.md?plain=1#L60-L94)
[^examples]: [README.md lines 171–197](https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/README.md?plain=1#L171-L197)
[^importcmd]: [Sources/folio-cli/ImportCommands.swift lines 21–34](https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Sources/folio-cli/ImportCommands.swift#L21-L34)
[^exportcmd]: [Sources/folio-cli/ExportCommands.swift lines 36–77](https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Sources/folio-cli/ExportCommands.swift#L36-L77)
[^cases]: [Tests/FolioImportTests/DNGRegressionTests.swift lines 350–385](https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Tests/FolioImportTests/DNGRegressionTests.swift#L350-L385)
[^backup]: [Sources/folio-cli/BackupCommands.swift](https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Sources/folio-cli/BackupCommands.swift)
[^open]: [Sources/FolioCatalog/Catalog.swift lines 22–48](https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Sources/FolioCatalog/Catalog.swift#L22-L48)
[^restore]: [Sources/FolioCatalog/CatalogRestore.swift lines 109–131](https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Sources/FolioCatalog/CatalogRestore.swift#L109-L131)
[^locktests]: [Tests/FolioCatalogTests/BackupTests.swift lines 211–253](https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Tests/FolioCatalogTests/BackupTests.swift#L211-L253)
[^message]: [Sources/FolioCatalog/Catalog.swift lines 319–323](https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Sources/FolioCatalog/Catalog.swift#L319-L323)
