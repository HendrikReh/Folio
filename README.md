# ![Folio – RAW photo manager for macOS](docs/assets/folio-banner.png)

<p align="center">
  <a href="https://github.com/HendrikReh/Folio/releases/tag/v0.14.0"><img src="https://img.shields.io/badge/Version-0.14.0-9B5DE5" alt="Version 0.14.0"></a>
  <img src="https://img.shields.io/badge/macOS-15%2B-263041?logo=apple&amp;logoColor=white" alt="macOS 15 or later">
  <img src="https://img.shields.io/badge/Mac-Apple%20Silicon-263041?logo=apple&amp;logoColor=white" alt="Apple Silicon">
  <img src="https://img.shields.io/badge/Swift-6-F08A4B?logo=swift&amp;logoColor=white" alt="Swift 6">
  <a href="#language"><img src="https://img.shields.io/badge/Language-German%20%7C%20English-E0557A" alt="Language: German and English"></a>
  <a href="docs/README.md"><img src="https://img.shields.io/badge/Docs-English%20%7C%20Deutsch-F6C453" alt="Documentation in English and German"></a>
</p>

Folio is a native RAW photo manager and editor for macOS. Find a frame in a
large library, develop it in color or black and white, and use luminosity masks
to adjust just the highlights, midtones or shadows. Export a finished image
or a 16-bit linear DNG for further editing.

Your originals stay in their folders. Folio saves edits in a local catalog,
and smart previews let you keep working when a drive is disconnected. Folio
was designed around a library of about 100,000 Canon and Sony RAW files.

**[Download Folio 0.14.0 for Mac](https://github.com/HendrikReh/Folio/releases/download/v0.14.0/Folio-0.14.0-macOS-arm64.zip)** ·
[SHA-256 checksum](https://github.com/HendrikReh/Folio/releases/download/v0.14.0/SHA256SUMS) ·
[Release notes](https://github.com/HendrikReh/Folio/releases/tag/v0.14.0)

![Folio's library with folders and collections on the left, photos in the middle and the details of the selected photo on the right](docs/assets/screens/library-en.webp)

Folio runs on **Apple Silicon with macOS 15 or later**. Unzip the download,
drag `Folio.app` to Applications and open it. Press ⇧⌘I to add your first photos.

The Mac app is signed with Developer ID and notarized by Apple.
You only need Xcode if you [build from source](#requirements).

[Website](https://hendrikreh.github.io/Folio/) ·
[First steps](docs/Manual.md#2-first-steps) · [Manual](docs/Manual.md) ·
[Handbuch](docs/Handbuch.md) · [Command line](docs/Manual.md#17-command-line)

## License

The [Folio Noncommercial License 1.1](LICENSE) permits personal use, modification and
noncommercial sharing. You need separate permission to use Folio for paid client work, for
photographs meant for sale or paid licensing, for presets or tutorials you sell, and for
paid courses or workshops. You keep your rights in your photographs and edits.

The sky model, the Swift packages Folio uses and the photographs in the screenshots keep
[their own terms](LICENSE).

## Requirements

Folio builds from source on Apple Silicon with macOS 15 or later and Xcode 16
or later (Swift 6). If `xcode-select -p` points to the standalone Command Line
Tools, [select full Xcode for this shell](docs/DeveloperGuide.md#2-setting-up)
before building. The app needs the SwiftUI macros that ship with Xcode.

## Try Folio with a temporary catalog

Download the [0.14.0 source](https://github.com/HendrikReh/Folio/releases/tag/v0.14.0)
or clone the repository. Open Terminal in the project folder and keep the same
shell open for the CLI examples.

```bash
demo="$(mktemp -d)"
catalog="$demo/Demo.folio"
FOLIO_CATALOG="$catalog" swift run Folio
```

Press ⇧⌘I or click **+ Import**. In **Add Photos or Folders**, select
individual photos, folders or both. Use **copies** of a few photos for this
test. For a folder, Folio first shows its photos and those of its subfolders, so you can
untick what you do not want. Open a photo in the loupe,
give it a star rating, then quit the app. Run `stats` to check the photo
count in the same catalog.

```bash
swift run folio-cli stats --catalog "$catalog"
```

Only `import` creates a new catalog automatically. A mistyped path makes
`stats` fail. Inspection commands read the installed database without upgrading
it or applying a pending restore.

The app reads `FOLIO_CATALOG`. Pass `--catalog` separately to each CLI command.
The CLI uses `~/Pictures/Folio/Folio.folio` by default. The app starts there too and
later opens the catalog used last. A temporary catalog isolates
the database and previews. XMP sidecars still go beside the source files when
enabled.

## What Folio does

The [manual](docs/Manual.md) covers the full workflow. Import recognises ARW,
CR2, CR3, DNG, NEF, ORF, RAF, RW2, HEIC, JPEG, PNG and TIFF. RAW rendering
depends on the camera and macOS support.

- **Catalog and import.** A `.folio` package holds a SQLite database and HEIC
  previews. Adding a folder shows its photos first, and you tick the ones or the
  subfolders you want and can type keywords for all of them. Photos stay where they are,
  or Folio copies them into a folder of yours, by day if you like: the default for memory
  cards. Before skipping a photo as already copied, Folio compares the whole file
  with a separate, accessible copy outside the card. The preview and CLI distinguish verified copies, missing files, offline drives and failed checks. Folio verifies each new copy
  against its source and never replaces a file. It can name
  the copies by a pattern with date, time and a running number. It can also copy the
  unedited originals of photos you pick in Apple Photos. Import skips files whose
  size and modification time are unchanged, so you can resume an interrupted import by
  adding the folder again. Folio
  recognises a volume by its identifier even if its mount point changes. For
  Canon CR2 files and DNGs made from them, Folio can recover portrait orientation
  even when the camera's automatic rotation was switched off.
- **Viewing.** A grid for 100,000 photos and more, a loupe with a 100 % view, a
  timeline, filters for camera, lens, keyword, rating and flag, and a full-text
  search over file name, folder, camera, lens, keywords and the ones above them, names
  of people, title and description. The title bar names the folder or
  collection and counts its photos, and filters that are set stand out. Drag the
  panel edges and filmstrip to resize them. Folio remembers the sizes. Thumbnails grow
  until four photos fill the grid. Rotate photos, zoom in or
  out, fit the picture to the window and switch the loupe background between
  black and white. The histogram switches show clipped shadows and highlights.
- **Organising.** Stars and flags, with an optional jump to the next photo,
  collections, and smart collections with rules you can edit (all, any or none of the
  conditions), groups for both that can sit in one another and are arranged by
  dragging, keywords in a hierarchy (read from and written to sidecars the way Lightroom does), a title and
  a description per photo, stacks. Use red, blue,
  yellow, green and cyan catalog labels for filtering and smart collections.
- **Cleaning up.** Folio checks the complete files
  before rejecting duplicate copies. Groups with different edits, captions, color labels or
  people stay available for review. After a confirmation, rejected photos leave the
  catalog. Their files stay where they are, and importing the folder again leaves
  them out until you ask for them. Import marks RAW files that are incomplete, and
  “Check Originals for Damage” also reads the RAW data of CR2 and losslessly compressed
  DNG files. Damaged photos are gathered in the sidebar.
- **Developing.** Adjust white balance, tone curves, HSL, sharpening and noise
  reduction with Core Image. Crop, straighten and apply local adjustments with
  linear, radial, subject, sky and brush masks. The
  [sky model](https://github.com/xiongzhu666/Sky-Segmentation-and-Post-processing/tree/1f7811b32b64ddc957269defff84bc87a3f0b74f)
  runs on your Mac and comes with its
  [MIT license](Sources/FolioRender/SkyModel/LICENSE.txt). Use the global or local
  [black-and-white mixer](docs/Manual.md#8-developing) with color
  filters and split toning. Sample a tonal zone or hue, constrain a brush
  or gradient by luminosity, combine selections, preview blends and save a
  mask as a 16-bit grayscale TIFF. Save presets, copy settings between
  photos and undo edits. The originals stay unchanged.
  Folio renders version 1 edits.
  Results can vary with macOS, camera support and DNG reader settings.
  See the [render comparison procedure](docs/TestManual.md#7-a-new-camera-a-new-file-format).
  Develop can explicitly record version 1 on older edits without changing their appearance. Export reports unsupported process versions and continues with the other photos.
  Unsupported edits are read-only, and a preset with unsupported settings cannot be overwritten by name.
  Folio preserves unfamiliar settings in catalogs and XMP sidecars, including settings inside masks.
- **Several catalogs.** Create, open and switch catalogs in the File menu. Switching waits for active jobs. Quitting keeps finished files and waits for pending writes. Presets
  and external developers are shared by all of them.
- **Handoff preview.** `external send --dry-run` lists available originals once, distinguishes new and existing TIFFs and reports unavailable files without launching an app.
- **External RAW developers.** Send photos to programs such as DxO PureRAW, or let
  PureRAW open its results in Folio. Folio imports the results and stacks them with
  the originals, whichever came first.
- **Image editors.** Open the developed photo in Affinity or another editor as a
  16-bit TIFF. Folio stacks it with the photo and shows every later save by itself.
- **Map, similar photos, people.** A map of where photos were taken, “Show Similar
  Photos”, faces to name in the loupe with suggestions for the rest, and people in
  the sidebar and the search, from an image analysis that runs entirely on the
  Mac. You decide which names to accept. Names and face regions
  (IPTC Person Shown, MWG regions) go into sidecars and exports and are read on
  import.
- **Export.** JPEG, HEIC, TIFF (16 bit), PNG (8 or 16 bit) and linear DNG, with
  size, colour profile, output sharpening, a metadata filter (location and people
  can stay home), name templates and a watermark. The DNG holds the developed
  picture, for further work in a RAW developer. **Share privately** numbers files
  and omits source and catalog metadata and watermarks. Faces remain visible.
- **Working without the volume.** Standard and 1:1 previews for the loupe, smart
  previews to develop and export while the original is not connected. Thumbnails
  can be made again from the originals.
- **Catalog trust.** Unknown and restored catalogs start restricted. Trust a catalog in Folio or use `--trust-catalog` for a single CLI invocation to allow external actions.
- **Safety.** XMP writing is off by default. Schedule catalog backups on quit,
  check database integrity and restore from a backup. Restoring retires mismatched previews and keeps smart previews for unchanged sources. Folio also backs up the
  catalog before a migration.
- **Command line.** `folio-cli` for import, previews, thumbnails, damage checks, export, sidecars,
  backups, analysis, people and captions.

**DNG support.** Folio recognises DNGs named `.tif` or
`.tiff`, checks the main image's strips or tiles and reports unsupported
uncompressed 8-bit LinearRaw files. For floating-point LinearRaw, Folio
rejects 24- and 32-bit samples and Float16 Deflate with a missing Predictor
or Predictor 1. Uncompressed Float16 and Deflate with Predictor 3 remain
supported. Folio's 16-bit integer DNG exports are unchanged.

Very small RAW exports keep the whole chosen frame. When reducing a linear
DNG such as a DxO PureRAW file, Folio now resizes the whole frame before
applying masks and crops. This prevents a dark
one-pixel edge at sizes such as 1024 × 683. Narrow DNG exports use smaller
tiles to prevent shifted rows in LibRaw and RawTherapee. Folio writes at
least 100 KiB per DNG and opens earlier small exports at full resolution.
Use **Photo › Previews › Make Thumbnails Again** to correct dimensions in older catalogs.
With metadata enabled, DNG
exports preserve the capture offset and known original RAW name. Folio wraps
embedded XMP in an `xpacket` and stores IPTC in the TIFF `LONG` format
ExifTool expects. Use `folio-cli export --private` for numbered files without
photo or catalog metadata or watermarks. Check the picture itself for faces
or other identifying details before sharing.

## Status

[Version 0.14.0](CHANGELOG.md) scrolls more smoothly, shows ratings right after you
press the key, and can share copies without your metadata.

- **Smoother grid.** On an M4 Pro, a 3840 × 2160 window full of small thumbnails scrolls at
  60 frames per second. It mostly keeps that up when you scroll fast, where 0.13.0 managed
  about 21. After long scrolling the grid uses up to 250 MB more memory for this.
- **Faster ratings and loupe.** Stars, flags and color labels appear in the grid as soon as
  they are saved, even while an import is running. With 100,000 photos on an M4 Pro that
  takes less than 40 ms instead of more than 600 ms (p95). The loupe opens photos that have
  a preview sooner.
- **Quicker import.** JPEG and CR2 files come in up to twice as fast on a Mac with many
  cores. RAW files that embed only a small picture, such as those from Sony and Fujifilm,
  take about three times as long, because Folio now develops the thumbnail from the RAW.
- **Share privately.** One switch in the export window numbers the files and leaves out
  metadata and the watermark. See [exporting](docs/Manual.md#11-exporting).
- **Safer copies and catalogs.** Before Folio skips a photo on a memory card, it compares
  the whole file with the copy you already have. Catalogs from elsewhere open restricted
  until you trust them.
- **The same brightness everywhere.** A RAW now looks the same in the grid and the loupe.
  DNGs made from Canon photos with Highlight Tone Priority are no longer too dark. They
  also look brighter with edits you made earlier.

**Upgrading from 0.13.0 or older.** Your existing catalog opens as a **restricted catalog**
the first time, because Folio only trusts catalogs it created itself. Choose **Trust
Catalog…** once to allow exports, sidecars and external programs again. To update the
thumbnails of RAW files you imported earlier, choose **Photo › Previews › Make Thumbnails
Again**.

The database format is the same as in 0.13.0. A catalog from an earlier version is backed
up before Folio upgrades it. Folio 0.12.0 can still open that catalog. It adds excluded
photos again when you import their folder, and shows smart collections that look for
damaged files as empty. Use 0.11.0 or later for photos with sky masks, because 0.10.1 can
interpret them as gradients. Luminosity masks need 0.10.0 or later.

Folio tracks backups per catalog and keeps failed XMP writes
queued for retry. Keep [catalog backups](docs/Manual.md#14-backups-and-restoring)
even with sidecars enabled. Names alone cannot restore face regions after a crop.

### Limits and test coverage

- About 65,000 RAW files have been imported and decoded once: CR2 from the Canon EOS-1D X,
  5D Mark III, PowerShot G10 and S95, ARW from the Sony ILCE-7 and ILCE-7M2, and RAF from
  the Fujifilm X100S. Colors were checked closely on only a few of them and on four DNGs
  from DxO PureRAW 4. The EOS-1D X Mark II, CR3 and NEF are untested. The
  [sample tests](docs/TestManual.md) use local files under `assets/RAW` and
  `assets/PureRAW<version>`, which are excluded from Git.
- Copying was tried with FAT32 and exFAT disk images, not with a real card in a reader.
  From Apple Photos, two JPEGs were copied. RAW and JPEG pairs, Live Photos and downloads
  from iCloud are untested with a real library.
- A trusted catalog on an external drive can open restricted again after you reconnect the
  drive. Confirm it once more.
- Smart previews use HEIC at 2560 px.
- A DNG export contains the developed picture. Keep the original RAW for the
  sensor data. Apple's RAW decoder can mute saturated colours. In RawTherapee
  5.13, start from Neutral and load the optional [Folio profile](profiles/rawtherapee/Folio-Neutral-Plus-0.5.pp3)
  to correct the half-stop difference. See the [export instructions](docs/Manual.md#11-exporting).
  Adobe’s DNG SDK can show a colour cast. Folio keeps its single D65 profile
  because the tested D50/D65 profile weakened white balance edits.
- LibRaw 0.22.2 and RawTherapee 5.13 reject DNGs with either side below 22 px.
  Folio keeps the requested size. For RawTherapee, export a 16-bit TIFF and
  use Neutral without the DNG profile. LibRaw itself cannot read that TIFF.
- No AI noise reduction.
- Suggestions use Vision's general image features for each face. Lighting and
  surroundings can make two people in the same photo look more similar to the
  system than the same person in two photos.
- Face regions go into sidecars and exports only for photos developed without crop
  or turn, and whether Lightroom and other programs read Folio's regions has not
  been tried.

## Language

Folio speaks German and English. On first launch it follows the system language
(English if the system speaks neither). In the app the language can be changed in
Settings (⌘,), and the interface switches at once. `folio-cli` follows the system
language. The environment variable `FOLIO_LANGUAGE=de` or `FOLIO_LANGUAGE=en` sets
the language for one launch, in the app and in `folio-cli`. The menus macOS supplies
itself (File, Edit, View, Window) follow the system language.

The manuals in `docs/` are in English and German. The changelog is in German.

## Build, test, run

Run [the local checks](scripts/check-local.sh) on your Mac before pushing.
The script checks the branding, builds with the pinned dependencies, runs the
debug tests, checks the CLI with Python 3 and a temporary catalog, then runs the
release tests. It stops at the first failure. The [pull request workflow](.github/workflows/pull-request.yml)
runs the same script on a hosted Mac with generated fixtures. Private camera
samples and signing credentials stay local. For each [Mac release](docs/DeveloperGuide.md#13-making-a-release),
the release workflow verifies the app ZIP and checksum on GitHub.

```bash
./scripts/check-local.sh
```

Use `swift run Folio` for the default catalog, or open `Package.swift` in Xcode
and run the **Folio** scheme. For the temporary catalog above, keep using
`FOLIO_CATALOG="$catalog" swift run Folio`.

### Command-line examples

After importing the sample photos, use the same terminal as above. The first export
omits location and people fields. The second uses numbered names and strips
photo and catalog metadata and watermarks. The image can still identify people.
The last command checks the live catalog. To check a backup instead, pass the
file path printed by `backup create` to `backup verify`.

```bash
swift run folio-cli previews --catalog "$catalog" --level standard
swift run folio-cli export --catalog "$catalog" --all --to "$demo/Export" \
  --long-edge 2048 --no-location --no-people
swift run folio-cli export --catalog "$catalog" --all --to "$demo/Private" --private
swift run folio-cli sidecars status --catalog "$catalog"
swift run folio-cli backup create --catalog "$catalog"
swift run folio-cli backup verify --catalog "$catalog"
```

Use `--picked`, `--min-rating` or `--search` to narrow an export, smart preview
job or thumbnail rebuild. Use `--all` for the whole catalog. For large jobs,
`swift run -c release folio-cli` builds an optimised executable.

`caption`, `similar`, `people faces` and `people name`
accept a filename or asset UUID. If a name is ambiguous, retry with one of
the UUIDs listed alongside the matching paths. Scripts should check the exit
status even when some files succeeded. See the [CLI examples](docs/Manual.md#17-command-line)
for imports, captions, face analysis and other commands.

## Structure

| Module | Content |
| --- | --- |
| `FolioCore` | File formats, EXIF dates, preview cache, develop settings, language, version |
| `FolioRender` | Develop pipeline on Core Image, histogram, local masks, linear DNG |
| `FolioCatalog` | Database schema, migrations, queries, backups |
| `FolioImport` | Import, previews, export, sidecars, external developers, image analysis |
| `Folio` | SwiftUI app with an AppKit grid and loupe |
| `folio-cli` | Command line: `import`, `previews`, `thumbnails`, `check`, `external`, `export`, `smart`, `sidecars`, `backup`, `analyze`, `similar`, `people`, `caption`, `stats` |

## Branding

The [README banner](docs/assets/folio-banner.png) and the matching
[GitHub social preview](docs/assets/github-social-preview-camera.png) are standalone PNGs.
The `Branding/` folder contains the [light](Branding/folio-logo-light.svg),
[dark](Branding/folio-logo-dark.svg) and [transparent](Branding/folio-logo-transparent.svg)
logos, [tiled F](Branding/folio-mark.svg), [alternate preview](Branding/github-social-preview.png)
and favicon ([SVG](Branding/favicon.svg) · [ICO](Branding/favicon.ico)).

Edit [the generator](Branding/make-branding.swift) and run
`swift Branding/make-branding.swift` to redraw the artwork in `Branding/`, including the macOS icon.
Run [`./scripts/check-branding.sh`](scripts/check-branding.sh) to regenerate the
artwork in a temporary directory and compare it byte for byte with `HEAD`.

Run [`./scripts/package-branding.py`](scripts/package-branding.py) to build
`Folio-Branding.zip` in the repository root. It packages the nine graphics
from `Branding/`, the README banner and the matching camera preview from `HEAD`.
When updating an existing ZIP, the script keeps any other entries, including
local exports. To package only the committed files, pass an empty directory
as the output location, for example `./scripts/package-branding.py /tmp/folio-export`.

## Documentation

The [Folio knowledge base](knowledge/index.md) connects photo workflows to the
Swift code, catalog records and tests behind them. It uses Open Knowledge
Format (OKF) and distinguishes released features from work in development.

| For | English | Deutsch |
| --- | --- | --- |
| Users | [Manual](docs/Manual.md) | [Handbuch](docs/Handbuch.md) |
| Testers | [Test Manual](docs/TestManual.md) | [Testhandbuch](docs/Testhandbuch.md) |
| Developers | [Developer Guide](docs/DeveloperGuide.md) | [Entwicklerhandbuch](docs/Entwicklerhandbuch.md) |

See the [documentation index](docs/README.md) for all six manuals. Contributors
using coding agents can find the project rules and optional
[Stack Overflow for Agents workflow](AGENTS.md#stack-overflow-for-agents-sofa)
in [AGENTS.md](AGENTS.md).
