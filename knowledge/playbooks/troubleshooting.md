---
type: Playbook
title: "Troubleshoot missing photos, stale images and hangs"
description: "Choose a first check for common symptoms and capture enough evidence for a reproducible report."
tags: [diagnostics, troubleshooting, hangs, support, dng, locking, restore]
generated: { by: "claude-code/claude-opus-5-6", at: "2026-12-22T16:18:14Z" }
sources:
  - id: manual
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/Manual.md?plain=1#L838-L858"
    title: "docs/Manual.md lines 838–858"
  - id: hang
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/TestManual.md?plain=1#L612-L630"
    title: "docs/TestManual.md lines 612–630"
  - id: report
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/TestManual.md?plain=1#L631-L647"
    title: "docs/TestManual.md lines 631–647"
  - id: sidecars
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/Manual.md?plain=1#L701-L708"
    title: "docs/Manual.md lines 701–708"
  - id: cli
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/Manual.md?plain=1#L787-L795"
    title: "docs/Manual.md lines 787–795"
  - id: work
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioCore/PictureWork.swift"
    title: "Sources/FolioCore/PictureWork.swift"
  - id: app
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/TestManual.md?plain=1#L71-L85"
    title: "docs/TestManual.md lines 71–85"
  - id: setup
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/TestManual.md?plain=1#L27-L38"
    title: "docs/TestManual.md lines 27–38"
  - id: input
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioRender/DNGInput.swift"
    title: "Sources/FolioRender/DNGInput.swift"
  - id: importing
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/Manual.md?plain=1#L96-L110"
    title: "docs/Manual.md lines 96–110"
  - id: batch
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/Manual.md?plain=1#L797-L802"
    title: "docs/Manual.md lines 797–802"
  - id: message
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioCatalog/Catalog.swift#L326-L330"
    title: "Sources/FolioCatalog/Catalog.swift lines 326–330"
  - id: readers
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Tests/FolioCatalogTests/BackupTests.swift#L223-L270"
    title: "Tests/FolioCatalogTests/BackupTests.swift lines 223–270"
  - id: lifetime
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/DeveloperGuide.md?plain=1#L215-L225"
    title: "docs/DeveloperGuide.md lines 215–225"
  - id: requests
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Tests/FolioCatalogTests/BackupTests.swift#L211-L221"
    title: "Tests/FolioCatalogTests/BackupTests.swift lines 211–221"
  - id: restore
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioCatalog/CatalogRestore.swift#L109-L131"
    title: "Sources/FolioCatalog/CatalogRestore.swift lines 109–131"
  - id: previews
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/Manual.md?plain=1#L622-L678"
    title: "docs/Manual.md lines 622–678"
  - id: sky
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/Manual.md?plain=1#L274-L448"
    title: "docs/Manual.md lines 274–448"
---

Reproduce the problem with [copied photos and a test catalog](setup.md). Record the build and macOS version. First distinguish a missing catalog result from a missing file and a stale preview. They call for different checks.[^app][^report][^manual][^setup]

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
| Pending XMP after export | Check the separate [sidecar job](../workflows/sidecars.md), access and mounted volume, then retry. [^sidecars] |
| Ambiguous CLI photo | Copy the asset UUID from the matching path in the [CLI](../reference/cli.md) error. [^cli] |
| Catalog errors | Use Settings → Safekeeping → Check Catalog. Review [backup verification](../workflows/backups.md) before restoring. [^manual] |

# “The catalog is in use” during restore

1. Quit Folio and let any `folio-cli` jobs on the same catalog finish. Close other tools reading `catalog.sqlite`. A direct SQLite reader can block replacement even if it never takes Folio’s package lock.[^message][^readers]
2. In code, check for a live GRDB snapshot after `pool.close()`. Close the snapshot too. The last connection releases the [shared lock](../catalog/storage.md) even if the closed objects remain in memory.[^readers][^lifetime]
3. If the CLI could not acquire the initial lock, rerun the command. If the app already staged a backup, reopen the catalog to retry installation. See [backup verification and restore](../workflows/backups.md).[^requests][^restore]

# If progress stops

Before quitting, identify the process with `pgrep -fl Folio` and take a three-second sample with `sample <pid> 3 -file "$HOME/Desktop/folio-sample.txt"`, replacing `<pid>`. Many workers waiting in `open` on a removable volume suggest checking access permissions. Workers waiting on the RAW decoder suggest inspecting [picture scheduling](../architecture/picture-work.md). These are diagnostic clues.[^hang][^work]

Include steps, expected and actual results, camera, format, orientation, drive type, test-catalog statistics, applicable check ID and the sample if relevant. Keep private photos out of public issues.[^report]

[^manual]: [docs/Manual.md lines 838–858](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/Manual.md?plain=1#L838-L858)
[^hang]: [docs/TestManual.md lines 612–630](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/TestManual.md?plain=1#L612-L630)
[^report]: [docs/TestManual.md lines 631–647](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/TestManual.md?plain=1#L631-L647)
[^sidecars]: [docs/Manual.md lines 701–708](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/Manual.md?plain=1#L701-L708)
[^cli]: [docs/Manual.md lines 787–795](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/Manual.md?plain=1#L787-L795)
[^work]: [Sources/FolioCore/PictureWork.swift](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioCore/PictureWork.swift)
[^app]: [docs/TestManual.md lines 71–85](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/TestManual.md?plain=1#L71-L85)
[^setup]: [docs/TestManual.md lines 27–38](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/TestManual.md?plain=1#L27-L38)
[^input]: [Sources/FolioRender/DNGInput.swift](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioRender/DNGInput.swift)
[^importing]: [docs/Manual.md lines 96–110](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/Manual.md?plain=1#L96-L110)
[^batch]: [docs/Manual.md lines 797–802](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/Manual.md?plain=1#L797-L802)
[^message]: [Sources/FolioCatalog/Catalog.swift lines 326–330](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioCatalog/Catalog.swift#L326-L330)
[^readers]: [Tests/FolioCatalogTests/BackupTests.swift lines 223–270](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Tests/FolioCatalogTests/BackupTests.swift#L223-L270)
[^lifetime]: [docs/DeveloperGuide.md lines 215–225](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/DeveloperGuide.md?plain=1#L215-L225)
[^requests]: [Tests/FolioCatalogTests/BackupTests.swift lines 211–221](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Tests/FolioCatalogTests/BackupTests.swift#L211-L221)
[^restore]: [Sources/FolioCatalog/CatalogRestore.swift lines 109–131](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioCatalog/CatalogRestore.swift#L109-L131)
[^previews]: [docs/Manual.md lines 622–678](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/Manual.md?plain=1#L622-L678)
[^sky]: [docs/Manual.md lines 274–448](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/Manual.md?plain=1#L274-L448)
