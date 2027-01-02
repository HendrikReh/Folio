# Folio – Developer Guide

*Deutsch: [Entwicklerhandbuch](Entwicklerhandbuch.md)*

For everyone who works on Folio's code. This guide explains how it is built, the
rules that the code does not show by itself, and the usual recipes: a field in the
catalog, a filter, a control, a text, a release. It covers version 0.14.0.

How Folio is used is in the [Manual](Manual.md). How it is checked is in the
[Test Manual](TestManual.md). Concise rules and navigation pointers for coding
agents live in [`AGENTS.md`](../AGENTS.md) in the project folder; this guide is
the authoritative reference for architecture, flows and recipes. Where the two
differ, that is a mistake, and it is fixed as soon as someone notices it.

## Contents

1. [What Folio is built on](#1-what-folio-is-built-on)
2. [Setting up](#2-setting-up)
3. [How the project is laid out](#3-how-the-project-is-laid-out)
4. [The catalog](#4-the-catalog)
5. [From folder to picture: the flows](#5-from-folder-to-picture-the-flows)
6. [The develop pipeline](#6-the-develop-pipeline)
7. [Concurrency](#7-concurrency)
8. [The app](#8-the-app)
9. [Rules](#9-rules)
10. [Recipes](#10-recipes)
11. [Writing tests](#11-writing-tests)
12. [Debugging](#12-debugging)
13. [Making a release](#13-making-a-release)
14. [Known gaps](#14-known-gaps)

## 1. What Folio is built on

Folio is a native photo manager for macOS, written in Swift 6 as a SwiftPM package,
for macOS 15 and later on Apple Silicon. It is meant for a library of about 100,000
RAW files. Four decisions shape the code:

- **Originals stay where they are.** The import moves nothing, and no place writes to an
  image file. If the user wants, the import copies photos into a folder first and adds the
  copies (`PhotoCopier`). Everything the user does is stored in the catalog.
  Folio never deletes or moves an original. Rejected photos leave the catalog only.
- **Speed at 100,000 photos.** That is why the grid is an AppKit
  `NSCollectionView`, the queries are hand-written SQL, the full-text search is an
  FTS5 index, and previews lie as files next to the database.
- **Volumes may be missing.** Folders are stored as a path relative to the root of
  their volume, and the volume by its identifier (UUID). This way a catalog
  survives a different mount point, and everything that needs only the catalog and
  previews works without the original. A pass over the catalog finds its volumes
  through one `VolumeRoots`, which looks up each volume once, connected or not.
- **Two languages in the source.** Every text is written with both languages at
  the place where it is needed. There are no string tables or language bundles,
  so that the same call works in the app, the import and the command line.

The two Swift package dependencies are [GRDB](https://github.com/groue/GRDB.swift)
(7.0 or later) for SQLite and
[swift-argument-parser](https://github.com/apple/swift-argument-parser) (1.5 or later)
for the command line. Folio also includes a sky segmentation
model. macOS supplies Core ML, ImageIO, Core Image, Vision, MapKit, AppKit and SwiftUI.

## 2. Setting up

You need macOS 15 or later, Apple Silicon and Xcode 16 or later.

```bash
git clone https://github.com/HendrikReh/Folio.git
cd Folio
./scripts/check-local.sh
```

Run the script locally before pushing. It uses the versions in `Package.resolved`
and stops on the first failure. It checks the branding, builds Folio, runs the
debug tests, checks the CLI with Python 3 and a temporary catalog, then runs the
release tests. For a custom Xcode installation, set `DEVELOPER_DIR` as shown below.

[Folio PR checks](../.github/workflows/pull-request.yml) runs the same script
on a GitHub-hosted Apple Silicon Mac with Xcode 27. The job has read-only
access, discards checkout credentials and points `FOLIO_ASSETS` at an empty
temporary folder. A new revision cancels the previous run for that PR.
The separate release workflow handles published downloads.

The app starts from the Terminal or from Xcode (open `Package.swift`, scheme
“Folio”, ⌘R). While developing, always use a catalog of your own, never the real one
in `~/Pictures/Folio/Folio.folio`:

```bash
FOLIO_CATALOG=/tmp/Demo.folio FOLIO_LANGUAGE=de swift run Folio
swift run -c release folio-cli import --catalog /tmp/Demo.folio ~/Desktop/TestPhotos
```

| Environment variable | Effect |
| --- | --- |
| `FOLIO_CATALOG` | Path of the catalog for this start of the app, which makes it if needed and neither remembers it nor lists others. The command line takes `--catalog` instead |
| `FOLIO_LANGUAGE` | `de` or `en`, for the app and the command line. Without it, the app goes by the choice in the settings, otherwise by the system language |
| `FOLIO_SHARED` | File with the presets and external developers shared by all catalogs, for this start of the app or of `folio-cli external`. Without it, a catalog named by `FOLIO_CATALOG` uses only its own, so a trial leaves the real ones alone |

If `xcode-select` points to the standalone command line tools, the script looks
for `Xcode.app` in `/Applications` and then in `Applications` on the external
volume containing the checkout. To choose another installation or run Swift
commands directly, set the path for your shell session:

```bash
export DEVELOPER_DIR="/Applications/Xcode.app/Contents/Developer"
```

## 3. How the project is laid out

```
Package.swift           targets and dependencies
Sources/FolioCore       foundations without dependencies
Sources/FolioCatalog    database
Sources/FolioRender     develop pipeline
Sources/FolioImport     everything that reads and writes files
Sources/Folio           the app
Sources/folio-cli       the command line
Plugins/BuildCommit     writes the commit into the app before every build
Tests/…Tests            one test target per library and one for the app
docs/                   manual, test manual, this guide, each in German and English
assets/                 your own test files, ignored by git
Branding/               app icon and logo, with the script that draws them
AGENTS.md, CLAUDE.md    notes for coding agents
CHANGELOG.md            changes per version
```

The modules depend on each other in one direction only. `FolioRender` and
`FolioCatalog` do not know each other; whatever needs both lives in `FolioImport`
or above.

```mermaid
graph TD
    App[Folio App] --> Import[FolioImport]
    CLI[folio-cli] --> Import
    Import --> Catalog[FolioCatalog]
    Import --> Render[FolioRender]
    Catalog --> Core[FolioCore]
    Render --> Core
```

| Module | Task | Important files |
| --- | --- | --- |
| `FolioCore` | File formats, EXIF date, where previews are kept, develop settings, language, finding volumes, putting picture work on threads of its own, version and copyright | `SupportedFormats`, `FileDamage`, `ExifDate`, `PreviewStore`, `DevelopSettings`, `Localization`, `VolumeLocator`, `PictureWork`, `AppInfo` |
| `FolioCatalog` | Schema, migrations, records, queries, filters, search, collections, keywords, stacks, external developers, develop settings, sidecar list, backups, map and similarity | `Catalog`, `Records`, `Queries`, `PhotoFilter`, `Search`, `Collections`, `Keywords`, `Stacks`, `External`, `EditedCopies`, `Develop`, `Sidecars`, `Backup`, `SharedSettings`, `Analysis`, `People`, `Cleanup`, `Damage`, `PreviewRequests`, `LocatedFile`, `IDChunks` |
| `FolioRender` | Core Image graph for developing a photo, rendering, histogram, subject, sky, brush and luminosity masks, writing linear DNG, orientation of Canon RAWs, finding damaged originals | `DevelopPipeline`, `ColorGrade`, `RenderEngine`, `RenderSource`, `SubjectMask`, `BrushMask`, `LinearDNG`, `CameraOrientation`, `OriginalCheck` |
| `FolioImport` | Import, previews, rendering developed photos, export, smart previews, sidecars, external developers, image analysis | `Importer`, `Scanner`, `ImportCandidates`, `PhotoCopier`, `NamePattern`, `ApplePhotos`, `LibraryOriginals`, `ImageReader`, `PreviewGenerator`, `PreviewRenderer`, `EditRenderer`, `ThumbnailRebuilder`, `OriginalChecker`, `Exporter`, `SmartPreviews`, `SidecarWriter`, `ExternalSender`, `ExternalCollector`, `ResultStacker`, `EditedCopies`, `PhotoAnalyzer` |
| `Folio` | SwiftUI app with an AppKit grid and an AppKit loupe | `FolioApp`, `MenuCommands`, `LibraryLayout`, `AppModel` and its extensions, `ThumbnailGrid`, `ImportPreview`, `LoupeView`, `DevelopModel`, `DevelopScreen`, `DevelopPanel`, `FilterBar`, `SettingsView`, `Texts` |
| `folio-cli` | The same work without a window, for measuring and for scripts | `FolioCLI` |

## 4. The catalog

A catalog is a package, that is a folder with the extension `.folio`:

```
Folio.folio/
  catalog.sqlite            database (GRDB DatabasePool)
  previews/thumb/ab/cd/     thumbnails, 320 px, HEIC
  previews/standard/ab/cd/  standard previews, 2560 px
  previews/full/ab/cd/      1:1 previews
  previews/smart/ab/cd/     smart previews, 2560 px
  backups/                  copies of the database
```

A preview is named after the UUID of its photo, and the first two pairs of
characters make the subfolders, so that no folder grows too large. **Which previews
exist is not in the database; the files say so.** A preview's modification date is
the time it was last used (`PreviewStore.markUsed`), and tidying up goes by that
date. No limit clears thumbnails or smart previews away.

### Tables

The core is a chain with cascading deletes:
`volume` → `folder` → `file` → `asset` → `exif`. Deleting the row in `file` deletes
the photo with everything attached to it.

| Migration | Brings |
| --- | --- |
| `v1-core` | `volume`, `folder`, `file`, `asset`, `exif` |
| `v2-collections` | `collection`, `collectionAsset`; a smart collection stores a `PhotoFilter` as JSON in `ruleJSON` |
| `v3-keywords` | `keyword`, `assetKeyword`; keywords with the same `foldedName` are the same keyword |
| `v4-search` | FTS5 table `assetSearch` (trigram), view `assetSearchSource`, triggers that keep the index up to date |
| `v5-previews` | `previewRequest`: previews still to be made |
| `v6-stacks` | `stack`, the columns `asset.stackId` and `asset.derivedFromId`, triggers that dissolve orphaned stacks |
| `v7-external` | `externalDeveloper`, `externalHandoff`, `setting` |
| `v8-develop` | `edit` (one row of settings per developed photo), `developPreset` |
| `v9-sidecars` | `sidecarPending` and triggers that put photos on that list |
| `v10-analysis` | `analysis`: feature vector and number of faces per photo |
| `v11-keyword-tree` | `keyword.parentId`: the keyword a keyword stands below |
| `v12-people` | `person`, `face` (place and feature print of every face, the person it was named as), `faceRejection` (“not this person”), `analysis.facesKept`; person names in the search index |
| `v13-captions` | `asset.title`, `asset.caption`; both in the search index; triggers that put photos on `sidecarPending` for new text and for faces named, renamed or removed |
| `v14-sidecar-revisions` | `sidecarClock`, `sidecarRequest` and per-request revisions, starting at 0 for existing rows |
| `v15-sidecar-regions` | Requeue named faces when face regions, orientation or dimensions change |
| `v16-color-labels` | `asset.colorLabel` stores zero for unlabeled photos and 1–5 for the five catalog colors |
| `v17-image-editors` | `externalDeveloper.input` (`original` or `developed`: what the app gets), `editedCopy`: the TIFFs Folio made for an image editor |
| `v18-collection-groups` | `collectionGroup` with `parentId`: the group a group is in; `collection.groupId` |
| `v19-search-keywords-above` | `assetSearchSource` with the keywords above a photo's own, view `keywordBelow`, trigger `assetSearch_keywordChange` |
| `v20-excluded-files` | `excludedFile`: files of rejected photos that left the catalog, by folder and name |
| `v21-places-without-reception` | Clears `exif.gpsLatitude` and `gpsLongitude` where both are 0: a photo taken without GPS reception |
| `v22-damaged-files` | Column `file.damage`, `truncated` or `corrupt` and otherwise `NULL`, with an index over the damaged ones only |

Migrations run when a catalog is opened. Before it migrates a catalog that has data,
`Catalog.init` writes a backup `…-pre-migration.sqlite`.

### What you need to know

- **Records and read models are separate.** `Records.swift` holds what is stored.
  `Queries.swift` holds what the interface reads (`GridPhoto`, `FolderSummary`,
  `PhotoDetail`, `CatalogStats`), as hand-written SQL. `GridPhoto` reads its
  columns by position (`init(row:)`), in the order of its `columns`: whoever changes
  one changes the other. Decoding by name took half of the 225 ms the whole grid of
  100,000 photos needed. The grid joins the edit once for both the badge and
  render stamp and counts stack members only for stacked photos. The ID-only
  query skips this join.
- **`LocatedFile` says where an original lives.** Every record with `volumeUUID`,
  `folderPath` and `fileName` conforms to it and gets `relativePath` from it. Its
  query takes the columns and joins from `FileLocation` instead of writing them out.
- **Bind a list of ids in chunks.** A selection can be the whole catalog, and SQLite
  takes 32,766 values per statement. `ids.forEachChunk` hands out 5,000 at a time.
  Where every row needs a statement of its own, prepare it once before the loop with
  `db.cachedStatement`: `db.execute` compiles its SQL on every call.
- **`PhotoFilter` builds the one WHERE clause** that the grid, the timeline and the
  filter menus share. It has two layers: the scope, which the sidebar sets
  (`folderId`, `collectionId`, `within`), and what the filter bar sets.
  All parts are joined with AND; only for the filters in `within` does `match` say all,
  any or none. “None” is written as `IS NOT TRUE`, because `NOT` would lose the photos
  whose camera or date is NULL.
  `GridPhoto.fetchIds` reads only the ids a filter matches, in grid order with open
  stacks. The CLI selects its photos that way.
- **The rule editor works on a rule taken apart.** `PhotoFilter.takenApart` gives one
  filter for each condition, `RuleDraft` holds them as rows, and `RuleCriterion` says
  which control a row gets. What has no control stays as it is. A rule with parts that
  an older Folio does not know is stored in envelopes (`envelopeCount`), so that version
  calls it unreadable instead of showing the wrong photos. Folio 0.11 reads no envelope,
  0.12 one, later ones two.
- **Groups are no kind of collection.** A Folio before 0.12 cannot read a
  `CollectionKind` it does not know, but it passes over the table `collectionGroup`.
  `CollectionList.fetch` reads both together and gives each group a scope: one filter with
  `match` “any” over the scopes of all collections in it. A group without collections gets
  `collectionId: 0`, because an empty `within` would show the whole catalog. `NameTree`
  holds the groups as it does the keywords.
- **The search keeps itself up to date.** Triggers on `asset`, `file`, `folder`,
  `exif`, `assetKeyword`, `keyword`, `face` and `person` rewrite the affected rows
  of the index. View
  and triggers call the SQL function `folio_fold`, which `Catalog` registers on
  every connection. That is why the `sqlite3` tool can read the catalog but cannot
  write to these tables. A photo's text holds the keywords above its own as well, so a
  keyword with a new name or place rewrites the photos of all keywords below it. The
  trigger finds them through the view `keywordBelow`, because SQLite does not support
  `WITH` in the statements of a trigger.
- **The integrity check needs a connection of its own.** A connection that has read
  the search index keeps part of it in memory. Once another connection has written
  to the index, `PRAGMA integrity_check` on the first one reports
  `fts5: checksum mismatch` for a sound catalog. The pool's readers serve the
  searches and its writer imports, so `CatalogBackup.problems(of:)` opens a fresh
  read-only connection. Never run the check through `dbPool.read` (fixed in 0.8.0).
- **Sidecars.** Triggers insert into `sidecarRequest`. Each request advances
  the revision, even on requeue. `SidecarWriter` locks one pass per catalog and
  acknowledges successful asset ID and revision pairs only. Errors stay queued.
  `SidecarJob` responds to the clock and volume mounts. Completion alone never
  schedules another pass.
- **Backups.** `RestorePreviews.swift` compares source size, timestamp, partial hash and edit state in the archived and staged snapshots before replacement. The grid requests missing thumbnails on demand. `CatalogBackup` publishes finished SQLite files atomically.
  Only regular files with matching receipts in the catalog's own subdirectory
  qualify for pruning. The identity combines `.backup-id` with the package
  directory's volume and file number. After copying to a new volume, older
  backups remain accessible by path. `CatalogRestore.swift` checks migration
  history, schema, integrity and foreign keys. Installation requires an exclusive
  package lock. In 0.10.0, each open SQLite
  connection holds a reference to the shared lock. Snapshot readers can
  outlive the pool. Closing the last connection releases the lock even if
  GRDB still retains its configuration. The SQLite snapshot includes committed
  WAL entries. Corrupt file sets stay together under `recovery-…` outside retention.
- **Release a file lock with `flock(…, LOCK_UN)` before `close`.** A program being
  started holds a copy of every open descriptor until `O_CLOEXEC` closes it, and the
  lock lasts as long as the copy. With `close` alone, the next sidecar pass or a
  restore could find a lock that nobody holds any more.
- **Title and description** (`Captions.swift`, since 0.9.3) are columns of `asset`.
  `Asset.setTitle` makes the title one line, `setCaption` keeps the description's
  lines; empty means `NULL`. `Asset.adoptCaptions` fills on import only what is
  still `NULL`. `CaptionSummary` says for a selection whether the photos share
  their text.
- **`asset.stackId` and `asset.derivedFromId` are deliberately not part of the
  `Asset` record**, so that importing again does not reset them. `file.damage` is not part
  of `FileRecord`; `Asset.setDamage` writes it.
- **Keywords form a tree** through `keyword.parentId` (since 0.9.0).
  `Keyword.subtreeSQL` is the recursive query below a keyword; `PhotoFilter.keywordId`
  and the counts of the sidebar (`KeywordSummary.shownCount`) use it; the search index
  looks the other way, up from a photo's keywords. `setParent` refuses a cycle, `delete` hands the children up,
  `rename` to an existing name merges and moves the children along. A sidecar holds
  the paths in `lr:hierarchicalSubject` (“Places|Iceland”) and every name with its
  parents in `dc:subject`; `Keyword.forFile` gives both, `Keyword.paths(names:
  hierarchical:)` turns what a file holds back into paths. A keyword typed as
  “A > B” goes through `Keyword.splitPaths`. An existing keyword keeps its place:
  only a new one or one without a parent is placed.
- **Faces are kept per photo** (`People.swift`, since 0.9.0). `People.keep`
  replaces the unnamed faces of a photo with what the analysis found and leaves a
  named face, and a found face that overlaps it (IoU above 0.4), alone. A face
  carries the feature print of its crop. `People.suggestions` and `People.guess`
  rank by the highest cosine against the named faces of a person, leave out
  rejected pairs and faces on photos where the person is named already; nothing
  assigns a name without the user. The suggestions compare every unnamed face with
  every named face of the person in one matrix product (`PrintMatrix`, Accelerate):
  pair by pair they took 0.94 s for a person named on 50 faces among 60,000 (release
  build), and the time grows with every face named. `PhotoAnalysis.similar` and
  `People.guess`, which have one reference, compare pair by pair; that is faster
  there. `People.defaultMinimumSimilarity` (0.8) is
  where the loupe starts guessing. `AppModel.loadFocusedFaces` asks for guesses only
  while the loupe is open: each one reads every named face. `People.adopt` takes over the people a file or
  a sidecar names: whoever is named on the photo already stays, a region on an
  unnamed face (IoU above 0.4) gives that face the name, else a face without a
  feature print is added. When the analysis finds it later, `People.keep` gives it
  the print of the face found. `NamedFace` is what sidecar and export need of it:
  name and place.
- **An edit is pending** as long as `edit.renderedAt` differs from `edit.updatedAt`.
  That is the work list of `EditRenderer`.
- **Timeline months are local time.** The SQL calculates with `localtime`, the Swift
  side with `TimelineBucket.calendar`. The two must agree.
- **Presets are shared by all catalogs** (`SharedSettings.swift`). The list is a
  SQLite file of its own, `~/Library/Application Support/Folio/Shared.sqlite`. Each
  catalog keeps a copy in `developPreset`, so its backups hold the presets, an
  earlier Folio finds them, and a lost or damaged list comes back. The setting
  `presets.copy` holds the list's id and a hash of the copy. `SharedSettings.join`
  runs when the app opens a catalog: if the copy still matches, the list wins; if
  not, the presets came from an earlier Folio, another Mac or a backup and are
  added. `Catalog.init` deletes the mark after a restore. Change presets only
  through `AppModel.writePresets`, which updates both.
- **Catalog trust.** `CatalogTrust` keeps user-local approvals outside the package, bound to package and database file identities. A replacement needs new consent, and so does a volume that macOS gives another device number when it is connected again. Inspection stays read-only. This is a policy for external actions, not a sandbox for untrusted SQLite or image data.
- **So are external developers** (`SharedDevelopers.swift`), but here the catalog's
  table is not a mere copy: `externalHandoff` refers to its rows, and `folio-cli`
  reads it. `SharedSettings.syncDevelopers` compares three states: the list, the
  catalog's rows, and what both held at the last sync (setting
  `externalDevelopers.copy`, which also says which row belongs to which entry). A
  change on one side goes to the other; changes on both sides leave two developers.
  Rows are updated in place and never deleted while a hand-over refers to them,
  because the delete would cascade. Change developers only through
  `AppModel.writeDevelopers`. `external send` (except dry runs) and `external collect` also sync a catalog the
  app has brought together with this list before, so trial catalogs stay on their own.
  In a note from Folio 0.11.0 or older the rows have no `input` and are read as
  `original`, else every developer would count as changed on both sides.
- **Settings in three places.** What the command line must know too is in the catalog
  (`setting`: the sidecar switch, the image analysis switch; `externalDeveloper`).
  What concerns only the app is in `UserDefaults` (language, preview limits, backup
  schedule, export options, expanded sections).
  Presets and external developers are in the shared list.

## 5. From folder to picture: the flows

**Import.** The app sends single photos from the open panel to `Importer.addSelection`.
If a folder is among them, `AppModel.chooseAmong` opens the import preview first and hands
the ticked photos to `addFiles`. `Scanner.scan(selection:)` reads only selected folders
recursively and counts overlapping paths once. Photos opened with Folio use `addSelection`
without a preview, the CLI `addFolder` and external developers `addFiles`. All share the
same batch processing.

**Import preview.** `ImportCandidates.find` lists the photos of a selection with what the
catalog knows of them: new, changed, in the catalog or excluded. It only reads, so it must
not use `Folder.findOrCreate`, or a cancelled preview would leave folders in the sidebar.
The importer and the preview share `Scanner.scan(selection:)`, `ExcludedFile.names(of:among:)`
and `ImageReader.thumbnail`, so that they cannot disagree. Files stand in the order of the
folder tree, which makes each folder with everything below it one range. `ImportPreview`
holds the ticks and counts them with running totals, `ImportPreviewGrid` is an
`NSCollectionView` because a folder can be as large as a library. Its thumbnails live only
as long as the sheet, and a gate lets six be made at once: a Sony RAW has to be decoded
whole. Looking through 12,100 files on the internal disk took 0.7 s.

**Copying** (`PhotoCopier`, `Importer.addCopies`). The preview or `import --copy-to` hands
over photos and a `CopyDestination`. `PhotoCopier.shots` groups them by folder and name, so
that RAW, JPEG and sidecars get the same folder and the same number. The copier works on one
shot after the other; after every 64 photos the copies go through the same `add` as any
import.

- `KnownContent` selects candidate locations by size and partial hash, excluding the
  source cards. `ImportCandidates.forCopying` compares the files byte for byte with
  `PhotoCopier.isSame` outside the database read, through `PictureWork`. Only a separate
  readable match counts. Check all candidates if necessary. Explicit exclusions still apply.
- The folder is named by `ExifDate.day`, the text in the file and not `captureTime`: the
  same photo has to land in the same folder on a Mac in another time zone, or an
  interrupted import would copy it twice.
- A copy is written as `Folio-<UUID>.partial` without the disk cache, flushed, read back and
  compared by SHA-256 with what was read from the source, and gets the dates of the source.
  Only then is it renamed. The name is not hidden, because FAT would keep that attribute.
  Leftovers older than a day are removed the next time a run uses the folder.
- `RENAME_EXCL` keeps an existing file safe. exFAT and FAT do not support it (measured on
  disk images: `ENOTSUP`); there an empty file created with `O_EXCL` takes the name and the
  copy replaces that one. A plain rename would overwrite.
- `freeStem` accepts a name if every file that has it already is the same as one of the shot,
  byte by byte. This is how an interrupted run goes on. A sidecar may differ beside a photo
  that is the same, since Folio may have written it, and is never replaced.
- With a `NamePattern` the name comes from `NumberedName`: the filled-in pattern, with a number
  either where `{seq}` stands or behind it. `NameTemplate.fill` replaces the placeholders for
  exports too. The next number is the highest one in the folder plus one, never a gap.
  For the highest, names with any date and time count (`series`), but only the photo's own
  `{name}`: otherwise `{name}_{seq}` would take `IMG_4711` for number 4711.
- A renamed photo can no longer be found by its name when a run goes on. The copier looks for
  a file of the same size and date (`Stamp`) whose name fits the pattern, and then compares
  byte by byte. Comparing with every numbered file instead would read far too much:
  uncompressed RAWs of one camera are all the same size.
- `PhotoCopier.joiningResults` puts “IMG_1-DxO.dng” behind the new name of `IMG_1`, because
  `ResultStacker` finds the RAW by the name.
- The import sheet asks the copier itself for its example (`CopyDestination.example`), so it
  shows what will happen. The pattern and the saved ones are in `UserDefaults`, like the
  destination.
- Cancelling and errors that would hit every photo (disk full, a drive gone) end the run with
  `ImportProgress.stop`. What is copied is added first, in a task of its own that the
  cancellation does not reach.
- Flags and extended attributes of the source are left behind: a photo locked in the camera
  comes as `uchg` from a FAT card, and the copy could not even be renamed.

**Apple Photos** (`ApplePhotos`, `LibraryOriginals`, `AppModel.chooseFromApplePhotos`).
`PHPickerViewController` lets the user choose and returns identifiers. `ImportPreview` then
fetches the originals into a temporary folder, and from there on they are photos of a folder
that can only be copied. The library's package is never opened.

- The picker alone would need no permission, but it hands over the photo as edited. The
  original comes from `PHAssetResource`: `.photo`, and `.alternatePhoto` for the other file of
  a RAW and JPEG pair. That needs access to the library, which exists only as `.readWrite`.
- macOS ends a process that asks without `NSPhotoLibraryUsageDescription` in its `Info.plist`,
  and denies one with the hardened runtime but without the entitlement in
  `scripts/Folio.entitlements`. `scripts/release.py` adds both and checks them. `swift run
  Folio` has neither, so `ApplePhotos.isAvailable` stops it before; `folio-cli` has no such
  command for the same reason.
- `LibraryOriginals` gives every photo a folder of its own, numbered by capture time. Two
  photos called `IMG_1` would otherwise pass for one shot, and a pair whose files have
  different names is brought under one. 5,000 folders take 1.3 s to scan in a debug build.
- A photo comes whole or not at all. A full disk ends the run, any other error only that photo.
- `ApplePhotos.Transfer` writes the data as it comes, because only `requestData` can be
  cancelled. PhotoKit may answer before it returns the number of the request, or after the
  end; the first end counts.
- The folder belongs to the preview until `takeOriginals` hands it to the import. Whoever has
  it deletes it. At launch `removeLeftovers` deletes those of processes that no longer run.
- The tests put a `PhotoLibraryAccess` of their own in place of Apple Photos.

Folder scans skip hidden files, packages and `.folio` catalogs.
Files whose size and modification date
(to within 1 s) are unchanged are skipped, which is why an interrupted import is
simply started again. The rest runs in batches of 64: a `TaskGroup` reads the
metadata of each file, computes the partial hash and writes the thumbnail, then a
single write saves the batch, in file-name order.

- The partial hash is SHA-256 over the size, the first and the last megabyte,
  truncated to 16 bytes. It is for finding duplicates, not for integrity.
- `OriginalCheck.run(_:depth:)` compares the length of the file with what it should hold
  (see “Checking originals for damage”). An incomplete file comes in all the same, with
  `file.damage`: what is left of it may be all there is. A changed file is judged anew, one
  known to be damaged thoroughly.
- The thumbnail of a camera's RAW shows what the loupe shows (`PreviewRenderer.picture`,
  see “One picture at every size”). An incomplete RAW keeps its embedded preview, because
  ImageIO shows a RAF that was cut off all black. All other files take the embedded
  preview. Their image is decoded only when that preview is too small (160 px or less, the
  usual EXIF thumbnail) or does not have the image's proportions
  (`ImageReader.hasProportions`). If the image cannot be decoded, the small preview serves
  after all. The preview before an import (`ImportCandidates`) always takes the embedded
  one, since whole RAWs take too long to read from a memory card.
  `ImageReader.writeThumbnail` writes under a temporary name and renames.
- `asset.orientation` is the file's EXIF orientation or, when a Canon reports only
  “upright” there, the orientation from its camera data (see “Orientation of Canon
  RAWs”).
- `captureTime` falls back to the file's modification date when EXIF has no date.
- A position of exactly 0°/0° is no place: Canon cameras write it without GPS reception,
  with `GPSStatus` “V”. The status alone does not decide, because shortly after losing
  reception they write the last known position with “V” too. In a real library those
  positions were at most 0.8 km from the next valid one. An export with location copies
  the original's GPS block as it is.
- Keywords come from IPTC, embedded XMP and a sidecar. The import only adds
  keywords and never removes one.
- `Importer.keywords` are the ones the user typed for this import, in the preview or with
  `--keywords`. The batch that saves the photos assigns them, so an interrupted import
  leaves no photo without them. They are created before those of the files: for a new
  keyword the typed spelling and place in the tree count. A photo that is read again gets
  them too, an edited copy included; one that is skipped does not.
- Title, description and people come from the embedded XMP (title and description
  else from IPTC) and from the sidecar, which wins. They fill only what Folio does
  not have yet.
- When a photo is imported again it keeps its UUID, and so the path of its
  thumbnail.

A run in which single photos can fail returns a `BatchResult`. Its `BatchErrors`
counts every error, keeps the first 50 messages and words the error count for the
summary, so no run needs its own limit or text.

**Excluded photos** (`ExcludedFile`). `Catalog.excludeRejected` deletes the catalog rows
of rejected photos, with their previews, and notes each file with size, date and partial
hash. It touches no file. `Importer.addFolder` leaves out a file as long as
`ExcludedFile.covers` it: same size and date, or the same partial hash with another date,
as after restoring the folder from a backup. A new photo under the old name comes in. A file the user
chose itself (`addSelection`, `addFiles`), `includesExcluded` and `addExcluded` bring
photos back, and saving one deletes its note. `ExternalCollector` checks the notes too,
so an excluded result is not collected again.

**Orientation of Canon RAWs** (`CameraOrientation`). With automatic image rotation
switched off, a Canon writes EXIF orientation 1 into every file, portrait ones too.
ImageIO and `CIRAWFilter` believe it, and ImageIO does not hand out the value that
is right. `CameraOrientation.read(from:)` therefore reads the first 1 MB of the file
itself: TIFF directory → Exif → MakerNote → field `0x000D` (CameraInfo). The position
inside it depends on the model, its surroundings do not: the block begins with
`AA AA`, `BB BB` follows somewhere after it, behind that, in steps of four, the number
`0x101`, and 8 bytes after its start comes 0 (upright), 1 (EXIF 6) or 2 (EXIF 8). A
DNG from DxO PureRAW or Adobe's DNG Converter carries the same MakerNote in
`DNGPrivateData`.

- The value counts only when the EXIF orientation is 1 or missing. If the file says
  something else, the file is right.
- Only `.cr2` and `.dng` are read. A JPEG stays as it is: a program may have turned
  its pixels and kept the MakerNote.
- **Whoever decodes an original must apply the orientation**, or two views show the
  same photo differently. For pictures from ImageIO,
  `CameraOrientation.upright(_:from:)` does that (thumbnail, previews, subject
  mask); for the RAW decoder, `RenderSource` and `CoreImageRawDecoder` set
  `CIRAWFilter.orientation`.
- Checked on CR2 from the EOS-1D X and the 5D Mark III and the PureRAW DNGs made from
  them. A file whose EXIF orientation is right confirms which value means which
  orientation.

**Larger previews** are a second pass. The import puts photos on the
`PreviewRequest` list, and `PreviewGenerator.run` works it off: it skips what
exists, leaves photos on volumes that are not connected on the list, and stops when
the room for standard previews is used up or the disk is nearly full. A cancelled
run leaves the list as it is. `PreviewRenderer` decodes for the generator and for
the loupe; `store` writes under a temporary name and renames, so that nobody reads
half a preview.

**One picture at every size.** A camera embeds a JPEG of its own making in a RAW. Sony and
Fujifilm embed a small one and brighten it, in the samples up to 1.8 times as bright on
average as what macOS makes of the RAW data. If the grid shows that one and the loupe the
RAW, the brightness jumps. So `PreviewRenderer.picture` asks ImageIO for the image itself
at every size, with `kCGImageSourceCreateThumbnailFromImageAlways`. ImageIO then takes the
embedded JPEG by itself where it has the full size, as in a CR2 or a DNG from DxO PureRAW:
the thumbnails of 494 CR2 were identical to the pixel either way and took 24 ms each.
Decoding an ARW or RAF takes about 150 ms.

**Developing.** The app stores `DevelopSettings` as JSON in `edit`.
`EditRenderer.run` then makes the thumbnail and the standard preview of every
pending edit again, so that the grid and the loupe show the developed picture.

**Checking originals for damage** (`OriginalChecker.run(assetIds:progress:)`). Neither
ImageIO nor `CIRAWFilter` reports damage: a RAW that lacks its end shows its embedded
preview, and one with overwritten blocks turns into a black picture without an error.
`OriginalCheck` therefore looks for itself, at two depths:

- `.structure` follows every TIFF directory (CR2, ARW, NEF, DNG, TIFF) or reads the header
  of a RAF and checks that everything they point to lies before the end of the file. That
  is a few reads at the beginning; the import does it for every file. 69,525 RAWs on an
  external SSD took 8 s.
- `.everything` also reads the RAW data as far as it is lossless JPEG (CR2 and most DNGs).
  `LosslessJPEG.isUndamaged` does not decode it but counts: every code says how many bits
  it and its difference take, and after as many samples as the header names, the data must
  be at its end. A foreign block throws the count off, whatever it holds. Rules about
  zeros, text or forbidden markers were not enough: blocks from another photo keep to
  them. Checked with 400 copies of 40 CR2s that each held 4 KB from another CR2: all
  found, none of the 40 intact ones reported. In a real library of 69,525
  RAWs and TIFFs (1.8 TB) the run found exactly the four files that developing every photo
  in full had shown to be damaged, two cut off and two overwritten. It took 2,152 s on a
  busy M4 Pro, limited by the processor.

Three habits of real files are allowed for: PowerShot cameras give compression 6 (JPEG) for
uncompressed pixels, so in a CR2 only the directory its header points to counts as RAW.
Long runs of zeros are no damage but plain areas. And a tile may have up to three bytes of
padding after its end marker.

The file is read with `FileHandle` and not through `mmap`: if the drive fails, that gives an
error and not a crash. A read error says nothing about the file and does not change
`file.damage`. Nor does `.structure` acquit a file that is known as `corrupt`.

**Making thumbnails again** (`ThumbnailRebuilder.run(assetIds:)`). An import skips
unchanged files, and no tidying up touches thumbnails. To replace a thumbnail whose
file has not changed, you therefore need this route: for the squeezed thumbnails
that 0.6.0 wrote of Sony ARW, or for one that shows the wrong picture. One that cannot be
decoded the grid has made again by itself (`PreviewGenerator.ensure`).

- A photo as it was taken gets the thumbnail that an import writes
  (`ImageReader.writeThumbnail`).
- A developed photo gets its thumbnail and standard preview from one render
  (`EditRenderer.writeDeveloped`). Its row in `edit` stays as it is.
- For older small DNGs, the rebuild corrects thumbnail dimensions stored in
  `asset.width` and `asset.height` using the uncropped primary image. A change
  in geometry invalidates the full and smart previews and any old standard
  preview. Keep the standard preview just rendered for an edited photo.
- A DNG that `RenderSource.needsMoreExposure` loses its larger previews and its smart
  preview the same way: up to 0.13.0 they were made too dark.
- A photo on a volume that is not connected is skipped and counted (`offline`). If
  the original is missing or cannot be read, the photo counts as failed. In both
  cases the old thumbnail stays.
- If `CameraOrientation` gives another orientation than the catalog holds, the run
  writes it to `asset.orientation` and removes the larger previews and the smart
  preview: they still show the photo lying on its side. This is how photos that
  0.7.0 or older imported are put right.
- Photos with a new thumbnail lose their row in `analysis`, as after the import of
  a changed file: the analysis saw the old picture.
- Several photos run at once, each through `PictureWork.run`.

**Export** (`Exporter.run`). Renders each photo with its settings (16 bits for TIFF
and DNG, and for PNG on request, `ExportOptions.isDeep`) and writes JPEG, HEIC,
TIFF, PNG or DNG. It never overwrites, cleans the name so that a template cannot
leave the folder, writes to a temporary file and renames. A HEIC must be decodable
first (`HEICFile`, [section 7](#7-concurrency)). If the original is missing, it takes
the smart preview. For DNG it renders in linear Rec. 2020
(`LinearDNG.colorSpace`; the colour profile in the options does not apply to it) and
hands the picture to `LinearDNG.write`, since ImageIO reads DNG but does not write
it. The metadata goes along twice: as properties (EXIF, TIFF, IPTC, GPS) and as XMP
(`Exporter.xmp`: title, description, keywords with their hierarchy, rating, people),
together through `CGImageDestinationAddImageAndMetadata`. HEIC knows no IPTC block;
there the keywords are in the XMP only.

For private sharing, `ExportOptions.effective` supplies a copy with sequential
names, no watermark and no source or catalog metadata. The batch uses it before
looking up people and keywords or choosing filenames. The single-image writer
also applies it for direct callers. The original options retain the user's choices.
Colour and image encoding stay the same. External editor TIFFs use separate options.

**Reading DNG.** `ImageReader` and `RenderSource` share
`DNGInput`. It maps classic TIFF, reads selected fields with a byte limit and
looks for `DNGVersion` in IFD0, including in files named `.tif` and `.tiff`.
It finds the full-resolution CFA or LinearRaw image in IFD0 or a SubIFD, checks
strip or tile counts and byte ranges, and checks minimum uncompressed sizes.
These checks do not decompress the payload. Unsigned 8-bit uncompressed
LinearRaw fails explicitly because Core Image can produce a white image. The
8-bit thumbnail and lossy JPEG have separate encodings.

For the LinearRaw primary with SampleFormat 3 (tag 339), `DNGInput` rejects
BitsPerSample (258) of 24 or 32 because ImageIO can omit the dimensions and
Core Image cannot develop the image. At 16 bits it rejects Deflate
(Compression 259 = 8) when Predictor (317) is absent or 1. On macOS 27.0.1
this combination can silently produce black or distorted pixels. Uncompressed
Float16 and Deflate with Predictor 3 matched in the tests. Import,
preview and export share the check so it also covers existing catalogs.
It requires no pixel decode.

For TIFF suffixes `RenderSource.rawFilter` supplies mapped data with a DNG
type hint so that Core Image selects the primary image. It also sets the
`BaselineExposure` (50730) of a DNG with sensor data if the file asks for more than half a
stop above macOS's value. macOS 27.3 has a value of its own for every camera it knows
(0.25 for an EOS-1D X from ISO 100) and ignores the one in the file, whatever it says; it
goes by the file for unknown cameras and in linear DNGs. The two differ when the camera
exposed less on purpose. Canon's Highlight Tone Priority does, and Lightroom writes 1.0
into the DNG. ImageIO cannot be told, so `PreviewRenderer.picture` takes such a DNG through
the pipeline (`RenderSource.needsMoreExposure`) unless it embeds a preview of the full size.
Checked on one real file, with 29 instead of 20 as its mean brightness; its CR2 has 33. Below the RAW
decoder's 1% minimum
`DevelopPipeline` scales the full frame again before masks and geometry.

**Small rendered DNGs.** On macOS 27.0.1, ImageIO
and Core Image may choose the 8-bit TIFF thumbnail below 100 KiB even with a
RAW type hint. Validate strip and tile ranges against the original length.
Only then does `DNGInput` extend a copy of a short rendered LinearRaw file
to 102,400 bytes in memory. Use the same bytes for ImageIO properties,
RAW sizing and decoding. The original stays untouched.

If ImageIO omits `OffsetTimeOriginal`, the EXIF IFD supplies it. The writer
restores it alongside `DateTimeOriginal`. Tag 50827 carries a known camera
filename only with metadata and an available original. Re-export uses the
DNG's original name if present. For both standalone and merged XMP, tag 700
holds one UTF-8 packet with `xpacket` begin and end markers. Its `BYTE` count
includes both markers. IPTC tag 33723 uses TIFF `LONG` for compatibility with
ExifTool. Preserve the IIM byte order, append up to three zero bytes to the
entire block and divide the padded length by four for the count.

Serialization errors fail the export. For embedded and sidecar
ratings, `Int(exactly:)` rejects fractional, non-finite and out-of-range values
before checking the star range. The CLI reports per-file failures after
finishing the batch and returns status 1, including offline exports without a
smart preview. Unchanged imports succeed.

For new files, `LinearDNG.write` counts the directories and even-aligned
payloads after compression. It inserts any missing bytes before the thumbnail
and adjusts the data offsets. Keep the image byte counts unchanged. LibRaw
and dcraw wrap rows early if the tile is wider than the whole image. Choose
the largest power of two up to 256 that fits the image width, with a minimum
of 16 px (TIFF 6.0 §15). The height stays at 256 px. Use the same width for
tag 322, the tile grid, the sample stride and the lossless JPEG frame.

The 22 px limit comes from the readers. [LibRaw 0.22.2](https://github.com/LibRaw/LibRaw/blob/0.22.2/src/metadata/identify.cpp#L1152-L1168)
and [RawTherapee 5.13's dcraw fallback](https://github.com/RawTherapee/RawTherapee/blob/5.13/rtengine/dcraw.cc#L11310-L11312)
reject a width or height below 22 before decoding. Keep the requested
dimensions in the primary IFD and `DefaultCropSize`. Padding the raster
to 22 px exposes the added pixels in both readers. Setting `ActiveArea`
to the original size triggers the same rejection. For RawTherapee, an
explicit 16-bit sRGB TIFF export preserves the frame (EXP-17).

**Writing DNG** (`LinearDNG`, `LosslessJPEG`, `TIFFDirectory`). The file is a TIFF
with three directories: first a small thumbnail with all metadata and DNG tags,
beneath it the picture (16 bits per colour, `PhotometricInterpretation` 34892
“linear raw”, tiles up to 256 × 256 px, lossless JPEG after ITU-T T.81 with predictor 1 and
one Huffman table per tile) and a JPEG preview of up to 2560 px; DxO PureRAW builds
its DNGs the same way. ImageIO serialises the metadata: it writes a TIFF of one
pixel into memory, `TIFFReader` reads its fields, and the Exif and GPS directories
are taken over. Make and model are only in the XMP (`tiff:Make`, `tiff:Model`), not
in the TIFF fields 271 and 272: RawTherapee looks the camera up there and then
replaces the file's colour matrix with the camera's, which turned the photos of a
5D Mark III pink and green. ImageIO reads both from the XMP, so Folio still finds
the camera. The colour tags say that the file is a finished picture: a colour matrix
for Rec. 2020, neutral 1, 1, 1, a straight tone curve (`ProfileToneCurve`),
`DefaultBlackRender` 1, `ColorimetricReference` 1 and, as the camera model,
`Folio Linear Rec.2020`.

**Rendering in other readers.** The encoding stays
the same. `LinearDNG.headroom` scales the linear samples by `2^(-0.5)`, placing
white at 46340 of 65535. `BaselineExposure` (50730) requests +0.5 EV.
Without that margin, Apple's highlight recovery turned cyan (0, 255, 255)
into (37, 251, 255) on re-import. Lowering `WhiteLevel` to 46340 caused
the same problem.

- On macOS 27.0.1, Core Image's default RAW settings turned sRGB blue
  (0, 0, 255) into (86, 86, 191). Disabling boost alone left the blue muted.
  Across 256 sRGB patches, disabling gamut mapping reduced the largest channel
  error from 118.6 to 4.4 on a 0–255 scale. Folio already disables both
  (`isGamutMappingEnabled` and `boostAmount`), bringing it down to 1.1.
  Changing primaries or omitting the forward matrix did not help. Quick Look's
  512 px thumbnail used the embedded JPEG in this test. It cannot tell us how
  Preview or Photos renders the full image.
- RawTherapee 5.13 [clears the baseline for integer data](https://github.com/RawTherapee/RawTherapee/blob/5.13/rtengine/rawimage.cc#L1024-L1026).
  With Neutral, changing the tag alone left midtones half a stop dark.
  The [partial profile](../profiles/rawtherapee/Folio-Neutral-Plus-0.5.pp3) restored
  midtone brightness on eight exports from four camera RAWs and their DxO
  PureRAW 4 derivatives. The largest sRGB chart error was 0.7. On the Display P3
  chart, +0.5 EV with sRGB output clipped colours. Switching the output to
  `RTv4_Rec2020` reduced the peak error from 116.9 to 4.1 on the same scale.

**Why Folio keeps D65.** Adobe DNG SDK 1.7.1
warns about `AsShotNeutral` when `ColorimetricReference` is 1. It discards the
neutral and uses D50. On eight camera RAWs and four DxO PureRAW 4 derivatives
exported at 1024 px, its mean absolute channel error against the pre-export
render was 8.449 (Display P3, 0–255). Two experimental D50/D65 profiles
reduced this to 0.007 and removed the warning. Decoded RGB samples and
preview pixels stayed identical across the three encodings.

Both trials omitted `AsShotNeutral`. Each colour matrix mapped its own
illuminant to equal RGB, with the same D50 forward matrix for both. The
interpolation in [DNG 1.4, chapter 6](https://www.kronometric.org/phot/processing/DNG/dng_spec_1.4.0.0.pdf#page=79)
then largely cancelled temperature edits. At 5000, 5800 and 6500 K with
tint 10, red minus blue on a grey patch in Folio rose from −29.37 through
−11.01 to −0.03 with D65. With the dual profile it went from −0.09 to
+1.30 and back to −0.03. The SDK showed the same reversal. White balance
edits made before export survived.

Without `AsShotWhiteXY`, Core Image started near 5502 K. Forcing D50 in
Folio fixed the initial colour but left the reversal. Supplying only D65 to
Core Image restored the response in Folio alone. With explicit D50 xy,
RawTherapee 5.13’s dcraw backend showed a mean error of 7.675 even with the
+0.5 EV profile. LibRaw gave 0.016. Neither trial resolved Apple’s gamut
mapping or RawTherapee’s exposure difference. Both prototype readers matched
Folio on nine archived charts and twelve exports recreated with the 0.9.3
writer, including saved white balance edits.

**Resizing linear DNGs.** At a long edge of 1024 px,
a 3:2 picture has a short edge of 682⅔ px. In four DxO PureRAW 4 files,
`CIRAWFilter` left one partly transparent column. Depending on whether the column was
made opaque before or after conversion from linear Rec. 2020 to sRGB, readings
differed by up to 44.4 steps before compression. Even a uniform grey image could
have a dark edge.

`CoreImageRawDecoder.decode` requests the next scale with two integral sides
(multiples of 1 divided by the greatest common divisor of width and height).
For 1024 × 683 it decodes 1026 × 684, extends the edge pixels and resamples
the whole frame before masks, sharpening and crop. Straightening also extends
the edges so a rounded corner stays covered. With the same four exports,
including the edges, the largest difference from the direct render was
0.77 steps or less in Folio and 0.22 or less in RawTherapee with the profile.

For 6001 × 4001 the first exact size would be the original. To limit memory
use, the decoder scale is capped at twice the requested scale after applying
the 1% minimum, allowing at least three pixels on the short side up to native
size. On a fractional frame, exclude partial samples and one more pixel on
each side from the area used for edge extension. The transform still uses
the full oriented frame. Fine detail can change with the sampling grid.

**Sidecars** (`SidecarWriter.run`). Works off `sidecarPending` only while the switch
is on. It merges rating, keywords, flag, develop settings, title, description and
people into the XMP that is already there, and leaves a sidecar it cannot read
untouched.

**People in XMP** (`XMPPeople`). The names are in `Iptc4xmpExt:PersonInImage`, the
faces are regions of the Metadata Working Group (`mwg-rs:Regions`, type `Face`).
Three things are easy to get wrong:

- After MWG 2.0 the regions refer to the picture as stored, before the EXIF
  orientation, centre and size in shares. Folio keeps faces on the upright picture
  from the top left; `ExifOrientation.stored` and `shown` convert. An export is
  upright already and writes with orientation 1.
- Regions are written only while developing keeps the frame
  (`AssetFile.keepsFrame`: no crop, no turn). Otherwise the places from the
  analysis no longer fit, and only the names go along. Existing regions whose
  `AppliedToDimensions` has other proportions (more than 5 %) are neither read nor
  changed.
- What other programs entered stays. In the sidecar Folio remembers in
  `folio:people` which names it wrote; only those and the names the photo carries
  in the catalog are replaced or removed. Without that list a photo imported
  before 0.9.3 would lose another program's faces.

ImageIO writes nested structures only through `CGImageMetadataTagCreate` with
`.structure` (a dictionary of tags) and `.arrayUnordered`, reads paths with a dot
(`mwg-rs:Regions.mwg-rs:RegionList`) and writes language alternatives (`dc:title`)
only through the path `dc:title[x-default]`.

**External developers.** `ExternalSender.plan` resolves files for confirmation, dry runs and execution. Execution plans again to account for disconnected volumes and pending edits. `ExternalSender.send` calls
`/usr/bin/open -a <app> <files>` and records the hand-over.
`ExternalCollector.collect` looks into the result folders, takes only files that
were made after the hand-over and have not changed for 5 seconds, matches each to an
original (`ResultMatcher`), imports it and stacks it on its original. It leaves alone
what is in `editedCopy`.

**Results without a hand-over.** `Importer.addFolder` and `addSelection` end with
`ResultStacker.stack`, which pairs the photos just read with RAWs in the catalog, in
either direction. A result is a file whose TIFF tag `Software` names a RAW developer
that is set up, or DxO PureRAW (`ResultMakers`). Name and capture time alone would also
fit a camera JPEG or an export; Folio's own exports name Folio. In a test file written
with ImageIO, set the camera make too: without it `Software` is missing when the file is
read back. Among RAWs that fit equally well, one in the same folder or the one above wins
(`ResultMatcher.match(…, near:)`). A photo with `derivedFromId` is never touched, so a
stack the user dissolved stays dissolved. `Importer.addFiles`, which the collector uses,
does not stack by itself. `collectAll` runs the stacker over the whole catalog; there it
skips a JPEG with the RAW's exact name in the same folder instead of opening it. With
100,000 made-up photos in the catalog, importing one more JPEG took 0.6 s in all, and
`collect --all` without anything to find 0.9 s (release build, busy Mac).

**Opening with Folio.** `scripts/release.py` declares the supported photo types with the
rank `Alternate`: Folio is offered, and the default app stays the one it was. macOS does
not list apps in temporary folders, so test this with a bundle elsewhere.
`application(_:open:)` hands the files to `AppModel.open`, which opens a catalog or
queues photos in `openedPhotos` until a catalog is open and no import runs. PureRAW uses
the same macOS call as `open -a`. Under `swift run` there is no bundle and so nothing to
open with.

**Image editors.** A developer with `input == .developed` gets no original.
`ExternalSender.send` has `EditedCopyMaker` write each photo through `Exporter` as a
16-bit Display P3 TIFF, import it, stack it (`EditedCopy.record`) and only then opens
the files. There is no hand-over to wait for. A photo that is an edited copy already is
opened as it is, because exporting it again would flatten its layers.
`EditedCopyTracker.refresh` compares size and modification time of every row in
`editedCopy` with the file and has `Importer` read the changed ones again. For these,
`Importer` takes only the picture and its size: what the file says otherwise is what
Folio once wrote into it, or Affinity's file name as a title. A file changed less than
2 seconds ago waits, and one that cannot be read counts as unfinished for a minute.
In the app, `EditedCopyFollower` watches the folders with FSEvents and calls `refresh`
at the start, when a volume is mounted and after changes. It holds App Nap off
(`AppNapPause`) meanwhile: the editor covers Folio's window, macOS throttles covered
apps, and on a busy Mac a saved TIFF had not been read after five minutes; now it takes
four seconds. `PhotoDetail.fileStamp` tells the loupe that the file is another one.

**Image analysis** (`PhotoAnalyzer.run`). Looks at the thumbnail of every photo
without a row in `analysis`: feature vector with Vision, four photos at once. Faces
are looked for on the standard preview where it exists, else on the thumbnail;
each face's crop, a quarter wider on each side, gets a feature print of its own
when it is at least 24 px. A second pass takes the photos analysed before 0.9.0
(`analysis.facesKept` false, `People.pendingFaces`). It needs no original. Cut faces
only out of `PreviewRenderer.facePicture`, which holds the pixels of a 10-bit preview
itself: ImageIO reads past the end of a decoded 10-bit HEIC when a crop reaches its
bottom right corner, and now and then crashes.

## 6. The develop pipeline

`RenderSource` probes the file and decoder capabilities. Only RAW sources
go through `RawDecoding`. Its inputs are the source and the session’s
`DecodeKey`. Add any new decoder input to that key. `CoreImageRawDecoder`
returns the upright linear frame before masks or geometry. Raster smart
previews keep their ImageIO path.

`DevelopPipeline.image` builds a Core Image graph from a `RenderSource` and its
`DevelopSettings`, always in the same order:

1. **Decoding.** A RAW gets white balance, exposure and noise reduction already in
   `CIRAWFilter`. Other files get them afterwards as filters (`adjustRaster`). A
   linear DNG for which the decoder offers no noise reduction
   (`decoderReducesNoise`, for example from DxO PureRAW) gets it as a filter after
   decoding. A DNG with a finished picture (`isRendered`, the ones Folio exported)
   is decoded without Apple's base contrast (`boostAmount` 0) and without its taming
   of strong colours (`isGamutMappingEnabled` off); otherwise a re-imported DNG would
   look different from the edit it came from.
2. **Highlights and shadows.**
3. **One colour table** for whites, blacks, contrast, curves, HSL, vibrance and
   saturation (`ColorGrade`, cached in `CubeCache`). Each mask with its own contrast,
   saturation or curve needs one more. `TableCache` drops the table used longest ago
   once its limit in bytes is reached: 16 tables at the final size.
4. **Local adjustments** (gradients, subject, sky, brush and luminosity masks).
5. **Sharpening.**
6. **Geometry:** quarter turns, straighten, crop.

`RenderOptions` sets the long edge, `draft` for a control that is being moved and
`wholeFrame` for the crop tool. The result has exactly the size
`DevelopPipeline.outputSize` names. The decoder rounds the size of a scaled-down
picture up. Geometry measures the crop from the source size and scale.
Linear DNGs already have the requested frame size after resampling. For
other uncropped images, `finish` trims any extra pixel. Measuring the crop on
the decoded picture once made a 2048 px export 2049 px wide (fixed in 0.9.1).
`RenderEngine.shared` renders (`develop`, `render`;
16 bits with `deep`). `DevelopSession` keeps the decoded picture, so that moving a
control does not decode again. A `RenderSource` is the original or a smart preview
that stands in for it (`isStandIn`). It also knows whether a RAW is a linear DNG
(`isLinearRaw`), whether it holds a finished picture (`isRendered`) and which noise
reduction the decoder offers (`decoderReducesNoise`, `decoderReducesColorNoise`; the
control “Color Noise” appears only where the decoder has it). `PreviewRenderer`
makes the previews of a DNG with a finished picture through the same pipeline
instead of through ImageIO, which would treat it like a camera RAW.

`DevelopSettings` is versioned JSON (`process_version`). Saving leaves out whatever
matches the default, so an untouched photo stores almost nothing.
A missing version selects v1 permanently. Unknown or invalid versions keep
their original JSON. The decoder, session cache key and final graph use
`DevelopSettings.Process`. Export and preview jobs check compatibility before
writing so unsupported edits stay pending and other photos can proceed.

Keep the absence of a version on non-neutral legacy edits until confirmation.
The stored marker participates in equality for undo, while the decoder cache
uses the effective process. A future change to the actual rendering needs its
own preview and migration. Recording v1 only makes an existing choice explicit.

`Edit.adopt` only inserts missing edits on import. User writes check both
the incoming recipe and the stored row in the write transaction. Bulk resets
validate edited rows in chunks before updating. An incompatible recipe or a
damaged stored row remains read-only. Shared preset copies keep the original
text, and saving over an unsupported preset is blocked.

Read stored recipes with `DevelopSettings(storedJSON:)` and persist `.json`.
Each `recipeContainer` compares the object's keys with its own coding keys.
Unknown fields or unfamiliar enum values flag the whole recipe for verbatim
storage. This preserves even numbers that cannot round-trip through Double.
Generic encoding of protected recipes throws to prevent a partial rewrite.

**Sky masks (since 0.11.0).** `DevelopModel.selectSky()`
checks the current source through `PictureWork` before adding a neutral mask.
`SkyMask` decodes the upright frame with neutral settings at up to 1536 px.
Vision screens out likely indoor scenes. Core ML predicts a 384 × 384 mask.
Core Image uses the photo to preserve edges when enlarging the mask.
The catalog and XMP store the settings only.
`SkyMask` and `SubjectMask` each keep up to twelve results in a `MaskCache`, keyed
by path, size and modification time. It searches a picture once even when several
renders ask for it at the same time, and different pictures side by side. Sky
detection has a lock of its own on top and runs serially.
The pipeline feathers the selection before rotation and crop. An absent sky
stays empty even when inverted. A model failure fails the render.

SwiftPM copies the [sky model](https://github.com/xiongzhu666/Sky-Segmentation-and-Post-processing/tree/1f7811b32b64ddc957269defff84bc87a3f0b74f)
and [MIT notice](../Sources/FolioRender/SkyModel/LICENSE.txt) into
`Folio_FolioRender.bundle`. Include that bundle in `Contents/Resources` for
a packaged app or beside a standalone CLI. Folio compiles the model on
first use. Detection needs no network access. To rebuild the model, run
[the conversion script](../scripts/convert-sky-model.py) with Python 3.12
and coremltools 9.0. It downloads the pinned inputs and checks their SHA-256
hashes. Run `swift test --filter 'SkyMaskTests|WindowTests/skySelection'`.

**Luminosity masks.** The selection follows
[Tony Kuyper’s tonal selections](https://goodlight.us/writing/luminositymasks/luminositymasks-5.html).
`DevelopPipeline.finish` measures every mask on the same global grade, before
local edits, sharpening and geometry. In the linear sRGB working space, take
Rec. 709 luminance, clamp it to [0, 1] and apply the sRGB transfer function
to obtain L. At level k, n = 2^(k − 1). Lights = L^n, Darks = (1 − L)^n and
Midtones = (1 − Lights) × (1 − Darks). Invert the final weight if requested.
Use these weights directly for blending. Only the `DevelopSession.frame`
preview converts the weight back to linear grey for display, skips sharpening
and uses the usual geometry. Store `tones` and `level` with the mask, keeping
the preview ID transient. Check with `swift test --filter LuminosityMaskTests`.

**Black & white and selection tools.** In
[`TonalTools.swift`](../Sources/FolioCore/TonalTools.swift), the global
`monochrome` and local `effect.mix` store the same settings. Defaults are
omitted from JSON. The eight color corrections run through the existing
grade before the channel mix. In linear sRGB the channel weights sum to
100%. Strength interpolates from the neutral mix, then brightness applies
an independent gain. Split toning leaves black and white fixed.

Keep two frames before local edits. Luminosity follows the global mix.
Color channels, hue and chroma use the original global grade. Saturation
measures RGB spread in encoded sRGB. Vibrance favors intermediate spread.
Zones use smooth falloff. Range limits have independent positions and a
shared falloff. A spatial selection multiplies the tonal weight. A second
mask can be combined by UUID with the first. Only earlier masks are
eligible, including those with hidden adjustments. The renderer evaluates
the chain once in order. Intersection multiplies weights. Addition takes
the complement of the product of complements. Subtraction multiplies by
the inverse. Difference takes the absolute difference.

`DevelopModel` keeps sampling, overlay and hover state out of the catalog.
Brush tip properties are stored per stroke. Opacity caps a whole stroke,
flow accumulates at evenly spaced dabs and hardness sets the solid radius.
Keep the 2048 px brush raster bound. `RenderEngine.writeMask` writes
single-channel 16-bit coverage with photo geometry. This is separate from
the normal photo exporter. Use `PictureWork.run` from async code.

## 7. Concurrency

These rules came out of bugs, and the code does not show them by itself.

- **Picture work never runs in Swift's task pool.** Decoding, rendering and encoding
  block. From async code they go through `PictureWork.run`, which puts the work on a
  dispatch thread, and never through `Task { }` or `Task.detached`. The reason: the
  system's RAW decoder hands part of a render to a dispatch queue and waits. Once
  RAW renders hold every thread of the task pool, that queue gets no thread any
  more. 28 RAW renders started as tasks never finish; the same 28 through
  `PictureWork` take two seconds.
- **At most 16 pieces of picture work run at once** (`PictureWork.limit`). Dispatch
  has a ceiling too: from about 64 blocked threads on it starts no new ones, and the
  RAW decoder's queue waits forever again. The test suite got there with 70 renders
  at once (`sample` reported “Dispatch Thread Soft Limit: 70 reached”). Whatever is
  over the limit waits in `PictureWork` without holding a thread.
- **`DevelopSession` has a serial queue of its own** for the same reason and is not
  an actor.
- **Rendering never runs on the main thread.**
- **Core Image is asked for pictures with `deferred: false`.** Otherwise it puts a
  large render (about 4000 px and more) off until the picture is drawn, and does it
  again at every draw, on the thread that draws.
- **`AppModel` is `@MainActor` and `@Observable`.** The sidebar and the grid follow
  the database through GRDB's `ValueObservation`, so the interface keeps up while an
  import writes. `CatalogSession` owns the tasks in `CatalogObservations`.
  This service runs the GRDB streams, skips identical results and builds grid
  snapshots off the main actor. `AppModel` connects those results to the window
  and jobs. Sidecar errors go to their own status message.
  Observed queries run again on a reader, never inside a commit. Without a fixed
  region GRDB would run them on the writer. With 100,000 photos an import and every
  rating beside it then waited for the timeline, the menus and the sidebar counts.
  `CatalogObservations.Tracking` names the commits a query follows. `sameTables`
  suits a query that reads the same tables whatever it finds. If its rows decide
  what it reads next, as the rules of smart collections do, it needs `everyCommit`.
  During import the grid observes database changes as signals and keeps only
  the latest one. It waits between reads before running SQL. A new filter,
  a successful queued write or an import state change replaces the reader
  immediately. Refreshing the same query preserves its selection generation.
  Replacing a query cancels the previous task. Callbacks discard cancelled results
  and errors, and the grid also checks the window generation after building its
  snapshot. Ratings, flags and color labels do not wait for that read:
  `LibraryWindow.show` puts them on the snapshot right after their commit and keeps
  them on top of results whose read began earlier. The next read still decides which
  photos the filter lets through. Shutdown waits for all readers, including replaced tasks, only after
  a successful relaunch. Dropping the session also cancels the tasks.
- **Beyond that, the caller decides how much runs at once.** The preview generator,
  making thumbnails again, smart previews and the analysis work in groups of at
  most four, export and developing one photo after another. Only the import reads
  more files at once (below). That keeps the app
  below the limit of `PictureWork`, and the loupe does not wait behind a run in
  the background. `PictureWork.forEach` does this for a list of photos: it reports
  each result as soon as it is there and starts nothing more once cancelled.
  `PictureWork.map` gives back all results in the order of the photos. Use one of
  the two instead of a task group of your own.
- **`PictureWork` has a low priority unless you ask for another.** On a busy Mac
  other programs then crowd the work out for seconds. Pass `qos: .userInitiated`
  where somebody waits for the result, as the loupe, the grid, the import and the
  analysis do; an import waits for a cancelled analysis to end. `PictureWork.runUnlessCancelled`
  skips work whose task was cancelled before its turn came: the grid uses it for the
  thumbnails of cells that were scrolled past.
  The loupe uses `PictureWork.runForLoupe` for standard and full-size images.
  A selection change removes queued requests. The shared gate alternates
  loupe and regular work when both are waiting. Decodes already under way
  finish and the view discards results for an earlier selection.
  The loupe starts reading the standard preview before the photo's details are there,
  and shows it once they say that it is up to date. `PreviewStore.fileNumber` tells
  whether the file is still the one that was read. If not, the loupe reads it again.
  This relies on the order of writes: a new preview is in place before
  `Edit.markRendered` calls the photo rendered.
  `PreviewRenderer.cached` decodes into an IOSurface. Core Animation decodes a HEIC
  that comes straight from ImageIO once more when it commits the layer, which held
  the main thread for 20 to 30 ms with every photo. A picture that stays undrawn is
  damaged, and its preview is made again.
  `PreviewRenderer.thumbnail` does the same for the grid, where the second decode took a
  quarter of the main thread's work when scrolling fast. Ordinary memory instead of an
  IOSurface is no way out: Core Animation copies it, which took 1 GB more after fast
  scrolling.
- **A covered app is slowed down whatever `qos` says.** App Nap lowers the whole process.
  Only work for an image editor holds it off so far (`AppNapPause`); import, previews
  and export behind another window do not.

Import takes batches of 64 through `PictureWork` in two rounds. In the first it reads up
to `PictureWork.readLimit` files at once: ten, or fewer so that four cores stay free, but
never fewer than `backgroundLimit`. JPEGs, and RAWs that embed a JPEG of the full size (CR2
by `EmbeddedPicture`, DNG by `DNGInput.embedsFullSize`), get their thumbnail there. The
others wait for the second round, which decodes at most four at once. Measured on a 14-core
M4 Pro beside the loupe (`ImportSpeedTests`, 29 December 2026):

| Files | 4 at once | 10 at once | Loupe without import, with 4, with 10 |
| --- | --- | --- | --- |
| 494 CR2 and one ARW, external SSD, not in memory | 70 per second | 141 per second | 57 ms (in memory), 55 ms, 67 ms |
| 192 JPEGs of 18 megapixels | 81 | 140 | 38 ms, 39 ms, 39 ms |
| 64 ARW, all decoded ten at once | 16 | 14 | 293 ms, 306 ms, 760 ms |
| 96 HEICs, all decoded ten at once | 12 | 11 | 70 ms, 186 ms, 479 ms |

The last two rows are why decoding keeps its own limit: macOS's decoders use the whole
Mac for a single picture already.

`PreviewRenderer.writeHEIC` atomically publishes thumbnails,
previews and smart previews, and only files that can be decoded: in a trial import
of 69,597 photos macOS's encoder (27.3) once reported success for a thumbnail its own
decoder cannot read. ImageIO gives no error for such a file. It hands out an image of
the right size that draws nothing and whose `dataProvider?.data` is nil, so
`HEICFile.write` looks at that and has the picture encoded again, three times at most.
The export writes its HEIC files through it too. `XMPList` encodes lists for export and
sidecars.

## 8. The app

- **`CatalogSession`** opens the catalog on a worker and owns its trust state and
  shared settings. A restricted catalog uses its own lists until confirmation.
  `AppModel` publishes the session after opening. `LibraryWindow` holds the
  window's filter, query generation and selection. It reconciles imported photos,
  editor replacements and loupe focus against the current grid. A new query
  discards pending selections. `AppModel` refreshes details and nearby previews
  once when the resulting focus changes.
  `GridSnapshot` builds the ID index off the main thread. The grid and model
  share it while order stays unchanged. The loupe observes the focused ID.
  Excluding rejected photos waits for a matching query generation and search string.
- **Jobs.** `CatalogJobs` coordinates the single catalog's background work.
  Import waits for analysis to stop before replacing thumbnails. Output and editor
  jobs can run independently. Progress from a previous run is ignored.
  On quit, cancellable batches stop and maintenance finishes before the final
  saves, sidecars and backup. A failed relaunch reopens the queues.
  Each session orders saves, undo and redo through `CatalogWrites`.
  The import benchmark scopes `InteractionStage.record` to a single command.
  Capture this task-local callback explicitly across GRDB and detached tasks.
  Only the test records times for these stages.
  `LibraryChange` captures prior values for the original IDs in its transaction.
  Undo registers immediately and reads that inverse when its turn arrives.
  Rendering awaits pending saves. Termination also drains follow-up writes. `finishImport` refreshes
  thumbnails after import and external collection and waits for edits before
  starting analysis.
- **Duplicates.** `Duplicates.rejectVerified` compares full SHA-256 digests
  outside the write transaction. Differing captions, settings or people keep
  the group intact. Folio checks membership and metadata again before writing.
- **`AppModel.filter` is the one source** for what the grid shows. The sidebar sets
  the scope (`applyScope`), `FilterBar` and `CaptureTimeline` the rest. The timeline
  is queried without the date range, so that it shows every month.
- **The grid** is an `NSCollectionView` in an `NSViewRepresentable`
  (`ThumbnailGrid`). It stays AppKit; a SwiftUI grid does not keep up with 100,000
  items. In 0.10.0, the filmstrip is a horizontal
  instance of the same view. Both use the same grid snapshot, selection and
  thumbnail cache. `LibraryLayout.swift` and `PhotoInspector.swift` store panel
  visibility in `@AppStorage`. The navigator and histogram follow the focused
  thumbnail. Convert its pixels to RGBA8 before passing them to `Histogram`.
- **Tile size.** `GridTiles` turns the slider's setting and the grid's visible area
  into a tile. The setting (`gridSize`) is a width in points, and the slider's right end
  is stored as `GridTiles.largest`, so the grid still shows 2 × 2 photos after the window
  has changed. Two rows always fit: with square tiles only, the last step in a wide
  window would make the photos smaller again.
- **Window layout.** `LibraryToolbar` is the only header: sidebar switches, the view
  picker, Import and Export. `AppModel.scopeTitle` and `scopeSubtitle` fill the
  title bar. Each view has one bar of its own at the bottom, and `FilterBar` and
  `CaptureTimeline` stand above the grid and the map. `PanelKey` holds the
  `@AppStorage` keys that views and menus share. The filmstrip has two of them, one
  for Grid (off by default) and one for Loupe and Develop. Use `BarButtonStyle` for
  the buttons in these bars and check each bar at 900 × 600 in German.
- **Sidebar rows need ids of their own.** All sections share one list, and every
  catalog table counts from 1. Give each `ForEach` the row's `SidebarSelection` as
  id (`sidebarRow`), or a collection takes the place of the folder with the same
  number. Show counts with `countBadge`, because `badge(_: Int)` groups digits as in
  the Mac's region. Groups of collections nest `DisclosureGroup`s, and which ones are
  folded is stored for each catalog under its path (`collapsedCollectionGroups`).
- **Use `SteadyList` instead of `List`.** SwiftUI lets NSTableView estimate row heights.
  The table reads them in batches of at most 200 neighbouring rows, and after each batch
  it needs the height of the last row to resize itself. If that one is still unknown, the
  table reads it from within the first look-up. macOS 27.3 logs “reentrant operation in
  its NSTableView delegate” and announces an assertion failure for a future version. This
  happens when a list starts with more than 200 rows, for example when the sidebar of a
  large catalog is shown again, and when rows come in at the end and elsewhere at once.
  `SteadyList` starts with an empty last row that is measured before the others come in.
  `ListReentryTests` reads the process's log for the warning. The list takes its rows
  ready made, as `List` does. If it kept the closure and called it later, the view around
  it would miss changes to a `@State` that only the rows read.
- **Dragging in the sidebar** uses `.itemProvider`, which leaves a click to the list,
  and one `CollectionDrop` for each row. `CollectionDrag.item` remembers what was picked
  up, so a row can refuse it while the pointer is still moving. macOS drops a drag whose
  type no app declares: `CollectionDrag.type` stands in the `Info.plist` that
  `release.py` writes, and under `swift run` dragging does nothing. Use “Move To” there,
  or a bundle with that entry. `LibraryChange.collectionPlace` and `groupPlace` undo both.
- **The grid stays mounted behind Loupe, Develop and Map** to keep its position. It is
  hidden from assistive access there; a new view mode must do the same.
- **Panels and viewing in 0.10.0.** `ResizablePanel` stores a preferred size
  in points on release. Constrain it locally for narrow windows. `ClippingWarnings`
  marks display copies in Display P3. Keep the originals and cached previews
  unchanged. Grid and Loupe use `LibraryChange.rotate` for undo, Develop uses
  the same crop transform in its live session. Color labels support smart
  filters and undo. Duplicate verification keeps groups with mismatched colors
  for manual review.
- **Thumbnails in memory.** `ThumbnailLoader` holds the thumbnails shown last,
  under the file path and the photo's `renderStamp`. The stamp changes when
  `EditRenderer` has rendered an edit again. If something else writes a thumbnail
  again under its old name, nothing changes that would let the grid see it. That is
  what `AppModel.thumbnailsChanged` is for: it empties the memory and counts
  `thumbnailGeneration` up, upon which `ThumbnailGrid` reads the thumbnails of the
  visible cells again. “Make Thumbnails Again” (`rebuildThumbnails`) calls it every
  few seconds during the run and at the end.
- **Large tiles** need more than the 320 px of a thumbnail. `ThumbnailItem` looks at its
  own size, shows the thumbnail and then the standard preview, reduced to 640, 1280 or
  2560 px (`GridTiles.pixels`). These lie in a memory of their own, bounded by bytes. If
  the standard preview is missing, `AppModel.makeGridPreview` makes it, few at once and
  only for tiles that stay in view. The filmstrip keeps to thumbnails.
- **Text on tiles** belongs in a `TileLabel`, not in an `NSTextField`. Whenever
  scrolling reaches rows that were not shown before, AppKit redraws every view in the
  document that draws itself, even one that stays in full view (measured on macOS 27.3).
  With 667 tiles that was 2,000 labels for each frame. `TileLabel` fills its layer in
  `updateLayer`, which AppKit leaves alone until the text, color or size changes. A view
  with `draw(_:)` on a tile brings the cost back.
- **Faces in memory.** `FaceCrops` holds the last 300 faces, each drawn into a small
  picture of its own. A crop from `cropping(to:)` alone keeps the whole preview
  alive: 240 faces held 5 GB. Faces of one photo share the decoding of its preview.
- **The loupe** (`LoupeView`) is a magnifying `NSScrollView` that lies over the
  grid; the grid lives on underneath and keeps its position. Its document always has
  the size of the full image, so magnification 1 always means 100 %, whichever
  stage is loaded: thumbnail, standard preview, 1:1 preview.
- **Commands.** The grid and the loupe turn keys, clicks and menu items into a
  `PhotoCommand`, which `AppModel.perform` carries out: in the grid on the
  selection, in the loupe on the photo shown.
- **Menus.** `MenuCommands` builds them. View changes what the window shows, Photo
  acts on the selected photos, Develop on their settings. Menu titles name keys
  without ⌘ in brackets. `ShortcutsSheet` lists all keys.
- **Keys without ⌘** (0 to 5, P, X, U, K, T, ?, Delete) are handled in the views'
  `keyDown` and are deliberately not keyboard shortcuts of menu items. Otherwise the
  menus would swallow digits that someone types into the search field.
- **Sections in Develop.** `DevelopSection` knows which settings belong to a section
  of the panel, the masks of Local Adjustments included. The dot in the heading and
  the arrow, dimmed without a change, use `isEdited`; a click on the arrow calls `reset`.
- **Developing.** `DevelopModel` holds the settings of the photo shown: `change`
  renders a draft while a control is moved, `commit` saves and registers the step
  with the window's `UndoManager`, `apply` does both in one step.
  `DevelopTrack` uses an AppKit double-click recognizer to defer the first
  track click. A reset commits the exact starting value once, bypassing
  drag rounding for camera white balance and mixer weights.
- **Language.** Texts are read when a view is built. `FolioApp` therefore gives the
  window's content `.id(model.language)`; switching the language rebuilds views and
  menus at once.
- **Quitting.** `AppDelegate` waits for `finishForTermination`. It observes running jobs, drains saves and sidecars before the backup, and stops readers only after a successful relaunch.
- **One catalog per run.** The process owns one session, so
  switching starts Folio anew (`CatalogHistory.swift`): `open(catalogAt:)` looks
  at the catalog with `Catalog.check`, which migrates nothing, notes `nextCatalog` and
  quits, and `AppDelegate` starts the new instance before it lets
  the old one go, so a failed start changes nothing. The latest entry of
  `recentCatalogs` in `UserDefaults` is what the next start opens. Only
  `CatalogHistory.Start.create` may make a catalog: at the very first start and for
  `FOLIO_CATALOG`. Everywhere else use `Catalog.open(existing:)`, because
  `Catalog.init` puts an empty catalog wherever none is, also into an empty or foreign
  database. Call `NSApp.terminate` from a task only through the run loop, as
  `AppModel.quit` does: it waits for work on the main actor and would hang. `scripts/release.py` declares
  the `.folio` type; without it, as with `swift run`, the Finder shows a folder.

## 9. Rules

1. **Every text the user sees has both languages in place:**
   `L10n.text("Ordner", en: "Folders")`, German first. This applies to the
   interface, the output of the command line and error descriptions. No bare string
   literal that the user gets to see.
2. **Numbers and dates** are formatted with `L10n.locale`, counts in the app with
   `Texts.number`, `Texts.position` or `Texts.photoCount`.
3. **Identifiers and comments are in English**, and so is the README, because it is
   the page on GitHub. The manuals exist in German and in English (`Handbuch.md` and
   `Manual.md`, `Testhandbuch.md` and `TestManual.md`, `Entwicklerhandbuch.md` and
   `DeveloperGuide.md`); a change goes into both versions in the same commit. The
   changelog and commit messages are in German.
4. **Only a new migration changes the schema.** `v1-core` and all the other existing
   steps stay as they are.
5. **Stored JSON must stay readable.** A new field in `PhotoFilter` is read with
   `decodeIfPresent`, a new field in `DevelopSettings` with `value(_:default:)`.
   Otherwise stored smart collections, develop settings and sidecars stop loading.
6. **Originals are not touched.** No new code moves or writes to an image file, and none
   deletes one or moves it to the Trash. Only `PhotoCopier` copies photos, and it never
   replaces a file. What `LibraryOriginals` deletes are its own temporary files.
7. **Files are made under a temporary name** and renamed: previews, exports,
   sidecars.
8. **Picture work goes through `PictureWork.run`** (section 7).
9. **The grid stays AppKit.**
10. **Tests use Swift Testing**, not XCTest, and keep to the limits in
    section 11.
11. **What the user sees belongs in the manual**, in both languages, and, if it
    changes the project's status, in the README and the changelog.

## 10. Recipes

### Adding a text

```swift
Button(L10n.text("Jetzt sichern", en: "Back Up Now")) { … }
```

Texts that occur in several places live in `Sources/Folio/Texts.swift`. With values
filled in:

```swift
L10n.text("\(count) Fotos exportiert", en: "\(count) photos exported")
```

### A field in the catalog

1. In `Catalog.swift`, append a new step `registerMigration("v23-…")`.
2. Extend the record in `Records.swift` or in the file of the subject.
3. Adjust the read models in `Queries.swift` if the interface shows the field.
4. If the field is to be searchable: add it to the view `assetSearchSource`, create
   a trigger for its table and rebuild the index in the same migration
   (`SearchIndex.rebuild`).
5. If it is to go into the sidecar: add triggers for `sidecarRequest` and extend
   `SidecarWriter` and `Sidecar.content`.
6. Write a test that opens a catalog in the old schema and runs the migration
   (pattern: `existingCatalogsGetTheKeywordTables`).

### A filter

1. Add the property to `PhotoFilter` and read it in `init(from:)` with
   `decodeIfPresent`.
2. Add the condition for the WHERE clause in `appendConditions` and the part in
   `takenApart`; without it the rule editor would drop it. An older Folio skips a key it
   does not know, so add it to `envelopeCount` as well.
3. Decide which layer the filter belongs to. A part of the scope goes into `scope`,
   a part of the filter bar into `narrowsWithinScope`.
4. Add the control in `FilterBar`, a `RuleCriterion` with its control in `RuleEditor`,
   and the words in `ruleSummary`.
5. Tests: the filter itself, its combination with other filters, and that a rule
   stored before the new field existed still loads (pattern:
   `rulesFromBeforeAFilterPartExistedStillLoad`).

### A develop control

1. Add the field to `DevelopSettings`, with a default value, and use
   `value(_:default:)` when reading. When writing, the default value is left out.
   Write the default once, in the property: reading, writing (`unless: standard.…`)
   and the slider's reset value take it from there. Never change a default afterwards.
   Every photo that leaves the field out would change.
2. Build it into `DevelopPipeline` at the place in the order where it belongs. If
   it acts on colour or tone as a whole, it belongs in `ColorGrade` and so in the
   colour table.
3. Add the control in `DevelopPanel`; `change` while dragging, `commit` on release.
   Add the field to its `DevelopSection`, in `isEdited` and in `reset`. A slider of a
   mask is a `MaskEdit.slider`; other changes to a mask go through
   `settings.updateMask(id)`, which does nothing if the mask is gone. Read the crop
   with `cropOrFull`: `crop` stays nil until one is set.
4. Check whether `Edit.paste` and presets should carry the field over (the crop is
   not carried over).
5. Tests in `RenderTests` (the effect on a generated image) and in
   `DevelopSettingsTests` (saving and reading).
6. If the way a stored value is rendered changes, `process_version` goes up.

### A command-line command

Use `CatalogOptions.inspect()` for reads and exports, `open()` for writes to an
existing catalog and `openForImport()` only for imports. Inspection needs the current
schema and the existing package lock. SQLite on macOS can refuse a read-only open
after a checkpoint removed the WAL. Only then does `CatalogLock.openReader` retry
with an immutable URI under an exclusive lock, after checking for journals.

Add an `AsyncParsableCommand` in the relevant domain file and register it in
`FolioCLI.swift`. Use `Asset.resolve` for filename or UUID lookup in the same
transaction. Run `python3 Tests/cli-regression.py` after `swift build`.
`SelectionOptions` chooses the photos (`--search`, `--min-rating`, `--picked`,
`--all`). Output goes through `L10n.text`. The command belongs in the README and
in the manual.

### A command in the app

1. Add a case to `PhotoCommand` and carry it out in `AppModel.perform`. A command
   that runs over many photos in the background (previews, smart previews,
   thumbnails) calls a method of its own on the model instead (`requestPreviews`,
   `requestSmartPreviews`). It takes its photos from `targetsOrAll` and asks first when
   there are many or nothing is selected.
2. Add the menu item in `MenuCommands`. A shortcut with ⌘ can be a menu key equivalent;
   a key without ⌘ belongs in the `keyDown` of the grid and the loupe.
3. Add it to the grid's context menu if it fits there (`makeGridContextMenu`).
4. Add it to the manual, including the table of keyboard shortcuts, and add its key
   to `ShortcutsSheet`.

### Changing the icon and logo

`Branding/make-branding.swift` draws the app icon (`AppIcon.svg`, `Folio.icns`)
and the light and dark logos (`folio-logo-light.svg`, `folio-logo-dark.svg`).
Edit the script and regenerate the artwork together.

```bash
swift Branding/make-branding.swift                 # redraw all branding
swift Branding/make-branding.swift /tmp/branding   # plus PNG previews and the iconset
./scripts/check-branding.sh                       # compare with the committed artwork
./scripts/package-branding.py                     # package the committed artwork and README banner
python3 Tests/branding-regression.py               # test the check and ZIP packaging
```

In 0.10.0, the [branding check](../scripts/check-branding.sh)
runs a copy of the generator in an empty temporary directory and compares the
file names and bytes with `Branding/` in `HEAD`. It also reports local changes
to tracked artwork. For an intentional redesign, review and commit the generator
and its outputs together, then rerun the check. Optional previews stay out of Git.

The [packaging script](../scripts/package-branding.py) reads the nine graphics
in `Branding/`, the README banner and the matching camera preview in `docs/assets/`
directly from one commit (`HEAD`). It writes
`Folio-Branding.zip` in the repository root or in the directory you pass as an
argument. Under `Folio-Branding/` it refreshes eleven files in `Banners`, `Icons`
and `Social`, ignoring staged and unstaged edits. It copies every other entry
from the destination ZIP, including local exports, before replacing the archive.
Use an empty output directory to package only the committed files.

The [regression tests](../Tests/branding-regression.py) run the check with a
small Swift generator in disposable Git repositories. With `core.autocrlf=true`,
the SVG has CRLF line endings in the checkout and LF in the commit. Only the
generated SVG with LF line endings should pass.

- The icon follows Apple's grid: the body is 824 of the 1024 pixels, centred, with
  the continuous corners of macOS icons and the template's shadow.
- Up to 32 pixels the dark tiles are left out, so that the F stays legible.
- The wordmark “Folio” is made of strokes and rings, not of a font, and so looks
  the same everywhere.
- The README uses the same [banner](assets/folio-banner.png) in light and dark
  mode. Replace this PNG directly to change the banner.

In 0.10.0 the generator also draws the [transparent logo](../Branding/folio-logo-transparent.svg)
with lettering that follows the page’s colour scheme, the [seven tiles alone](../Branding/folio-mark.svg)
and the favicon as [SVG](../Branding/favicon.svg) and [ICO](../Branding/favicon.ico)
(16, 32 and 48 px). It also draws an [alternate preview](../Branding/github-social-preview.png).

To match the README banner, upload the [camera preview](assets/github-social-preview-camera.png)
(1280 × 640 PNG) under **Settings → Social preview** on GitHub.
GitHub stores the uploaded image separately, so upload it again after changing the file.

SwiftPM builds no app bundle, so `swift run Folio` shows the generic icon. A bundle
gets the icon through `Contents/Resources/Folio.icns` and the entry
`CFBundleIconFile` with the value `Folio` in its `Info.plist`.

### Retaking the screenshots

The pictures in the manuals are in [assets/screens](assets/screens/README.md), one file
per language. Retake the ones that show something you changed, always in both languages.

1. Use only photographs that may be published. The [list](assets/screens/README.md) names
   the CC0 photos shown so far. Wikimedia Commons refuses more than about ten originals in
   a row; its versions 1920 px wide are large enough. Copy the photos into one folder per
   language with speaking names.
2. Import them into a throwaway catalog named `Folio.folio`, because the title bar shows
   this name. Add ratings, flags, keywords, collections and a group.
3. Start the app with `FOLIO_CATALOG` and `FOLIO_LANGUAGE` and bring it to the front, so
   that the title bar is not dimmed. The English window is 1360 × 860 points. The German
   one is 1440 × 910, because a narrower window folds the filters into one button.
4. Capture the window without its shadow, then convert the picture:

   ```bash
   screencapture -o -w window.png
   cwebp -q 88 window.png -o docs/assets/screens/loupe-en.webp
   ```

   For a dialog, crop the picture to the dialog and a narrow margin. The import window in
   `import-en.webp` belongs to a catalog that has only some of the folders, imported from
   another place, so that it shows new photos and some “Copy verified”.
5. The numbers in `window-en.webp` and `window-de.webp` match the list in section 3 of
   the manual. Change both together.

### The commit in the About dialog

The About dialog (`AboutPanel`) takes version, copyright and license from `AppInfo`,
not from the `Info.plist`, so that they are right under `swift run` too. `AboutInfo`
collects the details and the text that “Copy Details” copies. Leave out everything
personal there: user names, folders, serial numbers.

Before every build of the app, the plugin `BuildCommit` runs
[write-build-commit.sh](../scripts/write-build-commit.sh). It writes the commit into
`BuildCommit.swift` in the build folder, never into the checkout, and only if
something changed, so an unchanged commit compiles nothing again. `isModified` is
true if `Package.swift`, `Package.resolved`, `Plugins` or `Sources` differ from the
commit. `Context.gitInformation` in `Package.swift` is no substitute: SwiftPM caches
the evaluated manifest and would keep naming an old commit.

Without Git, in an unpacked source archive or inside another repository the commit
stays empty. Then the dialog shows the entry `FolioCommit` from the `Info.plist`,
which `release.py` writes, and without that “unknown”.

## 11. Writing tests

How the tests run and what they cover is in the
[Test Manual](TestManual.md#4-automated-tests). For new tests:

- Swift Testing: `import Testing`, `@Suite`, `@Test`, `#expect`.
- Every test works in a temporary folder with a catalog of its own. The importer
  tests make their JPEGs with EXIF themselves.
- Run `./scripts/check-architecture.sh` with full Xcode. The local and PR
  checks run it automatically. SwiftPM supplies the target graph. Xcode’s
  SwiftParser and SwiftSyntax inspect imports and direct calls, including
  trash operations, moving or deleting named source URLs, blocking picture
  work in tasks, required keys in stored settings, literal SwiftUI titles and
  `List` outside `SteadyList`.
  Positive and negative snippets run first. This cannot trace aliases or
  indirect calls. Keep the disk comparisons in `ExclusionTests.swift`.
- No test starts a program. `ExternalSender` gets a `launch` closure of its own.
- Faces are written with `People.keep` and hand-made feature prints
  (`PhotoAnalysis.pack`) instead of running Vision.
- The subject mask is set with `SubjectMask.set(_:for:)` instead of running the
  detection.
- A test that renders does so through `PictureWork.run`. The tests themselves run in
  the task pool, so the same rule applies to them as to the app.
- A test of the app that waits for something does so with `waitUntil`. A time limit is
  there for what never comes and is generous: it counts the time spent queueing behind
  other tests and programs too.
- Tests with real RAW files are in the two `RawSampleTests` and are tied with
  `.enabled(if:)` to files in `assets/RAW`, those with PureRAW DNGs to files in
  `assets/PureRAW…`. They only read the files and check at the end that the folders
  are unchanged. In a git worktree, which has no `assets` folder, `FOLIO_ASSETS`
  sets the folder. Of `assets/RAW` they take the first and the last file of every
  camera, file type and kind of orientation (`RawSamples.files`), every file with
  `FOLIO_ALL_SAMPLES=1` (`RawSamples.allFiles`). A test imports exactly these files,
  never the whole folder. Each of the two files has its own copy of `RawSamples`;
  whoever changes one changes the other too.
- `ScaleTests` (in `FolioCatalogTests`) makes a catalog of made-up photos and times
  what the app reads after every change, filters, search, people, changes to many
  photos and the backup. It runs only with `FOLIO_SCALE` (the number of photos);
  `FOLIO_SCALE_CATALOG` keeps the catalog for the next run, and `FOLIO_SCALE_LIMIT`
  (1000 ms) is the time above which a read after every change fails the test.
  Measure in the release build (`swift test -c release -Xswiftc -enable-testing`):
  the debug build is several times slower where Swift loops, and the values in the
  [Test Manual](TestManual.md#scale-test-with-100000-photos) are release values.
- A test of a migration builds an old catalog with
  `Catalog.migrator.migrate(_:upTo:)` on a `DatabaseQueue` of its own. From
  `v4-search` on, its connection needs `SearchIndex.foldFunction`, or the search
  triggers fail. What the old catalog is to hold, the test writes with SQL or with
  functions that know the old schema: today's may know columns that do not exist
  yet (`CaptionTests`).
- Test names say what is to hold: `aStackNeverHidesAPhotoTheFilterLooksFor`.
- `DocumentationTests` checks the manuals: the German and the English version have
  the same headings in the same order and the same checks, and every link in the
  README, `AGENTS.md` and `docs/` leads to a file and a heading that exist. Whoever
  adds a section adds it in both versions.

`swift test` does not start the app. A change to the interface is looked at in the
running app, with a throwaway catalog.

## 12. Debugging

- **Looking at the catalog:** `sqlite3 <catalog>.folio/catalog.sqlite` reads
  everything. Writing to tables with search triggers fails there on `folio_fold`;
  that is intended.
- **Figures about the catalog:** `folio-cli stats --catalog <path>`.
- **A hang:** record with `sample <process id>` what the threads are waiting for,
  before the process is ended. If threads of the task pool wait for the RAW
  decoder's queue, picture work has gone past `PictureWork`. If the decoder's queue
  (`RawCamera-Provider-Render-Queue`) waits in `dispatch_group_wait` and `sample`
  reports “Dispatch Thread Soft Limit”, too many renders are running at once.
- **A spinner that stays:** if all threads are stuck in `open` on a file on an
  external volume, macOS is probably waiting for the answer to its question about
  access to removable volumes. This was seen with a copy of the app in a bundle of
  its own, not when started from the Terminal; nobody saw the dialog itself. With
  photos on the internal disk it did not happen.
- **Slow at the first control:** the debug build makes a colour table in 0.4 to
  1.4 seconds. Judge speed on the release build.
- **A preview looks wrong:** the file is at `previews/<level>/ab/cd/<UUID>.heic` and
  can be opened directly. Embedded previews differ from camera to camera; see the
  [Test Manual, section 7](TestManual.md#7-a-new-camera-a-new-file-format).

## 13. Making a release

Starting with 0.10.1, every release includes `Folio-X.Y.Z-macOS-arm64.zip` and
`SHA256SUMS`. Use a clean checkout on Apple Silicon with full Xcode and the
GitHub CLI. Keep the release notes outside the checkout.

1. Update the German changelog, `AppInfo.version`, README badge, app and
   checksum links, and both languages of all manuals. If [LICENSE](../LICENSE) changed,
   also update `AppInfo.license` and the summaries in the README and both user manuals.
   Follow the [test checklist](TestManual.md#11-sign-off-before-a-release).
2. With full Xcode selected, run `python3 scripts/release_report.py`. It runs
   `./scripts/check-local.sh` on generated inputs and requires evidence of migration,
   restore, privacy, originals, offline export, rendering and documentation in
   both builds, plus the CLI dry run. It then runs `python3 scripts/release.py build`
   without publishing. Review `.build/release-report.json` for the commit,
   environment, results and gaps. Run private sample and manual checks separately.
   After publication, `python3 scripts/release_report.py --verify vX.Y.Z` from the
   clean tagged commit repeats the tests and checks the published signature,
   notarization, Gatekeeper assessment and checksum instead of building. Each
   run replaces the report, so keep a copy for each stage. For the rehearsal, unzip the
   archive in `.build/distribution/` and test the app with a disposable catalog.
   The script builds the pinned dependencies, embeds the icon, notices and
   Swift resources, signs ad hoc and verifies the extracted app. After every ad hoc build
   macOS may ask again for access to Apple Photos: it knows such an app only by its contents.
3. Merge to `main`, then tag the release commit and publish from that commit.
   Include changes, upgrade advice, test results and limitations in the notes.

   ```bash
   git tag -a vX.Y.Z -m "Folio X.Y.Z"
   git push origin vX.Y.Z
   python3 scripts/release.py publish vX.Y.Z --notes /path/to/notes.md
   ```

4. The script checks the remote tag and stages both assets before publication.
   The **Folio Mac release** workflow checks published releases, including
   those created on GitHub. It has read access only and requires a notarized
   app and matching checksum. For missing assets run
   `python3 scripts/release.py ensure vX.Y.Z` locally from the clean release tag.
   Check the run, download both files and run `shasum -a 256 -c SHA256SUMS`.
   A manual workflow run only builds and verifies the package.
5. Rebuild the [bilingual site](https://github.com/HendrikReh/Folio/tree/gh-pages)
   from this checkout and check both download buttons.
6. Bring the [knowledge base](../knowledge/index.md) up to the release. Compare
   each page with the changes since the commit it cites, point its links and line
   ranges to the release commit and add an entry to its
   [history](../knowledge/log.md). No test checks these pages.

Version numbers follow Semantic Versioning: fixes raise the third number, new
features the second.

### Configure Developer ID once

Install the Developer ID Application certificate with its private key in
the login Keychain. Create an app-specific password for notarization.
Run `python3 scripts/configure_macos.py` from Folio and enter your Apple
Account email and that password. With multiple teams, pass your Team ID
as the first argument. The validated profile `HendrikReh-Notary` stays in
Keychain. Only the Team ID goes into `~/.config/hendrikreh/macos-team-id`.
This one-time setup applies to Folio, Fireshark, NeonDojo and Hopper
Investigations on this Mac. Keep the private key and password off GitHub.

Rehearsals stay ad hoc. Publication and repair require a configured Mac,
a timestamped hardened runtime signature, Apple acceptance and a stapled
ticket. The script extracts the final ZIP, checks it with Gatekeeper and
then computes SHA-256. A failure stops the upload. GitHub only verifies
published downloads. Always use the local publish command so the app
and checksum are present at publication.

## 14. Known gaps

**Reproducing a render.** The v1 chart in `RenderReferenceTests` was
measured on macOS 27.3 (26C62), Apple M4 Pro. The native decoder uses
the installed Core Image camera support. Process numbers do not select
an older macOS decoder. A new sensor profile can affect demosaicing or
white balance even with identical slider values. Recheck camera samples
separately from generated linear DNGs, which bypass sensor demosaicing.

Section 5 describes earlier tests on macOS 27.0.1 and with RawTherapee
5.13, along with reader limits in LibRaw 0.22.2. In particular, check the +0.5 EV baseline and
gamut mapping before attributing a reader difference to a Folio change.
Follow [the comparison procedure](TestManual.md#7-a-new-camera-a-new-file-format)
and retain the old reference when a platform changes.

So that nobody takes them for done:

- Of real RAW files, about 65,000 have been imported and decoded in full with
  `CIRAWFilter` once: CR2 from the Canon EOS-1D X, 5D Mark III, PowerShot G10 and S95,
  ARW from the Sony ILCE-7 and ILCE-7M2, RAF from the Fujifilm X100S. That shows that
  they open, not that their colours are right; only a few have been looked at closely,
  together with four DNGs from DxO PureRAW 4. Not one file from the EOS-1D X Mark II,
  no CR3.
- `OriginalCheck` does not find every kind of damage. It finds overwritten RAW data only in
  lossless JPEG, that is in CR2 and most DNGs; in ARW, RAF, NEF and uncompressed data only
  that the end is missing; in CR3, ORF, RW2, JPEG, HEIC and PNG nothing. In the reduced
  RAWs of a Canon (sRAW, mRAW) and in data with restart markers it does not count but only
  looks for forbidden markers. NEF has not been tried on a real file. The import does not
  look for overwritten data, because it would have to read every file in full.
- The Duplicates view goes by size, first and last megabyte (`PartialHash`) and does not
  tell verified groups from others; its header speaks of possible duplicates. In one of
  about 4,300 groups of a real library one copy was damaged in between. `rejectVerified`
  compares the whole files and leaves such a group alone; whoever deletes files by hand
  does not have that check.
- Smart previews are HEIC and not the linear DNG that the specification names.
  `LinearDNG` could write them by now; nobody has switched them over.
- DNG exports contain the developed 16-bit picture. Values above white are
  clipped. Keep the camera RAW for the sensor data. Colour and brightness
  depend on the reader and processing profile. Lightroom and Adobe Camera Raw
  are untested.
- Copying on import has been tried with FAT32 and exFAT disk images, not with a real card
  in a reader, a card pulled out halfway or a network drive.
- The import from Apple Photos has been tried with two JPEGs from a real library. A RAW and
  JPEG pair, a Live Photo and a download from iCloud have not been confirmed with one.
- No AI noise reduction.
- The face suggestions compare Vision's generic image feature print
  (`VNGenerateImageFeaturePrintRequest`) of each face crop, not a face model. On
  495 RAW samples two people on the same photo often scored more alike than
  burst shots of one person; the rule that nobody is twice on one photo catches
  only part of that. Faces are found on the standard preview, or on the thumbnail
  where there is none, which misses small faces.
- The threshold for “similar” (`defaultMinimumSimilarity`, 0.7) comes from a few
  dozen photos, not from a large library.
- Face regions go into sidecars and exports only for photos without crop or turn.
  Whether Lightroom, digiKam and other programs read Folio's regions has not been
  tried. A sidecar that changes after the import is not read again as long as the
  photo is unchanged.
- Of the image editors only Affinity 3.2.3 has been tried. A copy saved under another
  name or renamed in the Finder is not followed.
- Keywords move with “Move To” in the context menu, not by dragging. Photos cannot be
  dragged onto a collection.
- Thumbnails that version 0.6.0 wrote squeezed for Sony ARW are not replaced by
  Folio on its own. The user has to run “Make Thumbnails Again” or
  `folio-cli thumbnails`; nothing recognises a squeezed thumbnail.
- The same goes for Canon portraits that 0.7.0 or older imported lying on their
  side. Anyone who has already turned such a photo in the crop tool now sees that
  turn on top; Folio does not take it back.
- The orientation from the camera data has not been checked on any file from the
  EOS-1D X Mark II, and `CameraOrientation` does not read CR3.
- “Make Thumbnails Again” does not remember which photos it skipped because their
  volume was missing. Run the command again later.
- Nor does Folio replace the 160 px thumbnails that 0.12.0 or older kept of JPEGs, mostly
  4:3 pictures, which look soft in the grid. `ImageReader.thumbnail` now decodes such a
  picture itself, and “Make Thumbnails Again” takes the same path.
- A RAW looks the same in grid and loupe, but Develop can differ from both: where a file
  embeds a JPEG of the full size, they show that one and Develop shows the RAW data. In one
  CR2 the mean brightness was 117 against 98.
- For cameras that embed a JPEG of between 2048 px and the full size, the loupe took that one
  up to 0.13.0. “Make Thumbnails Again” leaves such standard previews in the cache; emptying
  it in the settings removes them. No such camera has been tried.
- Importing RAWs with a small embedded picture takes about three times as long since they are
  decoded: 18 files from Sony and Fujifilm came in at 9 per second instead of 28, on a busy
  M4 Pro from the internal disk.
- macOS's encoder wrote one of about 70,000 thumbnails as a HEIC that nobody can decode.
  `HEICFile` checks new files ([section 7](#7-concurrency)), but Folio does not look for
  such pictures from 0.12.0 or older. “Make Thumbnails Again” replaces them.
- Import decodes RAWs other than CR2 and DNG four at a time even if they embed a JPEG of
  the full size, as a Nikon's NEF may: `EmbeddedPicture` cannot tell. How many files at
  once suit the loupe has only been measured on a 14-core M4 Pro, and not with the real
  library below: it was imported with four at once.
- The catalog is measured with 100,000 made-up photos (`ScaleTests`) and with a real
  library of about 70,000 photos on an external SSD. There an M4 Pro imported 58 photos
  per second, made 16 standard previews and analysed about 96; the grid took 0.1 s.
  Not tried at that size: smart previews, export, network volumes and slower Macs. In
  the app, the filter menus and the timeline have not been looked at with it.
