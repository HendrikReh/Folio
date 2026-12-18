# ![Folio – RAW photo manager for macOS](docs/assets/folio-banner.png)

<p align="center">
  <a href="CHANGELOG.md"><img src="https://img.shields.io/badge/Version-0.9.3-9B5DE5" alt="Version 0.9.3"></a>
  <img src="https://img.shields.io/badge/macOS-15%2B-263041?logo=apple&amp;logoColor=white" alt="macOS 15 or later">
  <img src="https://img.shields.io/badge/Mac-Apple%20Silicon-263041?logo=apple&amp;logoColor=white" alt="Apple Silicon">
  <img src="https://img.shields.io/badge/Swift-6-F08A4B?logo=swift&amp;logoColor=white" alt="Swift 6">
  <a href="#language"><img src="https://img.shields.io/badge/Language-German%20%7C%20English-E0557A" alt="Language: German and English"></a>
  <a href="docs/README.md"><img src="https://img.shields.io/badge/Docs-English%20%7C%20Deutsch-F6C453" alt="Documentation in English and German"></a>
</p>

Folio is a native macOS photo manager for large RAW libraries. It keeps the
originals in their existing folders, records edits in a local catalog and can use
smart previews while an external drive is disconnected. It was designed around
a personal library of about 100,000 Canon and Sony RAW files.

[Folio website](https://hendrikreh.github.io/Folio/) ·
[First steps](docs/Manual.md#2-first-steps) · [Handbuch](docs/Handbuch.md) ·
[Command line](docs/Manual.md#17-command-line) · [Changelog](CHANGELOG.md)

## License

The [Folio Noncommercial License](LICENSE) permits personal use, modification
and noncommercial sharing. Using Folio for paid client work requires separate
permission. You keep your rights in your photographs and edits.

## Requirements

Folio builds from source on Apple Silicon with macOS 15 or later and Xcode 16
or later (Swift 6). If `xcode-select -p` points to the standalone Command Line
Tools, [select full Xcode for this shell](docs/DeveloperGuide.md#2-setting-up)
before building. The app needs the SwiftUI macros that ship with Xcode.

## Try Folio with a temporary catalog

Start in the repository root. Keep this terminal open for the CLI examples.

```bash
demo="$(mktemp -d)"
catalog="$demo/Demo.folio"
FOLIO_CATALOG="$catalog" swift run Folio
```

Press ⇧⌘I or click **+ Import** (**+** in 0.9.3). In the development build after 0.9.3, **Add Photos
or Folders** lets you select individual photos, folders or both. Version
0.9.3 offers **Add Folder** only. Use **copies** of a few photos for this
test. Selecting a folder includes its subfolders. Open a photo in the loupe,
give it a star rating, then quit the app. Run `stats` to check the photo
count in the same catalog.

```bash
swift run folio-cli stats --catalog "$catalog"
```

The app reads `FOLIO_CATALOG`. Pass `--catalog` separately to each CLI command.
Both use `~/Pictures/Folio/Folio.folio` by default. A temporary catalog isolates
the database and previews. XMP sidecars still go beside the source files when
enabled, and confirming Trash can move those files and their sidecars.

## What Folio does

The [manual](docs/Manual.md) covers the full workflow. Import recognises ARW,
CR2, CR3, DNG, NEF, ORF, RAF, RW2, HEIC, JPEG, PNG and TIFF. RAW rendering
depends on the camera and macOS support.

- **Catalog and import.** A `.folio` package holds a SQLite database and HEIC
  previews. Import skips files whose size and modification time are unchanged,
  so you can resume an interrupted import by adding the folder again. Folio
  recognises a volume by its identifier even if its mount point changes. For
  Canon CR2 files and DNGs made from them, Folio can recover portrait orientation
  even when the camera's automatic rotation was switched off.
- **Viewing.** A grid for 100,000 photos and more, a loupe with a 100 % view, a
  timeline, filters for camera, lens, keyword, rating and flag, and a full-text
  search over file name, folder, camera, lens, keywords, names of people, title and
  description. In the development build after 0.9.3, drag the panel edges and
  filmstrip to resize them. Folio remembers the sizes. Rotate photos, zoom in or
  out, fit the picture to the window and switch the loupe background between
  black and white. The histogram switches show clipped shadows and highlights.
- **Organising.** Stars and flags, collections and smart collections, keywords in a
  hierarchy (read from and written to sidecars the way Lightroom does), a title and
  a description per photo, stacks. The development build adds red, blue,
  yellow, green and cyan catalog labels for filtering and smart collections.
- **Cleaning up.** In the development build, Folio checks the complete files
  before rejecting duplicate copies. Groups with different edits, captions, color labels or
  people stay available for review. Moving rejected photos to the macOS Trash
  is a separate action that requires confirmation.
- **Developing.** Adjust white balance, tone curves, HSL, sharpening and noise
  reduction with Core Image. Crop, straighten and apply local adjustments with
  linear, radial, subject and brush masks. The development build after 0.9.3
  adds a global and local [black-and-white mixer](docs/Manual.md) with color
  filters and split toning. Sample a tonal zone or hue, constrain a brush
  or gradient by luminosity, combine selections, preview blends and save a
  mask as a 16-bit grayscale TIFF. Save presets, copy settings between
  photos and undo edits. The originals stay unchanged.
- **External RAW developers.** Send photos to programs such as DxO PureRAW.
  Folio collects the results and stacks them with the originals.
- **Map, similar photos, people.** A map of where photos were taken, “Show Similar
  Photos”, faces to name in the loupe with suggestions for the rest, and people in
  the sidebar and the search, from an image analysis that runs entirely on the
  Mac. You decide which names to accept. Names and face regions
  (IPTC Person Shown, MWG regions) go into sidecars and exports and are read on
  import.
- **Export.** JPEG, HEIC, TIFF (16 bit), PNG and linear DNG, with size, colour
  profile, output sharpening, a metadata filter (location and people can stay
  home), name templates and a watermark. The DNG holds the developed picture, for
  further work in a RAW developer.
- **Working without the volume.** Standard and 1:1 previews for the loupe, smart
  previews to develop and export while the original is not connected. Thumbnails
  can be made again from the originals.
- **Safety.** XMP writing is off by default. Schedule catalog backups on quit,
  check database integrity and restore from a backup. Folio also backs up the
  catalog before a migration.
- **Command line.** `folio-cli` for import, previews, thumbnails, export, sidecars,
  backups, analysis, people and captions.

**DNG changes pending after 0.9.3.** Folio recognises DNGs named `.tif` or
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
Use **Photo › Make Thumbnails Again** to correct dimensions in older catalogs.
With metadata enabled, DNG
exports preserve the capture offset and known original RAW name. Folio wraps
embedded XMP in an `xpacket` and stores IPTC in the TIFF `LONG` format
ExifTool expects. For privacy, use
`--no-metadata --name '{seq}'` to omit embedded source names and identifying
output names.

## Status

The latest tagged release is [0.9.3](CHANGELOG.md). The development build adds
a single library window, an adaptive filter bar, keyboard controls for the
timeline, tone curve and crop, and a shared Activity popover. Undo and redo
keep the original targets of ratings, flags, paste and reset. Trash waits for
the current search results.

The development build tracks backups per catalog and keeps failed XMP writes
queued for retry. Keep [catalog backups](docs/Manual.md#14-backups-and-restoring)
even with sidecars enabled. Names alone cannot restore face regions after a crop.

### Limits and test coverage

- The original RAW sample set covered four photos from the Canon EOS-1D X
  and 5D Mark III (CR2) and Sony ILCE-7M2 (ARW), plus four DNGs made by DxO
  PureRAW 4. It did not cover the EOS-1D X Mark II or CR3. The [sample tests](docs/TestManual.md)
  use local files under `assets/RAW` and `assets/PureRAW<version>`. These
  files are excluded from Git.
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
- Collections cannot be nested.

## Language

Folio speaks German and English. On first launch it follows the system language
(English if the system speaks neither). In the app the language can be changed in
Settings (⌘,), and the interface switches at once. `folio-cli` follows the system
language. The environment variable `FOLIO_LANGUAGE=de` or `FOLIO_LANGUAGE=en` sets
the language for one launch, in the app and in `folio-cli`. The menus macOS supplies
itself (File, Edit, Window) follow the system language.

The manuals in `docs/` are in English and German. The changelog is in German.

## Build, test, run

Run [the local checks](scripts/check-local.sh) on your Mac before pushing.
The script checks the branding, builds with the pinned dependencies, runs the
debug tests, checks the CLI with Python 3 and a temporary catalog, then runs the
release tests. It stops at the first failure. Pushes and pull requests no longer
start a CI job.

```bash
./scripts/check-local.sh
```

Use `swift run Folio` for the default catalog, or open `Package.swift` in Xcode
and run the **Folio** scheme. For the temporary catalog above, keep using
`FOLIO_CATALOG="$catalog" swift run Folio`.

### Command-line examples

After importing the sample photos, use the same terminal as above. The export
writes JPEGs into a separate folder and omits location and people metadata.
The last command checks the live catalog. To check a backup instead, pass the
file path printed by `backup create` to `backup verify`.

```bash
swift run folio-cli previews --catalog "$catalog" --level standard
swift run folio-cli export --catalog "$catalog" --all --to "$demo/Export" \
  --long-edge 2048 --no-location --no-people
swift run folio-cli sidecars status --catalog "$catalog"
swift run folio-cli backup create --catalog "$catalog"
swift run folio-cli backup verify --catalog "$catalog"
```

Use `--picked`, `--min-rating` or `--search` to narrow an export, smart preview
job or thumbnail rebuild. Use `--all` for the whole catalog. For large jobs,
`swift run -c release folio-cli` builds an optimised executable.

In the development build, `caption`, `similar`, `people faces` and `people name`
accept a filename or asset UUID. If a name is ambiguous, retry with one of
the UUIDs listed alongside the matching paths. Scripts should check the exit
status even when some files succeeded. See the [CLI examples](docs/Manual.md#17-command-line)
for imports, captions, face analysis and other commands.

## Structure

| Module | Content |
| --- | --- |
| `FolioCore` | File formats, EXIF dates, preview cache, develop settings, language, version |
| `FolioRender` | Develop pipeline on Core Image, histogram, subject mask, linear DNG |
| `FolioCatalog` | Database schema, migrations, queries, backups |
| `FolioImport` | Import, previews, export, sidecars, external developers, image analysis |
| `Folio` | SwiftUI app with an AppKit grid and loupe |
| `folio-cli` | Command line: `import`, `previews`, `thumbnails`, `external`, `export`, `smart`, `sidecars`, `backup`, `analyze`, `similar`, `people`, `caption`, `stats` |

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
