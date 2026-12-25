---
type: Reference
title: "Version 0.12.0 and earlier releases"
description: "Look up what 0.12.0 and the releases before it added, how to upgrade a catalog, which build you have and which limits are known."
tags: [version, changelog, limitations, upgrade]
generated: { by: "claude-code/claude-opus-5-6", at: "2026-12-25T13:33:34Z" }
sources:
  - id: info
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioCore/AppInfo.swift"
    title: "Sources/FolioCore/AppInfo.swift"
  - id: v0120
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/CHANGELOG.md?plain=1#L9-L66"
    title: "CHANGELOG.md lines 9–66"
  - id: v0110
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/CHANGELOG.md?plain=1#L68-L166"
    title: "CHANGELOG.md lines 68–166"
  - id: v0101
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/CHANGELOG.md?plain=1#L168-L180"
    title: "CHANGELOG.md lines 168–180"
  - id: v0100
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/CHANGELOG.md?plain=1#L182-L268"
    title: "CHANGELOG.md lines 182–268"
  - id: v093
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/CHANGELOG.md?plain=1#L270-L303"
    title: "CHANGELOG.md lines 270–303"
  - id: readme
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/README.md?plain=1#L164-L217"
    title: "README.md lines 164–217"
  - id: manual
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/Manual.md?plain=1#L995-L1010"
    title: "docs/Manual.md lines 995–1010"
  - id: upgrade
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/Manual.md?plain=1#L38-L55"
    title: "docs/Manual.md lines 38–55"
  - id: tests
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Tests/FolioCoreTests/AppInfoTests.swift"
    title: "Tests/FolioCoreTests/AppInfoTests.swift"
  - id: docs
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/README.md"
    title: "docs/README.md"
  - id: schema
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioCatalog/Catalog.swift#L303-L343"
    title: "Sources/FolioCatalog/Catalog.swift lines 303–343"
  - id: locking
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/DeveloperGuide.md?plain=1#L242-L256"
    title: "docs/DeveloperGuide.md lines 242–256"
  - id: gaps
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/DeveloperGuide.md?plain=1#L1235-L1276"
    title: "docs/DeveloperGuide.md lines 1235–1276"
  - id: about
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/Manual.md?plain=1#L857-L862"
    title: "docs/Manual.md lines 857–862"
  - id: pr82
    resource: "https://github.com/HendrikReh/Folio/pull/82"
    title: "PR #82 – PNG with 16 bits per channel"
  - id: pr85
    resource: "https://github.com/HendrikReh/Folio/pull/85"
    title: "PR #85 – round trip to Affinity"
  - id: pr86
    resource: "https://github.com/HendrikReh/Folio/pull/86"
    title: "PR #86 – PureRAW results opened in Folio"
  - id: pr87
    resource: "https://github.com/HendrikReh/Folio/pull/87"
    title: "PR #87 – smart collection rules and Auto Advance"
  - id: pr88
    resource: "https://github.com/HendrikReh/Folio/pull/88"
    title: "PR #88 – collection groups and rotation keys"
  - id: pr89
    resource: "https://github.com/HendrikReh/Folio/pull/89"
    title: "PR #89 – release 0.12.0 and the menu language"
---

`AppInfo.version` names **0.12.0**, released on 25 December 2026. This knowledge base describes that release at [`18e5152`](https://github.com/HendrikReh/Folio/commit/18e515242ada559c455763669350b4d9a03258c7), the commit tagged [`v0.12.0`](https://github.com/HendrikReh/Folio/releases/tag/v0.12.0).[^info][^v0120][^tests]

# Which build is this?

The version alone does not tell a release from a later build. **Folio › About Folio** also names the commit. “modified since” means that the build contained uncommitted changes, “unknown” that it was made without Git. **Copy Details** copies the version, commit, build, macOS, Mac and catalog schema for a bug report, without names or folders.[^about]

# What is new in 0.12.0?

| Change | Where it matters |
| --- | --- |
| Image editors ([PR #85](https://github.com/HendrikReh/Folio/pull/85)) | **Photo › Edit In › Affinity** opens the developed photo as a 16-bit TIFF, and Folio shows every later save. See the [round trip to an image editor](../workflows/editors.md). The catalog adds `v17-image-editors`. [^pr85][^v0120][^schema] |
| Results from PureRAW ([PR #86](https://github.com/HendrikReh/Folio/pull/86)) | The Finder and PureRAW can open photos with Folio. A result is [stacked on its RAW](../workflows/stacks.md) at [import](../workflows/import.md), in either order. **Find Older Results** does this for photos already there. [^pr86][^v0120] |
| Smart collection rules ([PR #87](https://github.com/HendrikReh/Folio/pull/87)) | Build a [rule](../catalog/filters.md) from conditions and change it later. Photos meet all, at least one or none of them. [^pr87][^v0120] |
| Auto Advance ([PR #87](https://github.com/HendrikReh/Folio/pull/87)) | The next photo follows after `P`, `X`, `U` and `0` through `5`, always or while Caps Lock is on. See the [library window](../architecture/library-window.md). [^pr87][^v0120] |
| Groups of collections ([PR #88](https://github.com/HendrikReh/Folio/pull/88)) | Collections and groups go into [groups](../catalog/filters.md). The catalog adds `v18-collection-groups`. [^pr88][^v0120][^schema] |
| Rotating with keys ([PR #88](https://github.com/HendrikReh/Folio/pull/88)) | ⌘[ and ⌘] turn the selected photos, ⌘Ö and ⌘Ä on a German keyboard. [^pr88][^v0120] |
| PNG with 16 bits ([PR #82](https://github.com/HendrikReh/Folio/pull/82)) | A choice in the [export](../workflows/export.md) dialog and `--png-depth 16` in the [CLI](cli.md). The default stays at 8 bits. [^pr82][^v0120] |
| Menus in the chosen language ([PR #89](https://github.com/HendrikReh/Folio/pull/89)) | They change at once. Before, a menu kept the old language until something else in it changed. [^pr89][^v0120] |

Three existing commands behave differently. **New Smart Collection …** replaces “New Smart Collection from Filter …”. A handoff to a [RAW developer](../workflows/stacks.md) goes back to the first original, even from an image editor’s TIFF. `folio-cli external collect --all` also searches all photos in the catalog.[^v0120]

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

# Upgrading a catalog

The first time 0.12.0 opens an older catalog, it writes a [backup](../workflows/backups.md) and then updates the database.[^upgrade]

| Catalog last opened in | Steps applied |
| --- | --- |
| 0.9.3 | `v14` through `v18` [^schema] |
| 0.10.0, 0.10.1 or 0.11.0 | `v17` and `v18` [^schema] |

Version 0.11.0 can still open the updated catalog. It shows all collections in one list and smart collections with new kinds of rule as empty. Use 0.11.0 or later once a photo has a sky mask, because 0.10.1 can read it as a gradient. Luminosity masks and black-and-white mixes need 0.10.0 or later.[^readme][^upgrade]

The first time 0.11.0 or later opens a catalog, it adds that catalog’s presets and external developers to the [shared list](../catalog/switching.md).[^v0110]

# Known boundaries

The target library is about 100,000 RAWs. [Synthetic scale measurements](../playbooks/scale.md) measure catalog performance. Check [camera coverage](cameras.md) separately. Smart previews are 2560-pixel HEICs, [DNG exports](dng.md) are rendered, and the feature list excludes AI noise reduction. Of the [image editors](../workflows/editors.md) only Affinity 3.2.3 has been tried. Folio does not follow a copy that you rename or save under another name. Face suggestions need review. Third-party interpretation of face regions, Lightroom and Adobe Camera Raw remain untested.[^readme][^manual][^gaps]

The [manuals](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/README.md) pair English and German versions for users, testers and developers. Use the changelog for release attribution and the cited implementation for exact behavior.[^docs][^v0120]

[^info]: [Sources/FolioCore/AppInfo.swift](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioCore/AppInfo.swift)
[^v0120]: [CHANGELOG.md lines 9–66](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/CHANGELOG.md?plain=1#L9-L66)
[^v0110]: [CHANGELOG.md lines 68–166](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/CHANGELOG.md?plain=1#L68-L166)
[^v0101]: [CHANGELOG.md lines 168–180](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/CHANGELOG.md?plain=1#L168-L180)
[^v0100]: [CHANGELOG.md lines 182–268](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/CHANGELOG.md?plain=1#L182-L268)
[^v093]: [CHANGELOG.md lines 270–303](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/CHANGELOG.md?plain=1#L270-L303)
[^readme]: [README.md lines 164–217](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/README.md?plain=1#L164-L217)
[^manual]: [docs/Manual.md lines 995–1010](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/Manual.md?plain=1#L995-L1010)
[^upgrade]: [docs/Manual.md lines 38–55](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/Manual.md?plain=1#L38-L55)
[^tests]: [Tests/FolioCoreTests/AppInfoTests.swift](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Tests/FolioCoreTests/AppInfoTests.swift)
[^docs]: [docs/README.md](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/README.md)
[^schema]: [Sources/FolioCatalog/Catalog.swift lines 303–343](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioCatalog/Catalog.swift#L303-L343)
[^locking]: [docs/DeveloperGuide.md lines 242–256](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/DeveloperGuide.md?plain=1#L242-L256)
[^gaps]: [docs/DeveloperGuide.md lines 1235–1276](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/DeveloperGuide.md?plain=1#L1235-L1276)
[^about]: [docs/Manual.md lines 857–862](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/Manual.md?plain=1#L857-L862)
[^pr82]: [PR #82 – PNG with 16 bits per channel](https://github.com/HendrikReh/Folio/pull/82)
[^pr85]: [PR #85 – round trip to Affinity](https://github.com/HendrikReh/Folio/pull/85)
[^pr86]: [PR #86 – PureRAW results opened in Folio](https://github.com/HendrikReh/Folio/pull/86)
[^pr87]: [PR #87 – smart collection rules and Auto Advance](https://github.com/HendrikReh/Folio/pull/87)
[^pr88]: [PR #88 – collection groups and rotation keys](https://github.com/HendrikReh/Folio/pull/88)
[^pr89]: [PR #89 – release 0.12.0 and the menu language](https://github.com/HendrikReh/Folio/pull/89)
