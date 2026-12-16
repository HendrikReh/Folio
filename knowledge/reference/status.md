---
type: Reference
title: "Version 0.9.3 and the development checkout"
description: "Separate the last named release from changes already present in the source and identify documented limits."
tags: [version, changelog, limitations]
generated: { by: "codex/gpt-6", at: "2026-12-16T15:54:53Z" }
sources:
  - id: info
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioCore/AppInfo.swift"
    title: "Sources/FolioCore/AppInfo.swift"
  - id: changes
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/CHANGELOG.md?plain=1#L7-L44"
    title: "CHANGELOG.md lines 7–44"
  - id: readme
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/README.md"
    title: "README.md"
  - id: manual
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/Manual.md?plain=1#L614-L630"
    title: "docs/Manual.md lines 614–630"
  - id: tests
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Tests/FolioCoreTests/AppInfoTests.swift"
    title: "Tests/FolioCoreTests/AppInfoTests.swift"
  - id: docs
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/README.md"
    title: "docs/README.md"
  - id: schema
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioCatalog/Catalog.swift#L251-L266"
    title: "Sources/FolioCatalog/Catalog.swift lines 251–266"
---

`AppInfo.version` names **0.9.3**, released on 16 December 2026. This knowledge base describes the development checkout at `3045b33`. Its changelog distinguishes the numbered release from `Unveröffentlicht` (unreleased). The version string alone cannot tell you whether a build includes those changes.[^info][^changes][^tests]

# What changed when?

| Evidence | Capabilities |
| --- | --- |
| 0.9.3 | [Titles and descriptions](../catalog/metadata.md), searchable captions and [named face regions](../workflows/people.md) in files. The catalog adds `v13-captions`. [^changes][^schema] |
| Unreleased library work | [Window state and undo](../architecture/library-window.md), keyboard controls, Activity, current-result checks for [Trash](../workflows/cleanup.md) and full duplicate comparisons. [^changes][^readme] |
| Unreleased storage and tooling | Catalog-specific [backups](../workflows/backups.md), revision-aware [XMP writes](../workflows/sidecars.md), migrations through v15, [CLI](cli.md) UUID disambiguation and local checks replacing GitHub Actions. [^changes][^schema][^readme] |

# Known boundaries

The target library is about 100,000 RAWs. [Synthetic scale measurements](../playbooks/scale.md) and [camera coverage](cameras.md) answer different questions. Smart previews are 2560-pixel HEICs, [DNG exports](dng.md) are rendered, and the feature list excludes AI noise reduction and nested collection sets. Face suggestions need review. Third-party interpretation of face regions remains untested in the documented snapshot.[^readme][^manual]

The [manuals](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/README.md) pair English and German versions for users, testers and developers. Use the changelog for release attribution and the cited implementation for checkout behavior.[^docs][^changes]

[^info]: [Sources/FolioCore/AppInfo.swift](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioCore/AppInfo.swift)
[^changes]: [CHANGELOG.md lines 7–44](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/CHANGELOG.md?plain=1#L7-L44)
[^readme]: [README.md](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/README.md)
[^manual]: [docs/Manual.md lines 614–630](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/Manual.md?plain=1#L614-L630)
[^tests]: [Tests/FolioCoreTests/AppInfoTests.swift](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Tests/FolioCoreTests/AppInfoTests.swift)
[^docs]: [docs/README.md](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/README.md)
[^schema]: [Sources/FolioCatalog/Catalog.swift lines 251–266](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioCatalog/Catalog.swift#L251-L266)
