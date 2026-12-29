---
type: Playbook
title: "Troubleshoot missing photos, stale images and hangs"
description: "Choose a first check for common symptoms and capture enough evidence for a reproducible report."
tags: [diagnostics, troubleshooting, hangs, support, dng, damage, locking, restore]
generated: { by: "claude-code/claude-opus-5-6", at: "2026-12-29T17:30:00Z" }
sources:
  - id: manual
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L1137-L1163"
    title: "docs/Manual.md lines 1137–1163"
  - id: hang
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/TestManual.md?plain=1#L670-L687"
    title: "docs/TestManual.md lines 670–687"
  - id: report
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/TestManual.md?plain=1#L689-L703"
    title: "docs/TestManual.md lines 689–703"
  - id: sidecars
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L968-L973"
    title: "docs/Manual.md lines 968–973"
  - id: cli
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L1069-L1078"
    title: "docs/Manual.md lines 1069–1078"
  - id: work
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCore/PictureWork.swift"
    title: "Sources/FolioCore/PictureWork.swift"
  - id: app
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/TestManual.md?plain=1#L71-L86"
    title: "docs/TestManual.md lines 71–86"
  - id: setup
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/TestManual.md?plain=1#L27-L36"
    title: "docs/TestManual.md lines 27–36"
  - id: input
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioRender/DNGInput.swift"
    title: "Sources/FolioRender/DNGInput.swift"
  - id: importing
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L206-L220"
    title: "docs/Manual.md lines 206–220"
  - id: batch
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L1080-L1085"
    title: "docs/Manual.md lines 1080–1085"
  - id: message
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/Catalog.swift#L414-L418"
    title: "Sources/FolioCatalog/Catalog.swift lines 414–418"
  - id: readers
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioCatalogTests/BackupTests.swift#L224-L299"
    title: "Tests/FolioCatalogTests/BackupTests.swift lines 224–299"
  - id: lifetime
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L250-L264"
    title: "docs/DeveloperGuide.md lines 250–264"
  - id: requests
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioCatalogTests/BackupTests.swift#L212-L222"
    title: "Tests/FolioCatalogTests/BackupTests.swift lines 212–222"
  - id: restore
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/CatalogRestore.swift#L114-L136"
    title: "Sources/FolioCatalog/CatalogRestore.swift lines 114–136"
  - id: previews
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L888-L944"
    title: "docs/Manual.md lines 888–944"
  - id: sky
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L480-L659"
    title: "docs/Manual.md lines 480–659"
  - id: catalogs
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L267-L287"
    title: "docs/Manual.md lines 267–287"
  - id: restoring
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L975-L1009"
    title: "docs/Manual.md lines 975–1009"
  - id: organizing
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L361-L391"
    title: "docs/Manual.md lines 361–391"
  - id: cleaning
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L434-L478"
    title: "docs/Manual.md lines 434–478"
  - id: adding
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L59-L220"
    title: "docs/Manual.md lines 59–220"
  - id: photos
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L398-L420"
    title: "docs/DeveloperGuide.md lines 398–420"
  - id: gaps
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L1432-L1510"
    title: "docs/DeveloperGuide.md lines 1432–1510"
  - id: dragging
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L1012-L1017"
    title: "docs/DeveloperGuide.md lines 1012–1017"
---

Reproduce the problem with [copied photos and a test catalog](setup.md). Choose **Folio › About Folio › Copy Details** to record version, commit, macOS and Mac. First distinguish a missing catalog result from a missing file and a stale preview. They call for different checks.[^app][^report][^manual][^setup]

# First checks

| Symptom | First action |
| --- | --- |
| Photo absent from grid | Check the sidebar, reset [filters](../catalog/filters.md) and press S to expand stacks. [^manual] |
| Photo stays out although its folder was added again | It may be [excluded](../workflows/cleanup.md). Tick it in the import preview or choose File › Add Excluded Photos Again …. [^cleaning] |
| Import ended early | The message at the bottom of the window names the reason. The same [import](../workflows/import.md) again brings in the rest. [^adding] |
| Copy from Apple Photos has no access | Allow Folio in System Settings under Privacy & Security › Photos. A build started with `swift run` cannot get access. See [import](../workflows/import.md). [^adding][^photos] |
| RAW fine in the grid but black, of one color or striped in Develop | The file is probably [damaged](../workflows/cleanup.md). Choose Photo › Check Originals for Damage, then get the file back from a backup. [^manual][^cleaning] |
| Some JPEGs, mostly 4:3, soft in the grid but sharp in the loupe | 0.12.0 or earlier kept their 160 px thumbnail. Choose Photo › Previews › [Make Thumbnails Again](../workflows/previews.md). [^manual] |
| Thumbnail empty or damaged | Make this thumbnail again. Since 0.13.0 Folio [checks new ones](../workflows/previews.md) but does not look for old ones. [^manual][^gaps] |
| Blurry loupe or Original Not Available | Reconnect the volume. Prepare standard [previews](../workflows/previews.md) for viewing or smart previews for offline edits. [^manual] |
| Squeezed Sony thumbnail or sideways Canon portrait | Rebuild thumbnails with the original online. Check [orientation](../reference/cameras.md) and any earlier manual rotation before editing again. [^manual] |
| Invalid DNG image data despite a visible thumbnail | Check the [full-resolution strips or tiles](../reference/dng.md) and try a fresh copy from the original source. A preview can survive missing image data. [^input][^importing] |
| Unsupported uncompressed 8-bit linear DNG | Request a 16-bit linear DNG from the original developer. The macOS decoder can render the 8-bit input white. [^importing] |
| Unsupported floating-point DNG | Save a 16-bit integer linear DNG or a 16-bit TIFF in the source application. macOS cannot develop [some float encodings](../reference/dng.md) reliably. [^importing][^input] |
| DNG shown at thumbnail size | Choose Photo › Previews › Make Thumbnails Again with the original connected. This corrects the [stored dimensions](../reference/dng.md). [^previews] |
| Sky mask or linked mask changes nothing | Folio found no sky in this photo. Paint the area with the brush. See [why a mask has no effect](../workflows/masks.md). [^sky] |
| CLI exported some photos but exited with 1 | Check the summary for failures. Reconnect any missing original that lacks a smart preview and retry the affected [export](../workflows/export.md). [^batch] |
| People menu missing or map blank | Check [analysis](../catalog/analysis.md) for People, GPS in the selected results for missing pins and connectivity for an empty basemap. [^manual] |
| External output missing | Try Collect Results and inspect the configured [result folder and matching rules](../workflows/stacks.md). [^manual] |
| Result lies beside its RAW instead of on it | Connect the volume with the result and choose Photo › Find Older Results. The program must be PureRAW or listed in the settings as a RAW developer. See [how results find their RAW](../workflows/stacks.md). [^manual] |
| Picture saved in an image editor does not show | Check that you saved into the same `…-Edit.tif`. Then choose Photo › Collect Results. See [the round trip](../workflows/editors.md). [^manual] |
| Smart collection empty in an older Folio | Its rule has [parts that version does not know](../catalog/filters.md). The tooltip in the sidebar says so. Open the catalog with 0.12.0, or with 0.13.0 for a condition on damaged files. [^organizing] |
| Dragging a collection does nothing | Only the packaged app declares the [type of the drag](../catalog/filters.md). Under `swift run` use Move To. [^dragging] |
| Pending XMP after export | Check the separate [sidecar job](../workflows/sidecars.md), access and mounted volume, then retry. [^sidecars] |
| Ambiguous CLI photo | Copy the asset UUID from the matching path in the [CLI](../reference/cli.md) error. [^cli] |
| Catalog … Not Found | Connect the volume with the catalog. Folio then opens it by itself. After a move or rename, choose File › Open Catalog …. See [several catalogs](../catalog/switching.md). [^manual][^catalogs] |
| Catalog damaged or not a Folio catalog | Quit Folio and restore a [backup](../workflows/backups.md) with the CLI. The list of backups in the app is out of reach. [^manual][^restoring] |
| Catalog errors | Use Settings → Safekeeping → Check Catalog. Review [backup verification](../workflows/backups.md) before restoring. [^manual] |

# “The catalog is in use” during restore

1. Quit Folio and let any `folio-cli` jobs on the same catalog finish. Close other tools reading `catalog.sqlite`. A direct SQLite reader can block replacement even if it never takes Folio’s package lock.[^message][^readers]
2. In code, check for a live GRDB snapshot after `pool.close()`. Close the snapshot too. The last connection releases the [shared lock](../catalog/storage.md) even if the closed objects remain in memory.[^readers][^lifetime]
3. If the CLI could not acquire the initial lock, rerun the command. If the app already staged a backup, reopen the catalog to retry installation. See [backup verification and restore](../workflows/backups.md).[^requests][^restore]

# If progress stops

Before quitting, identify the process with `pgrep -fl Folio` and take a three-second sample with `sample <pid> 3 -file "$HOME/Desktop/folio-sample.txt"`, replacing `<pid>`. Many workers waiting in `open` on a removable volume suggest checking access permissions. Workers waiting on the RAW decoder suggest inspecting [picture scheduling](../architecture/picture-work.md). These are diagnostic clues.[^hang][^work]

Include the copied details, steps, expected and actual results, camera, format, orientation, drive type, test-catalog statistics, applicable check ID and the sample if relevant. Keep private photos out of public issues.[^report]

[^manual]: [docs/Manual.md lines 1137–1163](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L1137-L1163)
[^hang]: [docs/TestManual.md lines 670–687](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/TestManual.md?plain=1#L670-L687)
[^report]: [docs/TestManual.md lines 689–703](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/TestManual.md?plain=1#L689-L703)
[^sidecars]: [docs/Manual.md lines 968–973](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L968-L973)
[^cli]: [docs/Manual.md lines 1069–1078](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L1069-L1078)
[^work]: [Sources/FolioCore/PictureWork.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCore/PictureWork.swift)
[^app]: [docs/TestManual.md lines 71–86](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/TestManual.md?plain=1#L71-L86)
[^setup]: [docs/TestManual.md lines 27–36](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/TestManual.md?plain=1#L27-L36)
[^input]: [Sources/FolioRender/DNGInput.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioRender/DNGInput.swift)
[^importing]: [docs/Manual.md lines 206–220](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L206-L220)
[^batch]: [docs/Manual.md lines 1080–1085](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L1080-L1085)
[^message]: [Sources/FolioCatalog/Catalog.swift lines 414–418](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/Catalog.swift#L414-L418)
[^readers]: [Tests/FolioCatalogTests/BackupTests.swift lines 224–299](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioCatalogTests/BackupTests.swift#L224-L299)
[^lifetime]: [docs/DeveloperGuide.md lines 250–264](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L250-L264)
[^requests]: [Tests/FolioCatalogTests/BackupTests.swift lines 212–222](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioCatalogTests/BackupTests.swift#L212-L222)
[^restore]: [Sources/FolioCatalog/CatalogRestore.swift lines 114–136](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/CatalogRestore.swift#L114-L136)
[^previews]: [docs/Manual.md lines 888–944](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L888-L944)
[^sky]: [docs/Manual.md lines 480–659](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L480-L659)
[^catalogs]: [docs/Manual.md lines 267–287](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L267-L287)
[^restoring]: [docs/Manual.md lines 975–1009](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L975-L1009)
[^organizing]: [docs/Manual.md lines 361–391](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L361-L391)
[^cleaning]: [docs/Manual.md lines 434–478](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L434-L478)
[^adding]: [docs/Manual.md lines 59–220](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L59-L220)
[^photos]: [docs/DeveloperGuide.md lines 398–420](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L398-L420)
[^gaps]: [docs/DeveloperGuide.md lines 1432–1510](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L1432-L1510)
[^dragging]: [docs/DeveloperGuide.md lines 1012–1017](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L1012-L1017)
