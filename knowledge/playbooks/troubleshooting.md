---
type: Playbook
title: "Troubleshoot missing photos, stale images and hangs"
description: "Choose a first check for common symptoms and capture enough evidence for a reproducible report."
tags: [diagnostics, troubleshooting, hangs, support]
generated: { by: "codex/gpt-6", at: "2026-12-16T15:54:53Z" }
sources:
  - id: manual
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/Manual.md?plain=1#L592-L612"
    title: "docs/Manual.md lines 592–612"
  - id: hang
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/TestManual.md?plain=1#L514-L532"
    title: "docs/TestManual.md lines 514–532"
  - id: report
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/TestManual.md?plain=1#L533-L549"
    title: "docs/TestManual.md lines 533–549"
  - id: sidecars
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/Manual.md?plain=1#L464-L471"
    title: "docs/Manual.md lines 464–471"
  - id: cli
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/Manual.md?plain=1#L548-L556"
    title: "docs/Manual.md lines 548–556"
  - id: work
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioCore/PictureWork.swift"
    title: "Sources/FolioCore/PictureWork.swift"
  - id: app
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/TestManual.md?plain=1#L71-L85"
    title: "docs/TestManual.md lines 71–85"
  - id: setup
    resource: "https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/TestManual.md?plain=1#L27-L38"
    title: "docs/TestManual.md lines 27–38"
---

Reproduce the problem with [copied photos and a test catalog](setup.md). Record the build and macOS version. First distinguish a missing catalog result from a missing file and a stale preview. They call for different checks.[^app][^report][^manual][^setup]

# First checks

| Symptom | First action |
| --- | --- |
| Photo absent from grid | Check the sidebar, reset [filters](../catalog/filters.md) and press S to expand stacks. [^manual] |
| Blurry loupe or Original Not Available | Reconnect the volume. Prepare standard [previews](../workflows/previews.md) for viewing or smart previews for offline edits. [^manual] |
| Squeezed Sony thumbnail or sideways Canon portrait | Rebuild thumbnails with the original online. Check [orientation](../reference/cameras.md) and any earlier manual rotation before editing again. [^manual] |
| People menu missing or map blank | Check [analysis](../catalog/analysis.md) for People, GPS in the selected results for missing pins and connectivity for an empty basemap. [^manual] |
| External output missing | Try Collect Results and inspect the configured [result folder and matching rules](../workflows/stacks.md). [^manual] |
| Pending XMP after export | Check the separate [sidecar job](../workflows/sidecars.md), access and mounted volume, then retry. [^sidecars] |
| Ambiguous CLI photo | Copy the asset UUID from the matching path in the [CLI](../reference/cli.md) error. [^cli] |
| Catalog errors | Use Settings → Safekeeping → Check Catalog. Review [backup verification](../workflows/backups.md) before restoring. [^manual] |

# If progress stops

Before quitting, identify the process with `pgrep -fl Folio` and take a three-second sample with `sample <pid> 3 -file "$HOME/Desktop/folio-sample.txt"`, replacing `<pid>`. Many workers waiting in `open` on a removable volume suggest checking access permissions. Workers waiting on the RAW decoder suggest inspecting [picture scheduling](../architecture/picture-work.md). These are diagnostic clues.[^hang][^work]

Include steps, expected and actual results, camera, format, orientation, drive type, test-catalog statistics, applicable check ID and the sample if relevant. Keep private photos out of public issues.[^report]

[^manual]: [docs/Manual.md lines 592–612](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/Manual.md?plain=1#L592-L612)
[^hang]: [docs/TestManual.md lines 514–532](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/TestManual.md?plain=1#L514-L532)
[^report]: [docs/TestManual.md lines 533–549](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/TestManual.md?plain=1#L533-L549)
[^sidecars]: [docs/Manual.md lines 464–471](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/Manual.md?plain=1#L464-L471)
[^cli]: [docs/Manual.md lines 548–556](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/Manual.md?plain=1#L548-L556)
[^work]: [Sources/FolioCore/PictureWork.swift](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/Sources/FolioCore/PictureWork.swift)
[^app]: [docs/TestManual.md lines 71–85](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/TestManual.md?plain=1#L71-L85)
[^setup]: [docs/TestManual.md lines 27–38](https://github.com/HendrikReh/Folio/blob/3045b339ddcb8c018442b8a0ad5e6296d791d61c/docs/TestManual.md?plain=1#L27-L38)
