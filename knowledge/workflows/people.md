---
type: Workflow
title: "People, suggestions and face regions"
description: "Explain face naming, rejected suggestions and which regions survive a sidecar or export round trip."
tags: [people, faces, vision, xmp, orientation]
generated: { by: "codex/gpt-6", at: "2026-12-16T15:54:53Z" }
sources:
  - id: people
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioCatalog/People.swift"
    title: "Sources/FolioCatalog/People.swift"
  - id: vision
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioImport/PhotoAnalyzer.swift"
    title: "Sources/FolioImport/PhotoAnalyzer.swift"
  - id: guide
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/DeveloperGuide.md?plain=1#L238-L252"
    title: "docs/DeveloperGuide.md lines 238–252"
  - id: manual
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/Manual.md?plain=1#L293-L342"
    title: "docs/Manual.md lines 293–342"
  - id: regions
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioImport/XMPPeople.swift"
    title: "Sources/FolioImport/XMPPeople.swift"
  - id: frame
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioCatalog/Sidecars.swift#L268-L277"
    title: "Sources/FolioCatalog/Sidecars.swift lines 268–277"
  - id: io
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/DeveloperGuide.md?plain=1#L386-L407"
    title: "docs/DeveloperGuide.md lines 386–407"
  - id: checks
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/TestManual.md?plain=1#L309-L319"
    title: "docs/TestManual.md lines 309–319"
  - id: status
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/README.md"
    title: "README.md"
  - id: manual-xmp
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/Manual.md?plain=1#L461-L470"
    title: "docs/Manual.md lines 461–470"
---

Enable [image analysis](../catalog/analysis.md) and open the loupe to name a face. Vision looks for faces in the standard preview when available and can fall back to the thumbnail. Small faces can be missed. Each suggestion compares general image features from a crop, so lighting and backgrounds influence the ranking. A suggestion needs a user decision.[^vision][^manual][^status]

# How identity survives another pass

`People.keep` replaces unnamed detections and preserves named faces. When a detection overlaps a named region with intersection over union above 0.4, it can supply a missing print without adding a second face. `People.adopt` can attach an imported name to an overlapping unnamed face or create a region without a print.[^people][^guide]

The loupe’s `guess` defaults to a minimum cosine of 0.8. The review list ranks by the best match to the person’s named faces. Both exclude rejected face/person pairs and photos already naming that person. A rejected pair lives in `faceRejection`.[^people][^guide]

# What survives a round trip?

* Folio keeps normalized rectangles on the upright image. [Sidecars](sidecars.md) store MWG face regions relative to the stored pixels, so `ExifOrientation` converts coordinates. [Exports](export.md) are upright with orientation 1.[^io][^regions]
* `Iptc4xmpExt:PersonInImage` can carry names even when a crop or rotation prevents writing new face regions. Under `mwg-rs:Regions`, existing dimensions must have compatible proportions when known. The ratio test allows a difference below 5%.[^regions][^frame][^io]
* Import needs compatible named regions to reconstruct positions. Keep [catalog backups](backups.md). KAR-7 through KAR-11 cover naming, rejecting, merging and importing regions. The repository records external reader compatibility as untested.[^checks][^status][^io][^manual-xmp]

[^people]: [Sources/FolioCatalog/People.swift](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioCatalog/People.swift)
[^vision]: [Sources/FolioImport/PhotoAnalyzer.swift](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioImport/PhotoAnalyzer.swift)
[^guide]: [docs/DeveloperGuide.md lines 238–252](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/DeveloperGuide.md?plain=1#L238-L252)
[^manual]: [docs/Manual.md lines 293–342](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/Manual.md?plain=1#L293-L342)
[^regions]: [Sources/FolioImport/XMPPeople.swift](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioImport/XMPPeople.swift)
[^frame]: [Sources/FolioCatalog/Sidecars.swift lines 268–277](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioCatalog/Sidecars.swift#L268-L277)
[^io]: [docs/DeveloperGuide.md lines 386–407](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/DeveloperGuide.md?plain=1#L386-L407)
[^checks]: [docs/TestManual.md lines 309–319](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/TestManual.md?plain=1#L309-L319)
[^status]: [README.md](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/README.md)
[^manual-xmp]: [docs/Manual.md lines 461–470](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/Manual.md?plain=1#L461-L470)
