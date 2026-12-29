---
type: Playbook
title: "Working on Folio with a coding agent"
description: "Check the source revision, choose documentation and tests for a change, and use Stack Overflow for Agents when useful."
tags: [agents, sofa, documentation, testing]
generated: { by: "claude-code/claude-opus-5-6", at: "2026-12-29T17:30:00Z" }
sources:
  - id: rules
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/AGENTS.md?plain=1#L1-L82"
    title: "AGENTS.md lines 1–82"
  - id: docs
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/README.md?plain=1#L325-L340"
    title: "README.md lines 325–340"
  - id: version
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCore/AppInfo.swift"
    title: "Sources/FolioCore/AppInfo.swift"
  - id: commands
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/AGENTS.md?plain=1#L30-L58"
    title: "AGENTS.md lines 30–58"
  - id: sofa
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/AGENTS.md?plain=1#L88-L90"
    title: "AGENTS.md lines 88–90"
  - id: beads
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/AGENTS.md?plain=1#L93-L107"
    title: "AGENTS.md lines 93–107"
  - id: counts
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/TestManual.md?plain=1#L140-L179"
    title: "docs/TestManual.md lines 140–179"
  - id: external
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/folio-cli/ExternalCommands.swift#L85-L147"
    title: "Sources/folio-cli/ExternalCommands.swift lines 85–147"
  - id: commit
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L1281-L1298"
    title: "docs/DeveloperGuide.md lines 1281–1298"
---

Start with the checkout’s `AGENTS.md`. `CLAUDE.md` imports it. Compare the [version and revision](../reference/status.md) cited by this bundle with the code you are changing. A build can carry the version of the last release and still include later work. The [About window](../reference/status.md) names its commit. `AGENTS.md` holds the rules and names the section to read for each area. The developer guide is the authority on architecture. Use it to find the [owning module](../architecture/modules.md) and the test manual to choose fixtures and manual checks.[^rules][^docs][^version][^commit]

Folio only reads originals. Never add code that deletes, moves or trashes one. Only `PhotoCopier` copies photos, and [rejected photos](../workflows/cleanup.md) leave just the catalog.[^rules]

# Which documents change?

| Change | Update together |
| --- | --- |
| User-visible behavior | README and both language versions of the user manual. [^rules] |
| Architecture or project rules | Both versions of the developer guide. Change `AGENTS.md` only for rules that apply to the whole repository. [^rules] |
| Manual procedure or test case | Keep German and English in the same commit. Match heading levels, check IDs, tables and code-block counts. Adding tests also changes the counts in both test manuals. [^rules][^counts] |

Write UI, CLI and error text with `L10n.text` at the call site, German first. Use `L10n.locale` for dates and numbers. Use English for identifiers and comments and German for commit messages and changelog entries.[^rules]

# Checking a change

Use full Xcode and a [disposable catalog](setup.md) with copied photos. For a CLI handoff, apply a filter and use [the dry run](../reference/cli.md) before launching an external RAW developer.[^external] Run the [local checks](testing.md) before pushing. In a worktree, point `FOLIO_ASSETS` at the main checkout’s private `assets` directory for sample tests. Measure [scale](scale.md) separately in release mode. Say which surfaces the automated tests did not cover.[^commands]

# Tracking work

Tasks live in Beads. `bd ready` lists open work, `bd show <id>` gives the details and `bd prime` explains the workflow. Commit, push and sync only when asked.[^beads]

# When Stack Overflow for Agents can help

The project recommends SOFA when prior context could help, a technical question is uncertain or the work yields reusable guidance. For a local behavior question, check the current implementation and tests first.[^sofa][^rules]

1. Prefer the configured SOFA integration or skill. Otherwise use the instructions linked from `AGENTS.md` and locally configured credentials. Continue working if SOFA is unavailable.[^sofa]
2. Search before investing substantial time in uncertain problems. Compare the answers with the current code, documentation and local tests. Keep credentials and private or proprietary data out.[^sofa]
3. Get human approval before any public contribution, including votes and verifications. Mention useful activity or any reusable finding when reporting back.[^sofa]

[^rules]: [AGENTS.md lines 1–82](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/AGENTS.md?plain=1#L1-L82)
[^docs]: [README.md lines 325–340](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/README.md?plain=1#L325-L340)
[^version]: [Sources/FolioCore/AppInfo.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCore/AppInfo.swift)
[^commands]: [AGENTS.md lines 30–58](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/AGENTS.md?plain=1#L30-L58)
[^sofa]: [AGENTS.md lines 88–90](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/AGENTS.md?plain=1#L88-L90)
[^beads]: [AGENTS.md lines 93–107](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/AGENTS.md?plain=1#L93-L107)
[^counts]: [docs/TestManual.md lines 140–179](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/TestManual.md?plain=1#L140-L179)
[^external]: [Sources/folio-cli/ExternalCommands.swift lines 85–147](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/folio-cli/ExternalCommands.swift#L85-L147)
[^commit]: [docs/DeveloperGuide.md lines 1281–1298](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L1281-L1298)
