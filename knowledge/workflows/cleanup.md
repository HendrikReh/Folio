---
type: Workflow
title: "Rejected photos, duplicates and damaged files"
description: "See what excluding rejected photos changes, how Folio compares surplus copies and how to find damaged originals."
tags: [duplicates, rejection, exclusion, damage, safety]
generated: { by: "claude-code/claude-opus-5-6", at: "2026-12-29T17:30:00Z" }
sources:
  - id: manual
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L434-L478"
    title: "docs/Manual.md lines 434–478"
  - id: hash
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/ImageReader.swift#L410-L430"
    title: "Sources/FolioImport/ImageReader.swift lines 410–430"
  - id: verify
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/DuplicateVerification.swift"
    title: "Sources/FolioCatalog/DuplicateVerification.swift"
  - id: group
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/Cleanup.swift"
    title: "Sources/FolioCatalog/Cleanup.swift"
  - id: app
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/AppModel.swift#L724-L794"
    title: "Sources/Folio/AppModel.swift lines 724–794"
  - id: plan
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/TestManual.md?plain=1#L335-L349"
    title: "docs/TestManual.md lines 335–349"
  - id: log
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/CHANGELOG.md?plain=1#L309-L326"
    title: "CHANGELOG.md lines 309–326"
  - id: backup
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L975-L1009"
    title: "docs/Manual.md lines 975–1009"
  - id: errors
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/BatchErrors.swift"
    title: "Sources/FolioImport/BatchErrors.swift"
  - id: excluded
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/ExcludedFile.swift"
    title: "Sources/FolioCatalog/ExcludedFile.swift"
  - id: guide
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L466-L473"
    title: "docs/DeveloperGuide.md lines 466–473"
  - id: check
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioRender/OriginalCheck.swift"
    title: "Sources/FolioRender/OriginalCheck.swift"
  - id: checker
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/OriginalChecker.swift"
    title: "Sources/FolioImport/OriginalChecker.swift"
  - id: record
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/Damage.swift"
    title: "Sources/FolioCatalog/Damage.swift"
  - id: damage
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L511-L538"
    title: "docs/DeveloperGuide.md lines 511–538"
  - id: tests
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioImportTests/ExclusionTests.swift"
    title: "Tests/FolioImportTests/ExclusionTests.swift"
  - id: changes
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/CHANGELOG.md?plain=1#L53-L72"
    title: "CHANGELOG.md lines 53–72"
---

The sidebar gathers **Rejected** photos, **Duplicates** and **Damaged Files**. Cleaning up never deletes, moves or changes an original. Since [0.13.0](../reference/status.md) rejected photos only leave the catalog, and no code calls the macOS Trash.[^manual][^excluded][^tests]

# Excluding rejected photos

1. Reject photos with `X` and open **Rejected**. Use `U` to clear an unwanted rejection.[^manual]
2. Wait for the [current search results](../architecture/library-window.md). Folio remembers the photos shown when it asks, so check **all displayed photos**, including those outside the selection. Photos hidden by a filter stay.[^manual][^app]
3. Choose **Exclude … from the Catalog …** and confirm. `Catalog.excludeRejected` leaves alone any photo whose rejection was taken back in the meantime.[^excluded][^app]

| What | After excluding |
| --- | --- |
| Original and XMP file | Unchanged where they are. The volume need not be connected. [^manual][^excluded] |
| Rating, keywords, collections and edits | Gone from the catalog, with the previews. [^manual][^excluded] |
| Table `excludedFile` | Notes folder, name, size, date and partial hash, so that a later [import](import.md) leaves the photo out. [^excluded][^guide] |

# Bringing excluded photos back

| Way | Which photos |
| --- | --- |
| Tick them when you add their folder, or open them with Folio | Those photos. [^manual] |
| **File › Add Excluded Photos Again …** | All whose volume is connected. [^manual][^app] |
| `folio-cli import --include-excluded` | Those of one folder. [^manual] |

They return with what their files and XMP files say. What you gave them only in Folio is lost, so keep a [database backup](backups.md). **Collect Results** respects the notes too. Folio 0.12.0 does not know them and imports the photos again.[^manual][^guide][^backup][^changes]

# From candidate to keeper

**Reject Surplus Copies** checks candidates across the catalog, even with a filter set. It changes the catalog and no file.[^manual][^verify]

1. [Import](import.md) computes a partial hash from the size and up to the first MiB. Only files larger than two MiB also contribute their last MiB. The first 16 bytes of the SHA-256 digest group candidates. Sidebar counts can exceed the number of copies safe to reject.[^hash][^group]
2. `rejectVerified` compares title, description, edit JSON, named-face sets and [color labels](../catalog/metadata.md). It hashes complete originals outside the transaction and checks the candidate snapshot again inside the write. Offline, unreadable, mismatched and changed groups go to review.[^verify][^log]
3. Prefer picked over unflagged over rejected, then more stars, more keywords and finally the lowest asset ID. The keeper inherits the best rating and the union of keywords and manual memberships. Other copies receive the rejected flag.[^group]

The summary counts every error. Folio keeps the messages of the first 50.[^errors]

# Finding damaged originals

A damaged RAW can look fine in the grid, because its embedded preview often survives. Neither ImageIO nor Apple’s RAW decoder reports the damage, so `OriginalCheck` looks for itself at two depths:[^check][^damage]

| Depth | When | What it finds |
| --- | --- | --- |
| `.structure` | Every import and `folio-cli check --quick` | A CR2, ARW, NEF, RAF, TIFF or DNG without its end. [^check][^damage] |
| `.everything` | **Photo › Check Originals for Damage** and `folio-cli check` | Also foreign data within CR2 and losslessly compressed DNG files. [^check][^damage] |

CR3, ORF, RW2, JPEG, HEIC and PNG cannot be checked. The result stands in `file.damage` as `truncated` or `corrupt`. Folio shows it in the photo details under **Condition** and offers **Damaged Files** in the sidebar as soon as there is one. A [smart collection](../catalog/filters.md) can look for it too.[^manual][^record]

Folio cannot repair such a file. Put an intact copy in its place and choose **Check Again**. A file that cannot be reached or read keeps the state it had. Cancelling keeps what was checked so far. On a busy M4 Pro, 69,525 originals took 36 minutes in full and 8 seconds for the structure.[^manual][^checker][^damage]

# Checking a change

Use disposable copies for AUF-1 through AUF-9. AUF-2 confirms that files, XMP files and the macOS Trash stay as they were. The cited revision used `noCodeMovesFilesToTheTrash`.[^plan][^tests] The current [architecture check](../../scripts/architecture.swift) inspects calls, and [exclusion tests](../../Tests/FolioImportTests/ExclusionTests.swift) compare files on disk.
[^manual]: [docs/Manual.md lines 434–478](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L434-L478)
[^hash]: [Sources/FolioImport/ImageReader.swift lines 410–430](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/ImageReader.swift#L410-L430)
[^verify]: [Sources/FolioCatalog/DuplicateVerification.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/DuplicateVerification.swift)
[^group]: [Sources/FolioCatalog/Cleanup.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/Cleanup.swift)
[^app]: [Sources/Folio/AppModel.swift lines 724–794](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/AppModel.swift#L724-L794)
[^plan]: [docs/TestManual.md lines 335–349](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/TestManual.md?plain=1#L335-L349)
[^log]: [CHANGELOG.md lines 309–326](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/CHANGELOG.md?plain=1#L309-L326)
[^backup]: [docs/Manual.md lines 975–1009](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L975-L1009)
[^errors]: [Sources/FolioImport/BatchErrors.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/BatchErrors.swift)
[^excluded]: [Sources/FolioCatalog/ExcludedFile.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/ExcludedFile.swift)
[^guide]: [docs/DeveloperGuide.md lines 466–473](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L466-L473)
[^check]: [Sources/FolioRender/OriginalCheck.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioRender/OriginalCheck.swift)
[^checker]: [Sources/FolioImport/OriginalChecker.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioImport/OriginalChecker.swift)
[^record]: [Sources/FolioCatalog/Damage.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/Damage.swift)
[^damage]: [docs/DeveloperGuide.md lines 511–538](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L511-L538)
[^tests]: [Tests/FolioImportTests/ExclusionTests.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioImportTests/ExclusionTests.swift)
[^changes]: [CHANGELOG.md lines 53–72](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/CHANGELOG.md?plain=1#L53-L72)
