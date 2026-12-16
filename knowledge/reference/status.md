---
type: Reference
title: "Version 0.9.3 and the development checkout"
description: "Distinguish release 0.9.3 from later changes to the catalog, rendering, CLI and tests."
tags: [version, changelog, limitations]
generated: { by: "codex/gpt-6", at: "2026-12-16T19:09:02Z" }
sources:
  - id: info
    resource: "https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Sources/FolioCore/AppInfo.swift"
    title: "Sources/FolioCore/AppInfo.swift"
  - id: changes
    resource: "https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/CHANGELOG.md?plain=1#L7-L70"
    title: "CHANGELOG.md lines 7–70"
  - id: readme
    resource: "https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/README.md"
    title: "README.md"
  - id: manual
    resource: "https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/docs/Manual.md?plain=1#L655-L671"
    title: "docs/Manual.md lines 655–671"
  - id: tests
    resource: "https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Tests/FolioCoreTests/AppInfoTests.swift"
    title: "Tests/FolioCoreTests/AppInfoTests.swift"
  - id: docs
    resource: "https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/docs/README.md"
    title: "docs/README.md"
  - id: schema
    resource: "https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Sources/FolioCatalog/Catalog.swift#L254-L269"
    title: "Sources/FolioCatalog/Catalog.swift lines 254–269"
  - id: pr2
    resource: "https://github.com/HendrikReh/Folio/pull/2"
    title: "PR #2 – DNG import and export fixes"
  - id: regressions
    resource: "https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Tests/FolioImportTests/DNGRegressionTests.swift"
    title: "Tests/FolioImportTests/DNGRegressionTests.swift"
  - id: pr3
    resource: "https://github.com/HendrikReh/Folio/pull/3"
    title: "PR #3 – README, CLI and agent guidance"
  - id: agents
    resource: "https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/AGENTS.md?plain=1#L27-L58"
    title: "AGENTS.md lines 27–58"
  - id: pr5
    resource: "https://github.com/HendrikReh/Folio/pull/5"
    title: "PR #5 – XMP packet and IPTC field in DNG exports"
  - id: check
    resource: "https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/docs/TestManual.md?plain=1#L343-L345"
    title: "docs/TestManual.md lines 343–345"
  - id: pr6
    resource: "https://github.com/HendrikReh/Folio/pull/6"
    title: "PR #6 – grid test timing and completion checks"
  - id: grid
    resource: "https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/docs/TestManual.md?plain=1#L472-L485"
    title: "docs/TestManual.md lines 472–485"
  - id: pr8
    resource: "https://github.com/HendrikReh/Folio/pull/8"
    title: "PR #8 – release the catalog lock when the last SQLite connection closes"
  - id: locking
    resource: "https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/docs/DeveloperGuide.md?plain=1#L213-L223"
    title: "docs/DeveloperGuide.md lines 213–223"
  - id: locktests
    resource: "https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Tests/FolioCatalogTests/BackupTests.swift#L223-L253"
    title: "Tests/FolioCatalogTests/BackupTests.swift lines 223–253"
  - id: pr9
    resource: "https://github.com/HendrikReh/Folio/pull/9"
    title: "PR #9 – RawTherapee profile and DNG color rendering"
  - id: profile
    resource: "https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/profiles/rawtherapee/Folio-Neutral-Plus-0.5.pp3"
    title: "profiles/rawtherapee/Folio-Neutral-Plus-0.5.pp3"
---

`AppInfo.version` names **0.9.3**, released on 16 December 2026. This knowledge base describes the development checkout at `94f30b9`. Its changelog distinguishes the numbered release from `Unveröffentlicht` (unreleased). The version string alone cannot tell you whether a build includes those changes.[^info][^changes][^tests]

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
| Unreleased catalog fix in [PR #8](https://github.com/HendrikReh/Folio/pull/8) | The [shared catalog lock](../catalog/storage.md) lasts through the last open SQLite connection. A snapshot can still block restore after the pool closes. Closing the final reader allows immediate restore even if GRDB retains its configuration. [^pr8][^locking][^locktests] |
| Unreleased profile in [PR #9](https://github.com/HendrikReh/Folio/pull/9) | The optional [RawTherapee 5.13 profile](dng.md) corrects the half-stop brightness difference from Neutral on Folio DNGs. The file encoding stays the same. [^changes][^pr9][^profile] |

# Known boundaries

The target library is about 100,000 RAWs. [Synthetic scale measurements](../playbooks/scale.md) measure catalog performance. Check [camera coverage](cameras.md) separately. Smart previews are 2560-pixel HEICs, [DNG exports](dng.md) are rendered, and the feature list excludes AI noise reduction and nested collection sets. Face suggestions need review. Third-party interpretation of face regions remains untested in the documented snapshot.[^readme][^manual]

The [manuals](https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/docs/README.md) pair English and German versions for users, testers and developers. Use the changelog for release attribution and the cited implementation for checkout behavior.[^docs][^changes]

[^info]: [Sources/FolioCore/AppInfo.swift](https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Sources/FolioCore/AppInfo.swift)
[^changes]: [CHANGELOG.md lines 7–70](https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/CHANGELOG.md?plain=1#L7-L70)
[^readme]: [README.md](https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/README.md)
[^manual]: [docs/Manual.md lines 655–671](https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/docs/Manual.md?plain=1#L655-L671)
[^tests]: [Tests/FolioCoreTests/AppInfoTests.swift](https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Tests/FolioCoreTests/AppInfoTests.swift)
[^docs]: [docs/README.md](https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/docs/README.md)
[^schema]: [Sources/FolioCatalog/Catalog.swift lines 254–269](https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Sources/FolioCatalog/Catalog.swift#L254-L269)
[^pr2]: [PR #2 – DNG import and export fixes](https://github.com/HendrikReh/Folio/pull/2)
[^regressions]: [Tests/FolioImportTests/DNGRegressionTests.swift](https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Tests/FolioImportTests/DNGRegressionTests.swift)
[^pr3]: [PR #3 – README, CLI and agent guidance](https://github.com/HendrikReh/Folio/pull/3)
[^agents]: [AGENTS.md lines 27–58](https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/AGENTS.md?plain=1#L27-L58)
[^pr5]: [PR #5 – XMP packet and IPTC field in DNG exports](https://github.com/HendrikReh/Folio/pull/5)
[^check]: [docs/TestManual.md lines 343–345](https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/docs/TestManual.md?plain=1#L343-L345)
[^pr6]: [PR #6 – grid test timing and completion checks](https://github.com/HendrikReh/Folio/pull/6)
[^grid]: [docs/TestManual.md lines 472–485](https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/docs/TestManual.md?plain=1#L472-L485)
[^pr8]: [PR #8 – release the catalog lock when the last SQLite connection closes](https://github.com/HendrikReh/Folio/pull/8)
[^locking]: [docs/DeveloperGuide.md lines 213–223](https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/docs/DeveloperGuide.md?plain=1#L213-L223)
[^locktests]: [Tests/FolioCatalogTests/BackupTests.swift lines 223–253](https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/Tests/FolioCatalogTests/BackupTests.swift#L223-L253)
[^pr9]: [PR #9 – RawTherapee profile and DNG color rendering](https://github.com/HendrikReh/Folio/pull/9)
[^profile]: [profiles/rawtherapee/Folio-Neutral-Plus-0.5.pp3](https://github.com/HendrikReh/Folio/blob/94f30b9732c0d31c04f14d819b5f24e33a4110f4/profiles/rawtherapee/Folio-Neutral-Plus-0.5.pp3)
