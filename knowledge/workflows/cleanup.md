---
type: Workflow
title: "Duplicate review and Trash"
description: "Distinguish catalog-wide duplicate rejection from moving only the visible rejected originals to the macOS Trash."
tags: [duplicates, trash, safety, rejection]
generated: { by: "codex/gpt-6", at: "2026-12-16T15:54:53Z" }
sources:
  - id: manual
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/Manual.md?plain=1#L199-L215"
    title: "docs/Manual.md lines 199–215"
  - id: hash
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioImport/ImageReader.swift#L364-L384"
    title: "Sources/FolioImport/ImageReader.swift lines 364–384"
  - id: verify
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioCatalog/DuplicateVerification.swift"
    title: "Sources/FolioCatalog/DuplicateVerification.swift"
  - id: group
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioCatalog/Cleanup.swift"
    title: "Sources/FolioCatalog/Cleanup.swift"
  - id: app
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/Folio/AppModel.swift#L648-L711"
    title: "Sources/Folio/AppModel.swift lines 648–711"
  - id: trash
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioImport/PhotoTrasher.swift"
    title: "Sources/FolioImport/PhotoTrasher.swift"
  - id: tests
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/TestManual.md?plain=1#L272-L283"
    title: "docs/TestManual.md lines 272–283"
  - id: log
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/CHANGELOG.md?plain=1#L7-L22"
    title: "CHANGELOG.md lines 7–22"
  - id: backup
    resource: "https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/Manual.md?plain=1#L488-L514"
    title: "docs/Manual.md lines 488–514"
---

**Reject Surplus Copies** checks candidates across the catalog. **Move to the Trash** acts on the displayed rejected photos captured when confirmation opens. A filter that narrows the second operation does not restrict the first. Rejection changes a flag. Moving originals requires a separate confirmation.[^manual][^verify][^app]

# From candidate to keeper

1. [Import](import.md) computes a partial hash from the size and up to the first MiB. Only files larger than two MiB also contribute their last MiB. The first 16 bytes of the SHA-256 digest group candidates. Sidebar counts can exceed the number of copies safe to reject.[^hash][^group]
2. In the development build, `rejectVerified` compares title, description, edit JSON and named-face sets. It hashes complete originals outside the transaction and checks the candidate snapshot again inside the write. Offline, unreadable, mismatched and changed groups go to review.[^verify][^log]
3. Prefer picked over unflagged over rejected, then more stars, more keywords and finally the lowest asset ID. The keeper inherits the best rating and the union of keywords and manual memberships. Other copies receive the rejected flag.[^group]

# Before and after confirmation

Use `U` to clear an unwanted rejection. Wait for the [current search results](../architecture/library-window.md) in Rejected. Confirm only after checking **all displayed photos**, including those outside the selection. `PhotoTrasher` fetches only IDs still rejected.[^manual][^app][^group][^trash]

| Outcome | Catalog effect |
| --- | --- |
| Original moved | Remove the entry and its previews. Report sidecar move failures separately. [^trash] |
| Missing file on a still-mounted volume | Remove the stale entry after checking that the mount is still present. [^trash] |
| Offline, inaccessible or failed move | Keep the rejected entry for a later attempt. [^trash] |

Use disposable copies for AUF-1 through AUF-6. Restoring a file in Finder and reimporting gets the photo back into Folio. Keep a [database backup](backups.md) for catalog state.[^tests][^trash][^backup]

[^manual]: [docs/Manual.md lines 199–215](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/Manual.md?plain=1#L199-L215)
[^hash]: [Sources/FolioImport/ImageReader.swift lines 364–384](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioImport/ImageReader.swift#L364-L384)
[^verify]: [Sources/FolioCatalog/DuplicateVerification.swift](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioCatalog/DuplicateVerification.swift)
[^group]: [Sources/FolioCatalog/Cleanup.swift](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioCatalog/Cleanup.swift)
[^app]: [Sources/Folio/AppModel.swift lines 648–711](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/Folio/AppModel.swift#L648-L711)
[^trash]: [Sources/FolioImport/PhotoTrasher.swift](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/Sources/FolioImport/PhotoTrasher.swift)
[^tests]: [docs/TestManual.md lines 272–283](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/TestManual.md?plain=1#L272-L283)
[^log]: [CHANGELOG.md lines 7–22](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/CHANGELOG.md?plain=1#L7-L22)
[^backup]: [docs/Manual.md lines 488–514](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/Manual.md?plain=1#L488-L514)
