---
type: Reference
title: "Version 0.10.1 and the development checkout"
description: "Tell releases 0.10.0 and 0.10.1 apart from later changes to the window, sky masks, background work and tests."
tags: [version, changelog, limitations, upgrade]
generated: { by: "claude-code/claude-opus-5-6", at: "2026-12-22T16:17:32Z" }
sources:
  - id: info
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioCore/AppInfo.swift"
    title: "Sources/FolioCore/AppInfo.swift"
  - id: unreleased
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/CHANGELOG.md?plain=1#L7-L69"
    title: "CHANGELOG.md lines 7–69"
  - id: v0101
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/CHANGELOG.md?plain=1#L71-L84"
    title: "CHANGELOG.md lines 71–84"
  - id: v0100
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/CHANGELOG.md?plain=1#L85-L171"
    title: "CHANGELOG.md lines 85–171"
  - id: v093
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/CHANGELOG.md?plain=1#L173-L206"
    title: "CHANGELOG.md lines 173–206"
  - id: readme
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/README.md?plain=1#L153-L204"
    title: "README.md lines 153–204"
  - id: manual
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/Manual.md?plain=1#L860-L876"
    title: "docs/Manual.md lines 860–876"
  - id: upgrade
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/Manual.md?plain=1#L39-L53"
    title: "docs/Manual.md lines 39–53"
  - id: masks
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/Manual.md?plain=1#L274-L448"
    title: "docs/Manual.md lines 274–448"
  - id: tests
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Tests/FolioCoreTests/AppInfoTests.swift"
    title: "Tests/FolioCoreTests/AppInfoTests.swift"
  - id: docs
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/README.md"
    title: "docs/README.md"
  - id: schema
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioCatalog/Catalog.swift#L254-L280"
    title: "Sources/FolioCatalog/Catalog.swift lines 254–280"
  - id: release
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/DeveloperGuide.md?plain=1#L1021-L1072"
    title: "docs/DeveloperGuide.md lines 1021–1072"
  - id: locking
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/DeveloperGuide.md?plain=1#L215-L225"
    title: "docs/DeveloperGuide.md lines 215–225"
  - id: concurrency
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/DeveloperGuide.md?plain=1#L662-L707"
    title: "docs/DeveloperGuide.md lines 662–707"
  - id: pr36
    resource: "https://github.com/HendrikReh/Folio/pull/36"
    title: "PR #36 – automatic sky selection"
  - id: pr38
    resource: "https://github.com/HendrikReh/Folio/pull/38"
    title: "PR #38 – Developer ID and notarization"
  - id: pr47
    resource: "https://github.com/HendrikReh/Folio/pull/47"
    title: "PR #47 – window, menus and photo details"
  - id: pr51
    resource: "https://github.com/HendrikReh/Folio/pull/51"
    title: "PR #51 – import priority"
  - id: pr52
    resource: "https://github.com/HendrikReh/Folio/pull/52"
    title: "PR #52 – faces and guesses only in the loupe"
---

`AppInfo.version` names **0.10.1**, released on 18 December 2026. This knowledge base describes the development checkout at [`f3c88d3`](https://github.com/HendrikReh/Folio/commit/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6). The changelog lists what came after the release under `Unveröffentlicht` (unreleased). The version string alone cannot tell you whether a build includes those changes.[^info][^unreleased][^tests]

# What changed when?

| Version | Capabilities |
| --- | --- |
| 0.9.3, 16 December 2026 | [Titles and descriptions](../catalog/metadata.md), searchable captions and [named face regions](../workflows/people.md) in files. The catalog adds `v13-captions`. [^v093][^schema] |
| 0.10.0, 18 December 2026: developing | [Black-and-white mixer, luminosity masks and selection tools](../workflows/masks.md), mask export as TIFF, rotation, zoom and clipping warnings. [^v0100] |
| 0.10.0: library | One [library window](../architecture/library-window.md) with foldable panels, filmstrip and undo, photos and folders in one [import](../workflows/import.md) dialog, [color labels](../catalog/metadata.md) and full comparison of [duplicates](../workflows/cleanup.md). [^v0100] |
| 0.10.0: storage and tools | [Backups](../workflows/backups.md) per catalog, a [catalog lock](../catalog/storage.md) held through the last connection, revision-aware [XMP writes](../workflows/sidecars.md), migrations through `v16-color-labels`, [CLI](cli.md) UUID lookup and local checks in place of GitHub Actions. [^v0100][^schema][^locking] |
| 0.10.0: DNG | [Input checks](dng.md) including floating-point files, small and narrow exports, clean edges when reducing linear DNGs, capture offsets, source-name privacy and the optional RawTherapee profile. [^v0100] |
| 0.10.1, 18 December 2026 | The first ready-made Mac app. A double-click in [Develop](../workflows/development.md) resets one slider, and Temperature and Tint reset separately. [^v0101] |

# What is only in the development checkout?

| Change | Where it matters |
| --- | --- |
| [Select Sky](https://github.com/HendrikReh/Folio/pull/36) | A new mask type. Version 0.10.1 can read it as a gradient, so reopen such edits with the development build. See [masks](../workflows/masks.md). [^pr36][^unreleased][^masks] |
| [Signed and notarized app](https://github.com/HendrikReh/Folio/pull/38) | The [release steps](../playbooks/testing.md) sign on the local Mac. GitHub only verifies published files. [^pr38][^release] |
| [Reworked window](https://github.com/HendrikReh/Folio/pull/47) | One header, separate View, Photo and Develop menus, `?` for all shortcuts, a filmstrip in Develop, and dots and reset arrows per Develop section. See the [library window](../architecture/library-window.md). [^pr47][^unreleased] |
| Faster background work ([PR #45](https://github.com/HendrikReh/Folio/pull/45), [PR #46](https://github.com/HendrikReh/Folio/pull/46), [PR #51](https://github.com/HendrikReh/Folio/pull/51)) | Up to four smart previews at once, earlier stops after a cancel and an [import](../workflows/import.md) that keeps its speed on a busy Mac. See [picture work](../architecture/picture-work.md). [^unreleased][^concurrency][^pr51] |
| Less decoding in the grid and loupe ([PR #48](https://github.com/HendrikReh/Folio/pull/48), [PR #50](https://github.com/HendrikReh/Folio/pull/50), [PR #52](https://github.com/HendrikReh/Folio/pull/52)) | No thumbnails for cells already scrolled past, one decode for all faces on a photo and [name guesses](../workflows/people.md) only while the loupe is open. [^unreleased][^pr52] |
| Fixes ([PR #42](https://github.com/HendrikReh/Folio/pull/42), [PR #43](https://github.com/HendrikReh/Folio/pull/43), [PR #44](https://github.com/HendrikReh/Folio/pull/44), [PR #49](https://github.com/HendrikReh/Folio/pull/49)) | The loupe prepares a neighbor even if the other one is offline, failed exports leave no temporary file, `folio-cli stats` says “unknown” in English, and unreadable presets are reported. [^unreleased] |

# Upgrading a catalog

Opening a 0.9.3 catalog writes a [backup](../workflows/backups.md) and then applies `v14` through `v16`. Catalogs from 0.10.0 open in 0.10.1 without a migration. Use 0.10.0 or later once a photo has the newer masks or mixes.[^upgrade][^readme][^schema]

# Known boundaries

The target library is about 100,000 RAWs. [Synthetic scale measurements](../playbooks/scale.md) measure catalog performance. Check [camera coverage](cameras.md) separately. Smart previews are 2560-pixel HEICs, [DNG exports](dng.md) are rendered, and the feature list excludes AI noise reduction and nested collection sets. Face suggestions need review. Third-party interpretation of face regions, Lightroom and Adobe Camera Raw remain untested.[^readme][^manual]

The [manuals](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/README.md) pair English and German versions for users, testers and developers. Use the changelog for release attribution and the cited implementation for checkout behavior.[^docs][^unreleased]

[^info]: [Sources/FolioCore/AppInfo.swift](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioCore/AppInfo.swift)
[^unreleased]: [CHANGELOG.md lines 7–69](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/CHANGELOG.md?plain=1#L7-L69)
[^v0101]: [CHANGELOG.md lines 71–84](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/CHANGELOG.md?plain=1#L71-L84)
[^v0100]: [CHANGELOG.md lines 85–171](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/CHANGELOG.md?plain=1#L85-L171)
[^v093]: [CHANGELOG.md lines 173–206](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/CHANGELOG.md?plain=1#L173-L206)
[^readme]: [README.md lines 153–204](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/README.md?plain=1#L153-L204)
[^manual]: [docs/Manual.md lines 860–876](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/Manual.md?plain=1#L860-L876)
[^upgrade]: [docs/Manual.md lines 39–53](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/Manual.md?plain=1#L39-L53)
[^masks]: [docs/Manual.md lines 274–448](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/Manual.md?plain=1#L274-L448)
[^tests]: [Tests/FolioCoreTests/AppInfoTests.swift](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Tests/FolioCoreTests/AppInfoTests.swift)
[^docs]: [docs/README.md](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/README.md)
[^schema]: [Sources/FolioCatalog/Catalog.swift lines 254–280](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioCatalog/Catalog.swift#L254-L280)
[^release]: [docs/DeveloperGuide.md lines 1021–1072](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/DeveloperGuide.md?plain=1#L1021-L1072)
[^locking]: [docs/DeveloperGuide.md lines 215–225](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/DeveloperGuide.md?plain=1#L215-L225)
[^concurrency]: [docs/DeveloperGuide.md lines 662–707](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/DeveloperGuide.md?plain=1#L662-L707)
[^pr36]: [PR #36 – automatic sky selection](https://github.com/HendrikReh/Folio/pull/36)
[^pr38]: [PR #38 – Developer ID and notarization](https://github.com/HendrikReh/Folio/pull/38)
[^pr47]: [PR #47 – window, menus and photo details](https://github.com/HendrikReh/Folio/pull/47)
[^pr51]: [PR #51 – import priority](https://github.com/HendrikReh/Folio/pull/51)
[^pr52]: [PR #52 – faces and guesses only in the loupe](https://github.com/HendrikReh/Folio/pull/52)
