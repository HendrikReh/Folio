---
type: Playbook
title: "Measuring a 100,000-photo library"
description: "Run the synthetic release benchmark and distinguish grid rating latency from import and preview completion."
tags: [performance, scale, benchmark, grid, swift-testing]
generated: { by: "claude-code/claude-opus-5-6", at: "2026-12-23T23:20:09Z" }
sources:
  - id: scale
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Tests/FolioCatalogTests/ScaleTests.swift"
    title: "Tests/FolioCatalogTests/ScaleTests.swift"
  - id: grid
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Tests/FolioTests/WindowTests.swift#L1435-L1501"
    title: "Tests/FolioTests/WindowTests.swift lines 1435–1501"
  - id: manual
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/TestManual.md?plain=1#L599-L633"
    title: "docs/TestManual.md lines 599–633"
  - id: gaps
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/TestManual.md?plain=1#L233-L257"
    title: "docs/TestManual.md lines 233–257"
  - id: rules
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/AGENTS.md"
    title: "AGENTS.md"
  - id: timing
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/TestManual.md?plain=1#L558-L571"
    title: "docs/TestManual.md lines 558–571"
  - id: wait
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Tests/FolioTests/WaitUntil.swift"
    title: "Tests/FolioTests/WaitUntil.swift"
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

The printed duration starts before the burst of ratings and stops when the offscreen cell shows the final stars. After writes finish, the test waits up to a minute for the grid to reflect the rating, so a busy Mac does not fail it. Judge the printed duration, not the pass. The test then awaits import, edit completion and preview generation, checking for 66 imports and, when requested, 66 previews. These final waits fall outside the printed duration. Each complete case has a five-minute limit. The code is the reference for both limits. The test manual still names the earlier, shorter ones.[^grid][^wait][^timing]

# Interpreting a run

The read helper reports the median of three runs by default. `FOLIO_SCALE_LIMIT` defaults to 1000 ms and applies to reads marked `everyChange`. The suite also times filters, [search](../catalog/search.md), people, bulk changes and backups. Check the printed duration of each other operation separately.[^scale]

For context, the test manual reports a 129 ms full grid and a 64 ms timeline on a lightly loaded Apple Silicon Mac on 16 December 2026. These are historical release-build observations. Record build configuration, catalog size, machine load and fixture reuse when comparing a new result.[^manual]

[^scale]: [Tests/FolioCatalogTests/ScaleTests.swift](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Tests/FolioCatalogTests/ScaleTests.swift)
[^grid]: [Tests/FolioTests/WindowTests.swift lines 1435–1501](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Tests/FolioTests/WindowTests.swift#L1435-L1501)
[^manual]: [docs/TestManual.md lines 599–633](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/TestManual.md?plain=1#L599-L633)
[^gaps]: [docs/TestManual.md lines 233–257](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/TestManual.md?plain=1#L233-L257)
[^rules]: [AGENTS.md](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/AGENTS.md)
[^timing]: [docs/TestManual.md lines 558–571](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/TestManual.md?plain=1#L558-L571)
[^wait]: [Tests/FolioTests/WaitUntil.swift](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Tests/FolioTests/WaitUntil.swift)
