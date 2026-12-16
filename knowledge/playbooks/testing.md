---
type: Playbook
title: "Local checks and release sign-off"
description: "Select automated tests, private sample checks and manual scenarios for the feature that changed."
tags: [testing, swift-testing, release, localization, raw]
generated: { by: "codex/gpt-6", at: "2026-12-16T15:54:53Z" }
sources:
  - id: script
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/scripts/check-local.sh"
    title: "scripts/check-local.sh"
  - id: rules
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/AGENTS.md"
    title: "AGENTS.md"
  - id: plan
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/TestManual.md"
    title: "docs/TestManual.md"
  - id: raw
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Tests/FolioImportTests/RawSampleTests.swift#L12-L71"
    title: "Tests/FolioImportTests/RawSampleTests.swift lines 12–71"
  - id: render
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Tests/FolioRenderTests/RawSampleTests.swift"
    title: "Tests/FolioRenderTests/RawSampleTests.swift"
  - id: app
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Tests/FolioTests/WindowTests.swift"
    title: "Tests/FolioTests/WindowTests.swift"
  - id: docs
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Tests/FolioCoreTests/DocumentationTests.swift"
    title: "Tests/FolioCoreTests/DocumentationTests.swift"
  - id: version
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Tests/FolioCoreTests/AppInfoTests.swift"
    title: "Tests/FolioCoreTests/AppInfoTests.swift"
  - id: guide
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/DeveloperGuide.md?plain=1#L745-L775"
    title: "docs/DeveloperGuide.md lines 745–775"
  - id: cli
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Tests/cli-regression.py"
    title: "Tests/cli-regression.py"
  - id: log
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/CHANGELOG.md?plain=1#L7-L22"
    title: "CHANGELOG.md lines 7–22"
---

Run `./scripts/check-local.sh` before pushing. It builds with pinned dependencies, runs debug Swift tests, invokes the Python CLI regression script on the debug executable, then runs optimized tests with testing enabled. It stops on the first failure. The [development checkout](../reference/status.md) uses local checks.[^script][^rules][^cli][^log]

# Selecting evidence

| Change | Automated starting point | Manual check IDs |
| --- | --- | --- |
| [Import](../workflows/import.md) or orientation | `ImporterTests`, `RawSampleTests` | IMP-1 through IMP-7 [^rules][^plan] |
| Selection, undo or Trash | `WindowTests`, `TrashTests` with disposable destinations | UI-3, AUF-2 through AUF-6 [^app][^plan][^rules] |
| [Edits](../workflows/development.md), masks or output | `RenderTests`, `BrushTests`, `ExportTests`, `LinearDNGTests` | ENT-6 through ENT-16, EXP-1 through EXP-9 [^plan][^rules] |
| XMP, backups or CLI | `SidecarTests`, `BackupTests`, `Tests/cli-regression.py` | SID-1 through SID-8, BAK-1 through BAK-6, CLI-1 through CLI-9 [^cli][^plan] |
| Language and documentation | `DocumentationTests`, `AppInfoTests` | SPR-1 through SPR-4 and UI-1 in both languages [^docs][^version][^plan] |

# Private samples

Set `FOLIO_ASSETS` to the main checkout’s `assets` directory from a worktree. The import and render suites each maintain a sample selector. They use the first and last filename per camera, file type and orientation category. `FOLIO_ALL_SAMPLES=1` opts into every file. RAW tests depend on `assets/RAW` and PureRAW tests need `assets/PureRAW<version>`. Record skips explicitly.[^raw][^render][^rules]

# Release boundary

Use a [new catalog](setup.md) and a copy from the prior release. Confirm a pre-migration backup where applicable. Run [scale checks](scale.md) separately. Follow the test manual’s sign-off list for all changed features. Offscreen AppKit tests leave full UI interaction, MapKit, system panels, real Trash, live external developers and third-party readers for manual checks.[^plan][^app][^rules]

Update the German changelog, `AppInfo.version`, README badge and version references together. Keep each English and German manual pair in step. Documentation tests compare structure and check IDs and resolve relative links in the root documents and top-level docs. Report what remains untested.[^guide][^version][^docs][^plan]

[^script]: [scripts/check-local.sh](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/scripts/check-local.sh)
[^rules]: [AGENTS.md](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/AGENTS.md)
[^plan]: [docs/TestManual.md](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/TestManual.md)
[^raw]: [Tests/FolioImportTests/RawSampleTests.swift lines 12–71](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Tests/FolioImportTests/RawSampleTests.swift#L12-L71)
[^render]: [Tests/FolioRenderTests/RawSampleTests.swift](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Tests/FolioRenderTests/RawSampleTests.swift)
[^app]: [Tests/FolioTests/WindowTests.swift](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Tests/FolioTests/WindowTests.swift)
[^docs]: [Tests/FolioCoreTests/DocumentationTests.swift](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Tests/FolioCoreTests/DocumentationTests.swift)
[^version]: [Tests/FolioCoreTests/AppInfoTests.swift](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Tests/FolioCoreTests/AppInfoTests.swift)
[^guide]: [docs/DeveloperGuide.md lines 745–775](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/DeveloperGuide.md?plain=1#L745-L775)
[^cli]: [Tests/cli-regression.py](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Tests/cli-regression.py)
[^log]: [CHANGELOG.md lines 7–22](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/CHANGELOG.md?plain=1#L7-L22)
