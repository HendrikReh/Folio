---
type: Data model
title: "Several catalogs and shared settings"
description: "See how Folio switches between catalogs, what every catalog on the Mac shares and why a missing catalog is never replaced by an empty one."
tags: [catalogs, switching, presets, external, settings, sqlite]
generated: { by: "claude-code/claude-opus-5-6", at: "2026-12-23T23:21:00Z" }
sources:
  - id: manual
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/Manual.md?plain=1#L151-L171"
    title: "docs/Manual.md lines 151–171"
  - id: presets
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/Manual.md?plain=1#L467-L470"
    title: "docs/Manual.md lines 467–470"
  - id: external
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/Manual.md?plain=1#L476-L494"
    title: "docs/Manual.md lines 476–494"
  - id: restore
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/Manual.md?plain=1#L738-L772"
    title: "docs/Manual.md lines 738–772"
  - id: history
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/Folio/CatalogHistory.swift"
    title: "Sources/Folio/CatalogHistory.swift"
  - id: views
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/Folio/CatalogViews.swift"
    title: "Sources/Folio/CatalogViews.swift"
  - id: app
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/Folio/FolioApp.swift"
    title: "Sources/Folio/FolioApp.swift"
  - id: catalog
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/FolioCatalog/Catalog.swift#L18-L64"
    title: "Sources/FolioCatalog/Catalog.swift lines 18–64"
  - id: shared
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/FolioCatalog/SharedSettings.swift"
    title: "Sources/FolioCatalog/SharedSettings.swift"
  - id: developers
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/FolioCatalog/SharedDevelopers.swift"
    title: "Sources/FolioCatalog/SharedDevelopers.swift"
  - id: model
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/Folio/AppModel.swift#L484-L578"
    title: "Sources/Folio/AppModel.swift lines 484–578"
  - id: guide
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/DeveloperGuide.md?plain=1#L281-L304"
    title: "docs/DeveloperGuide.md lines 281–304"
  - id: run
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/DeveloperGuide.md?plain=1#L840-L851"
    title: "docs/DeveloperGuide.md lines 840–851"
  - id: command
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/folio-cli/ExternalCommands.swift#L18-L37"
    title: "Sources/folio-cli/ExternalCommands.swift lines 18–37"
  - id: trial
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/TestManual.md?plain=1#L72-L87"
    title: "docs/TestManual.md lines 72–87"
  - id: checks
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/TestManual.md?plain=1#L466-L478"
    title: "docs/TestManual.md lines 466–478"
  - id: tests
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Tests/FolioTests/CatalogHistoryTests.swift"
    title: "Tests/FolioTests/CatalogHistoryTests.swift"
  - id: listtests
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Tests/FolioCatalogTests/SharedSettingsTests.swift"
    title: "Tests/FolioCatalogTests/SharedSettingsTests.swift"
  - id: devtests
    resource: "https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Tests/FolioCatalogTests/SharedDevelopersTests.swift"
    title: "Tests/FolioCatalogTests/SharedDevelopersTests.swift"
---

Since [0.11.0](../reference/status.md) Folio can keep several [catalogs](storage.md). One is still the simplest choice, because search, people and collections work within one catalog only. A second one can keep family and work apart.[^manual]

# Creating, opening and switching

* **File › New Catalog …** makes an empty catalog and opens it. A name that is already taken is refused.[^manual][^catalog]
* **File › Open Catalog …**, **File › Recent Catalogs** or a double-click on the `.folio` package in Finder opens another one. The menu keeps the last ten.[^manual][^history]

Everything in `AppModel` belongs to one catalog, so Folio starts again to switch:[^run]

1. `open(catalogAt:)` refuses to switch while Folio imports, exports, moves photos to the Trash, prepares a restore, or checks or backs up the catalog. The commands in the File menu are dimmed.[^history][^views]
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
| Language, preview limits, backup schedule, export options | All catalogs, in the user defaults. Each catalog’s previews count separately. [^guide][^manual] |
| [Sidecar writing](../workflows/sidecars.md) and [image analysis](analysis.md) | One catalog. [^guide][^manual] |
| Search, people, keywords and collections | One catalog. [^manual] |

If the same photo is in two catalogs that both write sidecars, they share its one sidecar and the last change wins. Write sidecars from only one of them.[^manual]

# The shared list

The list is an SQLite file of its own, `~/Library/Application Support/Folio/Shared.sqlite`. `FOLIO_SHARED` names another one. A trial with `FOLIO_CATALOG` and without `FOLIO_SHARED` uses only what its own catalog holds.[^guide][^model][^trial]

* **Presets.** Each catalog keeps a copy, so its backups contain them. The setting `presets.copy` marks a copy that came from the list. When Folio opens a catalog with an unchanged copy, the list wins. Otherwise the catalog’s presets are added to the list. Two presets with the same name and different settings both stay, and one gets a number.[^shared][^presets][^listtests]
* **External developers.** `SharedSettings.syncDevelopers` compares the list, the catalog and what both held at the last sync. A change on one side goes to the other. Changes on both sides leave two developers. A removed developer stays in a catalog that still waits for its results.[^developers][^external][^devtests]
* **After a restore**, presets saved since the backup stay and those only the backup has come back. External developers stay as they are now.[^restore][^shared]

If the list cannot be opened, Folio reports it and goes on with the copy in the catalog.[^model] In code, change presets only through `AppModel.writePresets` and developers only through `AppModel.writeDevelopers`, which update both places.[^guide]

# What the command line does

[`folio-cli`](../reference/cli.md) does not follow the app. Without `--catalog` it always uses `~/Pictures/Folio/Folio.folio`. Its `external` commands take over changes to the shared developers, but only for a catalog the app has already joined to the list.[^command][^guide]

# Checking a change

KAT-1 through KAT-6 cover creating, switching, a missing and a damaged catalog by hand. Without `FOLIO_CATALOG` the list of recent catalogs is the real one, so use a copy of the app with its own bundle identifier. ENT-24 and EXT-5 check the shared list.[^checks] For the automated part, run the suites below.[^tests][^listtests][^devtests]

```bash
swift test --disable-automatic-resolution --filter 'CatalogFileTests|CatalogHistoryTests|SharedSettingsTests|SharedDevelopersTests'
```

[^manual]: [docs/Manual.md lines 151–171](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/Manual.md?plain=1#L151-L171)
[^presets]: [docs/Manual.md lines 467–470](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/Manual.md?plain=1#L467-L470)
[^external]: [docs/Manual.md lines 476–494](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/Manual.md?plain=1#L476-L494)
[^restore]: [docs/Manual.md lines 738–772](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/Manual.md?plain=1#L738-L772)
[^history]: [Sources/Folio/CatalogHistory.swift](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/Folio/CatalogHistory.swift)
[^views]: [Sources/Folio/CatalogViews.swift](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/Folio/CatalogViews.swift)
[^app]: [Sources/Folio/FolioApp.swift](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/Folio/FolioApp.swift)
[^catalog]: [Sources/FolioCatalog/Catalog.swift lines 18–64](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/FolioCatalog/Catalog.swift#L18-L64)
[^shared]: [Sources/FolioCatalog/SharedSettings.swift](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/FolioCatalog/SharedSettings.swift)
[^developers]: [Sources/FolioCatalog/SharedDevelopers.swift](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/FolioCatalog/SharedDevelopers.swift)
[^model]: [Sources/Folio/AppModel.swift lines 484–578](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/Folio/AppModel.swift#L484-L578)
[^guide]: [docs/DeveloperGuide.md lines 281–304](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/DeveloperGuide.md?plain=1#L281-L304)
[^run]: [docs/DeveloperGuide.md lines 840–851](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/DeveloperGuide.md?plain=1#L840-L851)
[^command]: [Sources/folio-cli/ExternalCommands.swift lines 18–37](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Sources/folio-cli/ExternalCommands.swift#L18-L37)
[^trial]: [docs/TestManual.md lines 72–87](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/TestManual.md?plain=1#L72-L87)
[^checks]: [docs/TestManual.md lines 466–478](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/docs/TestManual.md?plain=1#L466-L478)
[^tests]: [Tests/FolioTests/CatalogHistoryTests.swift](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Tests/FolioTests/CatalogHistoryTests.swift)
[^listtests]: [Tests/FolioCatalogTests/SharedSettingsTests.swift](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Tests/FolioCatalogTests/SharedSettingsTests.swift)
[^devtests]: [Tests/FolioCatalogTests/SharedDevelopersTests.swift](https://github.com/HendrikReh/Folio/blob/5b569f1d9ced940b8c2002c822ff992c06192640/Tests/FolioCatalogTests/SharedDevelopersTests.swift)
