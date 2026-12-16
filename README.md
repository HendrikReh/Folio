<h1 align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Branding/folio-logo-dark.svg">
    <img src="Branding/folio-logo-light.svg" alt="Folio" width="360">
  </picture>
</h1>

<p align="center">
  <a href="CHANGELOG.md"><img src="https://img.shields.io/badge/Version-0.9.3-9B5DE5" alt="Version 0.9.3"></a>
  <img src="https://img.shields.io/badge/macOS-15%2B-263041?logo=apple&amp;logoColor=white" alt="macOS 15 or later">
  <img src="https://img.shields.io/badge/Mac-Apple%20Silicon-263041?logo=apple&amp;logoColor=white" alt="Apple Silicon">
  <img src="https://img.shields.io/badge/Swift-6-F08A4B?logo=swift&amp;logoColor=white" alt="Swift 6">
  <a href="#language"><img src="https://img.shields.io/badge/Language-German%20%7C%20English-E0557A" alt="Language: German and English"></a>
  <a href="docs/README.md"><img src="https://img.shields.io/badge/Docs-English%20%7C%20Deutsch-F6C453" alt="Documentation in English and German"></a>
</p>

A native photo manager for macOS, built as a personal project for one library of
about 100,000 RAW files from a Canon EOS-1D X Mark II and Sony Alpha cameras.
Specification and plan: see the Claude document “Folio – Technische Spezifikation
und Implementierungsplan”.

## What Folio does

The [manual](docs/Manual.md) describes everything in detail. In short:

- **Catalog and import.** The catalog is a package, `~/Pictures/Folio/Folio.folio`
  (SQLite through GRDB, previews as HEIC). An import reads folders recursively; the
  originals stay where they are and are never changed. Unchanged files are skipped,
  so an interrupted import simply starts again. Folio recognises volumes by their
  identifier, not by their path. Portrait shots from a Canon stand upright even when
  the camera's automatic rotation was switched off (CR2 and DNGs made from them).
- **Viewing.** A grid for 100,000 photos and more, a loupe with a 100 % view, a
  timeline, filters for camera, lens, keyword, rating and flag, and a full-text
  search over file name, folder, camera, lens, keywords, names of people, title and
  description.
- **Organising.** Stars and flags, collections and smart collections, keywords in a
  hierarchy (read from and written to sidecars the way Lightroom does), a title and
  a description per photo, stacks.
- **Cleaning up.** Rejected photos go to the macOS Trash after a confirmation;
  duplicate candidates are checked against the complete files before rejection.
  Conflicting edits, captions and people remain available for review.
- **Developing.** Non-destructive with Core Image: white balance, tone, tone curve,
  HSL, sharpening and noise reduction, crop and straighten, local adjustments as
  linear, radial, subject and brush masks, presets, copy and paste, undo.
- **External RAW developers.** Hand photos to programs such as DxO PureRAW; Folio
  picks up the results by itself and stacks them with the original.
- **Map, similar photos, people.** A map of where photos were taken, “Show Similar
  Photos”, faces to name in the loupe with suggestions for the rest, and people in
  the sidebar and the search, from an image analysis that runs entirely on the
  Mac. Folio suggests; it never names anyone by itself. Names and face regions
  (IPTC Person Shown, MWG regions) go into sidecars and exports and are read on
  import.
- **Export.** JPEG, HEIC, TIFF (16 bit), PNG and linear DNG, with size, colour
  profile, output sharpening, a metadata filter (location and people can stay
  home), name templates and a watermark. The DNG holds the developed picture, for
  further work in a RAW developer.
- **Working without the volume.** Standard and 1:1 previews for the loupe, smart
  previews to develop and export while the original is not connected. Thumbnails
  can be made again from the originals.
- **Safety.** XMP sidecars next to the originals (can be switched off, off at
  first), catalog backups on quit and before every migration, an integrity check and
  restore.
- **Command line.** `folio-cli` for import, previews, thumbnails, export, sidecars,
  backups, analysis, people and captions.

**DNG changes pending after 0.9.3.** Folio recognises DNGs named `.tif` or
`.tiff`, checks the main image's strips or tiles and reports unsupported
uncompressed 8-bit LinearRaw files. Very small RAW exports keep the whole chosen
frame. DNG exports preserve the capture offset and known original RAW name when
metadata is enabled. For privacy, use `--no-metadata --name '{seq}'` to omit both
embedded source names and identifying output names.

## Status

The development build uses a single library window with an adaptive filter bar,
keyboard controls for the timeline, tone curve and crop, and a shared Activity
popover. Undo and redo retain the original targets of ratings, flags, paste and
reset. Trash waits for the current search results.

For CLI commands, use a unique filename or an asset UUID to identify
a photo. Ambiguous names list matching paths and UUIDs without changing photos.
Partial CLI failures return a nonzero status. Failed XMP writes remain queued.
Backups are tracked per catalog. Keep a database backup even with sidecars
enabled, as names alone cannot restore face regions after a crop.

Version 0.9.3; what changes from version to version is in the
[changelog](CHANGELOG.md) (in German). All six milestones of the plan are built:

| Milestone | Content |
| --- | --- |
| 1 Catalog and import | Catalog, import, thumbnails, grid, CLI |
| 2 Viewing | Filters, timeline, loupe, ratings, collections, keywords, search, cleaning up, previews |
| 3 External RAW developers | Hand-over, collecting results, stacks |
| 4 Developing | Develop pipeline, controls, crop, masks, presets |
| 5 Export and offline | Export, smart previews, XMP sidecars, backups |
| 6 As needed | Map, similar photos, people filter, subject mask |

What is missing or differs from the plan:

- Developing RAW files has been checked with four real files: CR2 from a Canon
  EOS-1D X and a 5D Mark III, ARW from a Sony ILCE-7M2, and the four DNGs DxO
  PureRAW 4 made of them. Not yet checked: the EOS-1D X Mark II and CR3. The tests
  with real files only run where `assets/RAW` and `assets/PureRAW…` hold some; the
  repository contains none.
- Smart previews are 2560 px HEIC, not linear DNG.
- A DNG export holds the developed picture, not the camera's sensor data. Apple's
  apps show its strong colours slightly muted, RawTherapee shows it half a stop
  darker.
- No AI noise reduction.
- People are named by hand. The suggestions compare Vision's general image feature
  print of each face, not a face model: light and surroundings count, and two
  people on one photo often look more alike to it than one person on two photos.
- Face regions go into sidecars and exports only for photos developed without crop
  or turn, and whether Lightroom and other programs read Folio's regions has not
  been tried.
- Collections cannot be nested.

## Language

Folio speaks German and English. On first launch it follows the system language
(English if the system speaks neither). In the app the language can be changed in
Settings (⌘,), and the interface switches at once. `folio-cli` follows the system
language. The environment variable `FOLIO_LANGUAGE=de` or `FOLIO_LANGUAGE=en` sets
the language for one launch, in the app and in `folio-cli`. The menus macOS supplies
itself (File, Edit, Window) follow the system language.

The manuals in `docs/` are in English and German; the changelog is in German.

## Requirements

- macOS 15 or later, Apple Silicon
- Xcode 16 or later (Swift 6)

## Build, test, run

Run [the local checks](scripts/check-local.sh) on your Mac before pushing.
The script builds with the pinned dependencies, runs the debug tests, checks
the CLI with Python 3 and a temporary catalog, then runs the release tests.
It stops at the first failure. Pushes and pull requests no longer start a CI job.

```bash
./scripts/check-local.sh

# Start the app (or open Package.swift in Xcode, choose the scheme "Folio", ⌘R)
swift run Folio

# Import from the command line, timed
swift run -c release folio-cli import ~/Pictures/Raw/2016
swift run -c release folio-cli stats

# Make the missing previews for the whole catalog (standard or full)
swift run -c release folio-cli previews --level standard

# Make thumbnails again from the originals, here for every photo from a Sony
swift run -c release folio-cli thumbnails --search sony

# Export, smart previews, sidecars, backups, image analysis
swift run -c release folio-cli export --to ~/Desktop/Selection --picked --long-edge 2048
swift run -c release folio-cli smart --min-rating 4
swift run -c release folio-cli sidecars on
swift run -c release folio-cli backup create
swift run -c release folio-cli analyze
swift run -c release folio-cli people list
swift run -c release folio-cli people faces IMG_0123.CR2
swift run -c release folio-cli caption IMG_0123.CR2 --title "Island"

# Another catalog instead of the default one
swift run -c release folio-cli import --catalog ~/Desktop/Test.folio /Volumes/Photos/2016

# Start the app with another catalog
FOLIO_CATALOG=~/Desktop/Test.folio swift run Folio
```

## Structure

| Module | Content |
| --- | --- |
| `FolioCore` | File formats, EXIF dates, preview cache, develop settings, language, version |
| `FolioRender` | Develop pipeline on Core Image, histogram, subject mask, linear DNG |
| `FolioCatalog` | Database schema, migrations, queries, backups |
| `FolioImport` | Import, previews, export, sidecars, external developers, image analysis |
| `Folio` | SwiftUI app with an AppKit grid |
| `folio-cli` | Command line: `import`, `previews`, `thumbnails`, `external`, `export`, `smart`, `sidecars`, `backup`, `analyze`, `similar`, `people`, `caption`, `stats` |

The app icon and the logo live in `Branding/`. `swift Branding/make-branding.swift`
draws them again; change the script, not the files.

## Documentation

The [Folio knowledge base](knowledge/index.md) connects photo workflows to the
Swift code, catalog records and tests behind them. It uses Open Knowledge
Format (OKF) and distinguishes released features from work in development.

Each manual comes in English and in German:

| For | English | Deutsch |
| --- | --- | --- |
| Users | [Manual](docs/Manual.md) | [Handbuch](docs/Handbuch.md) |
| Testers | [Test Manual](docs/TestManual.md) | [Testhandbuch](docs/Testhandbuch.md) |
| Developers | [Developer Guide](docs/DeveloperGuide.md) | [Entwicklerhandbuch](docs/Entwicklerhandbuch.md) |

The [overview](docs/README.md) says what is in which document. Guidance for coding
agents is in [AGENTS.md](AGENTS.md), in English.
