# Folio – Test Manual

*Deutsch: [Testhandbuch](Testhandbuch.md)*

For everyone who checks Folio: before a release, after a change or with a new
camera. This manual describes how to set up a safe test environment, what the
automated tests cover and what has to be checked by hand. It applies to
version 0.13.0.

How Folio is used is in the [Manual](Manual.md). How the code is laid out is in the
[Developer Guide](DeveloperGuide.md).

## Contents

1. [Three rules](#1-three-rules)
2. [Setting up a test environment](#2-setting-up-a-test-environment)
3. [Test photos](#3-test-photos)
4. [Automated tests](#4-automated-tests)
5. [What the automated tests do not check](#5-what-the-automated-tests-do-not-check)
6. [Manual check plan](#6-manual-check-plan)
7. [A new camera, a new file format](#7-a-new-camera-a-new-file-format)
8. [Measuring speed](#8-measuring-speed)
9. [When Folio hangs](#9-when-folio-hangs)
10. [Reporting a bug](#10-reporting-a-bug)
11. [Sign-off before a release](#11-sign-off-before-a-release)

## 1. Three rules

1. **Never test with the real catalog.** The real catalog lives in
   `~/Pictures/Folio/Folio.folio`. Every test runs with a catalog of its own that
   can be thrown away afterwards (section 2).
2. **Never test with the only originals.** Folio does not change, move or delete
   originals, but a test is there to find out whether that is true. So work with
   copies. Folio also writes sidecars next to the originals once the switch is on.
3. **Write down what was not checked.** A test report also names the checks that
   were left out. A function that was not checked does not count as working.

## 2. Setting up a test environment

You need macOS 15 or later on Apple Silicon and Xcode 16 or later.

```bash
swift build -c release
```

If the build reports that it cannot find Xcode, `xcode-select` points to the
command line tools instead of Xcode. Then set the path before every command:

```bash
export DEVELOPER_DIR="/Applications/Xcode.app/Contents/Developer"
```

**Starting the app with a test catalog.** The environment variable `FOLIO_CATALOG`
sets the catalog for this start, `FOLIO_LANGUAGE` the language (`de` or `en`).
Folio creates the catalog if it does not exist.

```bash
FOLIO_CATALOG=~/Desktop/Test.folio FOLIO_LANGUAGE=de swift run -c release Folio
```

**Command line with a test catalog.** Every `folio-cli` command takes `--catalog`:

```bash
swift run -c release folio-cli import --catalog ~/Desktop/Test.folio ~/Desktop/TestPhotos
swift run -c release folio-cli stats --catalog ~/Desktop/Test.folio
```

**Cleaning up.** The test catalog is deleted as a whole; it is a folder that looks
like a file in the Finder.

Keep in mind:

- The app's settings (language, preview limits, backup schedule, export settings)
  are not kept in the catalog but in the macOS user defaults. They apply to every
  catalog, the real one too. Whoever changes them for a test sets them back
  afterwards.
- The catalog itself, on the other hand, holds the sidecar switch and the image
  analysis switch. In a new test catalog they are in their initial state.
- Presets and external developers are shared by all catalogs, but a catalog named by
  `FOLIO_CATALOG` uses only its own. To test sharing, also set `FOLIO_SHARED` to a
  file of your own, for example `FOLIO_SHARED=~/Desktop/Shared.sqlite`.
- Photos on an external volume: when Folio starts from the Terminal, it has the
  Terminal's permissions. A copy of the app built on its own does not. With such a
  copy the loading spinner in the develop view stayed, because every access to a
  file on the volume waited, probably for the answer to macOS's question about
  access to removable volumes. Photos on the internal disk are better for tests.

## 3. Test photos

A usable set of test photos lies in a folder of its own on the internal disk and
contains:

| What | What for |
| --- | --- |
| JPEGs with capture data, some with the place where they were taken | Import, filters, timeline, map |
| RAW files from your own cameras | Developing, previews, aspect ratio |
| Portrait and landscape | Orientation in grid, loupe and export |
| One file twice, under two names | Duplicates |
| A photo with an XMP file next to it (keywords, rating) | Reading sidecars |
| A subfolder | Recursive import, folders in the sidebar |
| Photos with and without faces | The “People” filter |
| A series of similar photos | “Show Similar Photos” |

**RAW samples for the automated tests** lie in `assets/RAW` in the project folder,
DNGs from DxO PureRAW in `assets/PureRAW4` (one folder per version, whose name
begins with `PureRAW`). The `assets` folder is ignored by git; the repository holds
no camera originals. The tests only read the files. A git worktree has no `assets` folder
of its own; there the environment variable `FOLIO_ASSETS` points to the one in the
project folder:

```bash
FOLIO_ASSETS="/path/to/the/project/folder/assets" swift test --filter RawSample
```

`assets/RAW` may hold hundreds of files. Running every test over every one of them
would take hours, so the tests take a selection: of every camera, file type and
way the file tells which side is up (in the orientation tag, only in the camera's
data, not at all because it was taken level), the first and the last by name. They
take every file with `FOLIO_ALL_SAMPLES=1`, for instance after a new camera was
added:

```bash
FOLIO_ALL_SAMPLES=1 swift test --filter RawSample
```

State of the checks with real RAW files:

| Camera | Format | Checked |
| --- | --- | --- |
| Canon EOS-1D X | CR2 | Yes |
| Canon EOS 5D Mark III | CR2 | Yes |
| Sony ILCE-7M2 | ARW | Yes |
| Canon PowerShot G10 and S95 | CR2 | Imported and decoded once, colours not looked at |
| Sony ILCE-7 | ARW | Imported and decoded once, colours not looked at |
| Fujifilm X100S | RAF | Imported and decoded once, colours not looked at |
| Canon EOS-1D X Mark II | CR2 | No |
| Cameras with CR3 | CR3 | No |
| DxO PureRAW 4 (from the three CR2 and the ARW above) | linear DNG | Yes |

## 4. Automated tests

On a pull request, open **Checks → macOS checks with generated fixtures**
to see the first failing command. This run covers documentation and the CLI
as well as the Debug and Release suites. Camera files and opt-in load tests
need separate local runs.

Run `./scripts/check-local.sh` before pushing. It
first [checks the branding](DeveloperGuide.md#changing-the-icon-and-logo)
against the committed files. It tests the check itself in temporary Git
repositories with converted line endings, changed artwork and missing or extra
outputs. The ZIP tests check that repeated builds use the committed graphics
and banner, produce identical bytes and keep local exports. They also check
that a failed build leaves the archive intact. Tests in temporary Git
repositories also check [the commit the About dialog names](DeveloperGuide.md#the-commit-in-the-about-dialog).
The script then builds Folio,
runs the debug tests, checks the CLI with Python 3 and runs the release tests.
To run individual checks, use these commands.

```bash
./scripts/check-branding.sh                                             # regenerate and compare in a temporary folder
python3 Tests/branding-regression.py                                    # test the branding check and ZIP packaging
python3 Tests/build-commit-regression.py                                # test the commit written into the app
swift test                                                               # all debug tests
swift test --filter FolioImportTests                                     # one test target
swift build
python3 Tests/cli-regression.py .build/debug/folio-cli
swift test --filter ImporterTests/importsJPEGsWithMetadataAndThumbnails  # one test
swift test --filter RawSample                                            # only the RAW tests
swift test --filter "LinearDNG|LosslessJPEG|PureRaw|ImporterTests/dng"   # writing and reading DNG
```

At the end every test target reports a line “Test run with … tests … passed”. With
RAW samples in `assets/RAW` and PureRAW DNGs in `assets/PureRAW4`, 722 of the 734
tests run by default. One needs a private RAW reference (section 7). Five of the others are scale tests that need `FOLIO_SCALE`, one
measures the import with `FOLIO_IMPORT_FIXTURE`, and four measure the grid
query, grid display, loupe and Develop with `FOLIO_INTERACTION_FIXTURE`,
and one measures the image cache with `FOLIO_CACHE_PROFILE=1` ([section 8](#8-measuring-speed)). Without samples the suite skips another 26
tests that read real files.

| Test target | Tests | What is checked |
| --- | --- | --- |
| `FolioCoreTests` | 64 | EXIF date, EXIF orientation of regions (all eight, checked against ImageIO), file formats, where previews are stored and clearing them, develop settings (saving, the stored text of every field, defaults left out, reading older versions, crop, changing one mask, brush strokes and the way from the picture shown back onto the photo), language, looking up each volume once, the limit for picture work at the same time, version number in the changelog, README, badge and documents, copyright and license as in `LICENSE`, German and English versions of the manuals with the same structure, every link in the documents leads to a file and a heading that exist |
| `FolioCatalogTests` | 202 | Schema and migrations, making and opening catalogs, refusing damaged and foreign ones, where an original lives, selections longer than one statement takes, filters, timeline, collections and smart collections, rules with all, any or none of their conditions, rules an older version cannot read, groups of collections (what they show, moving without a cycle, taking a move back, deleting, catalogs from before), keywords and their hierarchy (paths, moving without a cycle, deleting, merging, sidecar list), people (naming, filter, search, analysing again keeps names, suggestions, “not this person”, nobody twice on one photo, taking people over from a file), title and description (cleaning, search, mixed selection, import fills only what is empty), the sidecar list for text and named faces, also after migrating an old catalog, full-text search, also by the keywords above a photo's own, duplicates, damaged files, stacks, external developers, the way back from an edited copy to the RAW, the list of previews, backups and restoring, also while a program is starting, presets and external developers shared by all catalogs, map and similarity; comparing many prints at once; with `FOLIO_SCALE`: a scale test with a made-up catalog |
| `FolioRenderTests` | 104 | Sky detection, inversion, crop and mask TIFF, when a picture is searched again for a subject or sky, every develop control on generated pictures, curve and colour table, which colour tables are kept, crop and rotation, exactly the long edge asked for also with a crop, masks, the brush also on a turned and cropped picture; writing DNG: lossless JPEG compression bit for bit, TIFF directories, colour matrices, a cube of strong colours that comes back unchanged, metadata, noise reduction for linear DNGs; orientation of Canon RAWs from rebuilt camera data, damaged data too; finding originals that are cut off or overwritten, with foreign blocks of every kind, plain areas that are no damage, and directories that point anywhere; with RAW samples: decoding, the camera's white balance, full resolution, many renders at the same time; with PureRAW DNGs: linear DNG, upright, noise reduction, the way through a DNG of Folio's own and back |
| `FolioImportTests` | 226 | Counting errors and keeping their first messages, import with metadata and thumbnails (JPEG with every extension, PNG, a 160 px EXIF thumbnail that is too small, also when the picture cannot be decoded), importing again, reading and writing sidecars, also while a program is starting, Lightroom's keyword hierarchy too, title, description and people with face regions on the picture as stored (turned portrait, other programs' people and regions stay, untouched too where Folio changes nothing in them, regions for a picture of another shape stay untouched, cropped photo without regions), title, description and people from the file itself (XMP and IPTC), export with title, description, keywords and people in every format and without people, older export settings, previews and their limits, writing a thumbnail again that cannot be decoded, also when the grid shows it, making thumbnails again (wrong thumbnail, missing volume, developed photo), developing through to the preview, a RAW as bright in the grid as in the loupe (not if it is cut off), a DNG that asks for more exposure than macOS gives it, export to every format and back into the catalog, exporting a HEIC again that cannot be decoded, PNG with 16 bits, DNG export with keywords and rating, smart previews, external developers, stacking results on their RAW in either order and for older photos, finding imported files again, TIFFs for an image editor and what it saves into them, excluding rejected photos without touching their files, leaving them out on the next import and bringing them back, looking through a folder before the import without changing the catalog, naming files that are cut off, how many files at once are read and decoded, checking originals for damage and taking the mark back once they are whole, image analysis; with RAW samples: import, damage in copies of them, aspect ratio, replacing a squeezed thumbnail, Canon portraits lying on their side upright in every view and in an old catalog, export as DNG too; with PureRAW DNGs: import, previews, matching to the original, stacking on it at import |
| `FolioTests` | 138 | Error counts in the summaries of all runs in both languages, what export, smart previews and thumbnails say while they run, at the end and when cancelled, commands without a selection, empty sky selection, import panel settings, selected photos and folders, the import preview with its ticks for photos and folders, filter changes and excluding rejected photos, grid, filmstrip, histogram and loupe, the size of the grid's tiles up to four photos in any window and the sharper pictures in large ones, scrolling that redraws no text on tiles staying in view, Undo, XMP jobs, narrow windows, the window title, every sidebar row leading to its own photos, long lists that open and grow without a warning from AppKit, the hidden grid staying out of reach for VoiceOver, counts in both languages, resetting a develop section, the sliders of every kind of mask, drawing gradients and painting, reimported thumbnails and rapid ratings during import, thumbnails of cells scrolled past, following the catalog, face pictures, faces and guesses only in the loupe, presets and external developers kept in the shared list, opening a photo in an image editor and following its saves in loupe and develop view, the rule editor of smart collections, dragging collections and groups in the sidebar and the entry in `Info.plist` it needs, going on to the next photo after a key, photos opened with Folio before and after the catalog is open, which catalog Folio starts with, switching catalogs, the details in the About dialog in both languages, copying them, a build without a known commit |

**Manual guarantees.** Follow the ID to the manual and the claim to its test.
The same ID appears in the test log. Generated fixtures exercise the stated
behavior. The interactive steps in section 6 still need a manual check.

| Check | Automated guarantee |
| --- | --- |
| [IMP-12](Manual.md#2-first-steps) | [Copying leaves the originals intact](../Tests/FolioImportTests/CopyTests.swift) |
| [VOR-4](Manual.md#12-previews-and-working-without-the-volume) | [Offline export uses a smart preview](../Tests/FolioImportTests/ExportTests.swift) |
| [BAK-6](Manual.md#14-backups-and-restoring) | [Restore archives the latest committed change](../Tests/FolioCatalogTests/BackupTests.swift) |
| [EXP-20](Manual.md#11-exporting) | [Private exports omit identifying metadata](../Tests/FolioImportTests/ExportTests.swift) |
| [CLI-12](Manual.md#17-command-line) | [Dry runs leave the catalog and photos intact](../Tests/cli-regression.py) |
| [BAK-7](Manual.md#1-the-essentials-first) | [Backup precedes migration](../Tests/FolioCatalogTests/BackupTests.swift) |

**DNG regressions.** Run
`swift test --filter ImporterTests/dng` without any camera files. The tests
expand charts from `Tests/Fixtures/DNG` and check malformed ratings, 8-bit
rejection with 16-bit controls, missing strips or tiles, late directories,
TIFF suffixes, tiny sizes with rotation, UTC offsets, metadata opt-out,
original names and the XMP wrapper with and without other metadata. They
check the IPTC field type, byte order and all four padding lengths using a
UTF-8 keyword. They also run `folio-cli` against a temporary catalog to
check partial, total and offline failures.

`swift test --filter ImporterTests/dngFloatingPoint` checks that the importer
skips Float16 Deflate with missing Predictor or Predictor 1 and Float24/32,
even with intact previews or TIFF suffixes. It also checks that replacing
cataloged originals with these files produces no export. Uncompressed Float16
and Deflate with Predictor 3 must render the expected grey levels and export.

`swift test --filter LinearDNGTests` checks the tile grid, JPEG dimensions
and edges of narrow pictures, plus a small panorama with and without EXIF.
The import tests use red thumbnails to distinguish the two images at 102,399
and 102,400 bytes even when their dimensions agree. They also cover missing
tile data, catalog repair with and without a crop, and re-export.

For tiny DNGs, the render tests check the primary dimensions, default crop
and every pixel of a generated chart. Cases include 1 × 1, a 15 × 257 strip
across a tile boundary and both orientations at 21 and 22 px. The import
tests crop and turn the 32 × 22 fixture, reimport each exported DNG and
check the catalog dimensions and the size and corner colours of the 16-bit
TIFF exported from it.

In 0.10.0, `swift test --filter LinearDNGTests/whiteBalance` checks the
D65 starting point, the rise in red minus blue at each temperature in EXP-18
and the effect of tint and reset. `swift test --filter ImporterTests/dngWhiteBalance`
saves a 5000 K edit with tint 35 on the older grey panorama in a temporary
catalog and compares the reopened DNG with the direct render.

`swift test --filter LinearDNGResizeTests` generates grey and coloured DNGs.
It checks all four edges at exact and fractional scales, tiny and panoramic
sizes, crops, quarter turns, straightening, sharpening and local adjustments.
It also checks the limit on the intermediate decode. With PureRAW samples,
`swift test --filter PureRawSampleTests` includes the corners and edges when
comparing the edited 1200 and 1024 px renders with the reopened DNGs.

The tests work in temporary folders only:

- Every test creates its own catalog and makes its JPEGs itself.
- No code calls the macOS Trash; a test makes sure of that.
- The tests for external developers start no program.
- The test of the subject mask sets the mask by hand instead of running the
  detection.

A test that hangs instead of failing is a finding, see
[section 9](#9-when-folio-hangs).

## 5. What the automated tests do not check

- **The user interface as a whole.** `swift test` does not start the app. Grid,
  loupe, develop view, menus, keyboard shortcuts and settings have to be checked
  by hand.
- **The map.** It needs MapKit and an internet connection.
- **The file dialogs** of macOS: selecting photos and folders, export folder, backup folder, the
  app for external developers.
- **A real external developer** such as DxO PureRAW.
- **Finding the subject** on real photos, finding faces and how good the
  suggestions for people are. The tests hand faces and features over by hand. On 40
  RAW samples the analysis found faces on 38 photos; two people on one photo
  looked up to 87 % alike to it.
- **Painting with the brush.** What is checked is that strokes work where they lie,
  also on a turned and cropped picture, not the mouse.
- **Large libraries of real files.** The tests work with a handful of photos. The
  scale test measures the catalog with 100,000 made-up photos (section 8); import,
  previews and analysis of 100,000 real RAWs are not measured.
- **Cameras and formats** with no file in `assets/RAW`.
- **Other readers of Folio DNGs.** The Swift tests use Apple's decoder. Check
  other applications separately (EXP-8, EXP-13 to EXP-15 and EXP-17).
- **Other programs with Folio's face regions.** The tests read them back with
  ImageIO and check the placement against ImageIO. Whether Lightroom or digiKam
  show the regions at the same place has to be checked by hand (SID-7).

## 6. Manual check plan

Every check says what to do and what must be seen. The id at the front (such as
`IMP-2`) goes into the test report. Everything runs with a test catalog and test
photos as described in sections 2 and 3.

### Import

| No. | Steps | Expected |
| --- | --- | --- |
| IMP-1 | Add a folder with **+ Import** or ⇧⌘I and confirm the preview with Return | Photos appear in the grid while the import is still running; the status line counts along and at the end names the number of new photos |
| IMP-2 | Add the same folder once more | No photo comes in twice; all are skipped as unchanged |
| IMP-3 | Interrupt the import (quit Folio), start again, add the folder once more | The import goes on; at the end all photos are there |
| IMP-4 | Import a photo with an XMP file next to it | Keywords and rating from the XMP file are on the photo |
| IMP-5 | Compare the originals before and after the import (size, modification date) | Unchanged |
| IMP-6 | Look at portrait and landscape photos | Thumbnails stand upright and are not squeezed |
| IMP-7 | Import a portrait CR2 that was taken with automatic image rotation switched off (among the RAW samples 45497 and 01347), and the PureRAW DNG made of it; look at it in the grid, the loupe, at 100 % and in the develop view, then export it as JPEG | Upright everywhere and in the export, the same picture without a jump when the view changes |
| IMP-8 | Open **Add Photos or Folders** with ⇧⌘I. Select one JPEG, then use ⌘ to select a PNG and a CR2 together. Leave another photo unselected. | All three files are selectable and import with thumbnails. The unselected photo stays out. |
| IMP-9 | Add a folder with subfolders, a photo already in the catalog and a damaged file. Untick one subfolder, select three photos and untick them with X, then add the rest | The preview counts along and marks “In the catalog” and “Cannot be read”. A subfolder in part has a dash in the checkbox of the folder above. Only the ticked photos come in |
| IMP-10 | Add a folder on an external drive with more than 10,000 photos, RAWs of several cameras among them, scroll quickly through the preview, then cancel | The number found counts up, scrolling stays smooth and thumbnails follow. After Cancel the catalog has no new photo and no new folder |
| IMP-11 | Add a folder. In the preview click a suggested keyword, type `, Places > Scotland` right after it, select a photo and press X, then click into the keyword field and press Return | What is typed goes after the picked keyword and changes no tick; X unticks the photo and does not end up in the field. Return adds the ticked photos, and each has both keywords besides its own, Scotland under Places |
| IMP-12 | Insert a memory card with RAW and JPEG pairs, one photo locked in the camera, and click **+ Import**. Select the card's `DCIM` folder, choose a folder of the test library as the destination and copy. Compare card and copies (size, date, checksum), then import the card once more | **Copy** is chosen already. The copies lie in folders by day, pairs side by side, the locked photo can be changed in the copy, and nothing on the card has changed. The second time all are marked “In the catalog” and none is ticked |
| IMP-13 | Copy a card with several hundred photos and click **Cancel** halfway; then pull the card out during another run; then copy to a drive that is almost full | Every time the photos copied so far are in the catalog, the message says why the import ended, and no `.partial` file is left. Importing the card again copies only the rest |
| IMP-14 | Copy a folder with a RAW and JPEG pair and **Rename** ticked. Put together `{date}_Test_{seq}` with **Insert**, start at 5 with three digits, save the pattern and copy. Import a second folder into the same destination with the saved pattern, then change the pattern, save it under the same name and delete it | The line below the pattern shows the name the first photo then has. The pair has one number, and the second folder goes on after the highest. An unknown placeholder such as `{rating}` is reported and blocks **Copy**. The menu shows the changed pattern once, and it is gone after deleting |
| IMP-15 | In a packaged Folio, choose **File › Copy from Apple Photos …** and allow access. Pick a photo edited there, a RAW and JPEG pair, a Live Photo, a GIF and one that is only in iCloud, and copy them. Pick the same again. Then take the access away in System Settings and choose the command once more | macOS asks once. The edited photo comes without the edit, the pair with both files, the Live Photo without its video; the GIF counts as not loaded. The second time all are marked “In the catalog”. Apple Photos is unchanged, and no `Folio-Originals-…` folder is left in `$TMPDIR`. Without access a message names the setting |
| IMP-16 | Keep only the beginning of the **copy** of a RAW (`head -c 5000000 Photo.CR2 > Short.CR2`), add its folder | The photo appears with a thumbnail. Activity says “1 damaged” and, when opened, gives the file name and the size that is missing |
| IMP-17 | Rename an archive copy from IMP-12 in Finder and select the card for copying again | The photo is ticked again. Unchanged copies are recognised and the card stays untouched. Check “Copy missing” and “Copy verified”, then tick a verified copy manually. |

### Finding

| No. | Steps | Expected |
| --- | --- | --- |
| FIN-1 | Type part of a file name into the search field (⌘F) | Matches in the middle of a word too |
| FIN-2 | Two terms, then one with a minus in front | Both must occur; the minus excludes |
| FIN-3 | Search for `agypten` when a folder or keyword is called “Ägypten” | It is found |
| FIN-4 | Combine the menus Camera, Lens, Rating, Flag | All filters apply together; “Reset” clears them, the folder stays selected |
| FIN-5 | Click a month in the timeline, then drag a range | The grid shows only that time; the timeline goes on showing all months |
| FIN-6 | Type digits into the search field | The digits land in the field and give no stars |
| FIN-7 | Search for a word from a photo's title, then one from its description | The photo is found both times |
| FIN-8 | Tag a photo with “Places > Iceland”, search for `places`; rename “Places” and search for the new name, then for `places` | Found by the first two searches, not by the last |

### Viewing

| No. | Steps | Expected |
| --- | --- | --- |
| SIC-1 | Open a photo with E, Return or a double-click | The loupe shows the photo fitted, blurred at first, then sharp |
| SIC-2 | Space, Z or a click | Switches to 100 %; “Loading 100 % …” shows briefly at the bottom, after that the picture is sharp |
| SIC-3 | Arrow keys | Next and previous photo |
| SIC-4 | 1 to 5, 0, P, X, U in the grid with several photos and in the loupe | In the grid for all selected photos, in the loupe for the photo shown |
| SIC-5 | G or Esc | Back in the grid at the same place |
| SIC-6 | In the loupe press T, enter a title and two lines of description, ⌘ and Return | The title is in the info bar, the description appears when the pointer rests on it; the speech bubble opens the sheet again with both texts |
| SIC-7 | Select two photos with different titles, T, change only the description, save | The title field shows “Mixed”; afterwards each photo has its own title and both have the new description |
| SIC-8 | In the grid drag the slider at bottom right slowly to its right end, then make the window smaller, larger and narrow, and show the filmstrip | The photos get larger with every step, never smaller. At the end exactly four fill the grid and still do at any window size; they are sharp after a moment |
| SIC-9 | Import RAWs from a Sony or Fujifilm, go from the grid to the loupe and to 100 % | The photo is equally bright everywhere |

### Organising

| No. | Steps | Expected |
| --- | --- | --- |
| ORD-1 | Create a collection, add photos, take one out with the Delete key | The photo stays in the catalog |
| ORD-2 | Set filters, “File › New Smart Collection …” | The filters are there as conditions. The collection shows what matches them, also after new imports |
| ORD-3 | K: assign keywords, several separated by commas | The keywords are in the sidebar with a count |
| ORD-4 | Rename a keyword to a name that exists already | The two are merged |
| ORD-5 | Stack photos with ⌘G, press S, ⇧⌘G | One place in the grid with a count; S opens and closes the stack; ⇧⌘G dissolves it |
| ORD-6 | Filter for something that only a photo inside a stack matches | The photo is shown |
| ORD-7 | K, type “Places > Iceland” | In the sidebar “Iceland” stands below “Places”; “Places” shows the photo and counts it |
| ORD-8 | Context menu of a keyword › “Move To” › another one, then “Top Level” | It moves with its sub-keywords; it cannot be moved below itself or one of its own sub-keywords |
| ORD-9 | Delete a keyword that has sub-keywords | The sub-keywords then stand one level higher |
| ORD-10 | Sidecars on, tag a photo with “Places > Iceland”, look at the XMP file | `dc:subject` holds “Places” and “Iceland”, `lr:hierarchicalSubject` “Places\|Iceland” |
| ORD-11 | “Edit Smart Collection …”: a color condition with red and blue, one with exactly 3 stars; switch between all, at least one and none | The number at the bottom follows each change; after “Save” the grid shows these photos at once |
| ORD-12 | Choose “Keyword” for a condition and no keyword | “A condition has no value yet.”; “Save” is dimmed |
| ORD-13 | Filter for “Unflagged”, open the first photo in the loupe, turn on Caps Lock, press P, X and U in turn | Each key goes on to the next photo, also where the photo leaves the view |
| ORD-14 | Caps Lock off, “Photo › Auto Advance” on, press 3 in the grid; then select several photos and press 4 | The next photo is selected; with several the selection stays |
| ORD-15 | Create two groups with **+**, one inside the other by its context menu, and a collection and a smart collection in them; click the outer group | It shows the photos of both and counts a photo that is in both once; the filter bar narrows it |
| ORD-16 | Context menu of a collection and of a group › “Move To”; then delete the outer group | A group cannot go into itself or one inside it. After the question the group is gone, what was in it stands one level higher |
| ORD-17 | Fold a group, restart Folio, then open another catalog | The group is still folded; the groups of the other catalog are open |
| ORD-18 | In the finished app, not under `swift run`: drag a collection onto a group, onto a collection in another group and onto the heading “Collections”; drag a group onto one inside it; press ⌘Z several times | A frame shows the place while dragging. The collection goes into the group, next to the collection, to the top; the group stays where it is. ⌘Z takes back one move at a time |

### Cleaning up

Only with copies of the photos, see [rule 2](#1-three-rules).

| No. | Steps | Expected |
| --- | --- | --- |
| AUF-1 | Reject photos with X, choose “Rejected” | Exactly these photos |
| AUF-2 | “Exclude … from the Catalog …”, confirm the question | The photos are gone from the catalog; their files and XMP files are where they were, with the same size and date; the macOS Trash is unchanged |
| AUF-3 | As AUF-2, but first hide some of them with the filter bar | Only the photos shown leave the catalog |
| AUF-4 | Reject surplus copies with identical content and edits | One stays with keywords, collections and the best rating |
| AUF-5 | Search, clear and switch folders rapidly in Rejected | Excluding waits for current results. Photos unflagged after confirmation stay |
| AUF-6 | Compare same-sized files with different middle bytes and copies with distinct captions, people or edits | The header speaks of possible duplicates. Groups are kept for review in Activity |
| AUF-7 | After AUF-2 add the folder again and cancel, then choose “File › Add Excluded Photos Again …” | The preview marks the photos as “Excluded”, without a tick, also after “All”; afterwards they are back, without the ratings and keywords given only in Folio |
| AUF-8 | After IMP-16 choose “Damaged Files” in the sidebar. Then copy the whole photo to the name of the shortened file and choose “Check Again” | Exactly this photo; the photo details name the damage under “Condition”. Afterwards the list is empty, and after a change to “All Photos” the entry is gone from the sidebar |
| AUF-9 | “Photo › Check Originals for Damage” without a selection, cancel on the way, then once more to the end | Activity counts along. Loupe and grid stay responsive. At the end it says how many were checked, are damaged and cannot be checked |

### Developing

| No. | Steps | Expected |
| --- | --- | --- |
| ENT-1 | Open a RAW with D | Picture and histogram appear; for a RAW the white balance shows the camera's values, not 6,500 and 0 |
| ENT-2 | Drag Exposure, Temperature, Shadows | The picture follows at once; the histogram follows |
| ENT-3 | Adjust Sharpening and Radius. Double-click the Sharpening track, press ⌘Z, then double-click the Radius handle. Change Temperature and Tint, double-click the Temperature value, then use “As Shot”. | Sharpening returns to 0 with Radius unchanged. One Undo restores the previous sharpening. Radius resets to 1. Temperature resets independently of Tint. “As Shot” restores both. |
| ENT-4 | Curve: set a point, drag it, drag it out of the field | The picture follows; the point disappears |
| ENT-5 | HSL: saturation of one colour to −100 | Only this colour turns grey |
| ENT-6 | R: drag the frame, choose an aspect ratio, straighten, “Rotate Left”, “Done” | The crop applies; a portrait lying on its side stands upright afterwards |
| ENT-7 | Add the local adjustment “Subject”, change the saturation, “Invert” | First the subject changes, then the background |
| ENT-8 | Hold M or `\` down | The photo as it came |
| ENT-9 | ⌘Z several times, ⇧⌘Z | Every step is undone and redone |
| ENT-10 | “Copy”, another photo, “Paste” | The settings are carried over, the crop is not |
| ENT-11 | Back to the grid | Shortly afterwards the thumbnail shows the developed picture and carries the mark ◐ |
| ENT-12 | “Save as Preset …”, apply it to another photo | The settings are carried over |
| ENT-13 | “Reset Develop Settings” | Photo and thumbnail are again as taken |
| ENT-14 | Local adjustments › “Brush”, paint over the picture, change exposure | Only the painted area changes; the circle follows the mouse and shows the size |
| ENT-15 | Paint over part of it with Option held down, then [ and ], then ⌘Z | Paint disappears under the brush; the size changes; ⌘Z takes back exactly one stroke |
| ENT-16 | After painting, R: change the crop and turn, “Done” | The painted spot stays on the same part of the subject |
| ENT-17 | In Local Adjustments add a Luminosity Mask. Compare Lights, Darks and Midtones from 1 to 5. Try Invert. | The grey preview isolates brighter or darker tones as the level rises. Midtones widen. Invert swaps white and black. |
| ENT-18 | Lower Exposure. Choose Mask, then export a TIFF. Reopen the photo. | The slider returns to the photo. The TIFF shows the adjusted photo even during preview. Reopening retains the mask settings with preview off. |
| ENT-19 | Black & White, B&W, compare Orange and Blue. Save a mix, Shuffle, reload it. | Colors separate differently. Neutral patches hold their brightness. The bookmark restores the mix alone. |
| ENT-20 | Use Hue and the eyedropper on a monochrome photo. Select Overlay, then Use Source Color. | The color source is visible during sampling. The overlay marks the hue. Only the selection regains its color. |
| ENT-21 | Paint with low flow and 50% opacity. Shift-click, then restrict by Lights and intersect with a gradient. | Each stroke has a ceiling. Repeated strokes build up. The straight segment follows both restrictions. |
| ENT-22 | Hover over blend modes. Leave without clicking. Save Mask as TIFF after a turn and crop. | The previous blend returns. The TIFF has one 16-bit gray channel and follows the crop. |
| ENT-23 | Open a landscape with a tree line. Choose Local Adjustments › Select Sky. Try Feather, Exposure and Invert. Paste the settings onto a second landscape, then try Select Sky indoors. | The magenta overlay follows the skyline before any adjustment. The selection follows the new horizon on paste. When no sky is detected, Folio reports it and adds no mask. |
| ENT-24 | With the same `FOLIO_SHARED` file for every start: save a preset in a first catalog, quit, start with a second one. Delete the preset there, quit, start with the first | The second catalog offers the preset. Back in the first it is gone |
| ENT-25 | In a disposable catalog open an older non-neutral edit without a version. Choose Record Version 1…, cancel, then confirm and undo. | Cancel leaves the recipe alone. Confirm adds only the version. Undo restores the missing number. The image stays the same throughout. |
| ENT-26 | Import a copy with a future process version or unknown mask field in its sidecar. Try Develop and export together with a supported photo. | Develop shows a read-only notice. Export reports the incompatible photo and writes the supported one. The unsupported recipe is intact. |

### External developers

| No. | Steps | Expected |
| --- | --- | --- |
| EXT-1 | Settings › External Developers | An installed DxO PureRAW is listed and gets the original; an installed Affinity is listed and gets the developed photo as a TIFF |
| EXT-2 | “Photo › Edit In” for a RAW | The program opens the original |
| EXT-3 | Let the program write its result | Folio collects it by itself, stacks it with the original and puts it on top |
| EXT-4 | “Photo › Edit In” for the result | The original is handed over, not the result |
| EXT-5 | With the same `FOLIO_SHARED` file for every start: add an app and change its result folder in a first catalog, quit, start with a second one. Remove the app there, quit, start with the first | The second catalog lists the app with that folder. Back in the first it is gone |
| EXT-6 | Develop a photo clearly (e.g. turn it), then “Photo › Edit In › Affinity” | `…-Edit.tif` opens in Affinity as developed; in Folio it lies on top of the stack and stays selected |
| EXT-7 | In Affinity add an adjustment layer, File › Save, “Save with layers”. Leave Folio behind Affinity's window meanwhile | A few seconds after the save Folio shows the new picture in grid and loupe; rating, keywords and title are unchanged |
| EXT-8 | Quit Folio, change and save the TIFF in Affinity, start Folio | The new picture is there shortly after the start |
| EXT-9 | “Photo › Edit In › Affinity” for the `…-Edit.tif` | The same file opens with its layers; no second copy |
| EXT-10 | “Photo › Edit In” with a RAW developer for the `…-Edit.tif` | The RAW is handed over Check the same original appears once with `external send --dry-run`. |
| EXT-11 | Import the RAWs, give one a rating, a color label and a title. In PureRAW process some of them, “Export to application”, “Select software”, choose Folio (a packaged app, not `swift run`) | Folio shows the results in their folder, each on top of its RAW and the last ones selected. A result has the rating, color label and title its RAW had |
| EXT-12 | Quit Folio and repeat EXT-11 with other photos | Folio starts, opens the last catalog and then shows the results |
| EXT-13 | Repeat EXT-11 while a photo is open in Develop | The develop view stays; the results are in the catalog and stacked |
| EXT-14 | Import a folder of PureRAW results first, their RAWs afterwards | After the second import every result lies on top of its RAW |
| EXT-15 | Dissolve one of these stacks, then “Photo › Find Older Results” | The note counts what was found; the dissolved stack stays dissolved |
| EXT-16 | In the Finder “Open With” for a JPEG and a CR2 | Folio is offered but is not the default app |

### Map, similar photos, people

| No. | Steps | Expected |
| --- | --- | --- |
| KAR-1 | Press M | A map with marks for the photos that match the filter and have a place where they were taken |
| KAR-2 | Zoom in, click a mark | Marks split up; the click shows exactly as many photos in the grid as the mark names; the filter bar shows “Place” |
| KAR-3 | Switch image analysis on (Settings › General) | The status line shows “Analysing photos: … of …”; the filter bar now has “People” |
| KAR-4 | “People”: with faces, without faces | Agrees with the photos; small faces in wide shots can be missing |
| KAR-5 | “Show Similar Photos” for a photo of a series | The series comes first |
| KAR-6 | Image analysis on, a photo with faces in the loupe | The faces stand above the info bar from left to right; the button with the person symbol hides and shows them |
| KAR-7 | Click a face, type a name, Return | The name stands below the face; “People” in the sidebar lists it with 1 photo; the search field finds the photo by the name |
| KAR-8 | Look at the same person on further photos | Where they look alike enough, “Name?” stands there with ✓ and ✗; ✓ names, ✗ stops asking about this face |
| KAR-9 | The person's context menu › “Review Suggestions …” | Faces without a name, the most alike first, none from a photo on which the person is named already; ✓ and ✗ take it off the list |
| KAR-10 | Rename the person to another one's name, then delete it | Both become one person; after deleting, the faces have no name, the photos stay |
| KAR-11 | Import a photo into a test catalog whose file or sidecar names people with face regions from another program, image analysis on | The loupe shows the people named, at the right place, for a portrait too |

### Export

| No. | Steps | Expected |
| --- | --- | --- |
| EXP-1 | ⇧⌘E, JPEG, long edge 2048 | Files of this size, developed as in Folio, upright |
| EXP-2 | TIFF | 16 bits |
| EXP-3 | Export twice into the same folder | Nothing is overwritten; the second file is called `…-2.jpg` |
| EXP-4 | “Include the location” off | The file holds no place (check with “Get Info” in the Finder or in the inspector in Preview) |
| EXP-5 | Name template `{date}_{name}` and a watermark | Name and text are right |
| EXP-6 | ⇧⌘E, DNG, original size, a developed RAW | The colour profile is hidden; below the format it says what a DNG holds; the file `….dng` is written |
| EXP-7 | Import the DNG from EXP-6 into a test catalog and look at it in the loupe next to the original | The same colours and brightness as the developed photo, upright, camera and capture time are right |
| EXP-8 | Compare the DNG from EXP-6 with a matching TIFF in Preview and any other available readers. Record the version and processing profile. | The picture opens upright. Compare saturated colours in the full image and the thumbnail separately. Apple's default RAW rendering can mute them even when the embedded JPEG matches the TIFF. |
| EXP-9 | Export a photo with a title, a description and a named person as JPEG, once with and once without “Include people”; import both files into a new test catalog | Title and description come along both times; the person only from the first file, with the face at the same place |
| EXP-10 | Export a RAW to DNG with metadata, re-import and export again. Repeat with metadata off and the name template `{seq}`. Inspect `OriginalRawFileName` in ExifTool. | Both metadata-enabled exports name the camera file. The numbered file has no source name, EXIF, GPS or XMP. |
| EXP-11 | Use `folio-cli export` with `--long-edge 32` on a large RAW with distinct corners. Then export a selection that includes an unreachable photo without a smart preview. | The small image keeps all four corners. The mixed batch writes the available images, prints a summary and exits with status 1. |
| EXP-12 | Export a photo with a rating and the keyword “Küste & Meer” as a DNG with metadata. Run `exiftool -validate -a -warning -error -XMP:Rating -XMP:Subject -IPTC:Keywords photo.dng` and re-import the file. | ExifTool reports `OK` and shows the rating and the same keyword in XMP and IPTC. Folio reads both the rating and the keyword. |
| EXP-13 | Export a photo with midtones and saturated colours as DNG and 16-bit TIFF with the same settings. In RawTherapee 5.13 compare Neutral with Neutral plus the [Folio profile](../profiles/rawtherapee/Folio-Neutral-Plus-0.5.pp3). | Neutral is about 0.5 EV darker. The corrected midtones match the reference TIFF in a colour-managed viewer. The output profile is `RTv4_Rec2020`. |
| EXP-14 | Reduce a 3:2 PureRAW DNG to 1023, 1024 and 1025 px. Repeat at 1024 px with a crop against the edge, a quarter turn and a local adjustment. Compare the reopened DNG with a 16-bit TIFF using the same settings. Check the corners at high zoom in Folio and in RawTherapee with the profile from EXP-13. | The long edge matches the requested size. The uncropped short edges are 682, 683 and 683 px respectively. There is no dark strip or uncovered corner. The local adjustment stays on its subject. |
| EXP-15 | Export a detailed portrait at 213 × 320 px and a uniform panorama at 320 × 58 px as DNG. Check both with `exiftool -validate -a -warning -error`, LibRaw and RawTherapee using EXP-13. Reopen and re-export in Folio. | ExifTool reports `OK`. The portrait has 128 × 256 tiles and no shifted rows. The panorama occupies at least 100 KiB and stays 320 × 58 throughout. |
| EXP-16 | Open an older catalog showing a 320 × 58 DNG as 256 × 46. Connect the original, select the photo and choose “Photo › Previews › Make Thumbnails Again”. | The catalog now shows 320 × 58. Existing edits remain, the original is unchanged and the loupe shows the full image. |
| EXP-17 | Export a chart as DNG at 32 × 21 and 32 × 22 px. Repeat with width and height swapped. Reimport each DNG into Folio and export it as a 16-bit sRGB TIFF at original size. Check the DNGs with LibRaw 0.22.2 and both formats with RawTherapee 5.13. Use Neutral without the EXP-13 profile for TIFF. | Folio keeps all four sizes. Both external readers reject the two DNGs with a 21 px side and open the two with a 22 px side. RawTherapee opens all four TIFFs at the requested size with matching corners. |
| EXP-18 | Reopen a Folio DNG with a grey patch. Set tint to 10 and increase temperature from 5000 through 5400, 5800 and 6100 to 6500 K. Choose “As Shot”, then change tint, export as DNG and reopen. | The grey warms at each step. “As Shot” restores the initial colours. The reopened export shows the tint once. |
| EXP-19 | ⇧⌘E, PNG. Switch “Color depth” between 8 and 16 bits and export a developed photo with each. Choose another format, then PNG again. | The setting shows only for PNG and is remembered. `sips -g bitsPerSample *.png` gives 8 and 16; both files look alike and the 16-bit file is several times as large. |
| EXP-20 | Enable “Share privately” with a custom name and watermark. Cancel the folder picker, then the sheet. Repeat and confirm, restart and switch it off. | Cancelling keeps the previous choices. Confirmation saves private sharing. Files start at 0001 with no watermark or source metadata. Switching off restores the custom name and watermark. |

For EXP-13, run these commands from the repository root.
Set `dir` to the absolute path of a fresh folder containing the Folio export
`input.dng`. Omit `-d` and `-s` so RawTherapee starts from neutral settings
without applying a default profile or a sidecar.

```bash
rawtherapee-cli -o "$dir/neutral.tif" -t -b16 -c "$dir/input.dng"
rawtherapee-cli -o "$dir/corrected.tif" \
  -p "$PWD/profiles/rawtherapee/Folio-Neutral-Plus-0.5.pp3" \
  -t -b16 -c "$dir/input.dng"
```

For a numerical check, use a chart with sRGB grey 136 and white 255. Convert
both TIFFs to sRGB before sampling the centres of the patches. Neutral gave
about 116 and 219. With the profile we measured 136 and 255.

### Previews and working without the volume

For these checks the test photos lie on an external volume or a USB stick.

| No. | Steps | Expected |
| --- | --- | --- |
| VOR-1 | “Photo › Previews › Make Standard Previews” | The status line counts; the settings show the disk space used |
| VOR-2 | Eject the volume | The photos stay in the grid; searching, rating and assigning keywords work |
| VOR-3 | Open a photo in the loupe | Shows the largest preview there is |
| VOR-4 | Beforehand: “Make Smart Previews”. Without the volume: develop and export | Both work; the develop view shows “Smart Preview” at the bottom; the export is at most 2560 px |
| VOR-5 | Develop without the volume and without a smart preview | The message “Original Not Available” with the hint about the volume and the smart preview |
| VOR-6 | Connect the volume again under another name or at another port | Folio finds the photos again |
| VOR-7 | Select one photo, “Photo › Previews › Make Thumbnails Again” | No confirmation; the status line reports “Thumbnail made again for 1 photo”; the original has the same size and modification date as before |
| VOR-8 | Quit Folio, replace the thumbnail of a photo in `<catalog>.folio/previews/thumb/…` with another HEIC picture, start Folio. Select no photo, “Make Thumbnails Again” | The confirmation names the number of photos shown; afterwards the grid shows the right picture again without a restart |
| VOR-9 | Select a developed photo, “Make Thumbnails Again” | The thumbnail still shows the developed picture and the mark ◐ |
| VOR-10 | Eject the volume, “Make Thumbnails Again” for photos on it | The status line reports them as skipped; the thumbnails stay as they are |
| VOR-11 | With the volume connected, open a photo that was never developed and has no full-size preview in the loupe, go to 100 %, back to the grid, eject the volume, open the photo again and go to 100 % | After the first time the full-size preview lies in `<catalog>.folio/previews/full/`; the second time the picture is sharp at 100 % without the volume too |

### Sidecars

| No. | Steps | Expected |
| --- | --- | --- |
| SID-1 | Switch off, rate a photo | No XMP file is written |
| SID-2 | Switch on, rate a photo, assign keywords, develop it | `Name.xmp` next to a RAW, `Name.jpg.xmp` next to a JPEG |
| SID-3 | An XMP file from another program is there already | Its entries are kept |
| SID-4 | Reimport into a new catalog | Rating, flag, keywords, edits and captions return. People need compatible regions |
| SID-5 | Compare the image file before and after SID-2 | Unchanged |
| SID-6 | Switch on, give a photo a title and a description and name a face, look at the XMP file | `dc:title`, `dc:description`, `Iptc4xmpExt:PersonInImage` with the name and `mwg-rs:Regions` with a region of type `Face`; for a cropped photo only the name |
| SID-7 | Open the folder from SID-6 in Lightroom or digiKam, if installed | Title, description and person appear; the face region lies on the face, for a portrait too |
| SID-8 | During export repair an unreadable sidecar, retry and remount a volume | Export still offers Cancel. After retry the file contains the latest title |

### Backups

| No. | Steps | Expected |
| --- | --- | --- |
| BAK-1 | Settings › Safekeeping › “Back Up Now” | A backup is in the list |
| BAK-2 | Search for a word, add a folder, then “Check Catalog” | Reports a sound catalog |
| BAK-3 | Rate photos, then “Restore …” the older backup | Folio quits; after the start the new ratings are missing; the previous catalog lies as a file with the backups Also undo a later crop by restoring. Check the grid offline with and without a smart preview. |
| BAK-4 | Schedule “Every time Folio quits”, quit Folio | A new backup has been written; older ones beyond the number set are gone |
| BAK-5 | Use a shared folder with two catalogs and an unrelated SQLite file, keeping one backup each | Both latest backups and the unrelated file remain |
| BAK-6 | Repeat BAK-3 and inspect the archived database separately | The archive contains the latest committed rating. A non-Folio database is refused |
| BAK-7 | Open a copy of an older populated test catalog. Inspect its backup read-only. | The backup contains the old schema and data. The upgraded catalog still contains the data. |

### Catalogs

Start without `FOLIO_CATALOG`, but only with a copy of the app that has a bundle
identifier of its own. Otherwise the list of recent catalogs is the real one.

| No. | Steps | Expected |
| --- | --- | --- |
| KAT-1 | “File › New Catalog …”, choose a name and a place | Folio starts again with an empty catalog; the title bar names it Open a copy. Check restricted mode and confirm trust before enabling XMP. |
| KAT-2 | “File › Recent Catalogs”, choose the first one | Folio starts again and shows its photos |
| KAT-3 | Quit, rename the open catalog in the Finder, start | “Catalog … Not Found”; no new catalog has been made. After renaming it back, “Try Again” opens it |
| KAT-4 | Double-click another catalog in the Finder, once with Folio quit and once with it running | Folio opens that catalog each time |
| KAT-5 | Start an export of many photos, open the File menu | The catalog commands are disabled until the export is done Repeat with TIFF creation, collection, XMP and backup. Quit during copying and verify completed files remain. |
| KAT-6 | Make a folder `Broken.folio` holding a text file named `catalog.sqlite`, open it with “File › Open Catalog …” | Folio reports that it is damaged or not a Folio catalog. The open catalog stays open, and “Recent Catalogs” does not list the other |

### Language

| No. | Steps | Expected |
| --- | --- | --- |
| SPR-1 | In the settings, switch the language to “English” and back to “Deutsch” | Window and menus change at once, without a restart |
| SPR-2 | Look through all views in both languages | No text stays in the other language; numbers and dates follow the language |
| SPR-3 | `FOLIO_LANGUAGE=en folio-cli stats` | English output |
| SPR-4 | “Folio › About Folio” (“Folio › Über Folio” in German) in both languages | Centred, readable in light and dark mode. Name, description, version, commit, build, macOS, Mac, catalog schema, copyright and license. “Copy Details” puts version to catalog schema on the clipboard as text. A value can be selected. The commit matches `git rev-parse HEAD` at build time, with “modified since” after a build with uncommitted changes and “unknown” without Git |
| UI-1 | At 900 pt window width set long camera and lens names, dates and all filters in both languages | Search, Filters and Reset remain reachable. D selects Develop |
| UI-2 | With Full Keyboard Access and VoiceOver change months, curve points and crop | Controls announce names and values. Every step works without the mouse |
| UI-3 | Select photos, press ⌘N and open Settings. Paste, change filter, undo and redo | One library window remains. Only the original targets change |
| UI-4 | In Grid, select the last photo in a folder. Fold Folders, resize to 900 × 600, open Loupe and click the filmstrip. Return to Grid, show the filmstrip there, toggle both panels and restart | Folder stays active. The grid and filmstrip follow the same photo. The histogram updates. Section and panel visibility survive restart |
| UI-5 | Drag both sidebars and the filmstrip. Reopen, shrink and enlarge the window | Preferred sizes return. The strip stays one row |
| UI-6 | Rotate a cropped selection with the arrows and with ⌘[ and ⌘] (⌘Ö and ⌘Ä on a German keyboard), undo, filter by color, zoom, fit and switch loupe background | Crop follows the turn. Undo restores each photo. Color is independent of flags. Background preserves zoom |
| UI-7 | Switch on each histogram warning. Edit Curve, HSL and Sharpening from Before and export | Blue and red warnings stay on screen. The edited picture updates. Export has no warning marks |
| UI-8 | Choose a folder, then set a rating filter and a search | The title bar names the folder and shows “n of m photos”. The filter that is set and the search field stand out in color. Narrow the window: the button reads “Filters (1)” and its list opens downwards |
| UI-9 | At 900 × 600 open Grid, Loupe, Develop and Map in both languages | The view switch stays in place. No button or star is cut off or overlaps. Map shows the filter bar |
| UI-10 | Hide the filmstrip in Loupe, open Grid and Develop, then use View › Filmstrip in each | Loupe and Develop share one switch, Grid has its own and starts without the strip |
| UI-11 | In Develop, change Exposure and Vibrance and add two masks. Reset Tone with the arrow in its heading and press ⌘Z. Do the same with Local Adjustments, folded | Every heading has an arrow, dimmed where nothing has changed. The three changed sections show a dot. Only the chosen section is reset; Local Adjustments loses both masks. ⌘Z restores it each time |
| UI-12 | Press ? in Grid and Loupe, then type ? in the search field | The list of shortcuts opens and closes with Done or Esc. In the search field the character is typed |
| UI-13 | Select several photos in Grid and look at the photo details | The heading gives their number and says which changes apply to all of them |
| UI-14 | In a new catalog, import two folders, create two collections and click each entry of the sidebar. Restart and click them again | Every folder and collection keeps its name, symbol and count and shows its own photos |
| UI-15 | With VoiceOver, go through Loupe, Develop and Map | VoiceOver reads the picture's controls and the filmstrip, not the photos of the grid behind them |

The menus “File”, “Edit”, “View” and “Window” (“Ablage”, “Bearbeiten”,
“Darstellung”, “Fenster” in German) come from macOS. They follow the language of the system, not Folio's; that
is not a bug.

### Command line

| No. | Steps | Expected |
| --- | --- | --- |
| CLI-1 | `import`, then `stats` | The numbers fit the folder |
| CLI-2 | `previews --level full` | Standard and 1:1 previews for all photos |
| CLI-3 | `export --to <folder> --all --long-edge 2000` | As many files as photos |
| CLI-4 | `backup create`, `backup list`, `backup verify` | The backup is in the list, the check passes |
| CLI-5 | `analyze`, then `similar <file name>` | A list of similar photos with a percentage |
| CLI-6 | `sidecars status`, `on`, `write --all`, `off` | Switch and files follow |
| CLI-7 | `thumbnails --all`; then call it without a selection | Counts along and says how many thumbnails are new; without a selection the command asks for `--search`, `--min-rating`, `--picked` or `--all` |
| CLI-8 | `caption <file name> --title "Test"`, then `caption <file name>`, then `caption <file name> --title ""` | The title is set, shown and removed again (“–”) |
| CLI-9 | Try `caption` and `people name` on a filename in two folders | Both paths and UUIDs appear, with nonzero exit. Only an explicit UUID changes one photo |
| CLI-10 | After IMP-16 `check --all --quick`, then `check --all`, then `stats` | Both name the shortened file and return status 1. `stats` counts it under “Damaged files” |
| CLI-11 | Pass a missing catalog path via `--catalog` to `stats` and to `export --all --to <folder>` | Both commands fail and leave the catalog path absent. |
| CLI-12 | Run `external send --dry-run` for a RAW developer and an image editor. Disconnect one photo and repeat. | The plan lists sources and missing photos. The catalog and photos stay unchanged and no TIFF is created. |

## 7. A new camera, a new file format

Every camera embeds its preview differently and writes the picture's orientation
differently. Before importing a large library from a new camera:

1. Copy a few files into a test folder: portrait and landscape, bright and dark
   subjects.
2. Import them and look at the thumbnails: upright, not squeezed, not blurred, as bright as
   in the loupe.
3. Run `folio-cli previews --level full` and go to 100 % in the loupe: sharp into
   the corners, no border.
4. In the develop view, check that the white balance shows the camera's values and
   that the picture matches the camera's.
5. Export once and check size and orientation.
6. If the files are fine, put some of them into `assets/RAW`, portrait and
   landscape. The RAW tests take two files of every camera and orientation, every
   file with `FOLIO_ALL_SAMPLES=1`. DNGs from a new version of DxO PureRAW go into a folder of
   their own, `assets/PureRAW<version>`.

**Render references.** Run `swift test --filter RenderReferenceTests`.
The v1 chart checks six sRGB patches in a linear DNG and in three edits
of a PNG. Each test reports the system, peak and mean absolute differences
in 8-bit channel values. Allow four levels for conversion and rounding,
as in the other render tests. Differences beyond that fail on any platform.

For a private camera comparison, use the same `FOLIO_ASSETS` sample set
on both runs. Set `FOLIO_RAW_REFERENCE` to an absolute path for a new local
JSON file outside the repository. Set `FOLIO_RECORD_REFERENCE=1` for the
first run only, then unset it and repeat the command. Recording refuses
to replace a file. The reference contains input checksums, system details,
dimensions and a 4 × 4 sRGB grid per 600 px render. Keep it private.
A different input set requires a separate recording. The same four-level
limit detects shifts at those points, not differences elsewhere.

**After a system or decoder change.** Keep the input set, recipes,
output profile, dimensions and reader settings fixed. Record the commit,
macOS build, GPU, camera and reader version with the differences. Compare
the old and new commits on the same Mac first. Then run one commit on
both systems. A shift between commits on one system points to a code
change. A shift with the same commit needs a platform investigation.
If only the external DNG looks different, compare a TIFF and the neutral
reader profile from section 5 of the Developer Guide. Keep the old
measurements until the cause is understood. Repeat ENT-25 and ENT-26.

Known peculiarities:

- Sony ARW embeds a preview of 1920 × 1080, squeezed from the 3:2 picture. Since
  version 0.6.1 Folio discards it and decodes the picture itself. Some embed 1616 × 1080
  in the right shape instead. The camera brightens it, so after 0.13.0 Folio no longer
  uses that one either. Fujifilm's 1920 × 1280 is the same case.
- Canon CR2 embeds a JPEG of the full size, which Folio takes for the thumbnail and
  the preview.
- DxO PureRAW writes linear DNGs with a JPEG of the full size. Apple's decoder
  offers no noise reduction for them; Folio uses a filter of its own for it.
- With automatic image rotation switched off, Canon writes “upright” into every
  file, portraits too. Programs that read only this tag, Apple's for example, show
  such photos lying on their side. For CR2 files and DNGs made of them, Folio also
  reads the orientation from the camera data. This has been checked on an
  EOS-1D X and a 5D Mark III. No file from an EOS-1D X Mark II was available yet,
  and CR3 is not read. So with a new Canon, check a portrait taken with rotation
  switched off, held once to the left and once to the right.
- Where this information does not exist, a portrait stays on its side; it is
  turned in the crop tool.

## 8. Measuring speed

The local checks use generated files and any available RAW samples. In a
worktree, set `FOLIO_ASSETS` to the main checkout's `assets` directory.
Run the scale tests separately in release mode. To measure rating updates, set
`FOLIO_GRID_FIXTURE` to the generated scale catalog and run
`swift test -c release -Xswiftc -enable-testing --filter rapidRatingsDuringImportReachTheGrid`.
In 0.10.0, the scale run imports 66 generated JPEGs
at 80 × 60 pixels, then repeats the test at 3200 × 2400 pixels on a fresh copy
of the catalog. The normal local checks use only the small images. The reported
time ends when the offscreen grid cell shows the final rating. The test then
waits for import, edits and requested previews to finish and checks the counts.
Each case has a five-minute limit. After the rating writes finish, the test waits
up to 60 seconds for the grid update, so that a busy Mac does not fail it. What
counts is the reported time, not that the test passes.

`folio-cli import` times itself and at the end names the duration and the images
per second. Measure with the release build; the debug build is several times
slower.

```bash
swift run -c release folio-cli import --catalog ~/Desktop/Test.folio /Volumes/Photos/2016
time swift run -c release folio-cli previews --catalog ~/Desktop/Test.folio --level standard
swift run -c release folio-cli stats --catalog ~/Desktop/Test.folio
```

Reference values from the check of 14 December 2026 (Apple Silicon, release build,
few files, so they say nothing about 100,000 photos):

| Measurement | Value |
| --- | --- |
| Import of 80 RAW files | about 35 files per second |
| Standard and 1:1 previews for 80 RAW files | 18.6 s |
| Thumbnail from the embedded preview (CR2) | about 20 ms |
| Thumbnail from the decoded picture (ARW) | about 150 ms |
| One step of a control at 2000 px | about 65 ms |
| All automated tests | about 15 s |

A measurement always comes with: the number and kind of files, where they lie
(internal, external, network), release or debug build, and whether it was the
first run. A second run is faster because macOS still holds the files in memory.

**Weekly checks.** Every Monday at 04:17 UTC, or manually under Actions →
Weekly Folio regressions, the hosted Mac runs `python3 -B scripts/weekly_checks.py`.
The job summary shows selected timings and cache memory, plus results for
bounded cache eviction, parallel picture work and backup recovery. The same
command prints Markdown locally. Each Release suite uses a separate temporary
directory. The scale case creates 100,000 photos and keeps the 1000 ms limit.
Only synthetic inputs are used. Compare timings on the same machine under
similar load. This tests cache pressure without exhausting system memory.

### Image cache while browsing

Run `FOLIO_CACHE_PROFILE=1 swift test -c release -Xswiftc -enable-testing --filter CacheProfileTests`
alone in a fresh process. The test makes 128 entries per size from a grey
3200 × 2400 JPEG. It replays forward and reverse scrolling twice, switching
between 320-pixel thumbnails and 1024-pixel tiles. It measures the loader
requests without drawing a window.

Each pass reports elapsed time, hits out of 256 requests, repeat decodes
and the highest process footprint sampled after a request in bytes. A hit
returns the same image object. Weak references let the cache release it.
The test then renders 21 standard previews with alternating exposure and
reports the peak for the whole process including setup. The system and
memory pressure affect when entries are evicted.

### Response times during import

Create the 100,000-photo scale catalog as in the next section. Run the tests
separately on an otherwise idle Mac in release mode.

```bash
FOLIO_INTERACTION_FIXTURE=/tmp/Last.folio swift test -c release -Xswiftc -enable-testing --filter InteractionTests
```

If the system temporary volume has less than the 5 GiB preview reserve,
set `FOLIO_TEST_TMPDIR` to a writable absolute directory on a volume with
enough space. ImporterTests, WindowTests and InteractionTests create their
own disposable subdirectories there. Use the same volume for all comparisons.

Each case checks a copy of the scale catalog, starts importing 4096 generated
JPEGs (3200 × 2400, thumbnails only) and waits for the first photos to arrive.
If import ends before sampling finishes, the run fails. Afterwards the test
cancels the import and discards the copy.

Lines starting with `interaction` give the Mac, system, import progress and
times in milliseconds. The first call stands alone. The p95 is the 19th of
20 subsequent values sorted in ascending order. The OS cache stays intact.
`database.grid` times reading and decoding the grid rows with collapsed stacks
in a separate query. It excludes waiting for a connection, building the selection
index and displaying the result in the window.

`window.rating`, `window.navigation` and `window.filter` time the command
through to a change in the visible part of the grid. The 1320 × 806 point
test window stays offscreen. Each case alternates between four and five stars,
the first two photos, or five stars only and all photos. It checks the stars
on the cell, the selection, or the first cell and row count respectively.
Times include catalog observation and layout. Polling roughly every millisecond
can lengthen the measurement. It stops before the monitor displays the frame.

For ratings and filters, each `trace` line splits one response into
consecutive milliseconds. Trial 0 is first use. Ratings start with command
dispatch, the session queue, writer acquisition, the transaction body and
commit including return to the main actor. Both commands then wait for
the first observation signal and reader, fetch rows, dispatch and build
the snapshot, publish it and update the window. Each field names the end
of its interval. The last interval includes polling.
Folio normally shows the badge right after the commit, before the new subscription
publishes. `observed` then covers the whole interval from the transaction body’s
end to the badge. The benchmark keeps that sample without waiting for the
writer to resume or attributing the later query to the visible change.

The picture tests use newly imported JPEGs. For `window.loupe.miss` and
`window.loupe.hit`, the loupe visits the same 21 photos twice. The test
skips neighbours that Folio preloads and checks the standard preview is
absent or present before each selection. Timing ends when the loupe layer
holds the new 2560-pixel image. `window.develop` alternates draft exposure
between −3 and +1 EV and checks the brightness of a small patch in the
middle of the window. The time includes drawing that patch for the check.

Navigation traces separate the command from delivery to the grid. Loupe
traces separate detail lookup and delivery, SwiftUI handoff and the start of
the load. `cacheReady` ends the remaining wait for the preview, which the loupe
has been reading since the photo changed. Cache misses also include locating
and scheduling the original, then decoding it. Develop records the return
from the slider change and the first observed new frame before the patch
check. That interval includes scheduling and polling as well as rendering.

Compare at least two fresh runs on the same Mac with the same build and load.
Save each successful run separately. The report checks all 20 repeat samples
against the printed p95 and shows the range of p95 values across runs.
Targets in milliseconds are 50 each for rating and navigation, 100 each for
the cached loupe and Develop, and 250 for filters. `OVER` marks any excess.
Add `--enforce` to the report command to exit with status 1 on an excess.
The uncached loupe and database query have no threshold.

```bash
for run in 1 2; do
  FOLIO_INTERACTION_FIXTURE=/tmp/Last.folio swift test -c release -Xswiftc -enable-testing --filter InteractionTests >".build/interaction-$run.log" 2>&1 || break
done
python3 scripts/interaction_report.py .build/interaction-{1,2}.log
```

Add `--stages` for logs with traces. The report checks every interval
against its trial total and prints the actual p95 trial for each run.
The longest field names the **end** of the interval. For example, `writing`
means waiting to enter the transaction and `fetched` means reading the grid.
CPU percentages cover all active cores, for two seconds before preparing
each fixture and during the 21 trials including import. Both loupe passes
share the same baseline. A busy baseline calls for a repeat on an idle Mac.

### Scale test with 100,000 photos

`ScaleTests` makes a catalog of made-up photos and measures what the app asks of it:
the grid, timeline, filter menus and sidebar, which it reads again after every
change, as well as filters, search, the map, similar photos, suggestions for people,
changes to many photos, backup and check. It runs only with `FOLIO_SCALE`;
`FOLIO_SCALE_CATALOG` keeps the catalog and uses it again on the next run, otherwise
making it alone takes over a minute. It fails when something that runs after every
change takes longer than `FOLIO_SCALE_LIMIT` milliseconds (1000 if not set).

```bash
FOLIO_SCALE=100000 FOLIO_SCALE_CATALOG=/tmp/Last.folio swift test -c release -Xswiftc -enable-testing --filter ScaleTests
```

The made-up catalog spans ten years in 1525 folders, three cameras, 201 keywords on
three levels, 25 collections in six groups, 1493 stacks, 10,450 developed photos, places on three
photos in ten and 60,104 faces, 1000 of them named as 20 people. Values of
16 December 2026 (Apple Silicon, release build, Mac hardly loaded):

| Measurement | Value |
| --- | --- |
| Grid, whole catalog | 129 ms |
| Filter menus, whole catalog | 100 ms |
| Timeline, whole catalog | 64 ms |
| Keywords in the sidebar | 67 ms |
| Search with two terms (20,532 hits) | 75 ms |
| Similar photos | 58 ms |
| Suggestions for a person with 50 named faces | 77 ms |
| One keyword onto 5000 photos | 353 ms |
| Backup (242 MB), “Check Catalog” | 0.4 s, 0.8 s |

Importing 495 RAWs into this catalog was hardly slower than into an empty one before
0.10.0 (142 instead of 149 files per second). For today's speed see the next section.

Before 0.9.2 the grid took 225 ms and the suggestions for a person 0.94 s; in the
debug build they take 400 ms and 162 s. The app itself stayed smooth with this
catalog: start, scrolling to the end, rating and search.

### Import beside the loupe

`ImportSpeedTests` imports a folder again and again into temporary catalogs and shows
photos from it at the same time. For each number of files at once it prints the import
speed and how long the loupe, opening in Develop and one step of a control take (median,
90%, longest). The photos are only read.

```bash
FOLIO_IMPORT_FIXTURE=/path/to/copies FOLIO_IMPORT_COLD=1 swift test -c release -Xswiftc -enable-testing --filter ImportSpeedTests
```

`FOLIO_IMPORT_COLD=1` drops the files from memory before each run, so that the volume
counts too. `FOLIO_IMPORT_LIMITS=0,4,10` sets the numbers of files at once (0: no import),
`FOLIO_IMPORT_ROUNDS` how often each has its turn, and `FOLIO_LOUPE_FIXTURE` a second
folder with photos for the loupe. RansomWhere can pause the run, because it writes many
pictures quickly. The [Developer Guide](DeveloperGuide.md#7-concurrency) has the values
measured so far.

## 9. When Folio hangs

A hang without processor load is something other than a slow run. Before quitting
the program, record what it is waiting for:

```bash
pgrep -fl Folio            # find the process id
sample <process id> 3 -file ~/Desktop/folio-sample.txt
```

The file belongs in the bug report. Two patterns are known:

- Many threads sit in `open` on a file of an external volume: probably macOS is
  waiting for the answer to its question about access to removable volumes
  (section 2).
- Threads of Swift's task pool wait for the queue of the RAW decoder: the bug that
  version 0.6.1 fixed. If it occurs again, picture work has ended up in the task
  pool at a new place (see the Developer Guide, “Concurrency”).

## 10. Reporting a bug

Bugs go into the repository on GitHub as issues. A useful report contains:

- The text from “Folio › About Folio › Copy Details”: version, commit, macOS and Mac.
- The steps that lead to the bug, from the start.
- What was expected and what happened instead. A screenshot helps.
- For photos: camera, file format, portrait or landscape, and whether the original
  lies on an external volume.
- The output of `folio-cli stats` for the test catalog.
- For a hang, the file from section 9.
- The id from the check plan, if the bug showed up there.

Private photos do not belong in an issue. If a description is not enough, the file
is passed on another way.

What is in “Limits of this version” in the
[Manual](Manual.md#19-limits-of-this-version) is known and not a bug.

## 11. Sign-off before a release

- [ ] `swift build -c release` runs without errors.
- [ ] Run `python3 scripts/release_report.py` and save `.build/release-report.json`.
      Check the commit and any missing tests. Test the extracted app below.
      After publication run `python3 scripts/release_report.py --verify vX.Y.Z` from the clean release tag.
      After publishing, download the Mac ZIP and `SHA256SUMS` from the release
      and run `shasum -a 256 -c SHA256SUMS` in the download folder.
- [ ] `./scripts/check-local.sh` passes, with RAW samples in `assets/RAW` and PureRAW DNGs in
      `assets/PureRAW…`.
- [ ] The app starts with a new test catalog and with a copy of a catalog of the
      previous version. If the release brings a migration, a backup
      `…-pre-migration.sqlite` is written for the copy before the change.
- [ ] From the check plan at least: IMP-1, IMP-2, SIC-1, SIC-2, ENT-1, ENT-2,
      ENT-11, EXP-1, BAK-1, SPR-1.
- [ ] Every function the release changes is checked with its checks from the check
      plan.
- [ ] The changelog names the changes; README and manuals name the new version;
      what the user sees is in the manual, in German and in English.
- [ ] The test report names what was not checked.
