---
type: Reference
title: "Command-line reference"
description: "Find all 13 top-level commands, their selection rules and how scripts detect ambiguity and partial failure."
resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/folio-cli/FolioCLI.swift"
tags: [cli, argument-parser, automation, uuid]
generated: { by: "codex/gpt-6", at: "2026-12-16T15:54:53Z" }
sources:
  - id: root
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/folio-cli/FolioCLI.swift"
    title: "Sources/folio-cli/FolioCLI.swift"
  - id: manual
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/Manual.md?plain=1#L548-L591"
    title: "docs/Manual.md lines 548–591"
  - id: lookup
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioCatalog/AssetLookup.swift"
    title: "Sources/FolioCatalog/AssetLookup.swift"
  - id: photo
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/folio-cli/PhotoCommands.swift"
    title: "Sources/folio-cli/PhotoCommands.swift"
  - id: external
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/folio-cli/ExternalCommands.swift"
    title: "Sources/folio-cli/ExternalCommands.swift"
  - id: tests
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Tests/cli-regression.py"
    title: "Tests/cli-regression.py"
  - id: guide
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/AGENTS.md"
    title: "AGENTS.md"
  - id: xmp
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/folio-cli/SidecarCommands.swift"
    title: "Sources/folio-cli/SidecarCommands.swift"
  - id: build
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/DeveloperGuide.md?plain=1#L60-L94"
    title: "docs/DeveloperGuide.md lines 60–94"
---

Run `swift run -c release folio-cli` followed by a command, or use the built executable. Pass `--catalog` on each invocation to work with an [isolated package](../playbooks/setup.md). The app’s `FOLIO_CATALOG` variable does not select a CLI database. `FOLIO_LANGUAGE=en` or `de` selects output language.[^root][^manual][^build]

# Command map

| Invocation after `folio-cli` | Scope and purpose |
| --- | --- |
| `import <folder>`, `stats` | [Add a folder](../workflows/import.md) or inspect the catalog and cache counts. [^root][^guide] |
| `previews --level standard` or `full` | Queue the catalog for [viewing previews](../workflows/previews.md). [^guide] |
| `thumbnails`, `smart`, `export --to <folder>` | Rebuild thumbnails, create offline copies or [export](../workflows/export.md) the specified selection. [^root][^manual] |
| `external list`, `external send`, `external collect` | List, send or collect [external results](../workflows/stacks.md). Send needs a filter. Collect accepts `--all`. [^external] |
| `analyze [--again]`, `similar <photo>` | Run [analysis](../catalog/analysis.md) or compare one photo. `--threshold` is a percentage and `--limit` bounds the list. [^photo] |
| `people list`, `people faces <photo>`, `people name <photo> <n> <name>`, `people suggest <name>` | List people, inspect numbered faces, [name a face](../workflows/people.md) or review suggestions. [^photo] |
| `caption <photo>` | Show text or set `--title` and/or `--description`. An empty value clears that field. [^photo] |
| `sidecars status`, `on`, `off`, `write [--all]` | Inspect or change [XMP writing](../workflows/sidecars.md). Enabling starts a write pass. [^xmp] |
| `backup create`, `list`, `verify [file]`, `restore <file>` | Manage [database backups](../workflows/backups.md). Close Folio before restoring. [^guide][^manual] |

# Selection and exit status

`export`, `smart` and `thumbnails` require a narrowing `--search`, `--min-rating`, `--picked` or explicit `--all`. Combining filters intersects them. `--all` permits a broad request and does not erase supplied filters.[^root][^manual]

For `<photo>`, use a unique filename or the asset UUID. On ambiguity, choose the UUID from the first column next to the correct volume and path. The development build resolves the photo inside the transaction. It refuses ambiguous edits and signals partial failures with a nonzero exit status. Check that status even when a summary reports successes.[^lookup][^photo][^manual][^tests]

# Examples

Use the `catalog` and `output` variables from the [setup example](../playbooks/setup.md) in the same shell.[^manual][^root]

```bash
swift run -c release folio-cli stats --catalog "$catalog"
swift run -c release folio-cli thumbnails --catalog "$catalog" --search sony
swift run -c release folio-cli export --catalog "$catalog" --to "$output" --picked --no-location --no-people
```

[^root]: [Sources/folio-cli/FolioCLI.swift](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/folio-cli/FolioCLI.swift)
[^manual]: [docs/Manual.md lines 548–591](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/Manual.md?plain=1#L548-L591)
[^lookup]: [Sources/FolioCatalog/AssetLookup.swift](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioCatalog/AssetLookup.swift)
[^photo]: [Sources/folio-cli/PhotoCommands.swift](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/folio-cli/PhotoCommands.swift)
[^external]: [Sources/folio-cli/ExternalCommands.swift](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/folio-cli/ExternalCommands.swift)
[^tests]: [Tests/cli-regression.py](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Tests/cli-regression.py)
[^guide]: [AGENTS.md](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/AGENTS.md)
[^xmp]: [Sources/folio-cli/SidecarCommands.swift](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/folio-cli/SidecarCommands.swift)
[^build]: [docs/DeveloperGuide.md lines 60–94](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/DeveloperGuide.md?plain=1#L60-L94)
