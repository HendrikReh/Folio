---
type: Data model
title: "Several catalogs and shared settings"
description: "See how Folio switches between catalogs, what every catalog on the Mac shares and why a missing catalog is never replaced by an empty one."
tags: [catalogs, switching, presets, external, settings, sqlite]
generated: { by: "claude-code/claude-opus-5-6", at: "2026-12-29T17:30:00Z" }
sources:
  - id: manual
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L267-L287"
    title: "docs/Manual.md lines 267–287"
  - id: presets
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L652-L655"
    title: "docs/Manual.md lines 652–655"
  - id: external
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L661-L723"
    title: "docs/Manual.md lines 661–723"
  - id: restore
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L975-L1009"
    title: "docs/Manual.md lines 975–1009"
  - id: history
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/CatalogHistory.swift"
    title: "Sources/Folio/CatalogHistory.swift"
  - id: views
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/CatalogViews.swift"
    title: "Sources/Folio/CatalogViews.swift"
  - id: app
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/FolioApp.swift"
    title: "Sources/Folio/FolioApp.swift"
  - id: catalog
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/Catalog.swift#L18-L64"
    title: "Sources/FolioCatalog/Catalog.swift lines 18–64"
  - id: shared
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/SharedSettings.swift"
    title: "Sources/FolioCatalog/SharedSettings.swift"
  - id: developers
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/SharedDevelopers.swift"
    title: "Sources/FolioCatalog/SharedDevelopers.swift"
  - id: model
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/AppModel.swift#L525-L620"
    title: "Sources/Folio/AppModel.swift lines 525–620"
  - id: guide
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L306-L331"
    title: "docs/DeveloperGuide.md lines 306–331"
  - id: run
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L1070-L1081"
    title: "docs/DeveloperGuide.md lines 1070–1081"
  - id: command
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/folio-cli/ExternalCommands.swift#L18-L38"
    title: "Sources/folio-cli/ExternalCommands.swift lines 18–38"
  - id: trial
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/TestManual.md?plain=1#L71-L86"
    title: "docs/TestManual.md lines 71–86"
  - id: checks
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/TestManual.md?plain=1#L499-L511"
    title: "docs/TestManual.md lines 499–511"
  - id: tests
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioTests/CatalogHistoryTests.swift"
    title: "Tests/FolioTests/CatalogHistoryTests.swift"
  - id: listtests
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioCatalogTests/SharedSettingsTests.swift"
    title: "Tests/FolioCatalogTests/SharedSettingsTests.swift"
  - id: devtests
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioCatalogTests/SharedDevelopersTests.swift"
    title: "Tests/FolioCatalogTests/SharedDevelopersTests.swift"
  - id: advance
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/PhotoCommand.swift#L56-L69"
    title: "Sources/Folio/PhotoCommand.swift lines 56–69"
  - id: folded
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/CollectionsSection.swift#L168-L199"
    title: "Sources/Folio/CollectionsSection.swift lines 168–199"
---

Since [0.11.0](../reference/status.md) Folio can keep several [catalogs](storage.md). One is still the simplest choice, because search, people and collections work within one catalog only. A second one can keep family and work apart.[^manual]

# Creating, opening and switching

* **File › New Catalog …** makes an empty catalog and opens it. A name that is already taken is refused.[^manual][^catalog]
* **File › Open Catalog …**, **File › Recent Catalogs** or a double-click on the `.folio` package in Finder opens another one. The menu keeps the last ten.[^manual][^history]

Everything in `AppModel` belongs to one catalog, so Folio starts again to switch:[^run]

1. `open(catalogAt:)` refuses to switch while Folio imports, exports, excludes photos, prepares a restore, or checks or backs up the catalog. The commands in the File menu are dimmed.[^history][^views]
2. `Catalog.check` looks at the other catalog without migrating it. If it is damaged or not a Folio catalog, Folio says so and keeps the open one.[^catalog][^history]
3. Folio quits as usual, with a [backup](../workflows/backups.md) if one is due.[^app][^manual]
4. `AppDelegate` starts the new instance before it lets the old one go. If that start fails, the open catalog stays open.[^app][^history]

# Which catalog does Folio start with?

| Situation | What happens |
| --- | --- |
| A catalog was open before | Folio opens it again. [^history] |
| It is missing | Folio says so and asks. It never puts an empty catalog in its place. Once the volume is mounted, it opens the catalog by itself. [^manual][^views] |
| It is damaged | Folio shows the error. [Restore a backup with the CLI](../workflows/backups.md). [^model][^restore] |
| The very first start | Folio opens `~/Pictures/Folio/Folio.folio` or makes it. [^history] |
| `FOLIO_CATALOG` is set | A trial: Folio makes the catalog if needed, does not remember it and offers no recent ones. [^history][^tests] |

# What do the catalogs share?

| Setting | Applies to |
| --- | --- |
| [Presets](../workflows/development.md) and [external developers](../workflows/stacks.md) | All catalogs, through the shared list below. [^guide] |
| Language, preview limits, backup schedule, export options, **Auto Advance** | All catalogs, in the user defaults. Each catalog’s previews count separately. [^guide][^manual][^advance] |
| [Sidecar writing](../workflows/sidecars.md) and [image analysis](analysis.md) | One catalog. [^guide][^manual] |
| Search, people, keywords, collections and their [groups](filters.md) | One catalog. Which groups are folded is stored per catalog path. [^manual][^folded] |

If the same photo is in two catalogs that both write sidecars, they share its one sidecar and the last change wins. Write sidecars from only one of them.[^manual]

# The shared list

The list is an SQLite file of its own, `~/Library/Application Support/Folio/Shared.sqlite`. `FOLIO_SHARED` names another one. A trial with `FOLIO_CATALOG` and without `FOLIO_SHARED` uses only what its own catalog holds.[^guide][^model][^trial]

* **Presets.** Each catalog keeps a copy, so its backups contain them. The setting `presets.copy` marks a copy that came from the list. When Folio opens a catalog with an unchanged copy, the list wins. Otherwise the catalog’s presets are added to the list. Two presets with the same name and different settings both stay, and one gets a number.[^shared][^presets][^listtests]
* **External developers.** `SharedSettings.syncDevelopers` compares the list, the catalog and what both held at the last sync. A change on one side goes to the other. Changes on both sides leave two developers. A removed developer stays in a catalog that still waits for its results. The list also says whether an app gets the original or the [developed photo](../workflows/editors.md). Notes from 0.11.0 or earlier lack this and count as “original”.[^developers][^external][^guide][^devtests]
* **Known apps.** Folio enters an installed PureRAW and an installed Affinity once. The list remembers that, so a new catalog does not bring back one you removed.[^developers]
* **After a restore**, presets saved since the backup stay and those only the backup has come back. External developers stay as they are now.[^restore][^shared]

If the list cannot be opened, Folio reports it and goes on with the copy in the catalog.[^model] In code, change presets only through `AppModel.writePresets` and developers only through `AppModel.writeDevelopers`, which update both places.[^guide]

# What the command line does

[`folio-cli`](../reference/cli.md) does not follow the app. Without `--catalog` it always uses `~/Pictures/Folio/Folio.folio`. Its `external` commands take over changes to the shared developers, but only for a catalog the app has already joined to the list.[^command][^guide]

# Checking a change

KAT-1 through KAT-6 cover creating, switching, a missing and a damaged catalog by hand. Without `FOLIO_CATALOG` the list of recent catalogs is the real one, so use a copy of the app with its own bundle identifier. ENT-24 and EXT-5 check the shared list.[^checks] For the automated part, run the suites below.[^tests][^listtests][^devtests]

```bash
swift test --disable-automatic-resolution --filter 'CatalogFileTests|CatalogHistoryTests|SharedSettingsTests|SharedDevelopersTests'
```

[^manual]: [docs/Manual.md lines 267–287](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L267-L287)
[^presets]: [docs/Manual.md lines 652–655](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L652-L655)
[^external]: [docs/Manual.md lines 661–723](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L661-L723)
[^restore]: [docs/Manual.md lines 975–1009](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L975-L1009)
[^history]: [Sources/Folio/CatalogHistory.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/CatalogHistory.swift)
[^views]: [Sources/Folio/CatalogViews.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/CatalogViews.swift)
[^app]: [Sources/Folio/FolioApp.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/FolioApp.swift)
[^catalog]: [Sources/FolioCatalog/Catalog.swift lines 18–64](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/Catalog.swift#L18-L64)
[^shared]: [Sources/FolioCatalog/SharedSettings.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/SharedSettings.swift)
[^developers]: [Sources/FolioCatalog/SharedDevelopers.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/SharedDevelopers.swift)
[^model]: [Sources/Folio/AppModel.swift lines 525–620](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/AppModel.swift#L525-L620)
[^guide]: [docs/DeveloperGuide.md lines 306–331](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L306-L331)
[^run]: [docs/DeveloperGuide.md lines 1070–1081](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L1070-L1081)
[^command]: [Sources/folio-cli/ExternalCommands.swift lines 18–38](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/folio-cli/ExternalCommands.swift#L18-L38)
[^trial]: [docs/TestManual.md lines 71–86](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/TestManual.md?plain=1#L71-L86)
[^checks]: [docs/TestManual.md lines 499–511](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/TestManual.md?plain=1#L499-L511)
[^tests]: [Tests/FolioTests/CatalogHistoryTests.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioTests/CatalogHistoryTests.swift)
[^listtests]: [Tests/FolioCatalogTests/SharedSettingsTests.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioCatalogTests/SharedSettingsTests.swift)
[^devtests]: [Tests/FolioCatalogTests/SharedDevelopersTests.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioCatalogTests/SharedDevelopersTests.swift)
[^advance]: [Sources/Folio/PhotoCommand.swift lines 56–69](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/PhotoCommand.swift#L56-L69)
[^folded]: [Sources/Folio/CollectionsSection.swift lines 168–199](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/CollectionsSection.swift#L168-L199)
