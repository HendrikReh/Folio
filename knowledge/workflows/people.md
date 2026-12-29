---
type: Workflow
title: "People, suggestions and face regions"
description: "Explain face naming, rejected suggestions and which regions survive a sidecar or export round trip."
tags: [people, faces, vision, xmp, orientation]
generated: { by: "claude-code/claude-opus-5-6", at: "2026-12-29T17:30:00Z" }
sources:
  - id: people
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/People.swift"
    title: "Sources/FolioCatalog/People.swift"
  - id: vision
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/PhotoAnalyzer.swift"
    title: "Sources/FolioImport/PhotoAnalyzer.swift"
  - id: guide
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L283-L301"
    title: "docs/DeveloperGuide.md lines 283–301"
  - id: manual
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L725-L773"
    title: "docs/Manual.md lines 725–773"
  - id: regions
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/XMPPeople.swift"
    title: "Sources/FolioImport/XMPPeople.swift"
  - id: frame
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/Sidecars.swift#L266-L275"
    title: "Sources/FolioCatalog/Sidecars.swift lines 266–275"
  - id: io
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L730-L751"
    title: "docs/DeveloperGuide.md lines 730–751"
  - id: checks
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/TestManual.md?plain=1#L405-L415"
    title: "docs/TestManual.md lines 405–415"
  - id: status
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/README.md"
    title: "README.md"
  - id: manual-xmp
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L964-L973"
    title: "docs/Manual.md lines 964–973"
  - id: loading
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/AppModel+People.swift#L26-L56"
    title: "Sources/Folio/AppModel+People.swift lines 26–56"
  - id: crop
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/PreviewRenderer.swift#L153-L186"
    title: "Sources/FolioImport/PreviewRenderer.swift lines 153–186"
---

Enable [image analysis](../catalog/analysis.md) and open the loupe to name a face. Vision looks for faces in the standard preview when available and can fall back to the thumbnail. Small faces can be missed. Up to 0.12.0 a face in the bottom right corner of a picture with more than 8 bits per color could crash the analysis. Since [0.13.0](../reference/status.md) `PreviewRenderer.facePicture` copies such a picture before Folio cuts faces out of it.[^crop] Each suggestion compares general image features from a crop, so lighting and backgrounds influence the ranking. A suggestion needs a user decision.[^vision][^manual][^status]

# How identity survives another pass

`People.keep` replaces unnamed detections and preserves named faces. When a detection overlaps a named region with intersection over union above 0.4, it can supply a missing print without adding a second face. `People.adopt` can attach an imported name to an overlapping unnamed face or create a region without a print.[^people][^guide]

The loupe’s `guess` defaults to a minimum cosine of 0.8. The review list ranks by the best match to the person’s named faces. Both exclude rejected face/person pairs and photos already naming that person. Each guess reads every named face, so Folio asks for guesses only while the loupe is open. The faces appear first and the guesses follow.[^loading] A rejected pair lives in `faceRejection`.[^people][^guide]

# What survives a round trip?

* Folio keeps normalized rectangles on the upright image. [Sidecars](sidecars.md) store MWG face regions relative to the stored pixels, so `ExifOrientation` converts coordinates. [Exports](export.md) are upright with orientation 1.[^io][^regions]
* `Iptc4xmpExt:PersonInImage` can carry names even when a crop or rotation prevents writing new face regions. Under `mwg-rs:Regions`, existing dimensions must have compatible proportions when known. The ratio test allows a difference below 5%.[^regions][^frame][^io]
* Import needs compatible named regions to reconstruct positions. Keep [catalog backups](backups.md). KAR-7 through KAR-11 cover naming, rejecting, merging and importing regions. The repository records external reader compatibility as untested.[^checks][^status][^io][^manual-xmp]

[^people]: [Sources/FolioCatalog/People.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/People.swift)
[^vision]: [Sources/FolioImport/PhotoAnalyzer.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/PhotoAnalyzer.swift)
[^guide]: [docs/DeveloperGuide.md lines 283–301](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L283-L301)
[^manual]: [docs/Manual.md lines 725–773](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L725-L773)
[^regions]: [Sources/FolioImport/XMPPeople.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/XMPPeople.swift)
[^frame]: [Sources/FolioCatalog/Sidecars.swift lines 266–275](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/Sidecars.swift#L266-L275)
[^io]: [docs/DeveloperGuide.md lines 730–751](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L730-L751)
[^checks]: [docs/TestManual.md lines 405–415](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/TestManual.md?plain=1#L405-L415)
[^status]: [README.md](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/README.md)
[^manual-xmp]: [docs/Manual.md lines 964–973](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L964-L973)
[^loading]: [Sources/Folio/AppModel+People.swift lines 26–56](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/AppModel+People.swift#L26-L56)
[^crop]: [Sources/FolioImport/PreviewRenderer.swift lines 153–186](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/PreviewRenderer.swift#L153-L186)
