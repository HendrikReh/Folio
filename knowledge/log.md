# Folio knowledge base history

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
