---
type: Playbook
title: "Run Folio with a disposable catalog"
description: "Build the app and CLI, select the same throwaway package for both and keep source photos safe."
tags: [setup, swiftpm, macos, isolation, localization]
generated: { by: "claude-code/claude-opus-5-6", at: "2026-12-29T17:30:00Z" }
sources:
  - id: tester
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/TestManual.md?plain=1#L27-L86"
    title: "docs/TestManual.md lines 27–86"
  - id: guide
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L60-L97"
    title: "docs/DeveloperGuide.md lines 60–97"
  - id: manifest
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Package.swift"
    title: "Package.swift"
  - id: lock
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Package.resolved"
    title: "Package.resolved"
  - id: cli
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/folio-cli/FolioCLI.swift#L25-L40"
    title: "Sources/folio-cli/FolioCLI.swift lines 25–40"
  - id: locale
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCore/Localization.swift"
    title: "Sources/FolioCore/Localization.swift"
  - id: setup
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/scripts/check-local.sh"
    title: "scripts/check-local.sh"
  - id: checks
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/TestManual.md?plain=1#L265-L276"
    title: "docs/TestManual.md lines 265–276"
  - id: demo
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/README.md?plain=1#L50-L77"
    title: "README.md lines 50–77"
  - id: download
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/README.md?plain=1#L1-L48"
    title: "README.md lines 1–48"
  - id: history
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/CatalogHistory.swift#L6-L86"
    title: "Sources/Folio/CatalogHistory.swift lines 6–86"
  - id: photos
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L398-L420"
    title: "docs/DeveloperGuide.md lines 398–420"
  - id: dragging
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L1012-L1017"
    title: "docs/DeveloperGuide.md lines 1012–1017"
  - id: release
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/scripts/release.py"
    title: "scripts/release.py"
---

Use a dedicated [catalog](../catalog/storage.md) and **copies of test photos**. Folio does not change, move or delete originals, but a test is there to find out whether that is true. A separate catalog alone also does not prevent [sidecar writes](../workflows/sidecars.md) beside the files. Keep output outside the folder you import.[^tester]

# Prerequisites

To try only the released version, download the [Mac app](https://github.com/HendrikReh/Folio/releases/tag/v0.13.0). Building from source gives you the checkout, which can be newer than the [release](../reference/status.md).[^download]

The documented setup is Apple Silicon, macOS 15 or later and Xcode 16 or later with Swift 6. SwiftPM pins GRDB and ArgumentParser in `Package.resolved`. If the standalone command line tools are selected, set `DEVELOPER_DIR` to the installed Xcode’s `Contents/Developer` directory. The [local check script](testing.md) can also look on the checkout’s volume.[^tester][^manifest][^lock][^setup][^guide]

# Examples

From the repository root, open a fresh package and keep the terminal open. The app reads `FOLIO_CATALOG` and [CLI commands](../reference/cli.md) take `--catalog` separately. Without the variable the app opens the [catalog used last](../catalog/switching.md). Without the option the CLI uses `$HOME/Pictures/Folio/Folio.folio`. The temporary package isolates the database and previews. The app neither remembers such a trial catalog nor lists the real ones beside it.[^tester][^cli][^demo][^history]

Presets and external developers are normally shared by all catalogs. A catalog named by `FOLIO_CATALOG` uses only its own. To test sharing, also set `FOLIO_SHARED` to a disposable file for every start.[^tester]

```bash
demo="$(mktemp -d)" || exit 1
catalog="$demo/Demo.folio"
output="$demo/Export"
mkdir "$output"
FOLIO_CATALOG="$catalog" FOLIO_LANGUAGE=en swift run Folio
```

Press ⇧⌘I or click **+ Import** and choose a folder of copies such as `"$HOME/Desktop/TestPhotos"`. Folio [shows its photos first](../workflows/import.md). Click **Add … photos**. Single photos come in at once. Open a photo in the loupe, give it a star rating and quit Folio. In the same terminal, compare the count with the grid.[^demo][^locale]

```bash
swift run folio-cli stats --catalog "$catalog"
```

Two features need a packaged app and do nothing under `swift run`: dragging [collections](../catalog/filters.md) in the sidebar and **Copy from Apple Photos …**. Build one with `python3 scripts/release.py build`.[^photos][^dragging][^release]

For a CLI-only test, use the same variables, skip launching the app and put your copies in `"$HOME/Desktop/TestPhotos"` before importing.[^guide][^checks]

```bash
swift build -c release --disable-automatic-resolution
swift run -c release folio-cli import --catalog "$catalog" "$HOME/Desktop/TestPhotos"
swift run -c release folio-cli stats --catalog "$catalog"
```

Repeat the [import](../workflows/import.md) to check that unchanged files are skipped. Compare the image files’ sizes and modification times with their initial values. For German labels, set `FOLIO_LANGUAGE=de`.[^checks][^locale][^tester]

# Settings that outlive a test

Restore any changed app defaults, including language, preview limits, backup schedule and export settings. The sidecar switch and image analysis belong to the catalog. For a removable-drive issue try local photo copies as a control.[^tester]

[^tester]: [docs/TestManual.md lines 27–86](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/TestManual.md?plain=1#L27-L86)
[^guide]: [docs/DeveloperGuide.md lines 60–97](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L60-L97)
[^manifest]: [Package.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Package.swift)
[^lock]: [Package.resolved](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Package.resolved)
[^cli]: [Sources/folio-cli/FolioCLI.swift lines 25–40](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/folio-cli/FolioCLI.swift#L25-L40)
[^locale]: [Sources/FolioCore/Localization.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCore/Localization.swift)
[^setup]: [scripts/check-local.sh](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/scripts/check-local.sh)
[^checks]: [docs/TestManual.md lines 265–276](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/TestManual.md?plain=1#L265-L276)
[^demo]: [README.md lines 50–77](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/README.md?plain=1#L50-L77)
[^download]: [README.md lines 1–48](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/README.md?plain=1#L1-L48)
[^history]: [Sources/Folio/CatalogHistory.swift lines 6–86](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/CatalogHistory.swift#L6-L86)
[^photos]: [docs/DeveloperGuide.md lines 398–420](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L398-L420)
[^dragging]: [docs/DeveloperGuide.md lines 1012–1017](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L1012-L1017)
[^release]: [scripts/release.py](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/scripts/release.py)
