---
type: Playbook
title: "Local checks and release sign-off"
description: "Choose checks for catalog locking, synthetic DNG fixtures, private samples and release sign-off."
tags: [testing, swift-testing, release, localization, raw, dng, exiftool, locking, restore, rawtherapee]
generated: { by: "claude-code/claude-opus-5-6", at: "2026-12-29T17:30:00Z" }
sources:
  - id: script
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/scripts/check-local.sh"
    title: "scripts/check-local.sh"
  - id: rules
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/AGENTS.md"
    title: "AGENTS.md"
  - id: plan
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/TestManual.md"
    title: "docs/TestManual.md"
  - id: raw
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioImportTests/RawSampleTests.swift#L12-L71"
    title: "Tests/FolioImportTests/RawSampleTests.swift lines 12–71"
  - id: render
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioRenderTests/RawSampleTests.swift"
    title: "Tests/FolioRenderTests/RawSampleTests.swift"
  - id: app
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioTests/WindowTests.swift"
    title: "Tests/FolioTests/WindowTests.swift"
  - id: docs
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioCoreTests/DocumentationTests.swift"
    title: "Tests/FolioCoreTests/DocumentationTests.swift"
  - id: version
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioCoreTests/AppInfoTests.swift"
    title: "Tests/FolioCoreTests/AppInfoTests.swift"
  - id: guide
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L1374-L1430"
    title: "docs/DeveloperGuide.md lines 1374–1430"
  - id: cli
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/cli-regression.py"
    title: "Tests/cli-regression.py"
  - id: log
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/CHANGELOG.md?plain=1#L309-L326"
    title: "CHANGELOG.md lines 309–326"
  - id: fixtures
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/Fixtures/DNG/README.md"
    title: "Tests/Fixtures/DNG/README.md"
  - id: dngtests
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioImportTests/DNGRegressionTests.swift"
    title: "Tests/FolioImportTests/DNGRegressionTests.swift"
  - id: changes
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/CHANGELOG.md?plain=1#L328-L356"
    title: "CHANGELOG.md lines 328–356"
  - id: fixture
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioCatalogTests/BackupTests.swift#L8-L18"
    title: "Tests/FolioCatalogTests/BackupTests.swift lines 8–18"
  - id: locktests
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioCatalogTests/BackupTests.swift#L212-L299"
    title: "Tests/FolioCatalogTests/BackupTests.swift lines 212–299"
  - id: staged
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/CatalogRestore.swift#L52-L55"
    title: "Sources/FolioCatalog/CatalogRestore.swift lines 52–55"
  - id: comparison
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/TestManual.md?plain=1#L428-L455"
    title: "docs/TestManual.md lines 428–455"
  - id: profile
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/profiles/rawtherapee/Folio-Neutral-Plus-0.5.pp3"
    title: "profiles/rawtherapee/Folio-Neutral-Plus-0.5.pp3"
  - id: grouptests
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioCatalogTests/CollectionGroupTests.swift"
    title: "Tests/FolioCatalogTests/CollectionGroupTests.swift"
  - id: ruletests
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioTests/RuleTests.swift"
    title: "Tests/FolioTests/RuleTests.swift"
  - id: stacktests
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioImportTests/ResultStackerTests.swift"
    title: "Tests/FolioImportTests/ResultStackerTests.swift"
  - id: opentests
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioTests/OpeningTests.swift"
    title: "Tests/FolioTests/OpeningTests.swift"
  - id: copytests
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioImportTests/EditedCopyTests.swift"
    title: "Tests/FolioImportTests/EditedCopyTests.swift"
  - id: editortests
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioTests/EditorTests.swift"
    title: "Tests/FolioTests/EditorTests.swift"
  - id: copying
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioImportTests/CopyTests.swift"
    title: "Tests/FolioImportTests/CopyTests.swift"
  - id: patterns
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioImportTests/NamePatternTests.swift"
    title: "Tests/FolioImportTests/NamePatternTests.swift"
  - id: library
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioImportTests/LibraryOriginalsTests.swift"
    title: "Tests/FolioImportTests/LibraryOriginalsTests.swift"
  - id: exclusion
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioImportTests/ExclusionTests.swift"
    title: "Tests/FolioImportTests/ExclusionTests.swift"
  - id: damage
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioImportTests/DamagedFileTests.swift"
    title: "Tests/FolioImportTests/DamagedFileTests.swift"
  - id: tiles
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioTests/GridTilesTests.swift"
    title: "Tests/FolioTests/GridTilesTests.swift"
---

Run `./scripts/check-local.sh` before pushing. It compares the branding with the committed files, tests the branding, release and build-commit scripts, builds with pinned dependencies, runs debug Swift tests, invokes the Python CLI regression script on the debug executable, then runs optimized tests with testing enabled. It stops on the first failure. At the cited revision, these checks ran only locally.[^script][^rules][^cli][^log] The [current PR workflow](../../.github/workflows/pull-request.yml) also runs the gate on a hosted Mac with generated fixtures. Keep camera checks local.

With samples present, 673 of 678 tests run by default. The other five are [scale tests](scale.md). Without samples another 26 are skipped.[^plan]

# Selecting evidence

| Change | Automated starting point | Manual check IDs |
| --- | --- | --- |
| [Import](../workflows/import.md), its preview or orientation | `ImporterTests`, `RawSampleTests` | IMP-1 through IMP-11 [^rules][^plan] |
| [Copying, new names and Apple Photos](../workflows/import.md) | `ImporterTests` in `CopyTests.swift`, `NamePatternTests`, `LibraryOriginalsTests` | IMP-12 through IMP-15 [^plan][^copying][^patterns][^library] |
| [Excluded photos and duplicates](../workflows/cleanup.md) | `ImporterTests` in `ExclusionTests.swift`, `CleanupTests` | AUF-1 through AUF-7 [^plan][^exclusion] |
| [Damaged originals](../workflows/cleanup.md) | `OriginalCheckTests`, `ImporterTests` in `DamagedFileTests.swift` | IMP-16, AUF-8, AUF-9, CLI-10 [^plan][^damage] |
| [Search](../catalog/search.md) and [keywords](../catalog/metadata.md) | `SearchTests`, `KeywordTreeTests` | FIN-1 through FIN-8, ORD-3, ORD-4, ORD-7 through ORD-10 [^plan] |
| Selection or undo | `WindowTests` | UI-3, UI-6, AUF-5 [^app][^plan][^rules] |
| [Window layout, tile size](../architecture/library-window.md), panels or shortcuts | `WindowTests`, `GridTilesTests` | SIC-8, UI-4 through UI-15 [^app][^plan][^tiles] |
| [Thumbnails and previews](../workflows/previews.md) | `ImporterTests` in `PreviewTests.swift` and `ThumbnailTests.swift` | VOR-1 through VOR-11 [^plan] |
| [Masks and black and white](../workflows/masks.md) | `LuminosityMaskTests`, `TonalToolsTests`, `SkyMaskTests` | ENT-17 through ENT-23 [^plan] |
| [Several catalogs](../catalog/switching.md), shared presets or external developers | `CatalogFileTests`, `CatalogHistoryTests`, `SharedSettingsTests`, `SharedDevelopersTests` | KAT-1 through KAT-6, ENT-24, EXT-5 [^plan] |
| [Collections, their groups and rules](../catalog/filters.md), Auto Advance | `CollectionTests`, `CollectionGroupTests`, `RuleTests` | ORD-1, ORD-2, ORD-11 through ORD-18 [^plan][^grouptests][^ruletests] |
| [RAW developers](../workflows/stacks.md) and photos opened with Folio | `ResultStackerTests`, `OpeningTests` | EXT-1 through EXT-5, EXT-11 through EXT-16 [^plan][^stacktests][^opentests] |
| [Image editors](../workflows/editors.md) | `EditedCopyTests`, `EditorTests` | EXT-1, EXT-6 through EXT-10 [^plan][^copytests][^editortests] |
| [PNG color depth](../workflows/export.md) | `ImporterTests/export`, `Tests/cli-regression.py` | EXP-19 [^plan][^cli] |
| [Edits](../workflows/development.md), masks or output | `RenderTests`, `BrushTests`, `ImporterTests/export`, `LinearDNGTests` | ENT-6 through ENT-16, EXP-1 through EXP-9 [^plan][^rules] |
| [DNG input and export](../reference/dng.md), tiny RAWs or batch failures | `ImporterTests/dng` with synthetic charts, `LinearDNGResizeTests` | EXP-10 through EXP-12, EXP-14 through EXP-18 [^plan][^dngtests] |
| DNG color across readers | Use matching DNG and 16-bit TIFF exports for a manual comparison | EXP-8 and EXP-13 [^comparison] |
| XMP, backups or CLI | `SidecarTests`, `BackupTests`, `Tests/cli-regression.py` | SID-1 through SID-8, BAK-1 through BAK-6, CLI-1 through CLI-10 [^cli][^plan] |
| Language, documentation and the About window | `DocumentationTests`, `AppInfoTests`, `AboutTests` | SPR-1 through SPR-4 and UI-1 in both languages [^docs][^version][^plan] |

# Test the last open SQLite connection

Run the focused [catalog lock](../catalog/storage.md) regression from the repository root. `BackupTests` creates a disposable catalog and backup.[^rules][^fixture][^locktests]

```bash
swift test --disable-automatic-resolution --filter BackupTests/restoreRequiresTheLastSQLiteConnectionToClose
```

1. Let `Catalog` go out of scope but retain its open pool. An immediate restore must throw `catalogInUse` and leave no `catalog.restore.sqlite`.[^locktests][^staged]
2. Make a snapshot, then close the pool. The reader still blocks restore and Folio still creates no staged file.[^locktests]
3. Close the snapshot and retry immediately. The test keeps both closed GRDB objects alive with `withExtendedLifetime` and expects restore to succeed.[^locktests]

For the wider [restore workflow](../workflows/backups.md), run `swift test --filter BackupTests`. The neighboring cases check that a previously staged request survives a blocked open and that a direct SQLite reader can prevent replacement independently of the package lock.[^locktests]

# Reproduce DNG issues without camera files

Run the 22 regression tests from the repository root with full Xcode selected. `DNGRegressionTests.swift` extends `ImporterTests`, which explains the filter. It expands synthetic charts from `Tests/Fixtures/DNG` in temporary directories. The compressed inputs stay unchanged.[^fixtures][^dngtests][^rules][^changes]

```bash
swift test --disable-automatic-resolution --filter ImporterTests/dng
```

| Question | What the suite checks |
| --- | --- |
| Does Folio read the right pixels? | Renamed TIFFs, a CFA image in the first directory, a late directory, missing strips or tiles, and uncompressed 8-bit ramps with 16-bit controls. [^fixtures][^dngtests] |
| Can macOS develop the encoding? | Float16 without compression or with Predictor 3 must render the expected grays. Float16 with Deflate and no predictor, Float24 and Float32 must be refused, also for originals already in a catalog. [^fixtures][^dngtests] |
| Does a small file show the right picture? | Files on both sides of the 100 KiB limit with red thumbnails, an older panorama, a truncated tile and the repair of an older catalog. [^fixtures][^dngtests] |
| Is the frame complete? | The `grid` chart exposes [scaling errors](../workflows/development.md) around the RAW decoder’s 1% limit, with and without a turn. [^fixtures][^dngtests] |
| Did the date shift? | `far` and `location` show 09:00 on 7 March 2026 at −07:00 and +01:00. They must import as 16:00 and 08:00 UTC respectively and retain the original local times and offsets on export. [^fixtures][^dngtests] |
| What happens to metadata and batch errors? | Malformed ratings, metadata opt-out, original names on re-export, XMP-only writes and [CLI exit codes](../reference/cli.md) for mixed, failed and offline jobs. [^dngtests][^plan] |

For EXP-10, inspect `OriginalRawFileName` with ExifTool after re-export and after a numbered export with metadata disabled. For EXP-11, check all four corners at 32 pixels and confirm that a mixed batch writes the available images and exits with status 1.[^plan]

# Check DNG metadata in another reader

For EXP-12, export a rated photo with the keyword `Küste & Meer` and metadata enabled. Run the following in the export directory, replacing `photo.dng` with the actual filename. Expect `OK`, the original rating and matching XMP and IPTC keywords. Reimport to check what Folio reads back. The automated tests separately inspect the [XMP wrapper and IPTC padding](../reference/dng.md).[^plan][^dngtests]

```bash
exiftool -validate -a -warning -error -XMP:Rating -XMP:Subject -IPTC:Keywords photo.dng
```

# Compare a DNG across readers

For EXP-8, compare the DNG and a matching 16-bit TIFF in a color-managed viewer. Record the reader version and processing profile. Check orientation and saturated colors separately in the full image and thumbnail. The thumbnail can show an embedded JPEG even when the RAW rendering looks different.[^comparison]

For EXP-13, export the same developed photo with midtones and saturated colors in both formats. Compare Neutral in RawTherapee 5.13 with Neutral plus the [Folio profile](../reference/dng.md). For the CLI comparison, put the Folio export named `input.dng` in a fresh directory, set `dir` to its absolute path and run these commands from the repository root. Omit `-d` and `-s` to keep default profiles and sidecars out of the comparison.[^comparison][^profile]

```bash
rawtherapee-cli -o "$dir/neutral.tif" -t -b16 -c "$dir/input.dng"
rawtherapee-cli -o "$dir/corrected.tif" \
  -p "$PWD/profiles/rawtherapee/Folio-Neutral-Plus-0.5.pp3" \
  -t -b16 -c "$dir/input.dng"
```

The corrected TIFF should use `RTv4_Rec2020` and match the reference midtones. For a numerical check, convert both results to sRGB before sampling the patch centers. On the manual’s chart, gray and white measured about 116 and 219 with Neutral, then 136 and 255 with the profile.[^comparison][^profile]

# Private samples

Set `FOLIO_ASSETS` to the main checkout’s `assets` directory from a worktree. The import and render suites each maintain a sample selector. They use the first and last filename per camera, file type and orientation category. `FOLIO_ALL_SAMPLES=1` opts into every file. RAW tests depend on `assets/RAW` and PureRAW tests need `assets/PureRAW<version>`. Record skips explicitly.[^raw][^render][^rules]

# Release boundary

Use a [new catalog](setup.md) and a copy from the prior release. Confirm a pre-migration backup where applicable. Run [scale checks](scale.md) separately. Follow the test manual’s sign-off list for all changed features. Offscreen AppKit tests leave full UI interaction, MapKit, system panels, real memory cards, the Apple Photos library, live external developers and third-party readers for manual checks. ORD-18 and IMP-15 need the packaged app.[^plan][^app][^rules]

1. Update the German changelog, `AppInfo.version`, README badge and download links and both languages of the manuals.
2. Run `./scripts/check-local.sh`, then `python3 scripts/release.py build` as a rehearsal. Test the app from `.build/distribution/` with a disposable catalog.
3. Merge, tag the release commit and run `python3 scripts/release.py publish vX.Y.Z --notes <file>` from it. The script signs, notarizes and uploads the ZIP with `SHA256SUMS`. GitHub only verifies the published files.
4. Download both files, verify the checksum and rebuild the website on `gh-pages`.
5. Compare these pages with the changes since the commit they cite. Point links and line ranges to the release commit and add an entry to the [history](../log.md).

Keep each English and German manual pair in step. Documentation tests compare structure and check IDs and resolve relative links in the root documents and top-level docs. They do not read this knowledge base. Report what remains untested.[^guide][^version][^docs][^plan]

[^script]: [scripts/check-local.sh](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/scripts/check-local.sh)
[^rules]: [AGENTS.md](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/AGENTS.md)
[^plan]: [docs/TestManual.md](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/TestManual.md)
[^raw]: [Tests/FolioImportTests/RawSampleTests.swift lines 12–71](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioImportTests/RawSampleTests.swift#L12-L71)
[^render]: [Tests/FolioRenderTests/RawSampleTests.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioRenderTests/RawSampleTests.swift)
[^app]: [Tests/FolioTests/WindowTests.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioTests/WindowTests.swift)
[^docs]: [Tests/FolioCoreTests/DocumentationTests.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioCoreTests/DocumentationTests.swift)
[^version]: [Tests/FolioCoreTests/AppInfoTests.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioCoreTests/AppInfoTests.swift)
[^guide]: [docs/DeveloperGuide.md lines 1374–1430](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L1374-L1430)
[^cli]: [Tests/cli-regression.py](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/cli-regression.py)
[^log]: [CHANGELOG.md lines 309–326](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/CHANGELOG.md?plain=1#L309-L326)
[^fixtures]: [Tests/Fixtures/DNG/README.md](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/Fixtures/DNG/README.md)
[^dngtests]: [Tests/FolioImportTests/DNGRegressionTests.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioImportTests/DNGRegressionTests.swift)
[^changes]: [CHANGELOG.md lines 328–356](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/CHANGELOG.md?plain=1#L328-L356)
[^fixture]: [Tests/FolioCatalogTests/BackupTests.swift lines 8–18](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioCatalogTests/BackupTests.swift#L8-L18)
[^locktests]: [Tests/FolioCatalogTests/BackupTests.swift lines 212–299](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioCatalogTests/BackupTests.swift#L212-L299)
[^staged]: [Sources/FolioCatalog/CatalogRestore.swift lines 52–55](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/CatalogRestore.swift#L52-L55)
[^comparison]: [docs/TestManual.md lines 428–455](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/TestManual.md?plain=1#L428-L455)
[^profile]: [profiles/rawtherapee/Folio-Neutral-Plus-0.5.pp3](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/profiles/rawtherapee/Folio-Neutral-Plus-0.5.pp3)
[^grouptests]: [Tests/FolioCatalogTests/CollectionGroupTests.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioCatalogTests/CollectionGroupTests.swift)
[^ruletests]: [Tests/FolioTests/RuleTests.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioTests/RuleTests.swift)
[^stacktests]: [Tests/FolioImportTests/ResultStackerTests.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioImportTests/ResultStackerTests.swift)
[^opentests]: [Tests/FolioTests/OpeningTests.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioTests/OpeningTests.swift)
[^copytests]: [Tests/FolioImportTests/EditedCopyTests.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioImportTests/EditedCopyTests.swift)
[^editortests]: [Tests/FolioTests/EditorTests.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioTests/EditorTests.swift)
[^copying]: [Tests/FolioImportTests/CopyTests.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioImportTests/CopyTests.swift)
[^patterns]: [Tests/FolioImportTests/NamePatternTests.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioImportTests/NamePatternTests.swift)
[^library]: [Tests/FolioImportTests/LibraryOriginalsTests.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioImportTests/LibraryOriginalsTests.swift)
[^exclusion]: [Tests/FolioImportTests/ExclusionTests.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioImportTests/ExclusionTests.swift)
[^damage]: [Tests/FolioImportTests/DamagedFileTests.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioImportTests/DamagedFileTests.swift)
[^tiles]: [Tests/FolioTests/GridTilesTests.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioTests/GridTilesTests.swift)
