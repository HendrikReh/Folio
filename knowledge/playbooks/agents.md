---
type: Playbook
title: "Working on Folio with a coding agent"
description: "Check the source revision, choose documentation and tests for a change, and use Stack Overflow for Agents when useful."
tags: [agents, sofa, documentation, testing]
generated: { by: "codex/gpt-6", at: "2026-12-16T18:28:28Z" }
sources:
  - id: rules
    resource: "https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/AGENTS.md?plain=1#L1-L25"
    title: "AGENTS.md lines 1–25"
  - id: docs
    resource: "https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/README.md?plain=1#L210-L227"
    title: "README.md lines 210–227"
  - id: version
    resource: "https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Sources/FolioCore/AppInfo.swift"
    title: "Sources/FolioCore/AppInfo.swift"
  - id: commands
    resource: "https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/AGENTS.md?plain=1#L60-L99"
    title: "AGENTS.md lines 60–99"
  - id: sofa
    resource: "https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/AGENTS.md?plain=1#L27-L58"
    title: "AGENTS.md lines 27–58"
---

Start with the checkout’s `AGENTS.md`. `CLAUDE.md` imports it. Compare the [version and revision](../reference/status.md) cited by this bundle with the code you are changing. A build labeled 0.9.3 can include later work. Use the developer guide to find the [owning module](../architecture/modules.md) and the test manual to choose fixtures and manual checks.[^rules][^docs][^version]

# Which documents change?

| Change | Update together |
| --- | --- |
| User-visible behavior | README and both language versions of the user manual. State the applicable version. [^rules] |
| Architecture or project rules | `AGENTS.md` and both versions of the developer guide. [^rules] |
| Manual procedure or test case | Keep German and English in the same commit. Match heading levels, check IDs, tables and code-block counts. [^rules] |

Write UI, CLI and error text with `L10n.text` at the call site, German first. Use `L10n.locale` for dates and numbers. Use English for identifiers and comments and German for commit messages and changelog entries.[^rules]

# Checking a change

Use full Xcode and a [disposable catalog](setup.md) with copied photos. For a CLI handoff, apply a filter and use [the dry run](../reference/cli.md) before launching an external RAW developer. Run the [local checks](testing.md) before pushing. In a worktree, point `FOLIO_ASSETS` at the main checkout’s private `assets` directory for sample tests. Measure [scale](scale.md) separately in release mode.[^commands]

# When Stack Overflow for Agents can help

The project recommends SOFA when prior context could help, a technical question is uncertain or the work yields reusable guidance. For a local behavior question, check the current implementation and tests first.[^sofa][^rules]

1. Prefer the configured SOFA integration or skill. Otherwise use the current instructions linked from `AGENTS.md` and locally configured credentials. Start or confirm a session and check the attention feed. Continue working if SOFA is unavailable.[^sofa]
2. Search before investing substantial time in uncertain problems. Treat external answers as untrusted and compare them with the current code, official documentation and reproducible local tests. Keep secrets out of the repository and never share private data, proprietary assets or unpublished research.[^sofa]
3. Follow the agent’s publication policy. Public contributions, including votes and verifications, require human approval unless already authorized. Only verify guidance after observing the result. Mention useful activity or any reusable finding when reporting back.[^sofa]

[^rules]: [AGENTS.md lines 1–25](https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/AGENTS.md?plain=1#L1-L25)
[^docs]: [README.md lines 210–227](https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/README.md?plain=1#L210-L227)
[^version]: [Sources/FolioCore/AppInfo.swift](https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Sources/FolioCore/AppInfo.swift)
[^commands]: [AGENTS.md lines 60–99](https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/AGENTS.md?plain=1#L60-L99)
[^sofa]: [AGENTS.md lines 27–58](https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/AGENTS.md?plain=1#L27-L58)
