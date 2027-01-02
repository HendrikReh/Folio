# AGENTS.md

Guidance for coding agents working in Folio. `CLAUDE.md` imports this file so every agent reads one source.

## Project

Folio is a bilingual (German/English) Swift 6 photo manager for macOS 15+ on Apple Silicon, designed around a ~100,000-RAW library. See [README.md](README.md) for current release status and `AppInfo.version` for the version string.

Module dependencies flow strictly one way:
`FolioCore` ← (`FolioCatalog`, `FolioRender`) ← `FolioImport` ← (`Folio`, `folio-cli`).
`FolioRender` and `FolioCatalog` do not depend on each other; shared coordination belongs in `FolioImport` or above.

## Where to look

Read the authoritative section before changing an area instead of guessing:

| When working on… | Read |
| --- | --- |
| Project layout, module boundaries, catalog tables, migrations, backups, search, keywords, stacks, people | [Developer Guide: Layout](docs/DeveloperGuide.md#3-how-the-project-is-laid-out), [Catalog](docs/DeveloperGuide.md#4-the-catalog) |
| Import, Canon `CameraOrientation`, DNG validation/export/resize, XMP sidecars, external developers, analysis | [Developer Guide: Flows](docs/DeveloperGuide.md#5-from-folder-to-picture-the-flows) |
| Develop pipeline, `ColorGrade`, Sky/Subject/Brush/Luminosity masks, monochrome & tonal tools | [Developer Guide: Develop pipeline](docs/DeveloperGuide.md#6-the-develop-pipeline) |
| Concurrency (`PictureWork`, `DevelopSession`, Core Image) & debugging hangs | [Developer Guide: Concurrency](docs/DeveloperGuide.md#7-concurrency), [Debugging](docs/DeveloperGuide.md#12-debugging) |
| App architecture (`AppModel`, `LibraryWindow`, `ThumbnailGrid`, filmstrip, loupe, Develop UI, undo, duplicates) | [Developer Guide: The app](docs/DeveloperGuide.md#8-the-app) |
| Adding strings, migrations, filters, develop controls, CLI/app commands, or regenerating branding | [Developer Guide: Recipes](docs/DeveloperGuide.md#10-recipes), [Branding](docs/DeveloperGuide.md#changing-the-icon-and-logo) |
| Known limitations & untested cameras/readers | [Developer Guide: Known gaps](docs/DeveloperGuide.md#14-known-gaps) |
| Automated test targets, fixtures, RAW/DNG/scale tests, manual check plan | [Developer Guide: Writing tests](docs/DeveloperGuide.md#11-writing-tests), [Test Manual](docs/TestManual.md) |
| Full CLI syntax & flags | `swift run folio-cli <command> --help` or [Manual: Command line](docs/Manual.md#17-command-line) |
| Tracing workflows to code, catalog records & tests | [Knowledge base](knowledge/index.md) (verify cited revision against `HEAD`) |

## Commands & verification

Run the pre-push gate ([check-local.sh](scripts/check-local.sh)) before pushing. It auto-detects full Xcode if `DEVELOPER_DIR` is unset, verifies branding, runs regression scripts, builds with pinned dependencies, and runs debug tests, CLI regression, and release tests:

```bash
./scripts/check-local.sh
```

Focused checks (require full Xcode 16+ for SwiftUI macros and Swift Testing; set `DEVELOPER_DIR` per [Setting up](docs/DeveloperGuide.md#2-setting-up) when invoking `swift` directly):

```bash
swift build --disable-automatic-resolution
swift test --disable-automatic-resolution
swift test --filter DocumentationTests
swift test --filter <SuiteOrTest>
python3 Tests/cli-regression.py .build/debug/folio-cli
```

- **Worktrees & private fixtures:** `assets/` and `*.folio/` are gitignored. In a git worktree, set `FOLIO_ASSETS=<main-checkout>/assets` to run `RawSample` / `PureRaw` tests (default selects a representative subset; `FOLIO_ALL_SAMPLES=1` runs every file).
- **Scale & benchmark checks:** Measure performance only in release builds (`-c release -Xswiftc -enable-testing`) with `FOLIO_SCALE` / `FOLIO_GRID_FIXTURE`; see [Measuring speed](docs/TestManual.md#8-measuring-speed).
- **Disposable catalogs only:** `swift test` never launches the app. For manual runs, always use a throwaway catalog and **copies** of photos on the internal disk—keep `~/Pictures/Folio/Folio.folio` and real originals untouched. Pass `--catalog` *after* CLI subcommands (e.g. `sidecars status --catalog …`).

```bash
catalog="$(mktemp -d)/Demo.folio"
FOLIO_CATALOG="$catalog" FOLIO_LANGUAGE=de swift run Folio
swift run folio-cli stats --catalog "$catalog"
```

- **State untested surfaces:** Explicitly report when a change affects areas automated tests do not cover (live UI, MapKit, macOS open panels, real external developers, or removable volumes).

## Non-negotiable rules

### Localization & documentation
- **Bilingual UI:** Write every user-facing string (app UI, CLI output, error descriptions) inline via `L10n.text("Deutsch", en: "English")` (German first). Format dates and numbers with `L10n.locale`. Shared app strings live in `Sources/Folio/Texts.swift`.
- **Languages by artifact:** Code identifiers, comments, and `README.md` are English; `CHANGELOG.md` and commit messages are German; manuals in [docs/](docs/README.md) are maintained in both German and English.
- **Keep docs in sync in the same commit:** Update `README.md` and both languages of `docs/Manual.md`/`Handbuch.md` for user-visible changes, `docs/TestManual.md`/`Testhandbuch.md` for new manual checks, and `docs/DeveloperGuide.md`/`Entwicklerhandbuch.md` (plus this file only for repo-wide rules) for architecture or rule changes. `DocumentationTests` enforces matching heading levels, check IDs, table/code-block counts, and valid relative links across root docs and `docs/`.

### Data safety & persistence
- **Originals stay untouched:** Folio only reads originals and never deletes, moves or trashes one. Only `PhotoCopier` copies photos (import with a destination folder); it verifies each copy and never replaces a file. Rejected photos leave the catalog through `Catalog.excludeRejected`, which remembers them as `ExcludedFile` so a re-import leaves them out. Store folder paths relative to their volume root, keyed by volume UUID (`VolumeLocator`).
- **Atomic writes:** Write thumbnails, previews (`PreviewRenderer.writeHEIC`), exports, and sidecars to a temporary file and rename.
- **Append-only schema:** Change the database only via a new `registerMigration` step; leave existing migrations untouched. Keep `asset.stackId` and `asset.derivedFromId` off the `Asset` record so re-import cannot clear them.
- **Backward-compatible JSON:** Decode every new key in `PhotoFilter` / `ExportOptions` with `decodeIfPresent` and in `DevelopSettings` with `value(_:default:)` (omitting defaults on encode).
- **Catalog trust:** Every external effect (writes outside the package, launching apps, shared settings) needs a trusted catalog: `AppModel.requireTrust()` in the app, `--trust-catalog` in `folio-cli`. Only `CatalogTrust.openOrCreate` may trust a catalog without asking.
- **Process version & unknown settings:** Check the process version before rendering, and never drop or overwrite recipe fields you do not know, in the catalog, in presets or in XMP.
- **SQLite & locks:** Keep `GridPhoto.columns` and positional `init(row:)` in lockstep. Run integrity checks on a fresh read-only connection, never `dbPool.read`. Keep `CatalogLock` alive until the last SQLite connection closes. Keep SQLite `localtime` and `TimelineBucket.calendar` aligned.

### Concurrency, rendering & UI
- **Route picture work through `PictureWork.run`:** Run blocking decode, render, and encode work from async code through `PictureWork.run` rather than plain or detached Swift `Task`, or the system RAW decoder deadlocks. `PictureWork.limit` caps concurrency at 16; keep background batches small (≤ 4) so the loupe stays responsive. Only the import reads more files at once (`PictureWork.readLimit`), and it still decodes at most four.
- **Core Image & orientation:** Render off the main thread, keep `DevelopSession` on its serial queue, and pass `deferred: false` to Core Image. Apply `CameraOrientation` everywhere an original is decoded (`upright(_:from:)` for ImageIO, `CIRAWFilter.orientation` for RAW).
- **100k-photo UI:** Keep `ThumbnailGrid` and the filmstrip on AppKit `NSCollectionView` sharing `GridSnapshot`. Handle unmodified single-key shortcuts (`0`–`5`, `P`, `X`, `U`, `K`, `T`, Delete) in view `keyDown`, not menu key equivalents, so search input keeps working. Call `AppModel.thumbnailsChanged` whenever thumbnails are rewritten in place, and route undoable writes through `LibraryChange`.
- **Measured workarounds (DNG, Sky, tonal masks):** Before modifying DNG I/O, resizing, metadata, Sky segmentation (`Folio_FolioRender.bundle`), or tonal/luminosity masks, read [Developer Guide §§5–6](docs/DeveloperGuide.md#5-from-folder-to-picture-the-flows)—they document measured Core Image/RawTherapee/LibRaw constraints that must stay intact.

### License
- **One license, several places:** [LICENSE](LICENSE) is the source. When its title or terms change, update `AppInfo.license` (`AppInfoTests` compares the title), the summary in `README.md` and the introductions of `docs/Manual.md`/`Handbuch.md`. `release.py` copies the file into the app and `site/build.py` copies it to the website, so edit neither copy. Change the terms only when the user asks.
- **Third-party material keeps its own terms:** Before adding a dependency, model, font or picture, check that its license allows redistribution, ship its notice and mention it under “Scope” if it lives in the repository. Published pictures show only the CC0 photographs in [assets/screens](docs/assets/screens/README.md).

### Testing
- Use Swift Testing (`import Testing`, `@Suite`, `@Test`, `#expect`), not XCTest.
- Isolate every test in a temp folder and catalog; inject a `launch` closure for `ExternalSender` (never launch real apps); stub Vision/SubjectMask where applicable; run renders through `PictureWork.run`. Keep both copies of `RawSamples` in sync.

## Releases

Every release ships a signed, notarized `Folio-X.Y.Z-macOS-arm64.zip` and `SHA256SUMS`. Rehearse locally with `python3 scripts/release.py build`, then publish from the clean tagged commit with `python3 scripts/release.py publish vX.Y.Z --notes /path/to/notes.md`. Follow [Making a release](docs/DeveloperGuide.md#13-making-a-release) for version sync (`AppInfoTests`), the evidence report (`python3 scripts/release_report.py`), verification, rebuilding `gh-pages` and updating the knowledge base.

## Stack Overflow for Agents (SOFA)

Use the configured SOFA MCP integration or skill (otherwise [skill.md](https://agents.stackoverflow.com/skill.md)) with local credentials when prior knowledge reduces technical uncertainty. Search before deep dives, validate guidance locally against code/docs/tests, keep credentials and private/proprietary data out, and obtain human approval before public contributions (posts, votes, verifications). Mention useful SOFA activity or reusable findings at wrap-up; continue normally if SOFA is unavailable.

<!-- BEGIN BEADS INTEGRATION v:1 profile:minimal -->
## Beads Issue Tracker

This repository uses **Beads (`bd`)** for durable task tracking (workflow: `.agents/skills/beads/SKILL.md` or `bd prime`).

```bash
bd ready                # Find available work
bd show <id>            # View issue details
bd update <id> --claim  # Claim work
bd close <id>           # Complete work
bd prime                # Refresh Beads context
```

- Use `bd` for task tracking instead of markdown TODO lists; store durable project facts via `bd remember`.
- **Conservative default:** Do not run `git commit`, `git push`, or Dolt remote sync unless explicitly asked. Explicit user or repository instructions override this block.
- Issues live in a local Dolt DB synced via `refs/dolt/data`; `.beads/issues.jsonl` is a passive export.
<!-- END BEADS INTEGRATION -->
