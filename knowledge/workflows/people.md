---
type: Workflow
title: "People, suggestions and face regions"
description: "Explain face naming, rejected suggestions and which regions survive a sidecar or export round trip."
tags: [people, faces, vision, xmp, orientation]
generated: { by: "claude-code/claude-opus-5-6", at: "2026-12-22T16:18:14Z" }
sources:
  - id: people
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioCatalog/People.swift"
    title: "Sources/FolioCatalog/People.swift"
  - id: vision
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioImport/PhotoAnalyzer.swift"
    title: "Sources/FolioImport/PhotoAnalyzer.swift"
  - id: guide
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/DeveloperGuide.md?plain=1#L274-L292"
    title: "docs/DeveloperGuide.md lines 274–292"
  - id: manual
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/Manual.md?plain=1#L571-L619"
    title: "docs/Manual.md lines 571–619"
  - id: regions
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioImport/XMPPeople.swift"
    title: "Sources/FolioImport/XMPPeople.swift"
  - id: frame
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioCatalog/Sidecars.swift#L264-L273"
    title: "Sources/FolioCatalog/Sidecars.swift lines 264–273"
  - id: io
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/DeveloperGuide.md?plain=1#L587-L608"
    title: "docs/DeveloperGuide.md lines 587–608"
  - id: checks
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/TestManual.md?plain=1#L391-L401"
    title: "docs/TestManual.md lines 391–401"
  - id: status
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/README.md"
    title: "README.md"
  - id: manual-xmp
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/Manual.md?plain=1#L808-L817"
    title: "docs/Manual.md lines 808–817"
  - id: loading
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/Folio/AppModel+People.swift#L26-L56"
    title: "Sources/Folio/AppModel+People.swift lines 26–56"
---

Enable [image analysis](../catalog/analysis.md) and open the loupe to name a face. Vision looks for faces in the standard preview when available and can fall back to the thumbnail. Small faces can be missed. Each suggestion compares general image features from a crop, so lighting and backgrounds influence the ranking. A suggestion needs a user decision.[^vision][^manual][^status]

# How identity survives another pass

`People.keep` replaces unnamed detections and preserves named faces. When a detection overlaps a named region with intersection over union above 0.4, it can supply a missing print without adding a second face. `People.adopt` can attach an imported name to an overlapping unnamed face or create a region without a print.[^people][^guide]

The loupe’s `guess` defaults to a minimum cosine of 0.8. The review list ranks by the best match to the person’s named faces. Both exclude rejected face/person pairs and photos already naming that person. Each guess reads every named face, so Folio asks for guesses only while the loupe is open. The faces appear first and the guesses follow.[^loading] A rejected pair lives in `faceRejection`.[^people][^guide]

# What survives a round trip?

* Folio keeps normalized rectangles on the upright image. [Sidecars](sidecars.md) store MWG face regions relative to the stored pixels, so `ExifOrientation` converts coordinates. [Exports](export.md) are upright with orientation 1.[^io][^regions]
* `Iptc4xmpExt:PersonInImage` can carry names even when a crop or rotation prevents writing new face regions. Under `mwg-rs:Regions`, existing dimensions must have compatible proportions when known. The ratio test allows a difference below 5%.[^regions][^frame][^io]
* Import needs compatible named regions to reconstruct positions. Keep [catalog backups](backups.md). KAR-7 through KAR-11 cover naming, rejecting, merging and importing regions. The repository records external reader compatibility as untested.[^checks][^status][^io][^manual-xmp]

[^people]: [Sources/FolioCatalog/People.swift](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioCatalog/People.swift)
[^vision]: [Sources/FolioImport/PhotoAnalyzer.swift](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioImport/PhotoAnalyzer.swift)
[^guide]: [docs/DeveloperGuide.md lines 274–292](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/DeveloperGuide.md?plain=1#L274-L292)
[^manual]: [docs/Manual.md lines 571–619](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/Manual.md?plain=1#L571-L619)
[^regions]: [Sources/FolioImport/XMPPeople.swift](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioImport/XMPPeople.swift)
[^frame]: [Sources/FolioCatalog/Sidecars.swift lines 264–273](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioCatalog/Sidecars.swift#L264-L273)
[^io]: [docs/DeveloperGuide.md lines 587–608](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/DeveloperGuide.md?plain=1#L587-L608)
[^checks]: [docs/TestManual.md lines 391–401](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/TestManual.md?plain=1#L391-L401)
[^status]: [README.md](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/README.md)
[^manual-xmp]: [docs/Manual.md lines 808–817](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/Manual.md?plain=1#L808-L817)
[^loading]: [Sources/Folio/AppModel+People.swift lines 26–56](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/Folio/AppModel+People.swift#L26-L56)
