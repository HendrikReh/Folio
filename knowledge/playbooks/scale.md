---
type: Playbook
title: "Measuring a 100,000-photo library"
description: "Run the synthetic release benchmark, compare it with one real library and distinguish grid rating latency from import and preview completion."
tags: [performance, scale, benchmark, grid, swift-testing]
generated: { by: "claude-code/claude-opus-5-6", at: "2026-12-29T17:30:00Z" }
sources:
  - id: scale
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioCatalogTests/ScaleTests.swift"
    title: "Tests/FolioCatalogTests/ScaleTests.swift"
  - id: grid
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioTests/WindowTests.swift#L1956-L2022"
    title: "Tests/FolioTests/WindowTests.swift lines 1956–2022"
  - id: manual
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/TestManual.md?plain=1#L634-L668"
    title: "docs/TestManual.md lines 634–668"
  - id: gaps
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/TestManual.md?plain=1#L234-L257"
    title: "docs/TestManual.md lines 234–257"
  - id: rules
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/AGENTS.md"
    title: "AGENTS.md"
  - id: timing
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/TestManual.md?plain=1#L592-L606"
    title: "docs/TestManual.md lines 592–606"
  - id: wait
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioTests/WaitUntil.swift"
    title: "Tests/FolioTests/WaitUntil.swift"
  - id: real
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L1432-L1510"
    title: "docs/DeveloperGuide.md lines 1432–1510"
  - id: damage
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L511-L538"
    title: "docs/DeveloperGuide.md lines 511–538"
---

Use `ScaleTests` to measure database and query costs independently of RAW decoding. The suite generates synthetic assets, metadata and relationships. Its timings cannot establish how long [importing](../workflows/import.md) or analyzing 100,000 real files will take. Run optimized tests separately from [routine checks](testing.md).[^scale][^gaps][^rules]

# Examples

Choose a disposable fixture. The suite loads an empty database or reuses one with the requested count and includes write tests. Keep the path in the same shell for both commands.[^scale][^manual]

```bash
bench=$(mktemp -d) || exit 1
fixture="$bench/Scale.folio"
FOLIO_SCALE=100000 FOLIO_SCALE_CATALOG="$fixture" swift test -c release -Xswiftc -enable-testing --filter ScaleTests
FOLIO_GRID_FIXTURE="$fixture" swift test -c release -Xswiftc -enable-testing --filter WindowTests/rapidRatingsDuringImportReachTheGrid
```

The second command measures rapid rating changes during import in an offscreen [grid](../architecture/library-window.md). With `FOLIO_GRID_FIXTURE`, each case takes its own verified snapshot of the source catalog. The first imports 66 generated JPEGs at 80 × 60 pixels. The second repeats the work on a fresh copy at 3200 × 2400 pixels. Routine checks without the fixture run only the small case.[^grid][^timing]

# Reading the grid timing

The printed duration starts before the burst of ratings and stops when the offscreen cell shows the final stars. After writes finish, the test waits up to a minute for the grid to reflect the rating, so a busy Mac does not fail it. Judge the printed duration, not the pass. The test then awaits import, edit completion and preview generation, checking for 66 imports and, when requested, 66 previews. These final waits fall outside the printed duration. Each complete case has a five-minute limit.[^grid][^wait][^timing]

# Interpreting a run

The read helper reports the median of three runs by default. `FOLIO_SCALE_LIMIT` defaults to 1000 ms and applies to reads marked `everyChange`. Reading the collections with their [groups](../catalog/filters.md) is one of them. The suite also times filters, a group of 25 collections, rules with any or none of five conditions, [search](../catalog/search.md), people, bulk changes and backups. Check the printed duration of each other operation separately.[^scale]

For context, the test manual reports a 129 ms full grid and a 64 ms timeline on a lightly loaded Apple Silicon Mac on 16 December 2026. These are historical release-build observations. Record build configuration, catalog size, machine load and fixture reuse when comparing a new result.[^manual]

# One real library

For [0.13.0](../reference/status.md) a trial run used about 70,000 photos on an external SSD and an M4 Pro. Import managed 58 photos per second, standard previews 16 and image analysis about 96. The grid took 0.1 s. A full [check for damage](../workflows/cleanup.md) of 69,525 originals took 36 minutes while the Mac was busy. Smart previews, export, network volumes and slower Macs have not been tried at that size.[^real][^damage]

[^scale]: [Tests/FolioCatalogTests/ScaleTests.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioCatalogTests/ScaleTests.swift)
[^grid]: [Tests/FolioTests/WindowTests.swift lines 1956–2022](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioTests/WindowTests.swift#L1956-L2022)
[^manual]: [docs/TestManual.md lines 634–668](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/TestManual.md?plain=1#L634-L668)
[^gaps]: [docs/TestManual.md lines 234–257](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/TestManual.md?plain=1#L234-L257)
[^rules]: [AGENTS.md](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/AGENTS.md)
[^timing]: [docs/TestManual.md lines 592–606](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/TestManual.md?plain=1#L592-L606)
[^wait]: [Tests/FolioTests/WaitUntil.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioTests/WaitUntil.swift)
[^real]: [docs/DeveloperGuide.md lines 1432–1510](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L1432-L1510)
[^damage]: [docs/DeveloperGuide.md lines 511–538](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L511-L538)
