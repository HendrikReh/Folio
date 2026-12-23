---
type: Reference
title: "Version 0.11.0 and earlier releases"
description: "Look up what 0.11.0 and the releases before it added, how to upgrade a catalog, which build you have and which limits are known."
tags: [version, changelog, limitations, upgrade]
generated: { by: "claude-code/claude-opus-5-6", at: "2026-12-23T23:21:00Z" }
sources:
  - id: info
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/FolioCore/AppInfo.swift"
    title: "Sources/FolioCore/AppInfo.swift"
  - id: v0110
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/CHANGELOG.md?plain=1#L9-L107"
    title: "CHANGELOG.md lines 9–107"
  - id: v0101
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/CHANGELOG.md?plain=1#L109-L121"
    title: "CHANGELOG.md lines 109–121"
  - id: v0100
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/CHANGELOG.md?plain=1#L123-L209"
    title: "CHANGELOG.md lines 123–209"
  - id: v093
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/CHANGELOG.md?plain=1#L211-L244"
    title: "CHANGELOG.md lines 211–244"
  - id: readme
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/README.md?plain=1#L156-L210"
    title: "README.md lines 156–210"
  - id: manual
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/Manual.md?plain=1#L905-L921"
    title: "docs/Manual.md lines 905–921"
  - id: upgrade
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/Manual.md?plain=1#L38-L53"
    title: "docs/Manual.md lines 38–53"
  - id: masks
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/Manual.md?plain=1#L297-L474"
    title: "docs/Manual.md lines 297–474"
  - id: tests
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Tests/FolioCoreTests/AppInfoTests.swift"
    title: "Tests/FolioCoreTests/AppInfoTests.swift"
  - id: docs
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/README.md"
    title: "docs/README.md"
  - id: schema
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/FolioCatalog/Catalog.swift#L303-L328"
    title: "Sources/FolioCatalog/Catalog.swift lines 303–328"
  - id: release
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/DeveloperGuide.md?plain=1#L1113-L1168"
    title: "docs/DeveloperGuide.md lines 1113–1168"
  - id: locking
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/DeveloperGuide.md?plain=1#L226-L240"
    title: "docs/DeveloperGuide.md lines 226–240"
  - id: concurrency
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/DeveloperGuide.md?plain=1#L707-L752"
    title: "docs/DeveloperGuide.md lines 707–752"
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
  - id: about
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/Manual.md?plain=1#L776-L781"
    title: "docs/Manual.md lines 776–781"
---

`AppInfo.version` names **0.11.0**, released on 24 December 2026. This knowledge base describes that release at [`5b569f1`](https://github.com/HendrikReh/Folio/commit/5b569f1d9ced940b8c2002c822ff992c06192640), the commit tagged [`v0.11.0`](https://github.com/HendrikReh/Folio/releases/tag/v0.11.0).[^info][^v0110][^tests]

# Which build is this?

The version alone does not tell a release from a later build. **Folio › About Folio** also names the commit. “modified since” means that the build contained uncommitted changes, “unknown” that it was made without Git. **Copy Details** copies the version, commit, build, macOS, Mac and catalog schema for a bug report, without names or folders.[^about]

# What changed when?

| Version | Capabilities |
| --- | --- |
| 0.9.3, 16 December 2026 | [Titles and descriptions](../catalog/metadata.md), searchable captions and [named face regions](../workflows/people.md) in files. The catalog adds `v13-captions`. [^v093][^schema] |
| 0.10.0, 18 December 2026: developing | [Black-and-white mixer, luminosity masks and selection tools](../workflows/masks.md), mask export as TIFF, rotation, zoom and clipping warnings. [^v0100] |
| 0.10.0: library | One [library window](../architecture/library-window.md) with foldable panels, filmstrip and undo, photos and folders in one [import](../workflows/import.md) dialog, [color labels](../catalog/metadata.md) and full comparison of [duplicates](../workflows/cleanup.md). [^v0100] |
| 0.10.0: storage and tools | [Backups](../workflows/backups.md) per catalog, a [catalog lock](../catalog/storage.md) held through the last connection, revision-aware [XMP writes](../workflows/sidecars.md), migrations through `v16-color-labels`, [CLI](cli.md) UUID lookup and local checks in place of GitHub Actions. [^v0100][^schema][^locking] |
| 0.10.0: DNG | [Input checks](dng.md) including floating-point files, small and narrow exports, clean edges when reducing linear DNGs, capture offsets, source-name privacy and the optional RawTherapee profile. [^v0100] |
| 0.10.1, 18 December 2026 | The first ready-made Mac app. A double-click in [Develop](../workflows/development.md) resets one slider, and Temperature and Tint reset separately. [^v0101] |

# What is new in 0.11.0?

| Change | Where it matters |
| --- | --- |
| [Select Sky](https://github.com/HendrikReh/Folio/pull/36) | A new mask type. Version 0.10.1 can read it as a gradient. See [masks](../workflows/masks.md). [^pr36][^v0110][^masks] |
| Several catalogs ([PR #63](https://github.com/HendrikReh/Folio/pull/63), [PR #66](https://github.com/HendrikReh/Folio/pull/66)) | Create, open and switch catalogs. Folio checks the other catalog first and never replaces a missing one with an empty one. See [several catalogs](../catalog/switching.md). [^v0110] |
| Shared presets and external developers ([PR #59](https://github.com/HendrikReh/Folio/pull/59), [PR #60](https://github.com/HendrikReh/Folio/pull/60)) | Both apply to every catalog on the Mac. See [the shared list](../catalog/switching.md). [^v0110] |
| [Reworked window](https://github.com/HendrikReh/Folio/pull/47) | One header, separate View, Photo and Develop menus, `?` for all shortcuts and a filmstrip in Develop. See the [library window](../architecture/library-window.md). [^pr47][^v0110] |
| Section arrows in Develop ([PR #47](https://github.com/HendrikReh/Folio/pull/47), [PR #74](https://github.com/HendrikReh/Folio/pull/74)) | A dot shows where something changed and an arrow resets that [section](../workflows/development.md). In Local Adjustments it removes all masks. [^v0110] |
| [About window](https://github.com/HendrikReh/Folio/pull/68) | The commit of every build and details to copy, as described above. [^v0110][^about] |
| [Signed and notarized app](https://github.com/HendrikReh/Folio/pull/38) | The [release steps](../playbooks/testing.md) sign on the local Mac. GitHub only verifies published files. [^pr38][^release] |
| Faster background work ([PR #45](https://github.com/HendrikReh/Folio/pull/45), [PR #46](https://github.com/HendrikReh/Folio/pull/46), [PR #51](https://github.com/HendrikReh/Folio/pull/51)) | Up to four smart previews at once, earlier stops after a cancel and an [import](../workflows/import.md) that keeps its speed on a busy Mac. See [picture work](../architecture/picture-work.md). [^v0110][^concurrency][^pr51] |
| Less decoding in the grid and loupe ([PR #48](https://github.com/HendrikReh/Folio/pull/48), [PR #50](https://github.com/HendrikReh/Folio/pull/50), [PR #52](https://github.com/HendrikReh/Folio/pull/52)) | No thumbnails for cells already scrolled past, one decode for all faces on a photo and [name guesses](../workflows/people.md) only while the loupe is open. [^v0110][^pr52] |
| Fixes in the window ([PR #42](https://github.com/HendrikReh/Folio/pull/42), [PR #53](https://github.com/HendrikReh/Folio/pull/53)) | The loupe prepares a neighbor even if the other one is offline. Folders, collections and people keep their own sidebar rows. [^v0110] |
| Fixes in storage and output ([PR #43](https://github.com/HendrikReh/Folio/pull/43), [PR #44](https://github.com/HendrikReh/Folio/pull/44), [PR #49](https://github.com/HendrikReh/Folio/pull/49), [PR #56](https://github.com/HendrikReh/Folio/pull/56), [PR #57](https://github.com/HendrikReh/Folio/pull/57)) | Failed exports leave no temporary file, unreadable presets are reported, `folio-cli stats` says “unknown” in English and errors are counted beyond 50. A program that is just starting no longer keeps a [released lock](../catalog/storage.md). [^v0110][^locking] |

# Upgrading a catalog

Opening a 0.9.3 catalog writes a [backup](../workflows/backups.md) and then applies `v14` through `v16`. Catalogs from 0.10.0 and 0.10.1 open in 0.11.0 without a migration. Use 0.10.0 or later once a photo has luminosity masks or black-and-white mixes, and 0.11.0 or later once it has a sky mask.[^upgrade][^readme][^schema]

The first time 0.11.0 opens a catalog, it adds that catalog’s presets and external developers to the [shared list](../catalog/switching.md).[^v0110]

# Known boundaries

The target library is about 100,000 RAWs. [Synthetic scale measurements](../playbooks/scale.md) measure catalog performance. Check [camera coverage](cameras.md) separately. Smart previews are 2560-pixel HEICs, [DNG exports](dng.md) are rendered, and the feature list excludes AI noise reduction and nested collection sets. Face suggestions need review. Third-party interpretation of face regions, Lightroom and Adobe Camera Raw remain untested.[^readme][^manual]

The [manuals](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/README.md) pair English and German versions for users, testers and developers. Use the changelog for release attribution and the cited implementation for exact behavior.[^docs][^v0110]

[^info]: [Sources/FolioCore/AppInfo.swift](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/FolioCore/AppInfo.swift)
[^v0110]: [CHANGELOG.md lines 9–107](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/CHANGELOG.md?plain=1#L9-L107)
[^v0101]: [CHANGELOG.md lines 109–121](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/CHANGELOG.md?plain=1#L109-L121)
[^v0100]: [CHANGELOG.md lines 123–209](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/CHANGELOG.md?plain=1#L123-L209)
[^v093]: [CHANGELOG.md lines 211–244](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/CHANGELOG.md?plain=1#L211-L244)
[^readme]: [README.md lines 156–210](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/README.md?plain=1#L156-L210)
[^manual]: [docs/Manual.md lines 905–921](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/Manual.md?plain=1#L905-L921)
[^upgrade]: [docs/Manual.md lines 38–53](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/Manual.md?plain=1#L38-L53)
[^masks]: [docs/Manual.md lines 297–474](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/Manual.md?plain=1#L297-L474)
[^tests]: [Tests/FolioCoreTests/AppInfoTests.swift](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Tests/FolioCoreTests/AppInfoTests.swift)
[^docs]: [docs/README.md](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/README.md)
[^schema]: [Sources/FolioCatalog/Catalog.swift lines 303–328](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/FolioCatalog/Catalog.swift#L303-L328)
[^release]: [docs/DeveloperGuide.md lines 1113–1168](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/DeveloperGuide.md?plain=1#L1113-L1168)
[^locking]: [docs/DeveloperGuide.md lines 226–240](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/DeveloperGuide.md?plain=1#L226-L240)
[^concurrency]: [docs/DeveloperGuide.md lines 707–752](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/DeveloperGuide.md?plain=1#L707-L752)
[^pr36]: [PR #36 – automatic sky selection](https://github.com/HendrikReh/Folio/pull/36)
[^pr38]: [PR #38 – Developer ID and notarization](https://github.com/HendrikReh/Folio/pull/38)
[^pr47]: [PR #47 – window, menus and photo details](https://github.com/HendrikReh/Folio/pull/47)
[^pr51]: [PR #51 – import priority](https://github.com/HendrikReh/Folio/pull/51)
[^pr52]: [PR #52 – faces and guesses only in the loupe](https://github.com/HendrikReh/Folio/pull/52)
[^about]: [docs/Manual.md lines 776–781](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/Manual.md?plain=1#L776-L781)
