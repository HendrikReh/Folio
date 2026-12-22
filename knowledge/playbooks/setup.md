---
type: Playbook
title: "Run Folio with a disposable catalog"
description: "Build the app and CLI, select the same throwaway package for both and keep source photos safe."
tags: [setup, swiftpm, macos, isolation, localization]
generated: { by: "claude-code/claude-opus-5-6", at: "2026-12-22T16:18:14Z" }
sources:
  - id: tester
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/TestManual.md?plain=1#L27-L85"
    title: "docs/TestManual.md lines 27–85"
  - id: guide
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/DeveloperGuide.md?plain=1#L61-L105"
    title: "docs/DeveloperGuide.md lines 61–105"
  - id: manifest
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Package.swift"
    title: "Package.swift"
  - id: lock
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Package.resolved"
    title: "Package.resolved"
  - id: cli
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/folio-cli/FolioCLI.swift#L24-L35"
    title: "Sources/folio-cli/FolioCLI.swift lines 24–35"
  - id: locale
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioCore/Localization.swift"
    title: "Sources/FolioCore/Localization.swift"
  - id: setup
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/scripts/check-local.sh"
    title: "scripts/check-local.sh"
  - id: checks
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/TestManual.md?plain=1#L260-L271"
    title: "docs/TestManual.md lines 260–271"
  - id: demo
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/README.md?plain=1#L48-L73"
    title: "README.md lines 48–73"
  - id: download
    resource: "https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/README.md?plain=1#L1-L47"
    title: "README.md lines 1–47"
---

Use a dedicated [catalog](../catalog/storage.md) and **copies of test photos**. A separate catalog alone cannot protect originals from an explicitly confirmed [Trash operation](../workflows/cleanup.md) or prevent [sidecar writes](../workflows/sidecars.md) beside the files. Keep output outside the folder you import.[^tester]

# Prerequisites

To try only the released version, download the [Mac app](https://github.com/HendrikReh/Folio/releases/tag/v0.10.1). Building from source gives you the [development checkout](../reference/status.md).[^download]

The documented setup is Apple Silicon, macOS 15 or later and Xcode 16 or later with Swift 6. SwiftPM pins GRDB and ArgumentParser in `Package.resolved`. If the standalone command line tools are selected, set `DEVELOPER_DIR` to the installed Xcode’s `Contents/Developer` directory. The [local check script](testing.md) can also look on the checkout’s volume.[^tester][^manifest][^lock][^setup][^guide]

# Examples

From the repository root, open a fresh package and keep the terminal open. The app reads `FOLIO_CATALOG` and [CLI commands](../reference/cli.md) take `--catalog` separately. Both default to `$HOME/Pictures/Folio/Folio.folio`. The temporary package isolates the database and previews.[^tester][^cli][^demo]

```bash
demo="$(mktemp -d)" || exit 1
catalog="$demo/Demo.folio"
output="$demo/Export"
mkdir "$output"
FOLIO_CATALOG="$catalog" FOLIO_LANGUAGE=en swift run Folio
```

Press ⇧⌘I or click **+ Import** and choose a folder of copies such as `"$HOME/Desktop/TestPhotos"`, or single photos. Open a photo in the loupe, give it a star rating and quit Folio. In the same terminal, compare the count with the grid.[^demo][^locale]

```bash
swift run folio-cli stats --catalog "$catalog"
```

For a CLI-only test, use the same variables, skip launching the app and put your copies in `"$HOME/Desktop/TestPhotos"` before importing.[^guide][^checks]

```bash
swift build -c release --disable-automatic-resolution
swift run -c release folio-cli import --catalog "$catalog" "$HOME/Desktop/TestPhotos"
swift run -c release folio-cli stats --catalog "$catalog"
```

Repeat the [import](../workflows/import.md) to check that unchanged files are skipped. Compare the image files’ sizes and modification times with their initial values. For German labels, set `FOLIO_LANGUAGE=de`.[^checks][^locale][^tester]

# Settings that outlive a test

Restore any changed app defaults, including language, preview limits, backup schedule and export settings. External developers, the sidecar switch and image analysis belong to the catalog. For a removable-drive issue try local photo copies as a control.[^tester]

[^tester]: [docs/TestManual.md lines 27–85](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/TestManual.md?plain=1#L27-L85)
[^guide]: [docs/DeveloperGuide.md lines 61–105](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/DeveloperGuide.md?plain=1#L61-L105)
[^manifest]: [Package.swift](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Package.swift)
[^lock]: [Package.resolved](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Package.resolved)
[^cli]: [Sources/folio-cli/FolioCLI.swift lines 24–35](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/folio-cli/FolioCLI.swift#L24-L35)
[^locale]: [Sources/FolioCore/Localization.swift](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/Sources/FolioCore/Localization.swift)
[^setup]: [scripts/check-local.sh](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/scripts/check-local.sh)
[^checks]: [docs/TestManual.md lines 260–271](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/docs/TestManual.md?plain=1#L260-L271)
[^demo]: [README.md lines 48–73](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/README.md?plain=1#L48-L73)
[^download]: [README.md lines 1–47](https://github.com/HendrikReh/Folio/blob/f3c88d3c4f92a00ff37cdd77576aef0c5ed8fac6/README.md?plain=1#L1-L47)
