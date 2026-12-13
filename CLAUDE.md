# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project

Folio is a native macOS photo manager (Swift 6, SwiftPM, macOS 15+, Apple Silicon) built for one personal library of about 100,000 RAWs (Canon EOS-1D X Mark II, Sony Alpha). Performance at that scale drives many design choices. The spec and milestone plan live in a separate Claude document, "Folio – Technische Spezifikation und Implementierungsplan". Milestone 1 (catalog, import, thumbnails, grid and CLI) is done. Milestone 2 (Sichten) is under way: the filter bar, the timeline, the loupe, and ratings and flags are done.

Folio is bilingual, German and English. Every user-facing string in the UI, the CLI output and error descriptions is written with both languages at the place of use: `L10n.text("Ordner", en: "Folders")` (German first). Do not add a bare string literal that the user will see. Dates and numbers are formatted with `L10n.locale`. The README is in German. Code identifiers and comments are in English.

## Commands

```bash
swift build
swift test
swift test --filter FolioImportTests                                         # one test target
swift test --filter ImporterTests/importsJPEGsWithMetadataAndThumbnails      # one test
swift run Folio                                                              # start the app (or open Package.swift in Xcode, scheme "Folio")
swift run -c release folio-cli import [--catalog <path.folio>] <folder>      # timed import
swift run -c release folio-cli stats [--catalog <path.folio>]
```

Tests use Swift Testing (`import Testing`, `@Suite`, `@Test`, `#expect`), not XCTest. The importer tests generate JPEGs with EXIF in a temp directory and use a throwaway catalog. Use `--catalog` with the CLI and the `FOLIO_CATALOG` environment variable with the app when experimenting, so you don't touch the real catalog at `~/Pictures/Folio/Folio.folio`.

## Architecture

Module dependencies run one way: `FolioCore` ← `FolioCatalog` ← `FolioImport` ← (`Folio` app, `folio-cli`).

- **FolioCore**: no dependencies. Holds the supported extensions (`SupportedFormats`), EXIF date parsing, and `PreviewStore`, which maps an asset UUID to `previews/thumb/ab/cd/<uuid>.heic`. The two-level fan-out keeps directories small. `L10n` and `AppLanguage` (`Localization.swift`) hold the current language: `FOLIO_LANGUAGE` (`de` or `en`) if set, else the system language, and in the app the choice from the settings window. There are no string tables or resource bundles, so the same call works in the app, the importer and folio-cli. `VolumeLocator` turns a stored volume UUID and relative path back into a file URL, or nil when the volume is not mounted.
- **FolioCatalog**: `Catalog` opens or creates a `.folio` package directory containing `catalog.sqlite` (GRDB `DatabasePool`) and `previews/`. Migrations run on open. To change the schema, add a new `registerMigration` step and leave `v1-core` alone. Tables are `volume` → `folder` → `file` → `asset` → `exif` (1:1 with asset), all with cascading deletes. Read models for the UI (`FolderSummary`, `GridPhoto`, `KnownFile`, `CatalogStats`) are hand-written SQL structs in `Queries.swift`, separate from the persistable records in `Records.swift`. `PhotoFilter` (`PhotoFilter.swift`) builds the one WHERE clause that the grid, the timeline (`TimelineBucket`) and the filter menus (`FilterFacets`) share. Ratings (0 to 5) and flags (`PhotoFlag`) are columns on `asset`, written with `Asset.setRating` and `Asset.setFlag`. `PhotoDetail` is the read model for one photo in the loupe, including where its original lives. Timeline months are local time: the SQL uses SQLite's `localtime` and the Swift side uses `TimelineBucket.calendar`, and the two must stay in step.
- **FolioImport**: `Importer.addFolder` scans the folder recursively. It skips hidden files, packages and `.folio` packages. It groups files by directory and resolves volume and folder rows, then skips files whose size and mtime are unchanged (within 1 s). The remaining files are processed in batches of 64: a parallel `TaskGroup` reads metadata, computes the partial hash and writes the thumbnail per file, then one DB write saves the batch. Because unchanged files are skipped, an interrupted import resumes simply by running it again. Details that are easy to break:
  - Originals are never moved or copied. Folders are stored as **paths relative to their volume root, keyed by volume UUID**, so catalogs survive changing mount points (`VolumeInfo`).
  - The partial hash is SHA-256 over the size, the first MB and the last MB, truncated to 16 bytes. It is for duplicate detection, not integrity.
  - Thumbnails (320 px HEIC) come from the preview embedded in the file. The code decodes the full image only when that preview is too small (older RAWs often embed only 160 px). On re-import the existing asset UUID is reused, so the thumbnail path stays stable.
  - `captureTime` falls back to the file mtime when EXIF has no date. The EXIF offset is applied if present, otherwise the local time zone.
  - Per-file failures are counted in `ImportProgress` (at most 50 messages kept). They don't abort the import.
- **Folio (app)**: SwiftUI shell with a `@MainActor @Observable AppModel` that opens the default catalog. It drives the sidebar and grid with GRDB `ValueObservation`, so the UI updates live as an import writes. `AppModel.filter` is the single source for what the grid shows: the sidebar sets its folder, `FilterBar` and `CaptureTimeline` set the rest, and the timeline is fetched without the capture range so it keeps showing every month. The grid is an AppKit `NSCollectionView` wrapped in `NSViewRepresentable` (`ThumbnailGrid`), so it stays smooth with 100k+ items. Keep it AppKit rather than switching to a SwiftUI grid. The model also owns the selection, the focused photo and the view mode (grid or loupe). The grid and the loupe turn keys, clicks and menu items into a `PhotoCommand`, and `AppModel.perform` carries it out: in the grid on the selection, in the loupe on the photo shown. The rating keys (0 to 5, P, X, U) are handled in the views' `keyDown` and are deliberately not menu key equivalents, which would swallow digits typed into the search field. The loupe (`LoupeView`) is an AppKit magnifying `NSScrollView` laid over the grid, which stays alive underneath to keep its scroll position. Its document view always has the size of the full image, so magnification 1 means 100 % whichever stage is loaded: the cached thumbnail first, then a 2560 px decode of the original, then the full image once the user zooms in. There is no preview cache between thumbnail and original yet. Texts are read when a view is built, so `FolioApp` gives the window's content `.id(model.language)` and reads the language in the scene body: switching the language in `SettingsView` rebuilds views and menus at once. Texts used in several places live in `Texts.swift`. `AppDelegate` sets the activation policy to regular so the app shows up properly under `swift run`.
- **folio-cli**: ArgumentParser commands `import` and `stats`. It exists to measure import speed against the real library.

Catalog packages (`*.folio/`) and `/assets/` are gitignored.
