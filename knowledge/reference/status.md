---
type: Reference
title: "Version 0.13.0 and earlier releases"
description: "Look up what 0.13.0 and the releases before it added, how to upgrade a catalog, which build you have and which limits are known."
tags: [version, changelog, limitations, upgrade]
generated: { by: "claude-code/claude-opus-5-6", at: "2026-12-29T17:30:00Z" }
sources:
  - id: info
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCore/AppInfo.swift"
    title: "Sources/FolioCore/AppInfo.swift"
  - id: release
    resource: "https://github.com/HendrikReh/Folio/releases/tag/v0.13.0"
    title: "Folio 0.13.0 release notes"
  - id: v0130
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/CHANGELOG.md?plain=1#L9-L95"
    title: "CHANGELOG.md lines 9–95"
  - id: v0120
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/CHANGELOG.md?plain=1#L97-L154"
    title: "CHANGELOG.md lines 97–154"
  - id: v0110
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/CHANGELOG.md?plain=1#L156-L254"
    title: "CHANGELOG.md lines 156–254"
  - id: v0101
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/CHANGELOG.md?plain=1#L256-L268"
    title: "CHANGELOG.md lines 256–268"
  - id: v0100
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/CHANGELOG.md?plain=1#L270-L356"
    title: "CHANGELOG.md lines 270–356"
  - id: v093
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/CHANGELOG.md?plain=1#L358-L391"
    title: "CHANGELOG.md lines 358–391"
  - id: readme
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/README.md?plain=1#L177-L237"
    title: "README.md lines 177–237"
  - id: manual
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L1165-L1182"
    title: "docs/Manual.md lines 1165–1182"
  - id: upgrade
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L38-L57"
    title: "docs/Manual.md lines 38–57"
  - id: tests
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioCoreTests/AppInfoTests.swift"
    title: "Tests/FolioCoreTests/AppInfoTests.swift"
  - id: docs
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/README.md"
    title: "docs/README.md"
  - id: schema
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/Catalog.swift#L303-L364"
    title: "Sources/FolioCatalog/Catalog.swift lines 303–364"
  - id: locking
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L250-L264"
    title: "docs/DeveloperGuide.md lines 250–264"
  - id: gaps
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L1432-L1510"
    title: "docs/DeveloperGuide.md lines 1432–1510"
  - id: about
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L1013-L1018"
    title: "docs/Manual.md lines 1013–1018"
  - id: organizing
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L361-L391"
    title: "docs/Manual.md lines 361–391"
  - id: pr93
    resource: "https://github.com/HendrikReh/Folio/pull/93"
    title: "PR #93 – keywords above in the search, dragging in the sidebar"
  - id: pr94
    resource: "https://github.com/HendrikReh/Folio/pull/94"
    title: "PR #94 – exclude rejected photos instead of the Trash"
  - id: pr95
    resource: "https://github.com/HendrikReh/Folio/pull/95"
    title: "PR #95 – choose the photos of a folder before the import"
  - id: pr96
    resource: "https://github.com/HendrikReh/Folio/pull/96"
    title: "PR #96 – crash of the image analysis, thumbnails up to four photos"
  - id: pr97
    resource: "https://github.com/HendrikReh/Folio/pull/97"
    title: "PR #97 – keywords for an import"
  - id: pr99
    resource: "https://github.com/HendrikReh/Folio/pull/99"
    title: "PR #99 – copy photos on import"
  - id: pr100
    resource: "https://github.com/HendrikReh/Folio/pull/100"
    title: "PR #100 – photos without GPS reception"
  - id: pr101
    resource: "https://github.com/HendrikReh/Folio/pull/101"
    title: "PR #101 – name the copies by a pattern"
  - id: pr102
    resource: "https://github.com/HendrikReh/Folio/pull/102"
    title: "PR #102 – originals from Apple Photos"
  - id: pr103
    resource: "https://github.com/HendrikReh/Folio/pull/103"
    title: "PR #103 – damaged originals"
  - id: pr104
    resource: "https://github.com/HendrikReh/Folio/pull/104"
    title: "PR #104 – sharp thumbnails for JPEGs with a 160 px thumbnail"
  - id: pr105
    resource: "https://github.com/HendrikReh/Folio/pull/105"
    title: "PR #105 – write a thumbnail again if it cannot be decoded"
  - id: pr106
    resource: "https://github.com/HendrikReh/Folio/pull/106"
    title: "PR #106 – export a HEIC again if it cannot be decoded"
---

`AppInfo.version` names **0.13.0**, released on 29 December 2026. This knowledge base describes that release at [`2b26be9`](https://github.com/HendrikReh/Folio/commit/2b26be9e31a99a8d2574c7abcaba64fda65225c4), the commit tagged [`v0.13.0`](https://github.com/HendrikReh/Folio/releases/tag/v0.13.0).[^info][^v0130][^tests]

# Which build is this?

The version alone does not tell a release from a later build. **Folio › About Folio** also names the commit. “modified since” means that the build contained uncommitted changes, “unknown” that it was made without Git. **Copy Details** copies the version, commit, build, macOS, Mac and catalog schema for a bug report, without names or folders.[^about]

# What is new in 0.13.0?

| Change | Where it matters |
| --- | --- |
| Choosing before an import ([PR #95](https://github.com/HendrikReh/Folio/pull/95)) | A folder shows its photos first. Untick what you do not want. Single photos still [come in at once](../workflows/import.md). [^pr95][^v0130] |
| Keywords for an import ([PR #97](https://github.com/HendrikReh/Folio/pull/97)) | One field in the preview, or `--keywords` in the [CLI](cli.md), tags every photo of the [import](../workflows/import.md). [^pr97][^v0130] |
| Copying ([PR #99](https://github.com/HendrikReh/Folio/pull/99) and [PR #101](https://github.com/HendrikReh/Folio/pull/101)) | Folio [copies photos](../workflows/import.md) from a memory card into your folder, compares each copy with its source and names it by a pattern. [^pr99][^pr101][^v0130] |
| Apple Photos ([PR #102](https://github.com/HendrikReh/Folio/pull/102)) | **File › Copy from Apple Photos …** fetches the unedited originals. The packaged app only. [^pr102][^v0130] |
| Damaged originals ([PR #103](https://github.com/HendrikReh/Folio/pull/103)) | Import names incomplete RAWs. **Check Originals for Damage** and `folio-cli check` also read the RAW data of CR2 and most DNGs. See [damaged files](../workflows/cleanup.md). The catalog adds `v22-damaged-files`. [^pr103][^v0130][^schema] |
| Excluding instead of the Trash ([PR #94](https://github.com/HendrikReh/Folio/pull/94)) | [Rejected photos](../workflows/cleanup.md) leave the catalog and their files stay. A later import leaves them out. The catalog adds `v20-excluded-files`. [^pr94][^v0130][^schema] |
| Keywords above ([PR #93](https://github.com/HendrikReh/Folio/pull/93)) | [Search](../catalog/search.md) for “Places” finds a photo tagged “Iceland”. The catalog adds `v19-search-keywords-above`. [^pr93][^v0130][^schema] |
| Dragging in the sidebar ([PR #93](https://github.com/HendrikReh/Folio/pull/93)) | [Collections and groups](../catalog/filters.md) move with the mouse, and ⌘Z takes it back. [^pr93][^v0130] |
| Larger thumbnails ([PR #96](https://github.com/HendrikReh/Folio/pull/96)) | The slider goes on until [four photos](../architecture/library-window.md) fill the grid. [^pr96][^v0130] |
| Map ([PR #100](https://github.com/HendrikReh/Folio/pull/100)) | Photos taken without GPS reception no longer appear at [0°/0°](../catalog/analysis.md). The catalog adds `v21-places-without-reception`. [^pr100][^v0130][^schema] |
| Checked HEIC files ([PR #105](https://github.com/HendrikReh/Folio/pull/105) and [PR #106](https://github.com/HendrikReh/Folio/pull/106)) | Folio decodes every [thumbnail, preview](../workflows/previews.md) and exported HEIC after writing it. [^pr105][^pr106][^v0130] |
| Other fixes ([PR #96](https://github.com/HendrikReh/Folio/pull/96) and [PR #104](https://github.com/HendrikReh/Folio/pull/104)) | Image analysis no longer crashes on a [face in the corner](../workflows/people.md). JPEGs in 4:3 are [sharp in the grid](../workflows/previews.md). [^pr96][^pr104][^v0130] |

Two habits change. **Exclude … from the Catalog …** replaces moving rejected photos to the Trash. A running import can be cancelled at the bottom of the window and keeps what is already in.[^v0130]

# What changed when?

| Version | Capabilities |
| --- | --- |
| 0.9.3, 16 December 2026 | [Titles and descriptions](../catalog/metadata.md), searchable captions and [named face regions](../workflows/people.md) in files. The catalog adds `v13-captions`. [^v093][^schema] |
| 0.10.0, 18 December 2026: developing | [Black-and-white mixer, luminosity masks and selection tools](../workflows/masks.md), mask export as TIFF, rotation, zoom and clipping warnings. [^v0100] |
| 0.10.0: library | One [library window](../architecture/library-window.md) with foldable panels, filmstrip and undo, photos and folders in one [import](../workflows/import.md) dialog, [color labels](../catalog/metadata.md) and full comparison of [duplicates](../workflows/cleanup.md). [^v0100] |
| 0.10.0: storage and tools | [Backups](../workflows/backups.md) per catalog, a [catalog lock](../catalog/storage.md) held through the last connection, revision-aware [XMP writes](../workflows/sidecars.md), migrations through `v16-color-labels`, [CLI](cli.md) UUID lookup and local checks in place of GitHub Actions. [^v0100][^schema][^locking] |
| 0.10.0: DNG | [Input checks](dng.md) including floating-point files, small and narrow exports, clean edges when reducing linear DNGs, capture offsets, source-name privacy and the optional RawTherapee profile. [^v0100] |
| 0.10.1, 18 December 2026 | The first ready-made Mac app. A double-click in [Develop](../workflows/development.md) resets one slider, and Temperature and Tint reset separately. [^v0101] |
| 0.11.0, 24 December 2026: developing | [Select Sky](../workflows/masks.md) as a new mask type. A dot marks each changed [section](../workflows/development.md) and an arrow resets it. [^v0110] |
| 0.11.0: library | [Several catalogs](../catalog/switching.md) with shared presets and external developers. A [reworked window](../architecture/library-window.md) with one header, separate View, Photo and Develop menus and `?` for all shortcuts. [^v0110] |
| 0.11.0: speed | Up to four smart previews at once, earlier stops after a cancel, less decoding in the grid and loupe and an [import](../workflows/import.md) that keeps its speed on a busy Mac. See [picture work](../architecture/picture-work.md). [^v0110] |
| 0.11.0: storage and tools | The About window, a [signed and notarized app](../playbooks/testing.md), no temporary files after failed exports and a [catalog lock](../catalog/storage.md) that a starting program no longer keeps. [^v0110][^locking] |
| 0.12.0, 25 December 2026: other programs | [Round trip to an image editor](../workflows/editors.md) with a 16-bit TIFF. Results from PureRAW [stacked on their RAW](../workflows/stacks.md), and photos opened from the Finder. PNG with 16 bits on [export](../workflows/export.md). The catalog adds `v17-image-editors`. [^v0120][^schema] |
| 0.12.0: library | [Rules](../catalog/filters.md) of smart collections that you can change, and groups of collections. Auto Advance, keys for rotating and menus in the chosen language in the [library window](../architecture/library-window.md). The catalog adds `v18-collection-groups`. [^v0120][^schema] |

# Upgrading a catalog

The first time 0.13.0 opens an older catalog, it writes a [backup](../workflows/backups.md) and then updates the database. At 100,000 photos the new search index takes a few seconds.[^upgrade][^v0130]

| Catalog last opened in | Steps applied |
| --- | --- |
| 0.9.3 | `v14` through `v22` [^schema] |
| 0.10.0, 0.10.1 or 0.11.0 | `v17` through `v22` [^schema] |
| 0.12.0 | `v19` through `v22` [^schema] |

This was tried before the release with a catalog made by 0.12.0. The backup came first, and photos and ratings were unchanged. Version 0.12.0 could open, import into and export from the updated catalog.[^release]

| Opened again in | What differs |
| --- | --- |
| 0.12.0 | It imports [excluded photos](../workflows/cleanup.md) again and shows smart collections that look for damaged files as empty. [^v0130] |
| 0.11.0 | It also shows all collections in one list and smart collections with the rules of 0.12.0 as empty. [^organizing] |
| 0.10.1 or earlier | It can read a sky mask as a gradient. Luminosity masks and black-and-white mixes need 0.10.0 or later. [^readme] |

The first time 0.11.0 or later opens a catalog, it adds that catalog’s presets and external developers to the [shared list](../catalog/switching.md).[^v0110]

# Known boundaries

The target library is about 100,000 RAWs. [Synthetic scale measurements](../playbooks/scale.md) measure catalog performance. A trial run used about 70,000 real photos. Check [camera coverage](cameras.md) separately. Smart previews are 2560-pixel HEICs, [DNG exports](dng.md) are rendered, and the feature list excludes AI noise reduction. Of the [image editors](../workflows/editors.md) only Affinity 3.2.3 has been tried. Folio does not follow a copy that you rename or save under another name. [Copying](../workflows/import.md) was tried with FAT32 and exFAT disk images and not with a real card, Apple Photos with two JPEGs. Damaged RAW data is found only in CR2 and losslessly compressed DNGs. Face suggestions need review. Third-party interpretation of face regions, Lightroom and Adobe Camera Raw remain untested.[^readme][^manual][^gaps]

The [manuals](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/README.md) pair English and German versions for users, testers and developers. Use the changelog for release attribution and the cited implementation for exact behavior.[^docs][^v0130]

[^info]: [Sources/FolioCore/AppInfo.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCore/AppInfo.swift)
[^release]: [Folio 0.13.0 release notes](https://github.com/HendrikReh/Folio/releases/tag/v0.13.0)
[^v0130]: [CHANGELOG.md lines 9–95](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/CHANGELOG.md?plain=1#L9-L95)
[^v0120]: [CHANGELOG.md lines 97–154](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/CHANGELOG.md?plain=1#L97-L154)
[^v0110]: [CHANGELOG.md lines 156–254](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/CHANGELOG.md?plain=1#L156-L254)
[^v0101]: [CHANGELOG.md lines 256–268](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/CHANGELOG.md?plain=1#L256-L268)
[^v0100]: [CHANGELOG.md lines 270–356](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/CHANGELOG.md?plain=1#L270-L356)
[^v093]: [CHANGELOG.md lines 358–391](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/CHANGELOG.md?plain=1#L358-L391)
[^readme]: [README.md lines 177–237](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/README.md?plain=1#L177-L237)
[^manual]: [docs/Manual.md lines 1165–1182](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L1165-L1182)
[^upgrade]: [docs/Manual.md lines 38–57](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L38-L57)
[^tests]: [Tests/FolioCoreTests/AppInfoTests.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioCoreTests/AppInfoTests.swift)
[^docs]: [docs/README.md](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/README.md)
[^schema]: [Sources/FolioCatalog/Catalog.swift lines 303–364](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/Catalog.swift#L303-L364)
[^locking]: [docs/DeveloperGuide.md lines 250–264](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L250-L264)
[^gaps]: [docs/DeveloperGuide.md lines 1432–1510](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L1432-L1510)
[^about]: [docs/Manual.md lines 1013–1018](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L1013-L1018)
[^organizing]: [docs/Manual.md lines 361–391](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L361-L391)
[^pr93]: [PR #93 – keywords above in the search, dragging in the sidebar](https://github.com/HendrikReh/Folio/pull/93)
[^pr94]: [PR #94 – exclude rejected photos instead of the Trash](https://github.com/HendrikReh/Folio/pull/94)
[^pr95]: [PR #95 – choose the photos of a folder before the import](https://github.com/HendrikReh/Folio/pull/95)
[^pr96]: [PR #96 – crash of the image analysis, thumbnails up to four photos](https://github.com/HendrikReh/Folio/pull/96)
[^pr97]: [PR #97 – keywords for an import](https://github.com/HendrikReh/Folio/pull/97)
[^pr99]: [PR #99 – copy photos on import](https://github.com/HendrikReh/Folio/pull/99)
[^pr100]: [PR #100 – photos without GPS reception](https://github.com/HendrikReh/Folio/pull/100)
[^pr101]: [PR #101 – name the copies by a pattern](https://github.com/HendrikReh/Folio/pull/101)
[^pr102]: [PR #102 – originals from Apple Photos](https://github.com/HendrikReh/Folio/pull/102)
[^pr103]: [PR #103 – damaged originals](https://github.com/HendrikReh/Folio/pull/103)
[^pr104]: [PR #104 – sharp thumbnails for JPEGs with a 160 px thumbnail](https://github.com/HendrikReh/Folio/pull/104)
[^pr105]: [PR #105 – write a thumbnail again if it cannot be decoded](https://github.com/HendrikReh/Folio/pull/105)
[^pr106]: [PR #106 – export a HEIC again if it cannot be decoded](https://github.com/HendrikReh/Folio/pull/106)
