---
type: Playbook
title: "Troubleshoot missing photos, stale images and hangs"
description: "Choose a first check for common symptoms and capture enough evidence for a reproducible report."
tags: [diagnostics, troubleshooting, hangs, support, dng, locking, restore]
generated: { by: "claude-code/claude-opus-5-6", at: "2026-12-25T13:32:52Z" }
sources:
  - id: manual
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/Manual.md?plain=1#L969-L993"
    title: "docs/Manual.md lines 969–993"
  - id: hang
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/TestManual.md?plain=1#L655-L672"
    title: "docs/TestManual.md lines 655–672"
  - id: report
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/TestManual.md?plain=1#L674-L688"
    title: "docs/TestManual.md lines 674–688"
  - id: sidecars
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/Manual.md?plain=1#L812-L817"
    title: "docs/Manual.md lines 812–817"
  - id: cli
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/Manual.md?plain=1#L913-L922"
    title: "docs/Manual.md lines 913–922"
  - id: work
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioCore/PictureWork.swift"
    title: "Sources/FolioCore/PictureWork.swift"
  - id: app
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/TestManual.md?plain=1#L72-L87"
    title: "docs/TestManual.md lines 72–87"
  - id: setup
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/TestManual.md?plain=1#L27-L37"
    title: "docs/TestManual.md lines 27–37"
  - id: input
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioRender/DNGInput.swift"
    title: "Sources/FolioRender/DNGInput.swift"
  - id: importing
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/Manual.md?plain=1#L102-L116"
    title: "docs/Manual.md lines 102–116"
  - id: batch
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/Manual.md?plain=1#L924-L929"
    title: "docs/Manual.md lines 924–929"
  - id: message
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioCatalog/Catalog.swift#L393-L397"
    title: "Sources/FolioCatalog/Catalog.swift lines 393–397"
  - id: readers
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Tests/FolioCatalogTests/BackupTests.swift#L224-L299"
    title: "Tests/FolioCatalogTests/BackupTests.swift lines 224–299"
  - id: lifetime
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/DeveloperGuide.md?plain=1#L242-L256"
    title: "docs/DeveloperGuide.md lines 242–256"
  - id: requests
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Tests/FolioCatalogTests/BackupTests.swift#L212-L222"
    title: "Tests/FolioCatalogTests/BackupTests.swift lines 212–222"
  - id: restore
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioCatalog/CatalogRestore.swift#L114-L136"
    title: "Sources/FolioCatalog/CatalogRestore.swift lines 114–136"
  - id: previews
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/Manual.md?plain=1#L732-L788"
    title: "docs/Manual.md lines 732–788"
  - id: sky
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/Manual.md?plain=1#L328-L505"
    title: "docs/Manual.md lines 328–505"
  - id: catalogs
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/Manual.md?plain=1#L157-L177"
    title: "docs/Manual.md lines 157–177"
  - id: restoring
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/Manual.md?plain=1#L819-L853"
    title: "docs/Manual.md lines 819–853"
  - id: organizing
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/Manual.md?plain=1#L249-L277"
    title: "docs/Manual.md lines 249–277"
---

Reproduce the problem with [copied photos and a test catalog](setup.md). Choose **Folio › About Folio › Copy Details** to record version, commit, macOS and Mac. First distinguish a missing catalog result from a missing file and a stale preview. They call for different checks.[^app][^report][^manual][^setup]

# First checks

| Symptom | First action |
| --- | --- |
| Photo absent from grid | Check the sidebar, reset [filters](../catalog/filters.md) and press S to expand stacks. [^manual] |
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
| Smart collection empty in Folio 0.11 or earlier | Its rule has [parts that version does not know](../catalog/filters.md). The tooltip in the sidebar says so. Open the catalog with 0.12.0. [^organizing] |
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

[^manual]: [docs/Manual.md lines 969–993](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/Manual.md?plain=1#L969-L993)
[^hang]: [docs/TestManual.md lines 655–672](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/TestManual.md?plain=1#L655-L672)
[^report]: [docs/TestManual.md lines 674–688](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/TestManual.md?plain=1#L674-L688)
[^sidecars]: [docs/Manual.md lines 812–817](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/Manual.md?plain=1#L812-L817)
[^cli]: [docs/Manual.md lines 913–922](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/Manual.md?plain=1#L913-L922)
[^work]: [Sources/FolioCore/PictureWork.swift](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioCore/PictureWork.swift)
[^app]: [docs/TestManual.md lines 72–87](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/TestManual.md?plain=1#L72-L87)
[^setup]: [docs/TestManual.md lines 27–37](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/TestManual.md?plain=1#L27-L37)
[^input]: [Sources/FolioRender/DNGInput.swift](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioRender/DNGInput.swift)
[^importing]: [docs/Manual.md lines 102–116](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/Manual.md?plain=1#L102-L116)
[^batch]: [docs/Manual.md lines 924–929](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/Manual.md?plain=1#L924-L929)
[^message]: [Sources/FolioCatalog/Catalog.swift lines 393–397](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioCatalog/Catalog.swift#L393-L397)
[^readers]: [Tests/FolioCatalogTests/BackupTests.swift lines 224–299](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Tests/FolioCatalogTests/BackupTests.swift#L224-L299)
[^lifetime]: [docs/DeveloperGuide.md lines 242–256](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/DeveloperGuide.md?plain=1#L242-L256)
[^requests]: [Tests/FolioCatalogTests/BackupTests.swift lines 212–222](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Tests/FolioCatalogTests/BackupTests.swift#L212-L222)
[^restore]: [Sources/FolioCatalog/CatalogRestore.swift lines 114–136](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioCatalog/CatalogRestore.swift#L114-L136)
[^previews]: [docs/Manual.md lines 732–788](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/Manual.md?plain=1#L732-L788)
[^sky]: [docs/Manual.md lines 328–505](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/Manual.md?plain=1#L328-L505)
[^catalogs]: [docs/Manual.md lines 157–177](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/Manual.md?plain=1#L157-L177)
[^restoring]: [docs/Manual.md lines 819–853](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/Manual.md?plain=1#L819-L853)
[^organizing]: [docs/Manual.md lines 249–277](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/Manual.md?plain=1#L249-L277)
