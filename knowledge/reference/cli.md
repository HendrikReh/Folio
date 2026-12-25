---
type: Reference
title: "Command-line reference"
description: "Find all 13 commands, their selection rules and how to handle ambiguous names, partial failures and blocked restores."
resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/folio-cli/FolioCLI.swift"
tags: [cli, argument-parser, automation, uuid, export, backups, locking]
generated: { by: "claude-code/claude-opus-5-6", at: "2026-12-25T13:32:33Z" }
sources:
  - id: root
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/folio-cli/FolioCLI.swift"
    title: "Sources/folio-cli/FolioCLI.swift"
  - id: manual
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/Manual.md?plain=1#L913-L967"
    title: "docs/Manual.md lines 913–967"
  - id: lookup
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioCatalog/AssetLookup.swift"
    title: "Sources/FolioCatalog/AssetLookup.swift"
  - id: photo
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/folio-cli/PhotoCommands.swift"
    title: "Sources/folio-cli/PhotoCommands.swift"
  - id: external
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/folio-cli/ExternalCommands.swift"
    title: "Sources/folio-cli/ExternalCommands.swift"
  - id: tests
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Tests/cli-regression.py"
    title: "Tests/cli-regression.py"
  - id: xmp
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/folio-cli/SidecarCommands.swift"
    title: "Sources/folio-cli/SidecarCommands.swift"
  - id: build
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/DeveloperGuide.md?plain=1#L60-L97"
    title: "docs/DeveloperGuide.md lines 60–97"
  - id: examples
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/README.md?plain=1#L247-L271"
    title: "README.md lines 247–271"
  - id: importcmd
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/folio-cli/ImportCommands.swift#L21-L35"
    title: "Sources/folio-cli/ImportCommands.swift lines 21–35"
  - id: exportcmd
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/folio-cli/ExportCommands.swift#L31-L81"
    title: "Sources/folio-cli/ExportCommands.swift lines 31–81"
  - id: cases
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Tests/FolioImportTests/DNGRegressionTests.swift#L586-L626"
    title: "Tests/FolioImportTests/DNGRegressionTests.swift lines 586–626"
  - id: backup
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/folio-cli/BackupCommands.swift"
    title: "Sources/folio-cli/BackupCommands.swift"
  - id: open
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioCatalog/Catalog.swift#L66-L104"
    title: "Sources/FolioCatalog/Catalog.swift lines 66–104"
  - id: restore
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioCatalog/CatalogRestore.swift#L114-L136"
    title: "Sources/FolioCatalog/CatalogRestore.swift lines 114–136"
  - id: locktests
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Tests/FolioCatalogTests/BackupTests.swift#L212-L254"
    title: "Tests/FolioCatalogTests/BackupTests.swift lines 212–254"
  - id: message
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioCatalog/Catalog.swift#L393-L397"
    title: "Sources/FolioCatalog/Catalog.swift lines 393–397"
  - id: stats
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/folio-cli/StatsCommand.swift"
    title: "Sources/folio-cli/StatsCommand.swift"
  - id: previewcmd
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/folio-cli/ImportCommands.swift#L52-L97"
    title: "Sources/folio-cli/ImportCommands.swift lines 52–97"
  - id: init
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioCatalog/Catalog.swift#L18-L64"
    title: "Sources/FolioCatalog/Catalog.swift lines 18–64"
  - id: shared
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/DeveloperGuide.md?plain=1#L306-L317"
    title: "docs/DeveloperGuide.md lines 306–317"
---

Run `swift run -c release folio-cli` followed by a command, or use the built executable. Pass `--catalog` after the command and any subcommand on each invocation to work with an [isolated package](../playbooks/setup.md). Without the option every command uses `~/Pictures/Folio/Folio.folio`, whichever [catalog](../catalog/switching.md) the app has open. The app’s `FOLIO_CATALOG` variable does not select a CLI database. Check the path you type: where no catalog is, the CLI makes an empty one. `FOLIO_LANGUAGE=en` or `de` selects output language.[^root][^manual][^build][^init]

# Command map

| Invocation after `folio-cli` | Scope and purpose |
| --- | --- |
| `import <folder>`, `stats` | [Add one folder](../workflows/import.md) with its subfolders or inspect the catalog and cache counts. [^importcmd][^stats] |
| `previews --level standard` or `full` | Make the missing [viewing previews](../workflows/previews.md) for the whole catalog. [^previewcmd] |
| `thumbnails`, `smart`, `export --to <folder>` | Rebuild thumbnails, create offline copies or [export](../workflows/export.md) the specified selection. [^root][^manual] |
| `external list`, `external send`, `external collect` | List the apps and what each one gets, send photos or collect [external results](../workflows/stacks.md). Send needs a filter. For an [image editor](../workflows/editors.md) it writes TIFFs and opens them. Use `--dry-run` to inspect the selection. Collect also reads saved TIFFs again. With `--all` it looks for older results too. [^external] |
| `analyze [--again]`, `similar <photo>` | Run [analysis](../catalog/analysis.md) or compare one photo. `--threshold` is a percentage and `--limit` bounds the list. [^photo] |
| `people list`, `people faces <photo>`, `people name <photo> <n> <name>`, `people suggest <name>` | List people, inspect numbered faces, [name a face](../workflows/people.md) or review suggestions. [^photo] |
| `caption <photo>` | Show text or set `--title` and/or `--description`. An empty value clears that field. [^photo] |
| `sidecars status`, `on`, `off`, `write [--all]` | Inspect or change [XMP writing](../workflows/sidecars.md). Enabling starts a write pass. [^xmp] |
| `backup create`, `list`, `verify [file]`, `restore <file>` | Manage [database backups](../workflows/backups.md). Close Folio before restoring. [^backup][^manual][^examples] |

# Selection and exit status

`export`, `smart` and `thumbnails` require a narrowing `--search`, `--min-rating`, `--picked` or explicit `--all`. Combining filters intersects them. `--all` permits a broad request and does not erase supplied filters.[^root][^manual]

For `<photo>`, use a unique filename or the asset UUID. On ambiguity, choose the UUID from the first column next to the correct volume and path. Folio resolves the photo inside the transaction. It refuses ambiguous edits and signals partial failures with a nonzero exit status. Check that status even when a summary reports successes.[^lookup][^photo][^manual][^tests]

For `import` and `export`, read the summary **and** the exit status. Folio finishes a batch even after a per-file failure. A successful output can coexist with status 1.[^manual][^importcmd][^exportcmd][^cases]

| Outcome | Exit status |
| --- | --- |
| All files imported or skipped as unchanged | 0 [^manual][^importcmd] |
| All exports succeeded, including any from smart previews | 0 [^manual][^exportcmd] |
| At least one file failed, including an unreachable export without a smart preview | 1 [^manual][^cases] |
| `--png-depth` other than 8 or 16 | 64, before any file is written [^tests] |

The `external` commands first take over changes from the [list of developers shared by all catalogs](../catalog/switching.md), but only for a catalog the app has already joined to it. `FOLIO_SHARED` names another list. If the list cannot be read, the command says so and uses the developers in the catalog.[^external][^shared]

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

`--png-depth 16` keeps [16 bits per channel](../workflows/export.md) in a PNG for further editing. The default is 8.[^exportcmd]

```bash
swift run folio-cli export --catalog "$catalog" --picked --to "$output" \
  --format png --png-depth 16
```

For a handoff, check `external list` and supply `--developer` with a unique matching name if several RAW developers are configured. An image editor always needs its name. With one RAW developer, preview the matching filenames and count without launching it.[^external]

```bash
swift run folio-cli external list --catalog "$catalog"
swift run folio-cli external send --catalog "$catalog" --picked --dry-run
```

`backup verify` without a file checks the **live catalog**. To verify the new backup, append the quoted path that `backup create` prints to the last command.[^examples][^backup]

```bash
swift run folio-cli backup create --catalog "$catalog"
swift run folio-cli backup verify --catalog "$catalog"
```

[^root]: [Sources/folio-cli/FolioCLI.swift](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/folio-cli/FolioCLI.swift)
[^manual]: [docs/Manual.md lines 913–967](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/Manual.md?plain=1#L913-L967)
[^lookup]: [Sources/FolioCatalog/AssetLookup.swift](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioCatalog/AssetLookup.swift)
[^photo]: [Sources/folio-cli/PhotoCommands.swift](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/folio-cli/PhotoCommands.swift)
[^external]: [Sources/folio-cli/ExternalCommands.swift](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/folio-cli/ExternalCommands.swift)
[^tests]: [Tests/cli-regression.py](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Tests/cli-regression.py)
[^xmp]: [Sources/folio-cli/SidecarCommands.swift](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/folio-cli/SidecarCommands.swift)
[^build]: [docs/DeveloperGuide.md lines 60–97](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/DeveloperGuide.md?plain=1#L60-L97)
[^examples]: [README.md lines 247–271](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/README.md?plain=1#L247-L271)
[^importcmd]: [Sources/folio-cli/ImportCommands.swift lines 21–35](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/folio-cli/ImportCommands.swift#L21-L35)
[^exportcmd]: [Sources/folio-cli/ExportCommands.swift lines 31–81](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/folio-cli/ExportCommands.swift#L31-L81)
[^cases]: [Tests/FolioImportTests/DNGRegressionTests.swift lines 586–626](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Tests/FolioImportTests/DNGRegressionTests.swift#L586-L626)
[^backup]: [Sources/folio-cli/BackupCommands.swift](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/folio-cli/BackupCommands.swift)
[^open]: [Sources/FolioCatalog/Catalog.swift lines 66–104](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioCatalog/Catalog.swift#L66-L104)
[^restore]: [Sources/FolioCatalog/CatalogRestore.swift lines 114–136](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioCatalog/CatalogRestore.swift#L114-L136)
[^locktests]: [Tests/FolioCatalogTests/BackupTests.swift lines 212–254](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Tests/FolioCatalogTests/BackupTests.swift#L212-L254)
[^message]: [Sources/FolioCatalog/Catalog.swift lines 393–397](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioCatalog/Catalog.swift#L393-L397)
[^stats]: [Sources/folio-cli/StatsCommand.swift](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/folio-cli/StatsCommand.swift)
[^previewcmd]: [Sources/folio-cli/ImportCommands.swift lines 52–97](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/folio-cli/ImportCommands.swift#L52-L97)
[^init]: [Sources/FolioCatalog/Catalog.swift lines 18–64](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioCatalog/Catalog.swift#L18-L64)
[^shared]: [docs/DeveloperGuide.md lines 306–317](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/DeveloperGuide.md?plain=1#L306-L317)
