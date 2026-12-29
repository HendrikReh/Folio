# Folio knowledge base history

## 2026-12-29

* Updated the bundle to [release 0.13.0 at `2b26be9`](https://github.com/HendrikReh/Folio/commit/2b26be9e31a99a8d2574c7abcaba64fda65225c4). Rechecked all source links and line ranges and rewrote the [version guide](reference/status.md). The changes of 0.12.0 moved into its table of earlier releases, and it now says how older versions treat an upgraded catalog.
* Rewrote [rejected photos, duplicates and damaged files](workflows/cleanup.md). Rejected photos leave the catalog and no longer go to the Trash, from [PR #94](https://github.com/HendrikReh/Folio/pull/94), and Folio finds damaged originals, from [PR #103](https://github.com/HendrikReh/Folio/pull/103). The [CLI reference](reference/cli.md) has the new command `check`.
* Extended [import](workflows/import.md) with the preview from [PR #95](https://github.com/HendrikReh/Folio/pull/95), keywords from [PR #97](https://github.com/HendrikReh/Folio/pull/97), verified copies from [PR #99](https://github.com/HendrikReh/Folio/pull/99), new names from [PR #101](https://github.com/HendrikReh/Folio/pull/101) and Apple Photos from [PR #102](https://github.com/HendrikReh/Folio/pull/102). [External developers](workflows/stacks.md) explains how a renamed result still finds its RAW.
* Added the keywords above a photo’s own to [search](catalog/search.md) and dragging to [collections](catalog/filters.md), both from [PR #93](https://github.com/HendrikReh/Folio/pull/93), positions without GPS reception to the [map](catalog/analysis.md) from [PR #100](https://github.com/HendrikReh/Folio/pull/100), and the migrations `v19` through `v22` to [storage](catalog/storage.md).
* Described tiles up to four photos in the [library window](architecture/library-window.md) and the fixed crash on a [face in the corner](workflows/people.md) from [PR #96](https://github.com/HendrikReh/Folio/pull/96), thumbnails for 4:3 JPEGs from [PR #104](https://github.com/HendrikReh/Folio/pull/104), and the check of every HEIC file in [previews](workflows/previews.md) and [picture work](architecture/picture-work.md) from [PR #105](https://github.com/HendrikReh/Folio/pull/105) and [PR #106](https://github.com/HendrikReh/Folio/pull/106).
* Took the results of a trial run with a real library from [PR #98](https://github.com/HendrikReh/Folio/pull/98) into [camera formats](reference/cameras.md) and [measuring](playbooks/scale.md). Corrected the test counts and check IDs in the [local checks](playbooks/testing.md) and added seven symptoms to [troubleshooting](playbooks/troubleshooting.md).

## 2026-12-25

* Updated the bundle to [release 0.12.0 at `18e5152`](https://github.com/HendrikReh/Folio/commit/18e515242ada559c455763669350b4d9a03258c7). Rechecked all source links and line ranges and rewrote the [version guide](reference/status.md). The changes of 0.11.0 moved into its table of earlier releases.
* Added the [round trip to an image editor](workflows/editors.md) for [PR #85](https://github.com/HendrikReh/Folio/pull/85). Updated [external developers](workflows/stacks.md), [several catalogs](catalog/switching.md), [metadata](catalog/metadata.md) and [picture work](architecture/picture-work.md) to match, including how App Nap slows a covered app.
* Described how photos opened from the Finder or PureRAW are [imported](workflows/import.md) and how results find their [RAW](workflows/stacks.md), from [PR #86](https://github.com/HendrikReh/Folio/pull/86).
* Extended [filters and collections](catalog/filters.md) with the rules of smart collections from [PR #87](https://github.com/HendrikReh/Folio/pull/87) and with groups from [PR #88](https://github.com/HendrikReh/Folio/pull/88), and [storage](catalog/storage.md) with the migrations `v17-image-editors` and `v18-collection-groups`.
* Added Auto Advance from [PR #87](https://github.com/HendrikReh/Folio/pull/87), the rotation keys from [PR #88](https://github.com/HendrikReh/Folio/pull/88) and the menus that follow the language from [PR #89](https://github.com/HendrikReh/Folio/pull/89) to the [library window](architecture/library-window.md), and PNG files with 16 bits from [PR #82](https://github.com/HendrikReh/Folio/pull/82) to [export](workflows/export.md) and the [CLI reference](reference/cli.md).
* Corrected the test counts and added the new suites and check IDs in the [local checks](playbooks/testing.md). Added three symptoms to [troubleshooting](playbooks/troubleshooting.md).

## 2026-12-24

* Updated the bundle to [release 0.11.0 at `5b569f1`](https://github.com/HendrikReh/Folio/commit/5b569f1d9ced940b8c2002c822ff992c06192640). Rechecked all source links and line ranges and rewrote the [version guide](reference/status.md). Select Sky, the reworked window and the faster background work are now part of a release.
* Added [several catalogs and shared settings](catalog/switching.md) for [PR #59](https://github.com/HendrikReh/Folio/pull/59), [PR #60](https://github.com/HendrikReh/Folio/pull/60), [PR #63](https://github.com/HendrikReh/Folio/pull/63) and [PR #66](https://github.com/HendrikReh/Folio/pull/66). Updated [setup](playbooks/setup.md), [backups](workflows/backups.md), [sidecars](workflows/sidecars.md), [external developers](workflows/stacks.md) and the [CLI reference](reference/cli.md) to match.
* Documented how a [catalog lock](catalog/storage.md) is released while another program starts, from [PR #57](https://github.com/HendrikReh/Folio/pull/57), and the shared [mask cache](workflows/masks.md) from [PR #67](https://github.com/HendrikReh/Folio/pull/67).
* Added the [section arrows](workflows/development.md) from [PR #74](https://github.com/HendrikReh/Folio/pull/74), the About window from [PR #68](https://github.com/HendrikReh/Folio/pull/68) to the [version guide](reference/status.md) and [troubleshooting](playbooks/troubleshooting.md), and the rule that [export, smart previews and thumbnails](architecture/library-window.md) run one at a time.
* Corrected the time limits in the [grid timing test](playbooks/scale.md), later also in both test manuals, and the test counts and check IDs in the [local checks](playbooks/testing.md).

## 2026-12-22

* Updated the bundle to [main at `f3c88d3`](https://github.com/HendrikReh/Folio/commit/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6), which includes versions 0.10.0 and 0.10.1 and the work after them. Refreshed all source links and line ranges and rewrote the [version guide](reference/status.md).
* Added [masks and black and white](workflows/masks.md), covering luminosity masks, linked selections and sky detection.
* Documented [color labels](catalog/metadata.md), the [reworked window](architecture/library-window.md) from [PR #47](https://github.com/HendrikReh/Folio/pull/47) and the [priorities and helpers for picture work](architecture/picture-work.md) from [PR #46](https://github.com/HendrikReh/Folio/pull/46) and [PR #51](https://github.com/HendrikReh/Folio/pull/51).
* Extended the [DNG reference](reference/dng.md) with floating-point files, small and narrow exports, white balance and the fixed dark edges.
* Replaced citations of command examples that `AGENTS.md` no longer contains, updated the [agent playbook](playbooks/agents.md) and added the [steps for a Mac release](playbooks/testing.md).

## 2026-12-16

* Updated the bundle to [main at `94f30b9`](https://github.com/HendrikReh/Folio/commit/94f30b9732c0d31c04f14d819b5f24e33a4110f4) and refreshed source links and line ranges. The [version guide](reference/status.md) lists [PR #8](https://github.com/HendrikReh/Folio/pull/8) as a change after 0.9.3.
* Explained how [SQLite connections hold the catalog lock](catalog/storage.md), when to [retry a restore](workflows/backups.md) and how to [test the last snapshot reader](playbooks/testing.md). Updated the [CLI](reference/cli.md) and [troubleshooting](playbooks/troubleshooting.md) instructions for a catalog in use.
* Added the [RawTherapee profile instructions](reference/dng.md) and [EXP-8 and EXP-13 comparisons](playbooks/testing.md) from [PR #9](https://github.com/HendrikReh/Folio/pull/9).
* Refreshed the bundle against [main at `1e4c62d`](https://github.com/HendrikReh/Folio/commit/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53). Updated the [release guide](reference/status.md) and pinned source references and line ranges to that checkout.
* Documented [PR #2](https://github.com/HendrikReh/Folio/pull/2) in the [DNG reference](reference/dng.md), [import](workflows/import.md) and [export](workflows/export.md) workflows, including validation, rating handling, tiny outputs, capture offsets and filename privacy.
* Updated [setup](playbooks/setup.md) and [CLI examples](reference/cli.md) and added a [coding agent playbook](playbooks/agents.md) for [PR #3](https://github.com/HendrikReh/Folio/pull/3).
* Added [PR #5](https://github.com/HendrikReh/Folio/pull/5) to the [DNG checks](playbooks/testing.md), covering the XMP wrapper, IPTC field type and EXP-12.
* Clarified the [grid timing and completion checks](playbooks/scale.md) from [PR #6](https://github.com/HendrikReh/Folio/pull/6).
* Created the [OKF 0.3 bundle](index.md) from Folio’s manuals, developer guidance, changelog, Swift package, implementation and tests at [`3045b33`](https://github.com/HendrikReh/Folio/commit/3045b339ddcb8c018442b8a0ad5e6296d791d61c).
* Added 25 linked concepts across [workflows](workflows/index.md), [catalog](catalog/index.md), [architecture](architecture/index.md), [reference](reference/index.md) and [playbooks](playbooks/index.md). The [version guide](reference/status.md) distinguishes 0.9.3 from unreleased changes.
