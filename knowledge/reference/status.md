---
type: Reference
title: "Version 0.9.3 and the development checkout"
description: "Separate the last named release from changes already present in the source and identify documented limits."
tags: [version, changelog, limitations]
generated: { by: "codex/gpt-6", at: "2026-12-16T18:28:28Z" }
sources:
  - id: info
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioCore/AppInfo.swift"
    title: "Sources/FolioCore/AppInfo.swift"
  - id: changes
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/CHANGELOG.md?plain=1#L7-L63"
    title: "CHANGELOG.md lines 7–63"
  - id: readme
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/README.md"
    title: "README.md"
  - id: manual
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/Manual.md?plain=1#L637-L653"
    title: "docs/Manual.md lines 637–653"
  - id: tests
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Tests/FolioCoreTests/AppInfoTests.swift"
    title: "Tests/FolioCoreTests/AppInfoTests.swift"
  - id: docs
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/README.md"
    title: "docs/README.md"
  - id: schema
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioCatalog/Catalog.swift#L251-L266"
    title: "Sources/FolioCatalog/Catalog.swift lines 251–266"
  - id: pr2
    resource: "https://github.com/HendrikReh/Folio/pull/2"
    title: "PR #2 – DNG import and export fixes"
  - id: regressions
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Tests/FolioImportTests/DNGRegressionTests.swift"
    title: "Tests/FolioImportTests/DNGRegressionTests.swift"
  - id: pr3
    resource: "https://github.com/HendrikReh/Folio/pull/3"
    title: "PR #3 – README, CLI and agent guidance"
  - id: agents
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/AGENTS.md?plain=1#L27-L58"
    title: "AGENTS.md lines 27–58"
  - id: pr5
    resource: "https://github.com/HendrikReh/Folio/pull/5"
    title: "PR #5 – XMP packet and IPTC field in DNG exports"
  - id: check
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/TestManual.md?plain=1#L344-L346"
    title: "docs/TestManual.md lines 344–346"
  - id: pr6
    resource: "https://github.com/HendrikReh/Folio/pull/6"
    title: "PR #6 – grid test timing and completion checks"
  - id: grid
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/TestManual.md?plain=1#L456-L469"
    title: "docs/TestManual.md lines 456–469"
---

`AppInfo.version` names **0.9.3**, released on 16 December 2026. This knowledge base describes the development checkout at `1e4c62d`. Its changelog distinguishes the numbered release from `Unveröffentlicht` (unreleased). The version string alone cannot tell you whether a build includes those changes.[^info][^changes][^tests]

# What changed when?

| Evidence | Capabilities |
| --- | --- |
| 0.9.3 | [Titles and descriptions](../catalog/metadata.md), searchable captions and [named face regions](../workflows/people.md) in files. The catalog adds `v13-captions`. [^changes][^schema] |
| Unreleased library work | [Window state and undo](../architecture/library-window.md), keyboard controls, Activity, current-result checks for [Trash](../workflows/cleanup.md) and full duplicate comparisons. [^changes][^readme] |
| Unreleased storage and tooling | Catalog-specific [backups](../workflows/backups.md), revision-aware [XMP writes](../workflows/sidecars.md), migrations through v15, [CLI](cli.md) UUID disambiguation and local checks replacing GitHub Actions. [^changes][^schema][^readme] |
| Unreleased fixes in [PR #2](https://github.com/HendrikReh/Folio/pull/2) | [DNG input checks](dng.md), capture offsets, source-name privacy, tiny RAW exports, and safe XMP rating parsing. [Synthetic regression tests](../playbooks/testing.md) also check the CLI exit status for partial failures. [^changes][^pr2][^regressions] |
| Documentation in [PR #3](https://github.com/HendrikReh/Folio/pull/3) | The README walks through a [disposable catalog](../playbooks/setup.md) and CLI examples. The [agent guide](../playbooks/agents.md) explains the optional Stack Overflow for Agents workflow. This PR changes guidance only. [^pr3][^readme][^agents] |
| Unreleased follow-up in [PR #5](https://github.com/HendrikReh/Folio/pull/5) | DNG exports wrap XMP in one packet and store IPTC as TIFF `LONG`. Manual check EXP-12 verifies both fields with ExifTool and reimport. [^pr5][^changes][^check] |
| Test coverage in [PR #6](https://github.com/HendrikReh/Folio/pull/6) | The [grid timing test](../playbooks/scale.md) waits for import and previews after measuring the rating update. The scale run repeats the test with large JPEGs. [^changes][^pr6][^grid] |

# Known boundaries

The target library is about 100,000 RAWs. [Synthetic scale measurements](../playbooks/scale.md) measure catalog performance. Check [camera coverage](cameras.md) separately. Smart previews are 2560-pixel HEICs, [DNG exports](dng.md) are rendered, and the feature list excludes AI noise reduction and nested collection sets. Face suggestions need review. Third-party interpretation of face regions remains untested in the documented snapshot.[^readme][^manual]

The [manuals](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/README.md) pair English and German versions for users, testers and developers. Use the changelog for release attribution and the cited implementation for checkout behavior.[^docs][^changes]

[^info]: [Sources/FolioCore/AppInfo.swift](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioCore/AppInfo.swift)
[^changes]: [CHANGELOG.md lines 7–63](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/CHANGELOG.md?plain=1#L7-L63)
[^readme]: [README.md](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/README.md)
[^manual]: [docs/Manual.md lines 637–653](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/Manual.md?plain=1#L637-L653)
[^tests]: [Tests/FolioCoreTests/AppInfoTests.swift](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Tests/FolioCoreTests/AppInfoTests.swift)
[^docs]: [docs/README.md](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/README.md)
[^schema]: [Sources/FolioCatalog/Catalog.swift lines 251–266](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioCatalog/Catalog.swift#L251-L266)
[^pr2]: [PR #2 – DNG import and export fixes](https://github.com/HendrikReh/Folio/pull/2)
[^regressions]: [Tests/FolioImportTests/DNGRegressionTests.swift](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Tests/FolioImportTests/DNGRegressionTests.swift)
[^pr3]: [PR #3 – README, CLI and agent guidance](https://github.com/HendrikReh/Folio/pull/3)
[^agents]: [AGENTS.md lines 27–58](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/AGENTS.md?plain=1#L27-L58)
[^pr5]: [PR #5 – XMP packet and IPTC field in DNG exports](https://github.com/HendrikReh/Folio/pull/5)
[^check]: [docs/TestManual.md lines 344–346](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/TestManual.md?plain=1#L344-L346)
[^pr6]: [PR #6 – grid test timing and completion checks](https://github.com/HendrikReh/Folio/pull/6)
[^grid]: [docs/TestManual.md lines 456–469](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/TestManual.md?plain=1#L456-L469)
