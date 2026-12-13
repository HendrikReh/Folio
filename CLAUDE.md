# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project

Folio is a native macOS photo manager (Swift 6, SwiftPM, macOS 15+, Apple Silicon) built for one personal library of about 100,000 RAWs (Canon EOS-1D X Mark II, Sony Alpha). Performance at that scale drives many design choices. The spec and milestone plan live in a separate Claude document, "Folio – Technische Spezifikation und Implementierungsplan". Milestone 1 (catalog, import, thumbnails, grid and CLI) is done. Milestone 2 (Sichten) has started with the filter bar and the timeline.

User-facing strings (UI, CLI output, error descriptions, README) are in German. Code identifiers and comments are in English.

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

- **FolioCore**: no dependencies. Holds the supported extensions (`SupportedFormats`), EXIF date parsing, and `PreviewStore`, which maps an asset UUID to `previews/thumb/ab/cd/<uuid>.heic`. The two-level fan-out keeps directories small.
- **FolioCatalog**: `Catalog` opens or creates a `.folio` package directory containing `catalog.sqlite` (GRDB `DatabasePool`) and `previews/`. Migrations run on open. To change the schema, add a new `registerMigration` step and leave `v1-core` alone. Tables are `volume` → `folder` → `file` → `asset` → `exif` (1:1 with asset), all with cascading deletes. Read models for the UI (`FolderSummary`, `GridPhoto`, `KnownFile`, `CatalogStats`) are hand-written SQL structs in `Queries.swift`, separate from the persistable records in `Records.swift`. `PhotoFilter` (`PhotoFilter.swift`) builds the one WHERE clause that the grid, the timeline (`TimelineBucket`) and the filter menus (`FilterFacets`) share. Timeline months are local time: the SQL uses SQLite's `localtime` and the Swift side uses `TimelineBucket.calendar`, and the two must stay in step.
- **FolioImport**: `Importer.addFolder` scans the folder recursively. It skips hidden files, packages and `.folio` packages. It groups files by directory and resolves volume and folder rows, then skips files whose size and mtime are unchanged (within 1 s). The remaining files are processed in batches of 64: a parallel `TaskGroup` reads metadata, computes the partial hash and writes the thumbnail per file, then one DB write saves the batch. Because unchanged files are skipped, an interrupted import resumes simply by running it again. Details that are easy to break:
  - Originals are never moved or copied. Folders are stored as **paths relative to their volume root, keyed by volume UUID**, so catalogs survive changing mount points (`VolumeInfo`).
  - The partial hash is SHA-256 over the size, the first MB and the last MB, truncated to 16 bytes. It is for duplicate detection, not integrity.
  - Thumbnails (320 px HEIC) come from the preview embedded in the file. The code decodes the full image only when that preview is too small (older RAWs often embed only 160 px). On re-import the existing asset UUID is reused, so the thumbnail path stays stable.
  - `captureTime` falls back to the file mtime when EXIF has no date. The EXIF offset is applied if present, otherwise the local time zone.
  - Per-file failures are counted in `ImportProgress` (at most 50 messages kept). They don't abort the import.
- **Folio (app)**: SwiftUI shell with a `@MainActor @Observable AppModel` that opens the default catalog. It drives the sidebar and grid with GRDB `ValueObservation`, so the UI updates live as an import writes. `AppModel.filter` is the single source for what the grid shows: the sidebar sets its folder, `FilterBar` and `CaptureTimeline` set the rest, and the timeline is fetched without the capture range so it keeps showing every month. The grid is an AppKit `NSCollectionView` wrapped in `NSViewRepresentable` (`ThumbnailGrid`), so it stays smooth with 100k+ items. Keep it AppKit rather than switching to a SwiftUI grid. `AppDelegate` sets the activation policy to regular so the app shows up properly under `swift run`.
- **folio-cli**: ArgumentParser commands `import` and `stats`. It exists to measure import speed against the real library.

Catalog packages (`*.folio/`) and `/assets/` are gitignored.
