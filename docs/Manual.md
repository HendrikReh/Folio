# Folio – Manual

*Deutsch: [Handbuch](Handbuch.md)*

Folio manages a large library of photos on the Mac: viewing, rating, tagging,
developing and exporting. The originals stay where they are and are never
changed. This manual describes version 0.14.0.

Anyone who tests Folio or works on the code finds what is missing here in the
[Test Manual](TestManual.md) and the [Developer Guide](DeveloperGuide.md).

The [Folio Noncommercial License](../LICENSE) allows noncommercial use only.
Paid client work, photos meant for sale or paid licensing, and paid courses
require separate permission. You keep your rights in your photos.

## Contents

1. [The essentials first](#1-the-essentials-first)
2. [First steps](#2-first-steps)
3. [The window](#3-the-window)
4. [Finding photos](#4-finding-photos)
5. [Viewing: loupe, rating, flag](#5-viewing-loupe-rating-flag)
6. [Organising: collections, keywords, stacks](#6-organising-collections-keywords-stacks)
7. [Cleaning up](#7-cleaning-up)
8. [Developing](#8-developing)
9. [External RAW developers and image editors](#9-external-raw-developers-and-image-editors)
10. [Map, similar photos, people](#10-map-similar-photos-people)
11. [Exporting](#11-exporting)
12. [Previews and working without the volume](#12-previews-and-working-without-the-volume)
13. [XMP sidecars](#13-xmp-sidecars)
14. [Backups and restoring](#14-backups-and-restoring)
15. [Settings](#15-settings)
16. [Keyboard shortcuts](#16-keyboard-shortcuts)
17. [Command line](#17-command-line)
18. [When something is wrong](#18-when-something-is-wrong)
19. [Limits of this version](#19-limits-of-this-version)

## 1. The essentials first

- **Originals stay untouched.** Folio never moves a photo and never writes to an image
  file. On import it leaves the photos where they are or, if you want, puts copies of
  them into a folder you choose. Ratings, keywords and develop settings are kept in the
  catalog. Folio never deletes a photo either: rejected photos leave the catalog on
  request, and their files stay where they are.
- **The catalog** is a package, at first `~/Pictures/Folio/Folio.folio`. It holds the
  database, the previews and the backups. You can keep
  [several catalogs](#3-the-window).
- **Upgrading.** The first time this version opens an older catalog, Folio saves a
  backup and then updates the database. Folio 0.12.0 can still open the updated
  catalog, but does not know excluded photos and adds them again when you import their
  folder. It shows smart collections that look for damaged files as empty, see
  [section 6](#6-organising-collections-keywords-stacks). A catalog you used with
  version 0.13.0 or older opens as a **restricted catalog** the first time. Choose
  **Trust Catalog…** once to allow exports, sidecars and external programs again, see
  [section 3](#3-the-window).
- **Volumes may be missing.** Folio remembers every volume by its identifier, not
  by its name or path. If one is not connected, its photos stay visible in the
  catalog and can be viewed. What needs the original is listed in
  [section 12](#12-previews-and-working-without-the-volume).
- **Language:** German or English, switched in the settings (⌘,).

## 2. First steps

**[Download Folio for Mac](https://github.com/HendrikReh/Folio/releases/download/v0.14.0/Folio-0.14.0-macOS-arm64.zip)** · [SHA-256 checksum](https://github.com/HendrikReh/Folio/releases/download/v0.14.0/SHA256SUMS)

You need Apple Silicon and macOS 15 or later. Unzip the download and drag
`Folio.app` to Applications. The Mac app is signed with Developer ID and notarized by Apple.

To build from source instead, install Xcode 16 or later and run this command
in the project folder.

```bash
swift run -c release Folio
```

![Folio's empty window with the Add Photos or Folders button in the middle and Import at top right](assets/screens/start-en.webp)

1. Open Folio. A new catalog is empty and looks like the picture above.
2. Click **Add Photos or Folders …** in the middle, **+ Import** at top right or press ⇧⌘I. In
   **Add Photos or Folders**, select one photo or hold ⌘
   to select several. You can also select folders in the same dialog.
   Click **Add**. Photos you selected one by one are added at once.
3. If you selected a folder or something on a memory card, Folio shows the photos first,
   with those of the subfolders. Untick what you do not want and click **Add … photos** or
   **Copy … photos**.
4. Photos appear in the grid during import. Progress appears at the bottom
   of the window. Import updates are grouped once a second. Rating a photo or
   changing filters requests a fresh grid immediately.
5. Double-click a photo to see it large, press P to pick it or 1 to 5 to give it stars,
   and press D to develop it. G brings you back to the grid. The next section shows
   where everything is.

**Choosing from a folder.** New photos are ticked. Looking at them adds nothing to the
catalog, and Cancel leaves everything as it was.

![The import window with the folders on the left, the ticked photos in the middle, and below them the choice between Add and Copy, the new names and the keywords](assets/screens/import-en.webp)

- The checkbox of a folder on the left stands for all photos in it and below it. Use it
  to leave out the folder of another program, for instance. Click a folder's name to see
  only its photos.
- “All” and “None” tick or untick the photos shown.
- To change several at once, select them as in the grid and click one of their
  checkboxes. Space, P (tick) and X (untick) do the same.
- “In the catalog” marks photos that Folio already has. They cannot be ticked, and
  “Hide photos in the catalog” takes them out of view. “Changed” means that the file is
  another one than Folio read, and ticking it reads it again.
- “Excluded” marks photos you took out of the catalog ([section 7](#7-cleaning-up)). They
  are not ticked, and “All” leaves them alone. Tick them yourself to bring them back.
- Every photo you add gets the keywords in the field at the bottom, besides those from its
  file. Separate several with commas; “Places > Iceland” puts Iceland under Places. The
  buttons beside it suggest keywords from the catalog. Photos already in the catalog stay
  as they are. Photos chosen one by one come in without this field; give them keywords
  with K afterwards ([section 6](#6-organising-collections-keywords-stacks)).

**Adding or copying.** Below the photos you choose what happens to the files. **Add**
leaves them where they are. **Copy** puts copies into a folder of yours and adds those,
which is what you want for a memory card; there it is chosen already.

- Choose the folder once; Folio remembers it. It cannot be on the card.
- Subfolders are named after the day a photo was taken, by the clock of the camera:
  `2019/2019-09-29`, only `2019-09-29`, or none.
- Folio marks a photo “Copy verified” and leaves it unticked only after comparing
  the entire file with a separate, readable file in the catalog outside the card.
  The preview and CLI distinguish missing files, offline drives, failed checks and files without a matching copy. Tick the photo to copy it anyway.
- If the other file differs, is missing or is on a disconnected drive and no other
  copy matches, Folio suggests copying the photo. Photos you excluded stay excluded.
- A RAW, the JPEG of the same name and their XMP files stay together. If the folder already
  has another photo of that name, all of them get a number: `IMG_0001-2.CR2`.
- Folio reads each copy back and compares all of it with what it read from the card. A copy
  that differs is discarded and reported. Folio never replaces a file in your folder.
- **Cancel** at the bottom of the window ends the import after the photo at hand. What is
  copied by then is in the catalog. Import the card again to copy the rest.

**New names for the copies.** Tick **Rename** to name the copies by a pattern of text and
placeholders. The line below shows where the first ticked photo goes and what it will be
called. The files on the card keep their names.

- **Insert** adds a placeholder: `{name}` original name, `{date}` date, `{time}` time and
  `{seq}` running number. `{date}_Iceland_{seq}` gives `2019-09-29_Iceland_0001.CR2`. Date
  and time are those of the camera's clock, and the extension stays.
- For the running number you choose the first number and how many digits it has. The photos
  are numbered in the order of the preview. If the folder already has photos of this
  pattern, the number goes on after the highest.
- A RAW, its JPEG and their XMP files get the same new name. A file that a program made from
  the RAW keeps its addition if the RAW is copied with it: `IMG_1-DxO.dng` becomes
  `Iceland_0001-DxO.dng`.
- Without `{name}` or `{seq}`, photos can end up with the same name. They then get a number:
  `Iceland.CR2`, `Iceland-2.CR2`.
- The menu at the end of the row saves the pattern under a name and brings back saved ones.
  To change one, choose it, edit it and save it under the same name. “Delete Pattern” removes
  one.
- Folio does not note the old name. Keep `{name}` in the pattern if you will need it.

Folio only reads the card. It does not empty or eject it. Before you format it, look at the
result: errors are listed under “Activity” at the bottom of the window. Videos are not
copied.

**From Apple Photos.** Choose **File › Copy from Apple Photos …** and pick photos in Apple's
own window. Folio then loads their originals, shows them as above and copies them into your
folder. New names and keywords work the same way.

- The first time, macOS asks whether Folio may access your photos. macOS has no access just
  for reading, but Folio changes nothing in the library. If you declined, allow it in System
  Settings under “Privacy & Security” > “Photos”.
- You get the photo as it came into Apple Photos, without what you edited there. Of a RAW and
  JPEG pair you get both files, of a Live Photo the picture without its video.
- Originals that are only in iCloud are downloaded, which can take a while. **Cancel** ends it.
- Until they are copied, the originals lie in a temporary folder on the startup disk, which
  needs room for them. Folio deletes the folder after the import or when you cancel.
- Albums, titles, keywords, favourites and corrected dates or places stay in Apple Photos.
- File types Folio does not read, such as GIF, are left out. The bottom line says how many
  photos were not loaded; hold the pointer over it to see why.

On import Folio reads capture data, camera, lens, the place where the photo was
taken and keywords from the file and makes a thumbnail. If an XMP file lies next to
the photo (`IMG_0001.xmp` for `IMG_0001.CR2`), Folio takes keywords, rating and, if
the file comes from Folio, flag and develop settings from it.

Folio turns portrait photos upright. If automatic image rotation is switched off on
a Canon, the file says “upright” even when the camera was held on its side. For RAW
files (CR2) and the DNGs DxO PureRAW makes of them, Folio then looks in the
camera's own data to see how it was really held.

Adding the same folder again later is the way to bring in new photos: only those are
ticked. An interrupted import carries on the same way.

You can also open photos and folders with Folio from the Finder (“Open With”). Folio
adds them to the open catalog at once, a folder too, without copying them, and goes to
their folder. If you
opened photos rather than a folder, they are selected.

Folio supports RAW files (among them CR2, CR3, ARW, DNG) as well as JPEG, HEIC,
TIFF and PNG, whether the extension is written in upper or lower case (`.jpg`,
`.JPG`, `.jpeg`). The import skips hidden files and packages. Folio reads DNG files
from DxO PureRAW and the DNG files Folio exports itself like any RAW
([section 8](#8-developing) and [section 11](#11-exporting)).

**Incomplete files.** If copying a card breaks off, a RAW lacks its end. The preview
embedded in it stands at the beginning and still looks fine. On import Folio therefore
compares the length of the file with what it should hold. An incomplete RAW comes into the
catalog all the same; Activity gives its name and how much is missing at least. Folio
rejects a DNG whose main image is incomplete. [Section 7](#7-cleaning-up) shows where to
find damaged files and how to check the RAW data too.

**DNG import.** Folio also recognises DNGs named
`.tif` or `.tiff`. It checks that the main image's strips or tiles are present
even when the preview looks intact. Uncompressed 8-bit linear DNGs can appear
white in the macOS decoder. Folio reports these files as unsupported.

For **floating-point linear DNGs**, Folio accepts uncompressed Float16 and
Float16 compressed with Deflate and Predictor 3. Without prediction (Predictor
absent or 1), Deflate can produce black or distorted pictures. Folio rejects
that combination and 24-bit or 32-bit floating-point files that macOS cannot
develop. This also protects exports from older catalogs. Keep the original
and use the source application to save a separate 16-bit integer linear DNG
or 16-bit TIFF. Folio's own DNG exports use 16-bit integers and are unaffected.

Folio ignores malformed XMP ratings and accepts whole stars from 1 to 5,
including values written as `4.0`.

## 3. The window

![The library window in Grid. Numbers mark the library, the grid, the photo details, the filter bar, the view switcher, Import and Export, and the filmstrip button](assets/screens/window-en.webp)

1. **Library** on the left. Choose All Photos, Rejected, Duplicates, a folder,
   collection, keyword or person. “Damaged Files” is only there if Folio knows of any.
   Folding a section keeps your selection.
   Expand Navigator to see the focused photo.
2. **Grid** in the middle. Drag the slider at bottom right to change thumbnail
   size. At its right end four photos fill the grid, whatever size the window has.
   The number of selected photos is at bottom left.
3. **Photo details** on the right in Grid and Loupe. The heading names the photo or
   says how many are selected. The histogram uses the
   cached thumbnail, so it works offline. Check fine tonal changes in Develop.
   Rating and Quick Develop act on the selection in Grid and on the current photo
   in Loupe. You can also view metadata and edit keywords, title and caption.
4. **Filter bar** above the grid and the map. Search or filter by camera, lens,
   keyword, rating and flag. A filter that is set stands out in color. The chart
   button at the right opens the timeline below the bar.
5. **Views.** Switch between Grid (G), Loupe (E), Develop (D) and Map (M).
6. **Import and Export.** The button beside them hides or shows the photo details.
7. **Filmstrip** along the bottom in Loupe and Develop. Scroll to browse, click to
   select or double-click to open the loupe. The film icon toggles
   the strip. In Grid it starts hidden and has a switch of its own.

The title bar names the folder, collection, keyword or person you are looking at
and counts its photos. With filters set it reads “4 of 102 photos”. The name of the
catalog follows.

**Activity** at the bottom shows progress. Open it for all jobs, error details,
retries and cancellation. An XMP failure leaves export controls available.

Click a section heading to fold or
expand it. The two sidebar buttons at the top hide or show entire panels.
The “View” menu switches every panel as well.
Drag the inside edge of either sidebar or the top edge of the filmstrip to
resize it. The thumbnails grow with the strip. Develop has its own right panel
width. Folio remembers the sizes and which panels are open. A smaller window
temporarily limits their size so the photo stays visible.

Folio has one library window. In a narrow window, **Filters** opens the secondary
choices and shows how many are set, as in “Filters (2)”. Search and Reset remain on
the bar. The calendar button beside the timeline lets you choose the first and last
month with the keyboard.

**Several catalogs.** One catalog for everything is the simplest way: search, people
and collections work within one catalog only. A second one helps to keep, say, family
and work apart.

Folio trusts catalogs it creates locally. Other catalogs, including restored
databases, open in restricted mode. You can edit the catalog and back it up
inside its package. External writes, app launches and shared settings wait
until you choose **Trust Catalog…** and confirm. Trust only sources you know.
The CLI accepts `--trust-catalog` for one invocation. Inspection commands
remain read-only even with this flag. A catalog on an external volume can become
restricted again after you reconnect the volume. Confirm it once more in that case.

- “File › New Catalog …” asks for a name and a place and creates an empty catalog.
- “File › Open Catalog …”, “File › Recent Catalogs” or a double-click on the `.folio`
  file in the Finder opens another one.
- To switch, Folio quits as usual, with a backup if one is due, and starts again. While
  an import, export, backup, handoff, collection or sidecar write is running,
  wait for it to finish before switching. Quitting stops cancellable batches,
  keeps completed files and waits for pending saves. If the restart fails,
  you can continue in the open catalog.
- If the other catalog is damaged or not a Folio catalog, Folio says so and keeps the
  open one. [Section 14](#14-backups-and-restoring) explains how to restore it.
- Folio starts with the catalog that was open last. If it is not there, for example
  because its volume is not connected, Folio says so and asks. It never puts an empty
  catalog in its place. Once the volume is connected, Folio opens it by itself.
- Presets, external developers and the settings apply to all catalogs. Writing XMP
  sidecars and image analysis are switched on for each catalog separately, and the
  room for previews counts per catalog.
- If the same photo is in two catalogs that both write XMP sidecars, they share its one
  sidecar, and the last change wins. Write sidecars from only one of them.
- To move or rename a catalog, quit Folio first and open it at the new place
  afterwards.

## 4. Finding photos

**Search field (⌘F).** Searches file name, folder, camera, lens, keywords and the
keywords above them, the names of people, title and description.

| Input | Effect |
| --- | --- |
| `island sony` | Both terms must occur |
| `0042` | Also finds inside a word, such as `DSC00042.ARW` |
| `"Kap Verde"` | Quotation marks keep words together |
| `island -sony` | A minus excludes |

Upper and lower case, umlauts and accents do not count: `agypten` finds
“Ägypten”. Esc clears the field.

**Menus.** Camera, lens, keyword, rating (this many stars and up), flag and color label. All
filters apply together. “Reset” clears them; the chosen folder stays.

**Timeline.** Shows the photos taken per month. A click selects a month, dragging
selects a range, another click clears the selection. The chart button in the filter
bar shows or hides the timeline.

## 5. Viewing: loupe, rating, flag

**Loupe.** E, Return or a double-click open the photo large. The arrow keys page
through the photos. Space, Z or a click switch between fitted and 100 %, dragging
moves the part shown. G or Esc lead back to the grid.

When you page quickly, the loupe drops queued loads for photos you have passed.

![The loupe with one large photo, the bar with rating, flag and zoom below it, the filmstrip at the bottom and the photo details on the right](assets/screens/loupe-en.webp)

The half-black circle in the bar below the photo, or View › White Loupe Background,
switches the background between black and white. Folio remembers this preference.
In a narrow window the bar shows fewer buttons. The rest stays in the menus.

**Zoom.** Use the magnifying glasses below the photo or + and −. From Grid this opens Loupe.
**Fit to Screen** (⌘0) keeps the entire photo visible as you resize the viewing
area. Zooming and panning also work in Develop. When cropping or painting,
dragging controls the tool instead of moving the photo.

**Rotation.** The curved arrows in the bottom bar or Photo › Rotate Left (⌘[) and Rotate
Right (⌘]) turn the photo by 90°. On a German keyboard the keys are ⌘Ö and ⌘Ä, as the menu
shows. The crop turns with it. In Grid this affects the
selection, in Loupe and Develop only the photo on screen. Undo with ⌘Z.
The rotation appears in exports and leaves the original unchanged.

**Color labels.** In the Rating section, choose red, blue, yellow, green or
cyan, or click the slashed circle to clear the label. Photo › Color Label and
the grid context menu offer the same choices. Filter by color or save the filter
as a smart collection. Labels belong to the catalog and its backups. Folio
does not write them to XMP or exported files.

**Rating.** The keys 1 to 5 give stars, 0 takes them away.

**Flagging.** P flags a photo as picked, X as rejected, U removes the flag.

**On to the next photo.** Turn on “Photo › Auto Advance” and Folio goes to the next
photo after each of these keys. Without it, Caps Lock does the same for as long as it is
on. With several photos selected in the grid the selection stays.

**Title and description (T).** T, “Photo › Title and Description …” or the speech
bubble in the loupe's info bar open two fields: the title, one line, and the
description, which may have several. Return in the title or ⌘ and Return save. If
several photos have different texts, the field says “Mixed”; what you leave
unchanged stays as it is on each photo, and a field you empty removes the text from
all of them. The loupe shows the title in the info bar and the description when the
pointer rests on it. Titles and descriptions that a file or its sidecar holds
already (IPTC or XMP, from Lightroom for instance) are taken over on import where
Folio has none of its own.

In the grid the keys apply to all selected photos, in the loupe to the one shown.
The same commands are in the “Photo” menu. Press ? for a list of all keys.

## 6. Organising: collections, keywords, stacks

**Collections** do not depend on the folders. A photo can be in several.

- *Collection:* create one with the **+** next to “Collections” and put photos into
  it with “Photo › Add to Collection”. The Delete key takes a photo out again; it
  stays in the catalog.
- *Smart collection:* has a rule instead and always shows the photos that match it.
  Create one with “File › New Smart Collection …” or the **+**. Filters that are set are
  there as conditions already.

**The rule of a smart collection.** Choose whether photos meet all conditions, at least
one or none of them. A condition looks at the rating (at least, exactly or at most), the
flag, one or more color labels, a keyword, a person, faces, the capture date, the camera,
the lens, a folder, a collection, the search text, duplicates or damaged files. + adds a
condition, − removes one. At the bottom you see how many photos match. A folder counts without its
subfolders, a keyword with those below it. To change the rule later, choose “File › Edit
Smart Collection …” or “Edit …” in the context menu. A place from the map or a rule
within the rule stays as one condition that you can only remove. Folio 0.11 and earlier
shows a collection whose rule has new parts as empty, Folio 0.12 one with damaged files; its
tooltip in the sidebar says why.

![The rule of a smart collection with three conditions and the number of matching photos at bottom left](assets/screens/collection-en.webp)

**Groups of collections.** A group holds collections and other groups, such as “Travel”
with one group for each trip. Create it with “New Collection Group …” in the **+** menu, or
inside another group with the context menu of that group. A group shows the photos
of all collections in it, also of those in the groups inside it. A photo that is in several
of them counts once. Click the arrow to fold a group away. Deleting a group deletes nothing
else: what is in it moves up one level. The commands in the File menu create a collection
in the selected group. Folio 0.11 and earlier shows all collections in one list.

**Moving collections and groups.** Drag them in the sidebar. A frame shows where they go:

- onto a group: into it,
- onto a collection: next to it, so into the same group,
- onto the heading “Collections”: back to the top level.

A group takes everything in it along. It cannot go into itself or into a group inside it.
“Move To” in the context menu does the same without dragging, and ⌘Z undoes either.

macOS supplies the “File”, “Edit” and “View” menus. They are called “Ablage”,
“Bearbeiten” and “Darstellung” when the system runs in German.

**Keywords.** K opens the keyword dialog for the selected photos: type names
(several separated by commas), take suggestions, remove existing ones. “Island”
and “island” are the same keyword. The sidebar lists all keywords. Renaming applies
to all photos; if the new name exists already, Folio merges the two.

**Keywords in a hierarchy.** A keyword can stand below another one, such as
“Iceland” below “Places”:

- In the keyword dialog, “Places > Iceland” creates both and arranges them that
  way. A keyword that has a place already keeps it.
- In the sidebar, a keyword's context menu creates a sub-keyword (“New
  Sub-Keyword …”) or puts it somewhere else (“Move To”). “File › New Keyword …”
  creates one below the selected keyword.
- A keyword also shows the photos of its sub-keywords, and its number in the
  sidebar counts them. The search field finds them too: “places” finds a photo with
  “Iceland”.
- A deleted keyword hands its sub-keywords to the one above it.
- Sidecars and exports list a photo with “Iceland” under “Places” too. In sidecars
  the hierarchy is written the way Lightroom writes and reads it, and an import
  takes it over from there.

**Stacks** gather photos that belong together into one place in the grid, such as
a RAW and its developed version.

- ⌘G stacks the selected photos, ⇧⌘G dissolves stacks.
- S expands all stacks and collapses them again.
- A filter also finds photos inside a stack: if the top photo does not match,
  Folio shows the first one that does.

## 7. Cleaning up

**Rejected.** This entry in the sidebar gathers every photo rejected with X. U takes
a rejection back. “Exclude … from the Catalog …” and a confirmation take the photos
shown out of the catalog, with their ratings, keywords, collections and edits. The
files and their XMP files stay on the drive unchanged. The volume need not be connected.

Excluded photos stay out when you add their folder again; they are marked there and not
ticked. To bring them back:

- Tick them when you add their folder, or open the photo itself with Folio.
- “File › Add Excluded Photos Again …” reads in all of them whose volume is connected.
- `folio-cli import --include-excluded` does it for one folder.

They come back with what their files and XMP files say. What you had given them only in
Folio is gone. If the photo was replaced by another one of the same name, Folio reads
the new one in as usual.

Wait until search and the sidebar finish updating before you exclude photos. Folio
remembers the photos shown when you were asked and checks their rejection once more.

**Duplicates** shows possible duplicates: files whose size, first and last megabyte match.
One of them can still be damaged in between, so do not delete a copy in the Finder on the
strength of this list. “Reject Surplus Copies” compares the whole
files across the catalog. Offline, unreadable or different files and groups
with different edits, captions or named faces stay for inspection in Activity.
For verified groups the keeper gets the keywords, collections and best rating.

**Damaged Files** is in the sidebar as soon as Folio knows of any. It holds photos whose
file is incomplete or whose RAW data is damaged. The photo details say which under
“Condition”. The picture in the grid is often only the embedded preview. Folio cannot
repair such files: get them back from a backup to the same place and choose “Check Again”.
If the file is intact, the mark goes away.

The import only looks whether new files are complete. “Photo › Check Originals for Damage”
reads the RAW data too, for the selection or, if no photo is selected, for all photos
shown. That way you can also check what has been in the catalog for long. The files are
only read, and their volume must be connected. A large library
takes a while: 69,525 RAWs and TIFFs on an external SSD took 36 minutes on a Mac with an
M4 Pro that was busy with other work. You can cancel the check in Activity; what was checked
so far stays noted.

| Format | Is the file complete? | Is the RAW data intact? |
| --- | --- | --- |
| CR2, losslessly compressed DNG | checked | checked |
| ARW, NEF, RAF, TIFF, other DNGs | checked | cannot be checked |
| CR3, ORF, RW2, JPEG, HEIC, PNG | cannot be checked | cannot be checked |

## 8. Developing

D opens the develop view for the selected photo. Every change is only a setting in
the catalog: the original stays as it is, and every step can be undone (⌘Z) or
reset altogether.

Folio uses process version 1 for edits, including older edits without a
version number. If an edit needs another version, Folio cannot render it.
Export reports that photo and continues with the others. Open the catalog
with a version of Folio that supports the edit to export it.
Develop shows a notice and leaves the settings read-only. Pasting, rotating
or resetting a selection that includes such a photo leaves the entire selection
unchanged. Saving over a preset with unsupported settings is also blocked.

New edits record the current version. For an older edit without a number,
choose **Record Version 1…** below the presets in Develop. The picture
already uses version 1, so only the number changes. Cancel leaves the edit
alone. Confirm records the number and ⌘Z removes it again. Applying a preset
or pasting settings keeps the target photo’s version.

**Will a photo always look the same?** The process version fixes how
Folio interprets the controls. Core Image on your Mac still decodes the
RAW. A macOS update or a different camera model can change the available
noise reduction, brightness or color. Compare the same original at the
same size and color profile. A smart preview already has a tone curve.

A linear DNG exported by Folio contains developed pixels. Another reader may apply its own
tone curve or interpret the exposure differently. If the appearance matters
for delivery, also keep a full-size 16-bit TIFF with its color profile.
Check a few representative photos before updating a production system.

The same protection applies to unfamiliar settings inside an edit, even
with version 1. Import keeps the original recipe. Updating ratings or
keywords in an XMP sidecar preserves an unsupported recipe already there.
Folio omits face positions when it cannot verify the edited frame.

![The Develop view with the photo in the middle and the histogram and controls on the right](assets/screens/develop-en.webp)

Open **Curve Points** to add and remove points and adjust input and output with
the keyboard. The two endpoints have fixed inputs. **Crop Percentages** adjusts
left, top, width and height. Changing a dimension switches to the free aspect ratio.
Use ⌘Z and ⇧⌘Z for ratings, flags, pasting and resetting settings. Each command
applies to its original photos even after a filter change.

**Controls on the right.** Click a heading to open or close its section.
Double-click the handle, track, label or displayed value to reset just that
slider. For example, resetting **Sharpening** leaves **Radius** unchanged.
Press ⌘Z to undo the reset.

**Temperature** and **Tint** each return to their own starting value. When
working from a smart preview, Folio uses the camera values saved with the
edit if available. Choose **As Shot** to reset both together.

| Section | Controls |
| --- | --- |
| White Balance | Temperature, Tint, “As Shot” |
| Tone | Exposure, Contrast, Highlights, Shadows, Whites, Blacks |
| Presence | Vibrance, Saturation |
| Black & White | Filter presets, Channel Mixer, color brightness and Split Toning |
| Tone Curve | For all channels or Red, Green, Blue. Dragging on the curve sets a point and moves it; dragged out of the field it disappears |
| Color (HSL) | Hue, Saturation and Luminance for eight colours |
| Detail | Sharpening with Radius, Noise, Color Noise |
| Local Adjustments | Gradient, Radial, Subject, Select Sky, Brush and Luminosity Mask, see below |

**DNG from DxO PureRAW.** These files are denoised already and no longer split into
the single colour points of the sensor (linear DNG). The “Noise” control works on
them as a filter of its own; “Color Noise” is missing because Apple's RAW decoder
does not offer it for such files. A PureRAW DNG mostly needs neither.

**Clipping warnings.** A filled triangle on the histogram indicates clipping.
Click the left triangle to mark clipped shadows blue or the right one to mark
clipped highlights red. Click again to turn either warning off. Both choices
are remembered. The warnings check individual RGB channels in the displayed
preview. Red takes priority where both apply. In Grid, check the focused
thumbnail. The overlays stay out of exports.

Changing a control ends **Before** comparison so you can see your edits.
HSL affects only the selected color range. Increase Sharpening before adjusting
Radius. Zoom in to judge fine detail.

**Black & White.** Choose **B&W** for a
monochrome print or **Color** to keep the colors while changing their brightness.
**Off** lets you compare the mix with the photo before conversion.

1. For a landscape with white clouds, try **Orange** to darken blue skies.
   Compare **Blue** to see how much detail it reveals in the sky. **Neutral**
   uses the photo’s luminance. Cyan, Magenta and Yellow average two channels.
   **IR Look** simulates bright foliage with extra green. It cannot recover
   infrared light that the camera did not record.
2. **Strength** moves from neutral at 0 through the current mix at 100 and
   exaggerates the separation above 100. In **Channel Mixer** the three
   weights always total 100%. Change **Brightness** in stops to move grays too.
   Watch the histogram triangles for clipping, especially with negative weights.
3. **Lighten or Darken Colors** fine-tunes eight color ranges. In **Split
   Toning**, start with Sepia, Cool or Cool / Warm. Set the shadow and highlight
   strengths and hues separately. A strength of zero removes that tint.
4. **Shuffle** tries a new mix. Use Undo and Redo to compare variations. The
   bookmark saves just the mix under a name on this Mac. Use a Develop preset
   to include the rest of the photo's adjustments. **Reset** resets this mixer.

**Crop (R).** Shows the frame: drag the handles, choose an aspect ratio (Free,
Original, 1 : 1, 3 : 2, 4 : 3, 5 : 4, 16 : 9), level the horizon with “Straighten”,
turn the photo in quarter turns. Return, Esc or “Done” close the tool. This is also
where you turn a portrait photo that lies on its side because Folio finds nothing
in the file about which way up it is: “Rotate Left” or “Rotate Right”, then “Done”.

**Local adjustments** change only part of the picture, each with Exposure,
Contrast, Saturation and Warmth:

- *Gradient:* runs from one point (full effect) to a second one (none), for example
  for a sky that is too bright.
- *Radial:* an ellipse with a soft edge.
- *Subject:* Folio finds the subject in the foreground by itself. “Invert” makes it
  work on the background instead.
- *Select Sky* finds the sky on your Mac.
  Check the magenta **Overlay** along the horizon. The new mask starts with
  all adjustments at zero. Try lowering **Exposure** to bring out cloud
  detail. **Feather** softens the edge. **Invert** selects the rest of the
  photo. Use **Mask** for a grayscale view or **Photo** to see the result.
- *Brush:* you paint the mask with the mouse. The circle shows the size; the keys
  [ and ] or the “Size” control change it, “Feather” the transition. With Option
  held down or with “Erase”, the brush takes paint away again; “Clear” takes all
  of it away. Esc stops painting, “Paint” takes it up again. Every stroke can be
  undone with ⌘Z. The strokes lie on the photo, not on the crop: a later crop or
  turn does not move them.

**Checking a sky selection.** Inspect fine branches, reflections and open
water, especially when the horizon is out of frame. If Folio finds no sky,
it adds no mask. You can still paint the area with **Brush**. When you
paste settings, Folio finds the sky separately in each photo. A sky mask
has no effect where no sky is detected, even with **Invert** on. If you
worked on a smart preview, check the selection again with the original
connected. Use 0.11.0 or later to reopen these edits. Version 0.10.1
can interpret a sky mask as a gradient.

**Luminosity Mask.** To bring out detail in a
bright sky, open **Local Adjustments › Luminosity Mask**. The first view shows
the selection in grey. White receives the full adjustment, black receives none
and grey receives a share. A new mask leaves the photo unchanged.

1. Choose **Lights** and try level **2** or **3**. Higher levels progressively
   isolate the brightest tones. **Darks** works the same way for deep shadows.
   **Midtones** starts with a gentle effect and covers a wider range at higher
   levels. **Invert** reverses the selection.
2. Lower **Exposure** slightly. Moving a slider returns to the photo. Use
   **Mask** to check the selection again. Clipping colours stay hidden
   while you view the mask.
3. Check other bright areas too. The mask follows brightness everywhere in the
   frame. Global tone changes update the selection. Local adjustments leave it
   in place. Copying settings to another photo recalculates it there.

**Selecting by brightness or color.** Choose **Photo**, **Mask**
or **Overlay**. Magenta indicates selected pixels. On a gradient, subject, sky or
brush, turn on **Limit by Tone or Color** to restrict that shape further.

- **Source** can follow the finished global mix, the luminance before B&W,
  a primary or complementary channel, saturation, vibrance, hue, edges or texture.
  Choose **Hue** and use the eyedropper on the color image. Set the tolerance.
  This works even if the global mix is monochrome. **Use Source Color** brings
  color back inside the selection, starting from the photo before local edits.
- **Levels** uses the five strengths above. **Zone** isolates a brightness
  around a center. Pick one of eleven swatches or sample the source in the photo
  with the eyedropper, then adjust Width. **Range** selects between two limits.
  **Falloff** softens the transition outside them. **Refine Mask** changes
  coverage and blur. Inverting applies to the complete selection.
- **With Mask** links to an earlier mask. Intersect, add, subtract or take
  the difference. To dodge only the bright part of a face, make a Subject mask,
  hide its adjustment with the eye, then intersect a Lights mask with it.
  The eye keeps the selection available. Deleting the earlier mask removes
  its link. The double-square button duplicates a mask.
- **Draw on Photo** places a gradient with one drag. For Radial, drag from
  the center to a corner of the ellipse's bounding box. Try a soft band or a
  reflected gradient and adjust the midpoint. For a fade to transparent,
  enable **Color Fill** and pick black, white or another color.
- For the brush, **Opacity** limits each stroke. **Flow** builds up within it.
  **Hardness** controls the edge. Shift-click connects to the last point.
  The numbered slots save size and tip settings on this Mac. Click an empty
  slot to save, a filled one to recall, or use its menu to overwrite or delete.
- Under **Compare Blends**, hover to preview a blend and click to apply it.
  You can remember the current opacity for that mode. **Local Black & White**
  gives this selection its own mixer. **Local Tone Curve** shapes contrast
  inside the mask. Choose **Use Source Color** for a second
  conversion of a region in an already monochrome image.

**Save Mask as TIFF…** writes the cropped, rotated coverage as a separate
16-bit grayscale file. With an offline original the smart preview limits the
resolution. Ordinary exports always show the adjusted photo. Folio stores
the settings with the edits, including in its XMP sidecar if enabled. Older
versions may ignore or misinterpret new masks and mixes. Use the same or a
newer version when reopening these edits.

**Comparing.** Holding M or the `\` key down shows the photo as it came.

Next to the name of a section, a dot marks changed settings. The curved arrow at
the right resets this section only, also while it is folded. The arrow is dimmed
while nothing in the section has changed. In “Local Adjustments” it removes all
masks. ⌘Z brings the settings back.

**Applying to other photos.**

- “Copy” (⇧⌘C) and “Paste” (⇧⌘V) carry the settings over to the photo shown or the
  selected photos. The crop is not carried over.
- *Presets* are named settings: “Save as Preset …” and “Apply Preset” in the
  “Develop” menu, or the “Presets” menu above the controls. They apply to every
  catalog on this Mac. Folio takes over the presets of a catalog when you open it. If
  two have the same name but different settings, it keeps both and numbers one of them.
- “Reset Develop Settings” puts the photos back to how they were taken.

Developed photos carry a sign ◐ in the grid. Thumbnail and preview follow the
develop settings shortly after you leave the view.

## 9. External RAW developers and image editors

Folio can hand photos to another program and bring back what it makes. There are two
kinds of program, set apart by what they get:

| | Gets | Example |
| --- | --- | --- |
| RAW developer | the original | DxO PureRAW |
| Image editor | the developed photo as a TIFF | Affinity |

**Setting up.** Settings › External Developers › “Add App …”. “Gets” says which kind
the program is. Folio enters an installed DxO PureRAW and an installed Affinity by
itself. The list applies to all catalogs on this Mac; another catalog takes over
changes when Folio opens it. If it still waits for results of a developer you removed,
it keeps that one until then.

**Handing over.** “Photo › Edit In” or the context menu in the grid.

**RAW developers.** Folio always hands over the original, even when a developed
version is selected. In the settings you say where the program puts its results (a
subfolder next to the original, beside the original or one fixed folder) and which file
types count. As long as hand-overs are open, Folio watches the result folders and
collects finished files by itself. “Photo › Collect Results” does the same at the press
of a button. The result comes into the catalog, is stacked with its original, lies on
top and takes over rating, flag, color label, title, description and keywords where it
has none of its own. It does not take over your develop settings, because they were made
for the RAW; ⇧⌘C and ⇧⌘V copy them.

**Starting in PureRAW.** You need not begin in Folio. In PureRAW choose “Export to
application” for the processed photos, then “Select software” and Folio. Folio brings
the results into the catalog, goes to their folder and selects them. If you are
developing a photo at that moment, Folio stays there and only imports.

**Stacking at import.** Folio stacks the result of a RAW developer on its RAW whenever
it imports either of them, in any order and from any folder. Three things must agree:
the file names the program that wrote it, its name begins with the RAW's name
(`IMG_0042-DxO.dng` for `IMG_0042.CR2`), and the capture time is the same. If several
RAWs fit equally well, Folio stacks nothing and says so. “Photo › Find Older Results”
does the same for photos that are in the catalog already, and also looks through the
result folders.

**Image editors.** Folio writes the photo as you developed it into a TIFF with 16 bits
in Display P3 and full size, named `…-Edit.tif`, and opens it. The settings say where
these files go; at first they lie beside the original. The TIFF is stacked with its
photo at once, lies on top and takes over rating, flag, color label and keywords.

- **Every save arrives.** Save in the editor and Folio shows the new picture a few
  seconds later, however long ago you opened it. What you save while Folio is closed or
  the volume is away, it reads at the next start or once the volume is back.
- **Keep the layers.** Affinity asks at the first save. Choose “Save with layers”: that
  writes into the same file. Folio does not follow a file you save under another name
  or as an Affinity document.
- **Carry on editing.** “Edit In” for such a TIFF opens the file itself, with its
  layers. Do so rather than starting from the photo below it, which makes another
  copy, `…-Edit-2.tif`.
- **What Folio keeps.** Only the picture comes from the saved file. Rating, keywords,
  title and description stay as they are in Folio.
- **Developing a copy.** You can develop the TIFF in Folio too. The editor does not see
  that: it gets the file as it is, and your settings stay on top of it in Folio.

A TIFF of a 24-megapixel photo is about 145 MB, with layers more. For more than ten
photos at once Folio asks first. A photo whose original is on a volume that is not
connected cannot be opened in an editor.

## 10. Map, similar photos, people

**Map (M).** Shows where the photos that match the filter right now were taken.
Photos close to each other share a mark showing their number; as you zoom in, the
marks split up. A click on a mark shows its photos in the grid. The filter bar
then shows “Place”; a click on it clears the choice. Only photos in which the
camera stored where they were taken appear on the map; a photo taken without GPS
reception has no place. The map needs an internet connection.

**Image analysis.** “Similar Photos” and everything about people need the image
analysis. It is off at first. Once it is switched on (Settings › General › Image
analysis), Folio looks at the thumbnail of every photo once and remembers what it
looks like. It looks for faces on the standard preview where there is one, else on
the thumbnail, where small faces escape it. That happens in the background on this
Mac; nothing is sent anywhere. New photos are added after every import.

**Show Similar Photos** (“Photo” menu). Shows, for the selected photo, the photos of
the whole catalog that look like it: the same subject, the same scene, a series.
The filter bar then shows “Similar Photos”.

**Naming people.** The loupe shows the photo's faces above the info bar, from left
to right; the button with the person symbol in the info bar hides and shows them.
A click on a face asks for the name: type it, or choose someone named before. If a
face looks like someone who has been named, “Name?” stands below it with ✓ and ✗.
✗ means “not this person”, and Folio does not ask about it again.

- Folio never assigns anyone by itself; it only suggests. Its features describe
  what a part of a picture looks like, not a face in particular: light and
  surroundings count too, and two people on the same photo often look more alike
  to it than one person on two photos. Check every suggestion.
- Someone already named on a photo is not suggested for another face of the same
  photo.
- The sidebar lists everyone named under “People”, with their number of photos. A
  click shows their photos, the name finds them in the search field too, and a
  smart collection can have a person as its rule.
- In a person's context menu, “Review Suggestions …” shows the faces without a name
  that look most like them, with ✓ and ✗ on each. “Rename …” (a name that exists
  already merges the two) and “Delete …” (the faces lose the name, the photos stay)
  are there too.
- Sidecars and exports name the people on a photo (IPTC “Person Shown”) and, as
  long as the photo is developed without crop or turn, where their faces are: as
  face regions after the standard of the Metadata Working Group, which Lightroom
  and digiKam write too. Whether those programs read Folio's regions has not been
  tried yet.
- If a file or its sidecar names people with face regions on import, Folio takes
  them over. A region lying on a face the image analysis found gives that face the
  name; otherwise a face is added.

The “People” menu in the filter bar shows photos with or without faces.

## 11. Exporting

“File › Export …” (⇧⌘E) exports the selected photos, or every photo shown if none
is selected, as they are developed.

![The export dialog with private sharing, format, quality, size and metadata](assets/screens/export-en.webp)

| Setting | Meaning |
| --- | --- |
| Format | JPEG, HEIC, TIFF (16 bits), PNG or DNG |
| Quality | For JPEG and HEIC |
| Color depth | For PNG: 8 bits per channel for the web, 16 bits for further editing |
| Color profile | sRGB for the web and print services, Display P3 for Apple devices; not for DNG |
| Size | Original size or a long edge in pixels |
| Output sharpening | Makes up for the softness that scaling down brings |
| Share privately | Number files from 0001 and omit photo and catalog metadata and the watermark. Faces and places can still be recognizable in the picture. |
| Include metadata | Capture data, camera, keywords, rating, title and description |
| Include the location | Switch it off before a photo goes online |
| Include people | The names of people and, without crop or turn, where their faces are. Switch it off if strangers should not learn who is on the photo |
| File name | A template with placeholders, see below |
| Watermark | Text in the lower right corner of the picture |

**Share privately** starts off. Switch it off again to restore your usual
metadata, name and watermark settings. Folio remembers all choices, including
private sharing, only after you confirm the destination folder. Cancel the
sheet to discard changes. Reset restores the defaults in the sheet.

Placeholders in the file name: `{name}` original name, `{date}` date, `{time}`
time, `{seq}` running number, `{rating}` stars. Example: `{date}_{name}` gives
`2025-03-02_IMG_0042.jpg`.

**PNG with 16 bits** holds the same picture as a TIFF, compressed without loss. At
18 megapixels a file has about 100 MB instead of 27 MB with 8 bits, and one photo
takes about three seconds. JPEG and HEIC always have 8 bits per channel, TIFF and
DNG 16.

**DNG** is meant for further work in a RAW developer. This has been checked with
RawTherapee; Lightroom and Adobe Camera Raw read linear DNGs too, but nobody has
tried them with Folio's files yet. Folio writes the developed picture as a linear
DNG: 16 bits per colour, compressed without loss, with a preview in JPEG format.
White balance, exposure, crop and all other settings are applied in it already;
the file does not hold the camera's sensor data, so it does not replace the RAW.
With “Include metadata”, the file can carry camera and capture data, keywords,
rating, title, description and people.

Folio keeps the capture time's UTC offset on DNG
import and export. With metadata enabled, it records the original camera RAW
name when known, including on re-export from a DNG. A smart preview supplies no
original name. Turning metadata off also omits that tag. Choose `{seq}` as the
filename template if the output filename should also hide the source name.
Very small RAW exports keep the entire chosen crop or frame. New DNG exports
also resolve ExifTool's warnings about the missing XMP packet wrapper and the
IPTC field type.

When you reduce a linear DNG, for example from DxO PureRAW, Folio now avoids
the dark one-pixel edge that could appear at sizes such as 1024 × 683. To fix
an existing export, export again from the original with the same edits.

**Small DNGs.** New narrow exports such as a
213 × 320 portrait open without shifted rows in LibRaw and RawTherapee 5.13.
For an older portrait that shows stripes there, export it again from Folio.

LibRaw 0.22.2 and RawTherapee 5.13 require **at least 22 px on each side**
of a DNG. Both open a 32 × 22 px image and reject 32 × 21 or 21 × 32 px.
Folio keeps the requested dimensions and can reopen the DNG down to 1 × 1 px.

For RawTherapee, choose **TIFF** and **sRGB** in Folio and keep the same
crop and export size. Folio writes 16 bits per channel. If you already have
a tiny DNG, open it in Folio and export it as a TIFF at original size.
In RawTherapee choose **Neutral** and leave off the +0.5 EV DNG profile.
RawTherapee preserved all 102 sizes we tested. LibRaw itself cannot read
these TIFFs.

Folio writes DNGs of at least 100 KiB so macOS can identify the full image.
It also opens older, smaller exports at their original resolution without
changing the file. If an earlier export already saved only the thumbnail,
export again from the intact original.

- Folio turns off Apple's gamut mapping and contrast boost when it reopens
  these exports. Other readers using Apple's defaults can mute saturated
  colours. A thumbnail may show the embedded JPEG instead.
- For a close visual match across applications, export a 16-bit TIFF with its
  colour profile and view it in a colour-managed application.
- Whatever is brighter than white in the developed picture is clipped, as with
  TIFF.
- A DNG file at full size is about three times as large as the RAW, 65 to 100 MB
  at 18 to 24 megapixels: as large as the DNGs of DxO PureRAW and a good half the
  size of a TIFF. One photo takes about two seconds.

**White balance.** Folio keeps the D65
profile. When you reopen a Folio DNG, “As Shot” returns to the colours you
exported. To change the original camera white balance, edit the camera RAW.
Adobe’s DNG SDK showed a colour cast with the current profile. A trial
profile with two white points (D50 and D65) corrected that cast, but moving
the temperature from 5000 to 6500 K then had little effect in Folio and
the SDK. Lightroom and Adobe Camera Raw remain untested.

**RawTherapee 5.13.** With the Neutral processing profile, Folio DNGs appear
half a stop too dark. Folio includes an
optional partial profile to match the brightness before editing.

1. Save [Folio-Neutral-Plus-0.5.pp3](../profiles/rawtherapee/Folio-Neutral-Plus-0.5.pp3)
   as a `.pp3` file. On GitHub, use “Download raw file”.
2. Open a fresh Folio DNG and select **Neutral** in Processing Profiles.
   Leave the fill mode button off and choose “Load a profile from file”.
   Select the saved `.pp3`. It sets exposure compensation to **+0.5 EV**,
   switches off automatic exposure and histogram matching, and selects
   `RTv4_Rec2020` for output to preserve saturated colours.
3. For the web, convert the result to sRGB. For a wide-gamut TIFF, keep the
   selected output profile embedded.

Use this correction only for Folio DNG exports.
Auto-Matched Curve adjusts each image differently. Adding half a stop
on top of it can make the picture too bright.

Folio never overwrites an existing file but adds a number (`…-2.jpg`). At the end
the status line says how many photos were exported; “Show in Finder” opens the
folder.

## 12. Previews and working without the volume

Folio keeps four kinds of preview in the catalog:

| Preview | Size | What for |
| --- | --- | --- |
| Thumbnail | 320 px | Grid. Made by every import and always kept |
| Standard | 2560 px | Loupe and large thumbnails in the grid |
| 1:1 | full resolution | 100 % view in the loupe |
| Smart preview | 2560 px | Developing and exporting without the original |

Standard and 1:1 previews are made in the background after the import (depending on
the setting), when a photo is viewed in the loupe or large in the grid, or with “Photo › Previews › Make
Standard Previews” and “Make 1:1 Previews”. Standard previews take up no more than
the room set for them; when it is full, the ones not viewed for longest go. 1:1
previews are deleted a few days after they were last viewed.

**Smart previews** are made on request only: “Photo › Previews › Make Smart
Previews”, for the selection or for every photo shown. They take about 1 MB per
photo and are never deleted by themselves.

**Thumbnails** are written by Folio on import and after that only when the file
changes or the photo is developed. The thumbnail of a RAW is as bright as the photo in
the loupe. The preview before an import shows the picture the camera embedded instead,
which can be brighter. If a thumbnail is wrong, for instance because it
is squeezed or damaged or lies on its side, “Photo › Previews › Make Thumbnails
Again” makes it again from the original: for the selection or, if no photo is
selected, after a confirmation for every photo shown. The grid shows the new
thumbnails at once. A thumbnail that cannot be decoded at all Folio makes again by
itself when the grid shows the photo and the original can be reached.

- The originals are read for this and not changed.
- A developed photo gets the thumbnail of its develop settings again.
- If the catalog shows an older DNG at thumbnail size, for example 256 × 46
  instead of 320 × 58, select it and use “Photo › Previews › Make Thumbnails Again”
  with the original connected. Folio corrects the dimensions and removes
  outdated previews. Make a new smart preview if you need one.
- A Canon portrait photo that version 0.7.0 or earlier read in lying on its side
  stands upright afterwards. Folio removes its larger previews and its smart
  preview in the process, because they show the picture lying down. Standard and
  1:1 preview are made again when the photo is viewed; you make the smart preview
  again if you need it.
- A DNG made from a Canon photo with Highlight Tone Priority, for instance by
  Lightroom's noise reduction, was too dark in the loupe up to version 0.13.0. Folio
  removes its larger previews and its smart preview too; what was said above holds for
  making them again.
- Photos whose volume is not connected are skipped; the status line gives their
  number, and their thumbnail stays as it is. The same goes for a photo whose
  original is missing or cannot be read.
- The work runs in the background and can be cancelled in the status line. What is
  done stays.
- If the image analysis is switched on, it looks at these photos again afterwards.

What works without a connected volume:

| Task | Possible without the volume? |
| --- | --- |
| Searching, filtering, rating, tagging | Yes |
| Viewing in the loupe | Yes, with the largest preview there is |
| Developing | Yes, if there is a smart preview |
| Exporting | Yes, with a smart preview, up to 2560 px |
| Handing over to an external developer or image editor | No |
| Making thumbnails again | No, such photos are skipped |
| Excluding rejected photos | Yes, bringing them back needs the volume |

## 13. XMP sidecars

A sidecar is a small XMP file next to the original that holds rating, keywords,
title, description and people where other programs can read them. Folio writes sidecars only if you switch this
on: Settings › Safekeeping › “Write XMP sidecars”.

Switched on, Folio writes rating, flag, keywords, develop settings, title,
description and the named people after every change into `IMG_0001.xmp` (for RAWs)
or `IMG_0001.jpg.xmp` (for other files). The rules:

- What another program wrote into the sidecar is kept, people and face regions
  too: Folio changes and removes only the names it wrote itself or knows in the
  catalog.
- Folio writes where the faces are only as long as the photo is developed without
  crop or turn, and only if existing face regions fit the picture's size. Regions
  a program wrote for a picture of another shape stay as they are.
- A sidecar that Folio cannot read is left untouched.
- Photos Folio knows none of this about get no sidecar.
- Photos on volumes that are not connected are caught up as soon as the volume is
  back.
- Switched off, existing sidecars stay as they are.

Folio reimports named people from compatible face regions. Names alone, for
example after a crop or rotation, cannot reconstruct them. Keep catalog backups.
Failed writes stay pending. Folio retries once after an error and checks again
when a volume mounts. After correcting a file or permissions, use **Retry** in
Safekeeping or run `folio-cli sidecars write`. A partial failure returns a nonzero
exit status. An edit made during a write stays queued for the next pass.

## 14. Backups and restoring

A backup is a copy of the catalog database: ratings, keywords, collections and
develop settings. Photos and previews are not part of it. A copy of your
presets and external developers is.

Settings › Safekeeping:

- **Back up automatically:** never, once a day, once a week (the default) or every
  time Folio quits. The backup is written when Folio quits.
- **Keep backups** applies only to recorded backups of this catalog. Each
  catalog has its own folder at a shared destination. Older, unregistered
  backups stay untouched. Pass their file path to `backup verify` or `backup restore`.
- **Folder:** the default is the catalog itself. A folder on another volume also
  protects against the failure of the catalog's own volume.
- **Back Up Now** writes a backup at once.
- **Check Catalog** checks the database for damage.

Before a new version of Folio changes the database, Folio writes a backup by
itself.

**Restoring.** Choose “Restore …” in the list of backups. Folio checks the backup,
quits, and at the next start works with the catalog of that time. What has been
rated, tagged, developed or imported since then is missing. The previous catalog
stays as a file with the backups, including its latest committed changes.
Presets saved since then stay, and those the backup has in addition come back.
The external developers stay as they are now.
Folio sets aside outdated previews in a `recovery-previews-…` folder inside the catalog. Visible thumbnails return first. A matching smart preview works offline. Without either source the tile stays blank.
Close other instances and CLI jobs first. Folio checks that the database has
a supported Folio schema before installing it.

**If a catalog no longer opens**, its list of backups is out of reach. Quit Folio and
use the [command line](#17-command-line):
`folio-cli backup restore <file> --catalog <catalog>`. Unless you chose another folder,
the backups are in the catalog itself: in the Finder, right-click the catalog, choose
“Show Package Contents” and open `backups`. The damaged database is kept there too.

## 15. Settings

“Folio › About Folio” gives the version, the commit the app was built from, the kind
of build, macOS, the Mac and its chip, the catalog schema, the copyright and the
license. “Copy Details” copies all but the copyright and license as text for a bug
report. The text contains no names and no folders. “modified since” after the commit
means that the build contained uncommitted changes; “unknown” means that it was made
without Git.

The settings (⌘,) have three tabs.

**General**

- Language: German or English.
- Previews: which ones an import makes, room for standard previews, how long 1:1
  previews stay.
- Image analysis: switch it on and off, progress, “Analyse Again”.
- Disk space used per kind of preview, with “Empty …”.

**External Developers:** see
[section 9](#9-external-raw-developers-and-image-editors).

**Safekeeping:** backups and sidecars, see sections [13](#13-xmp-sidecars) and
[14](#14-backups-and-restoring).

## 16. Keyboard shortcuts

| Key | Effect |
| --- | --- |
| G | Grid |
| E, Return, double-click | Loupe |
| D | Develop |
| M | Map (in the develop view: show Before while held down) |
| Esc | Back to the grid |
| Arrow keys | Next and previous photo |
| Space, Z | Loupe: fitted or 100 % |
| +, −, ⌘0 | Zoom in, zoom out, fit to screen |
| 0 to 5 | Stars |
| P, X, U | Picked, rejected, remove flag |
| Caps Lock on | After 0 to 5, P, X and U on to the next photo |
| K | Keywords |
| T | Title and description |
| S | Expand and collapse stacks |
| ⌘[, ⌘] | Rotate left, right (⌘Ö, ⌘Ä on a German keyboard) |
| ⌘G, ⇧⌘G | Stack, unstack |
| Delete | Remove from the collection shown |
| R | Developing: crop |
| [ and ] | Developing, brush: smaller, larger |
| ⇧⌘C, ⇧⌘V | Copy and paste develop settings |
| ⌘Z, ⇧⌘Z | Undo or redo ratings, flags, develop changes and moving a collection or group |
| ⌘F | Search field |
| ⇧⌘I | Add photos or folders |
| ⇧⌘E | Export |
| ⌘, | Settings |
| ? | List of all keyboard shortcuts |

The keys without ⌘ only work when the cursor is not in the search field.

## 17. Command line

`caption`, `similar`, `people faces` and `people name` accept a filename or an
asset UUID. If several photos share a filename, Folio lists the paths and UUIDs
and exits without changes. Repeat the command with the desired UUID. Scripts
should check the exit code even if some files succeeded.

`folio-cli` does the same jobs without a window, for instance for large imports or
scripts. Without `--catalog` it works with the catalog `~/Pictures/Folio/Folio.folio`,
whichever catalog is open in the app.

Only `import` creates a catalog automatically. Check the path if `stats` reports a
missing catalog. Queries, export and `external send --dry-run` read the current
database without installing a pending restore or updating the schema. Open older
catalogs in Folio first. `external list` and the dry run show the developers saved
in this catalog. Sending and collecting can sync the shared list. The dry run resolves results to their original once for RAW developers. For editors it lists which TIFFs it would create or reopen. Unreachable files are listed separately. It creates no copies and launches no app.

The `import` and `export` commands finish the batch
and print a summary. They return status 1 if any file failed. An unreachable
original without a smart preview also counts as a failed export for this status.
Skipped unchanged imports and successful exports from smart previews count as
success.

Use `export --private` to number files from 0001 and omit photo and catalog
metadata in all formats. It overrides `--name` and `--watermark`. Faces and
places may still be recognizable. Use `--no-metadata` alone to keep your chosen
filenames and watermark.

For the backup examples, set `backup` to the file path printed by `backup create`.
Quit Folio before restoring. Only send photos from a catalog you trust.

```bash
folio-cli import /Volumes/Photos/2016           # import a folder, timed
folio-cli import --include-excluded /Volumes/Photos/2016   # excluded photos as well
folio-cli import --keywords "Places > Iceland, Trip" /Volumes/Photos/2016   # with keywords for all
folio-cli import --copy-to ~/Pictures/Archive /Volumes/CARD/DCIM   # copy first, into 2019/2019-09-29
folio-cli import --copy-to ~/Pictures/Archive --subfolders day /Volumes/CARD/DCIM   # or day by day, or none
folio-cli import --copy-to ~/Pictures/Archive --rename "{date}_Iceland_{seq}" --start 1 --digits 3 /Volumes/CARD/DCIM   # with new names
folio-cli stats                                 # figures about the catalog
folio-cli previews --level standard             # make the missing previews
folio-cli thumbnails --search sony              # make thumbnails again
folio-cli check --all                           # check originals for damage
folio-cli smart --min-rating 4                  # smart previews for the best photos
folio-cli export --to ~/Desktop/Selection --picked --long-edge 2048 --name "{date}_{name}"
folio-cli export --to ~/Desktop/Share --picked --private --long-edge 2048
folio-cli export --to ~/Desktop/DNG --min-rating 4 --format dng   # linear DNGs
folio-cli export --to ~/Desktop/PNG --picked --format png --png-depth 16   # PNGs with 16 bits
folio-cli sidecars on                           # switch sidecars on
folio-cli sidecars write --all                  # write every sidecar again
folio-cli backup create --keep 10               # write a backup, keep ten
folio-cli backup verify                         # check the live catalog
folio-cli backup verify "$backup"               # check the backup file
folio-cli backup restore "$backup"              # restore with Folio closed
folio-cli analyze                               # image analysis for all photos
folio-cli similar IMG_0042.CR2                  # list similar photos
folio-cli people faces IMG_0042.CR2             # a photo's faces, numbered
folio-cli people name IMG_0042.CR2 1 Anna       # name the first of them
folio-cli people suggest Anna                   # faces that look like Anna
folio-cli people list                           # everyone named
folio-cli caption IMG_0042.CR2 --title "At the beach"   # set the title, show it without options
folio-cli export --to ~/Desktop/Web --picked --no-location --no-people   # without place and people
folio-cli external list                         # external developers and open hand-overs
folio-cli external send --developer Affinity --picked --dry-run   # preview without launching Affinity
folio-cli external send --developer Affinity --picked   # open developed photos in Affinity
folio-cli external collect                      # collect results, read saved TIFFs again
folio-cli external collect --all                # look for older results too
```

`export`, `smart`, `thumbnails` and `check` choose photos with `--search <text>` (like the
search field), `--min-rating <n>`, `--picked` or `--all`. `folio-cli <command> --help`
lists all options.

`thumbnails` makes thumbnails again from the originals, even if the files have not
changed; a new import would not, because it skips unchanged files. The command
counts as it goes and says at the end how many thumbnails are new, how many photos
it skipped because their volume is not connected, and what could not be read.
Details are in [section 12](#12-previews-and-working-without-the-volume).

`check` checks originals like “Photo › Check Originals for Damage” and names the damaged
ones ([section 7](#7-cleaning-up)). With `--quick` it only looks whether the files are
complete, which takes seconds even for tens of thousands. It returns status 1 if a file is
damaged, missing or on a volume that is not connected. `import` names incomplete files too
but does not return status 1 because of them.

## 18. When something is wrong

| What you see | What helps |
| --- | --- |
| A Canon portrait photo (CR2 or a DNG made from it) lies on its side | Version 0.7.0 or earlier read it in. Connect the volume, choose the Canon under “Camera” in the filter bar and, without selecting a photo, “Photo › Previews › Make Thumbnails Again” |
| Another portrait photo lies on its side | Folio finds nothing in the file about which way up it is. D, then R, “Rotate Left” or “Rotate Right”, “Done” |
| A portrait photo you turned yourself earlier now lies on the other side or upside down | Folio now turns it upright by itself, and your turn comes on top. D, then R, turn it back, “Done”. Check any crop and masks afterwards |
| Thumbnails of Sony RAWs are squeezed | They come from version 0.6.0. Connect the volume, choose the Sony under “Camera” in the filter bar and, without selecting a photo, “Photo › Previews › Make Thumbnails Again”. For the whole library from the command line: `folio-cli thumbnails --all`. If the loupe shows a photo squeezed too, also empty the standard previews in the settings |
| A RAW is brighter in the grid than in the loupe | Version 0.13.0 or older read it in, and the thumbnail shows the picture the camera embedded. This affects Sony and Fujifilm among others, and some DNGs from Lightroom. Connect the volume, select the photos and choose “Photo › Previews › Make Thumbnails Again” |
| Some JPEGs, mostly in 4:3, look soft in the grid but sharp in the loupe | They were imported by version 0.12.0 or older, which kept the 160 px thumbnail in the file. Connect the volume, select the photos and choose “Photo › Previews › Make Thumbnails Again”. For the whole library from the command line: `folio-cli thumbnails --all` |
| A thumbnail is empty, damaged or shows another picture | Select the photo, “Photo › Previews › Make Thumbnails Again” ([section 12](#12-previews-and-working-without-the-volume)) |
| A RAW looks fine in the grid and is black, of one colour or full of stripes in Develop | The file is probably damaged. “Photo › Check Originals for Damage” tells. Then get the file back from a backup ([section 7](#7-cleaning-up)) |
| The loupe stays blurred | The volume with the original is missing and there is only the thumbnail. Connect the volume; next time make standard previews beforehand |
| Developing reports “Original Not Available” | Connect the volume, or make a smart preview beforehand ([section 12](#12-previews-and-working-without-the-volume)) |
| The number keys give no stars | The cursor is in the search field. Esc or a click into the grid |
| “People” is missing from the filter bar | The image analysis is off: Settings › General › Image analysis |
| The map shows “No Photos with a Place” | The photos that match the filter have no place stored where they were taken |
| The map stays empty or grey | It needs an internet connection |
| Results of an external developer do not arrive | “Photo › Collect Results”. If that does not help, check in the settings whether the result folder is right |
| A result lies beside its RAW instead of on it | “Photo › Find Older Results”. The volume with the result must be connected, and the program must be PureRAW or listed in the settings as a RAW developer |
| Folio does not show what you saved in the image editor | Was it saved into the same `…-Edit.tif`? “Photo › Collect Results” looks at the file again |
| A photo that still exists is missing from the grid | Reset the filters. If it is inside a stack, S expands the stacks |
| Folio reports “Catalog … Not Found” | Connect the volume with the catalog. If you moved or renamed the catalog, choose “Open Catalog …” ([section 3](#3-the-window)) |
| Folio reports that a catalog is damaged or not a Folio catalog | Restore a backup from the command line ([section 14](#14-backups-and-restoring)) |
| The catalog behaves oddly or reports errors | Settings › Safekeeping › “Check Catalog”. If the check reports damage, restore a backup ([section 14](#14-backups-and-restoring)) |

If a problem remains, a report with the details from the
[Test Manual, section 10](TestManual.md#10-reporting-a-bug) helps.

## 19. Limits of this version

- Smart previews are HEIC files of 2560 px, not linear DNGs. For strong
  corrections to exposure and white balance they leave less latitude than the
  RAW.
- A DNG export contains the developed picture. Keep the original RAW for the
  sensor data. For differences between readers and the optional RawTherapee
  profile, see [section 11](#11-exporting).
- Folio finds damaged RAW data only in CR2 and losslessly compressed DNGs, an incomplete
  file also in ARW, NEF, RAF and TIFF ([section 7](#7-cleaning-up)).
- No AI noise reduction; an external developer can be brought in for that.
- You name people yourself. Folio suggests by general picture features, not by a
  face model, and is often wrong.
- Sidecars and exports say where the faces are only for photos without crop or
  turn. Whether Lightroom and other programs read Folio's face regions has not
  been tried yet.
- A sidecar that changes after the import is only read again by Folio once the
  photo changes too.
