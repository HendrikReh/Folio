# Folio – Entwicklerhandbuch

*English: [Developer Guide](DeveloperGuide.md)*

Für alle, die am Code von Folio arbeiten. Das Handbuch erklärt den Aufbau, die
Regeln, die im Code nicht von selbst zu sehen sind, und die üblichen Handgriffe:
ein Feld im Katalog, ein Filter, ein Regler, ein Text, ein Release. Es gilt für
Version 0.14.0.

Wie Folio bedient wird, steht im [Handbuch](Handbuch.md). Wie geprüft wird, steht
im [Testhandbuch](Testhandbuch.md). Kompakte Regeln und Einstiegspunkte für
Coding-Agenten stehen in [`AGENTS.md`](../AGENTS.md) im Projektordner; dieses
Handbuch ist die maßgebliche Referenz für Aufbau, Abläufe und Handgriffe. Weichen
beide voneinander ab, ist das ein Fehler, der behoben wird, sobald er auffällt.

## Inhalt

1. [Worauf Folio gebaut ist](#1-worauf-folio-gebaut-ist)
2. [Einrichten](#2-einrichten)
3. [Aufbau des Projekts](#3-aufbau-des-projekts)
4. [Der Katalog](#4-der-katalog)
5. [Vom Ordner zum Bild: die Abläufe](#5-vom-ordner-zum-bild-die-abläufe)
6. [Die Entwicklungs-Pipeline](#6-die-entwicklungs-pipeline)
7. [Nebenläufigkeit](#7-nebenläufigkeit)
8. [Die App](#8-die-app)
9. [Regeln](#9-regeln)
10. [Handgriffe](#10-handgriffe)
11. [Tests schreiben](#11-tests-schreiben)
12. [Fehlersuche](#12-fehlersuche)
13. [Ein Release erstellen](#13-ein-release-erstellen)
14. [Bekannte Lücken](#14-bekannte-lücken)

## 1. Worauf Folio gebaut ist

Folio ist eine native Fotoverwaltung für macOS, geschrieben in Swift 6 als
SwiftPM-Paket, für macOS 15 und neuer auf Apple Silicon. Es ist für einen
Bestand von etwa 100.000 RAW-Dateien gedacht. Vier Entscheidungen prägen den Code:

- **Originale bleiben, wo sie sind.** Der Import verschiebt nichts, keine Stelle schreibt
  in eine Bilddatei. Auf Wunsch kopiert der Import Fotos erst in einen Ordner und nimmt die
  Kopien auf (`PhotoCopier`). Alles, was der Anwender tut, steht im Katalog. Folio löscht und verschiebt nie ein Original. Abgelehnte Fotos verlassen nur
  den Katalog.
- **Tempo bei 100.000 Fotos.** Deshalb ist das Raster ein `NSCollectionView` aus
  AppKit, die Abfragen sind handgeschriebenes SQL, die Volltextsuche ist ein
  FTS5-Index, und Vorschauen liegen als Dateien neben der Datenbank.
- **Laufwerke dürfen fehlen.** Ordner sind als Pfad relativ zur Wurzel ihres
  Laufwerks gespeichert, das Laufwerk an seiner Kennung (UUID). Ein Katalog
  übersteht so einen anderen Einhängepunkt, und alles, was nur den Katalog und
  Vorschauen braucht, geht ohne Original. Ein Durchlauf durch den Katalog findet
  seine Laufwerke über ein `VolumeRoots`. Es sucht jedes Laufwerk nur einmal, auch
  wenn es nicht angeschlossen ist.
- **Zwei Sprachen im Quelltext.** Jeder Text steht mit beiden Sprachen an der
  Stelle, an der er gebraucht wird. Es gibt keine String-Tabellen und kein
  Sprachpaket, damit derselbe Aufruf in App, Import und Kommandozeile gilt.

Die beiden Swift-Paketabhängigkeiten sind [GRDB](https://github.com/groue/GRDB.swift)
(ab 7.0) für SQLite und
[swift-argument-parser](https://github.com/apple/swift-argument-parser) (ab 1.5)
für die Kommandozeile. Folio enthält auch ein Modell zur
Himmelserkennung. macOS liefert Core ML, ImageIO, Core Image, Vision, MapKit,
AppKit und SwiftUI.

## 2. Einrichten

Voraussetzung sind macOS 15 oder neuer, Apple Silicon und Xcode 16 oder neuer.

```bash
git clone https://github.com/HendrikReh/Folio.git
cd Folio
./scripts/check-local.sh
```

Das Skript vor dem Push lokal ausführen. Es verwendet die in
`Package.resolved` festgelegten Versionen und beendet sich beim ersten Fehler.
Es prüft die Grafiken, baut Folio, führt die Debug-Tests aus, prüft die
Kommandozeile mit Python 3 und einem temporären Katalog und startet anschließend
die Release-Tests.
Bei einer abweichenden Xcode-Installation setze `DEVELOPER_DIR` wie unten gezeigt.

[Folio PR checks](../.github/workflows/pull-request.yml) führt dasselbe Skript
auf einem GitHub-Mac mit Apple Silicon und Xcode 27 aus. Der Auftrag hat nur
Lesezugriff, behält keine Git-Zugangsdaten und setzt `FOLIO_ASSETS` auf einen
leeren temporären Ordner. Ein neuer Stand bricht den vorigen Lauf desselben
Pull Requests ab. Veröffentlichte Downloads prüft der separate Release-Workflow.

Die App startet aus dem Terminal oder aus Xcode (`Package.swift` öffnen, Schema
„Folio“, ⌘R). Beim Entwickeln immer mit einem eigenen Katalog, nie mit dem echten
in `~/Pictures/Folio/Folio.folio`:

```bash
FOLIO_CATALOG=/tmp/Demo.folio FOLIO_LANGUAGE=de swift run Folio
swift run -c release folio-cli import --catalog /tmp/Demo.folio ~/Desktop/Testfotos
```

| Umgebungsvariable | Wirkung |
| --- | --- |
| `FOLIO_CATALOG` | Pfad des Katalogs für diesen Start der App. Sie legt ihn bei Bedarf an, merkt ihn sich nicht und nennt keine anderen. Die Kommandozeile nimmt stattdessen `--catalog` |
| `FOLIO_LANGUAGE` | `de` oder `en`, für App und Kommandozeile. Ohne sie gilt in der App die Wahl aus den Einstellungen, sonst die Systemsprache |
| `FOLIO_SHARED` | Datei mit den Vorgaben und externen Entwicklern, die sich alle Kataloge teilen, für diesen Start der App oder von `folio-cli external`. Ohne sie nutzt ein mit `FOLIO_CATALOG` genannter Katalog nur seine eigenen, damit ein Versuch die echten nicht berührt |

Zeigt `xcode-select` auf die separaten Kommandozeilen-Werkzeuge, sucht das Skript
`Xcode.app` zuerst in `/Applications` und dann in `Applications` auf dem externen
Laufwerk des Projekts. Für eine andere Installation oder den direkten Aufruf von
Swift-Befehlen den Pfad für die Terminal-Sitzung setzen:

```bash
export DEVELOPER_DIR="/Applications/Xcode.app/Contents/Developer"
```

## 3. Aufbau des Projekts

```
Package.swift           Ziele und Abhängigkeiten
Sources/FolioCore       Grundlagen ohne Abhängigkeit
Sources/FolioCatalog    Datenbank
Sources/FolioRender     Entwicklungs-Pipeline
Sources/FolioImport     alles, was Dateien liest und schreibt
Sources/Folio           die App
Sources/folio-cli       die Kommandozeile
Plugins/BuildCommit     schreibt vor jedem Build den Commit in die App
Tests/…Tests            je ein Testziel für die Bibliotheken und die App
docs/                   Handbuch, Testhandbuch, dieses Handbuch, je Deutsch und Englisch
assets/                 eigene Testdateien, von git ignoriert
Branding/               App-Icon und Logo, mit dem Skript, das sie zeichnet
AGENTS.md, CLAUDE.md    Hinweise für Coding-Agenten
CHANGELOG.md            Änderungen je Version
```

Die Module hängen nur in eine Richtung voneinander ab. `FolioRender` und
`FolioCatalog` kennen einander nicht; wer beide braucht, steht in `FolioImport`
oder darüber.

```mermaid
graph TD
    App[Folio App] --> Import[FolioImport]
    CLI[folio-cli] --> Import
    Import --> Catalog[FolioCatalog]
    Import --> Render[FolioRender]
    Catalog --> Core[FolioCore]
    Render --> Core
```

| Modul | Aufgabe | Wichtige Dateien |
| --- | --- | --- |
| `FolioCore` | Dateiformate, EXIF-Datum, Ablage der Vorschauen, Entwicklungseinstellungen, Sprache, Laufwerke finden, Bildarbeit auf eigene Threads legen, Version und Copyright | `SupportedFormats`, `FileDamage`, `ExifDate`, `PreviewStore`, `DevelopSettings`, `Localization`, `VolumeLocator`, `PictureWork`, `AppInfo` |
| `FolioCatalog` | Schema, Migrationen, Datensätze, Abfragen, Filter, Suche, Sammlungen, Stichwörter, Stapel, externe Entwickler, Entwicklungen, Sidecar-Liste, Backups, Karte und Ähnlichkeit | `Catalog`, `Records`, `Queries`, `PhotoFilter`, `Search`, `Collections`, `Keywords`, `Stacks`, `External`, `EditedCopies`, `Develop`, `Sidecars`, `Backup`, `SharedSettings`, `Analysis`, `People`, `Cleanup`, `Damage`, `PreviewRequests`, `LocatedFile`, `IDChunks` |
| `FolioRender` | Core-Image-Graph für eine Entwicklung, Rendern, Histogramm, Motiv-, Himmels-, Pinsel- und Luminanzmasken, lineares DNG schreiben, Lage von Canon-RAWs, beschädigte Originale erkennen | `DevelopPipeline`, `ColorGrade`, `RenderEngine`, `RenderSource`, `SubjectMask`, `BrushMask`, `LinearDNG`, `CameraOrientation`, `OriginalCheck` |
| `FolioImport` | Import, Vorschauen, Entwicklungen rendern, Export, Smart-Vorschauen, Sidecars, externe Entwickler, Bildanalyse | `Importer`, `Scanner`, `ImportCandidates`, `PhotoCopier`, `NamePattern`, `ApplePhotos`, `LibraryOriginals`, `ImageReader`, `PreviewGenerator`, `PreviewRenderer`, `EditRenderer`, `ThumbnailRebuilder`, `OriginalChecker`, `Exporter`, `SmartPreviews`, `SidecarWriter`, `ExternalSender`, `ExternalCollector`, `ResultStacker`, `EditedCopies`, `PhotoAnalyzer` |
| `Folio` | SwiftUI-App mit AppKit-Raster und AppKit-Lupe | `FolioApp`, `MenuCommands`, `LibraryLayout`, `AppModel` und seine Erweiterungen, `ThumbnailGrid`, `ImportPreview`, `LoupeView`, `DevelopModel`, `DevelopScreen`, `DevelopPanel`, `FilterBar`, `SettingsView`, `Texts` |
| `folio-cli` | Dieselben Arbeiten ohne Fenster, zum Messen und für Skripte | `FolioCLI` |

## 4. Der Katalog

Ein Katalog ist ein Paket, also ein Ordner mit der Endung `.folio`:

```
Folio.folio/
  catalog.sqlite            Datenbank (GRDB DatabasePool)
  previews/thumb/ab/cd/     Miniaturen, 320 px, HEIC
  previews/standard/ab/cd/  Standard-Vorschauen, 2560 px
  previews/full/ab/cd/      1:1-Vorschauen
  previews/smart/ab/cd/     Smart-Vorschauen, 2560 px
  backups/                  Kopien der Datenbank
```

Eine Vorschau heißt nach der UUID ihres Fotos, die beiden ersten Zeichenpaare
bilden die Unterordner, damit kein Ordner zu groß wird. **Welche Vorschauen es
gibt, steht nicht in der Datenbank; die Dateien sagen es.** Das Änderungsdatum
einer Vorschau ist der Zeitpunkt, zu dem sie zuletzt benutzt wurde
(`PreviewStore.markUsed`), und danach wird aufgeräumt. Miniaturen und
Smart-Vorschauen räumt keine Grenze weg.

### Tabellen

Der Kern ist eine Kette mit kaskadierendem Löschen:
`volume` → `folder` → `file` → `asset` → `exif`. Wer die Zeile in `file` löscht,
löscht das Foto mit allem, was daran hängt.

| Migration | Bringt |
| --- | --- |
| `v1-core` | `volume`, `folder`, `file`, `asset`, `exif` |
| `v2-collections` | `collection`, `collectionAsset`; eine Smart-Sammlung speichert einen `PhotoFilter` als JSON in `ruleJSON` |
| `v3-keywords` | `keyword`, `assetKeyword`; gleich ist, was denselben `foldedName` hat |
| `v4-search` | FTS5-Tabelle `assetSearch` (Trigramm), Sicht `assetSearchSource`, Trigger, die den Index nachführen |
| `v5-previews` | `previewRequest`: Vorschauen, die noch zu machen sind |
| `v6-stacks` | `stack`, die Spalten `asset.stackId` und `asset.derivedFromId`, Trigger, die verwaiste Stapel auflösen |
| `v7-external` | `externalDeveloper`, `externalHandoff`, `setting` |
| `v8-develop` | `edit` (eine Zeile Einstellungen je entwickeltem Foto), `developPreset` |
| `v9-sidecars` | `sidecarPending` und Trigger, die Fotos auf diese Liste setzen |
| `v10-analysis` | `analysis`: Merkmalsvektor und Zahl der Gesichter je Foto |
| `v11-keyword-tree` | `keyword.parentId`: das Stichwort, unter dem ein Stichwort steht |
| `v12-people` | `person`, `face` (Lage und Merkmalsvektor jedes Gesichts, die Person, als die es benannt ist), `faceRejection` („nicht diese Person“), `analysis.facesKept`; Namen der Personen im Suchindex |
| `v13-captions` | `asset.title`, `asset.caption`; beide im Suchindex; Trigger, die Fotos bei neuem Text und bei benannten, umbenannten oder entfernten Gesichtern auf `sidecarPending` setzen |
| `v14-sidecar-revisions` | `sidecarClock`, `sidecarRequest` und Revision pro Auftrag, vorhandene Einträge starten bei 0 |
| `v15-sidecar-regions` | Geänderte Gesichtsregionen, Ausrichtung oder Bildmaße lösen einen neuen Auftrag für benannte Gesichter aus |
| `v16-color-labels` | `asset.colorLabel` speichert 0 für Fotos ohne Farbe und 1–5 für die fünf Katalogfarben |
| `v17-image-editors` | `externalDeveloper.input` (`original` oder `developed`: was die App bekommt), `editedCopy`: die TIFFs, die Folio für eine Bildbearbeitung erstellt hat |
| `v18-collection-groups` | `collectionGroup` mit `parentId`: die Gruppe, in der eine Gruppe liegt; `collection.groupId` |
| `v19-search-keywords-above` | `assetSearchSource` mit den Stichwörtern über denen eines Fotos, Sicht `keywordBelow`, Trigger `assetSearch_keywordChange` |
| `v20-excluded-files` | `excludedFile`: Dateien abgelehnter Fotos, die den Katalog verlassen haben, nach Ordner und Name |
| `v21-places-without-reception` | Leert `exif.gpsLatitude` und `gpsLongitude`, wo beide 0 sind: ein Foto ohne GPS-Empfang |
| `v22-damaged-files` | Spalte `file.damage`, `truncated` oder `corrupt` und sonst `NULL`, mit einem Index nur über die beschädigten |

Migrationen laufen beim Öffnen. Vor einer Migration eines Katalogs mit Daten
schreibt `Catalog.init` ein Backup `…-pre-migration.sqlite`.

### Was man wissen muss

- **Datensätze und Lesemodelle sind getrennt.** `Records.swift` hält, was
  gespeichert wird. `Queries.swift` hält, was die Oberfläche liest (`GridPhoto`,
  `FolderSummary`, `PhotoDetail`, `CatalogStats`), als handgeschriebenes SQL.
  `GridPhoto` liest seine Spalten nach ihrer Stelle (`init(row:)`), in der Folge
  von `columns`: Wer das eine ändert, ändert das andere mit. Das Lesen nach Namen
  kostete die Hälfte der 225 ms, die das ganze Raster bei 100.000 Fotos brauchte,
  bevor die Abfrage optimiert wurde. Das Raster liest Kennzeichen und
  Renderzeit mit einem gemeinsamen Join und zählt Stapelmitglieder nur bei
  gestapelten Fotos. Die reine ID-Abfrage spart den Join aus.
- **`LocatedFile` sagt, wo ein Original liegt.** Jeder Datensatz mit `volumeUUID`,
  `folderPath` und `fileName` erfüllt das Protokoll und bekommt `relativePath` von
  dort. Seine Abfrage nimmt Spalten und Joins aus `FileLocation`, statt sie
  auszuschreiben.
- **Eine Liste von IDs in Blöcken binden.** Eine Auswahl kann der ganze Katalog
  sein, und SQLite nimmt 32.766 Werte pro Anweisung. `ids.forEachChunk` gibt
  jeweils 5.000 heraus. Braucht jede Zeile eine eigene Anweisung, wird sie vor der
  Schleife einmal mit `db.cachedStatement` vorbereitet: `db.execute` übersetzt sein
  SQL bei jedem Aufruf.
- **`PhotoFilter` baut die eine WHERE-Klausel**, die Raster, Zeitleiste und
  Filtermenüs teilen. Er hat zwei Schichten: den Bereich, den die Seitenleiste
  setzt (`folderId`, `collectionId`, `within`), und das, was die Filterleiste
  setzt. Alle Teile sind mit AND verbunden; nur für die Filter in `within` sagt `match`,
  ob alle, einer oder keiner passen muss. „Keiner“ steht als `IS NOT TRUE` in der
  Abfrage, denn mit `NOT` fielen Fotos heraus, deren Kamera oder Datum NULL ist.
  `GridPhoto.fetchIds` liest nur die IDs, auf die ein Filter passt, in der
  Reihenfolge des Rasters mit offenen Stapeln. So wählt die CLI ihre Fotos aus.
- **Der Regeleditor arbeitet mit einer zerlegten Regel.** `PhotoFilter.takenApart`
  liefert für jede Bedingung einen Filter, `RuleDraft` hält sie als Zeilen, und
  `RuleCriterion` sagt, welches Bedienelement eine Zeile bekommt. Was keines hat, bleibt,
  wie es ist. Eine Regel mit Teilen, die ein älteres Folio nicht kennt, liegt in
  Umschlägen (`envelopeCount`): Jene Version nennt sie dann nicht lesbar, statt falsche
  Fotos zu zeigen. Folio 0.11 liest keinen Umschlag, 0.12 einen, spätere zwei.
- **Gruppen sind keine Art von Sammlung.** Ein Folio vor 0.12 kann eine `CollectionKind`
  nicht lesen, die es nicht kennt, an der Tabelle `collectionGroup` geht es vorbei.
  `CollectionList.fetch` liest beides zusammen und gibt jeder Gruppe einen Bereich: einen
  Filter mit `match` „any“ über die Bereiche aller Sammlungen darin. Eine Gruppe ohne
  Sammlungen bekommt `collectionId: 0`, denn ein leeres `within` zeigte den ganzen Katalog.
  `NameTree` hält die Gruppen wie die Stichwörter.
- **Die Suche führt sich selbst nach.** Trigger auf `asset`, `file`, `folder`,
  `exif`, `assetKeyword`, `keyword`, `face` und `person` schreiben die betroffenen
  Zeilen des Index neu. Sicht und Trigger rufen die SQL-Funktion `folio_fold`, die `Catalog` auf
  jeder Verbindung anmeldet. Das Werkzeug `sqlite3` kann den Katalog deshalb lesen,
  aber nicht in diese Tabellen schreiben. Der Text eines Fotos enthält auch die
  Stichwörter über seinen eigenen. Bekommt ein Stichwort einen neuen Namen oder Platz,
  werden deshalb die Fotos aller Stichwörter darunter neu geschrieben. Der Trigger findet
  sie über die Sicht `keywordBelow`, denn SQLite unterstützt `WITH` in den Anweisungen
  eines Triggers nicht.
- **Die Integritätsprüfung braucht eine eigene Verbindung.** Eine Verbindung, die
  den Suchindex einmal gelesen hat, behält einen Teil davon im Speicher. Hat danach
  eine andere Verbindung in den Index geschrieben, meldet `PRAGMA integrity_check`
  auf der ersten `fts5: checksum mismatch` für einen heilen Katalog. Die Leser des
  Pools bedienen die Suche und sein Schreiber importiert, deshalb öffnet
  `CatalogBackup.problems(of:)` eine frische Verbindung nur zum Lesen. Die Prüfung
  nie über `dbPool.read` laufen lassen (behoben in 0.8.0).
- **Sidecars.** Trigger schreiben in `sidecarRequest`. Jeder Auftrag erhöht
  die Revision, auch bei erneutem Einreihen. `SidecarWriter` sperrt pro Katalog
  jeweils einen Durchgang und quittiert nur erfolgreich bearbeitete Paare aus
  Foto-ID und Revision. Fehler bleiben vorgemerkt. `SidecarJob` reagiert auf die
  Uhr und angeschlossene Laufwerke. Normale Quittungen lösen keinen Lauf aus.
- **Sicherungen.** `RestorePreviews.swift` vergleicht Größe, Zeitstempel, Teil-Hash und Bearbeitung in beiden Sicherungen vor dem Austausch. Das Raster fordert fehlende Miniaturen bei Bedarf an. `CatalogBackup` veröffentlicht fertige SQLite-Dateien atomar.
  Nur reguläre Dateien mit passendem Nachweis im eigenen Unterordner werden
  gelöscht. Die Kennung nutzt `.backup-id`, Laufwerk und Dateinummer des Pakets.
  Nach dem Kopieren auf ein anderes Laufwerk sind frühere Backups per Pfad
  erreichbar. `CatalogRestore.swift` prüft Migrationsfolge, Schema, Integrität und
  Fremdschlüssel. Nur eine exklusive Paketsperre erlaubt das Einsetzen.
  In 0.10.0 hält jede offene SQLite-Verbindung die
  gemeinsame Sperre. Ein Snapshot kann den Pool überdauern. Beim Schließen
  der letzten Verbindung wird die Sperre frei, auch wenn GRDB die Konfiguration
  noch hält. Die SQLite-Sicherung nimmt bestätigte WAL-Einträge mit.
  Beschädigte Dateisätze bleiben getrennt unter `recovery-…` erhalten.
- **Eine Dateisperre vor `close` mit `flock(…, LOCK_UN)` freigeben.** Ein Programm,
  das gerade startet, hält eine Kopie jedes offenen Deskriptors, bis `O_CLOEXEC` sie
  schließt, und so lange bleibt die Sperre bestehen. Mit `close` allein konnten der
  nächste Sidecar-Durchgang oder eine Wiederherstellung auf eine Sperre treffen, die
  niemand mehr hält.
- **Titel und Beschreibung** (`Captions.swift`, seit 0.9.3) sind Spalten von
  `asset`. `Asset.setTitle` macht den Titel einzeilig, `setCaption` behält die
  Zeilen der Beschreibung; leer heißt `NULL`. `Asset.adoptCaptions` füllt beim
  Import nur, was noch `NULL` ist. `CaptionSummary` sagt für eine Auswahl, ob die
  Fotos denselben Text haben.
- **`asset.stackId` und `asset.derivedFromId` gehören absichtlich nicht zum
  Datensatz `Asset`**, damit ein erneuter Import sie nicht zurücksetzt. `file.damage`
  gehört nicht zu `FileRecord`; `Asset.setDamage` schreibt es.
- **Stichwörter bilden einen Baum** über `keyword.parentId` (seit 0.9.0).
  `Keyword.subtreeSQL` ist die rekursive Abfrage unter einem Stichwort;
  `PhotoFilter.keywordId` und die Zahlen der Seitenleiste
  (`KeywordSummary.shownCount`) nutzen sie; der Suchindex geht den umgekehrten Weg, von
  den Stichwörtern eines Fotos nach oben. `setParent`
  verweigert einen Kreis, `delete` gibt die Kinder nach oben ab, `rename` auf einen
  vorhandenen Namen legt zusammen und nimmt die Kinder mit. Ein Sidecar hält die
  Pfade in `lr:hierarchicalSubject` („Orte|Island“) und jeden Namen samt seinen
  Eltern in `dc:subject`; `Keyword.forFile` liefert beides,
  `Keyword.paths(names:hierarchical:)` macht aus dem, was eine Datei enthält,
  wieder Pfade. Ein als „A > B“ getipptes Stichwort geht durch
  `Keyword.splitPaths`. Ein vorhandenes Stichwort behält seinen Platz: Eingeordnet
  wird nur ein neues oder eines ohne Elternteil.
- **Gesichter werden je Foto behalten** (`People.swift`, seit 0.9.0).
  `People.keep` ersetzt die unbenannten Gesichter eines Fotos durch das, was die
  Analyse fand, und lässt ein benanntes Gesicht und ein gefundenes, das es
  überdeckt (IoU über 0,4), in Ruhe. Ein Gesicht trägt den Merkmalsvektor seines
  Ausschnitts. `People.suggestions` und `People.guess` ordnen nach dem höchsten
  Kosinus gegen die benannten Gesichter einer Person und lassen abgelehnte Paare
  und Gesichter auf Fotos, auf denen die Person schon benannt ist, weg; nichts
  vergibt einen Namen ohne den Anwender. Die Vorschläge vergleichen jedes
  unbenannte Gesicht mit jedem benannten der Person in einem Matrixprodukt
  (`PrintMatrix`, Accelerate): Paar für Paar brauchten sie 0,94 s für eine Person
  mit 50 benannten Gesichtern unter 60.000 (Release-Build), und die Zeit wächst mit
  jedem benannten Gesicht. `PhotoAnalysis.similar` und `People.guess`, die nur eine
  Referenz haben, vergleichen Paar für Paar; dort ist das schneller. Ab `People.defaultMinimumSimilarity` (0,8)
  rät die Lupe. `AppModel.loadFocusedFaces` fragt nur bei offener Lupe nach
  Vermutungen: Jede liest alle benannten Gesichter. `People.adopt` übernimmt die Personen, die eine Datei oder ein
  Sidecar nennt: Wer auf dem Foto schon benannt ist, bleibt, ein Rahmen auf einem
  unbenannten Gesicht (IoU über 0,4) gibt diesem den Namen, sonst kommt ein Gesicht
  ohne Merkmalsvektor dazu. Findet die Analyse es später, gibt `People.keep` ihm den
  Vektor des gefundenen Gesichts. `NamedFace` ist, was Sidecar und Export davon
  brauchen: Name und Lage.
- **Eine Entwicklung ist offen**, solange `edit.renderedAt` von `edit.updatedAt`
  abweicht. Das ist die Arbeitsliste von `EditRenderer`.
- **Monate der Zeitleiste sind Ortszeit.** Das SQL rechnet mit `localtime`, die
  Swift-Seite mit `TimelineBucket.calendar`. Beide müssen zusammenpassen.
- **Vorgaben teilen sich alle Kataloge** (`SharedSettings.swift`). Die Liste ist eine
  eigene SQLite-Datei, `~/Library/Application Support/Folio/Shared.sqlite`. Jeder
  Katalog hält in `developPreset` eine Kopie. So enthalten seine Backups die Vorgaben,
  ein früheres Folio findet sie, und eine verlorene oder beschädigte Liste kommt
  zurück. Die Einstellung `presets.copy` hält die Kennung der Liste und eine Prüfsumme der Kopie.
  `SharedSettings.join` läuft, wenn die App einen Katalog öffnet: Passt die Kopie noch,
  gilt die Liste. Sonst stammen die Vorgaben aus einem früheren Folio, von einem anderen
  Mac oder aus einem Backup und kommen hinzu. `Catalog.init` löscht den Vermerk nach
  einer Wiederherstellung. Vorgaben nur über `AppModel.writePresets` ändern, das beide
  Orte nachführt.
- **Katalogvertrauen.** `CatalogTrust` speichert die Zustimmung außerhalb des Pakets für die Identitäten von Paket und Datenbank. Nach Austausch ist eine neue Zustimmung nötig, ebenso wenn macOS einem Laufwerk beim erneuten Anschließen eine andere Gerätenummer gibt. Prüfungen bleiben lesend. Der Schutz externer Aktionen ist keine Sandbox für SQLite oder Bilddaten.
- **Externe Entwickler ebenso** (`SharedDevelopers.swift`), aber hier ist die Tabelle
  des Katalogs keine bloße Kopie: `externalHandoff` verweist auf ihre Zeilen, und
  `folio-cli` liest sie. `SharedSettings.syncDevelopers` vergleicht drei Stände: die
  Liste, die Zeilen des Katalogs und was beide beim letzten Abgleich enthielten
  (Einstellung `externalDevelopers.copy`, die auch sagt, welche Zeile zu welchem
  Eintrag gehört). Eine Änderung auf einer Seite geht auf die andere über; Änderungen
  auf beiden Seiten ergeben zwei Entwickler. Zeilen werden an Ort und Stelle geändert
  und nie gelöscht, solange eine Übergabe auf sie verweist, denn das Löschen nähme sie
  mit. Entwickler nur über `AppModel.writeDevelopers` ändern. `external send` (außer beim Probelauf)
  und `external collect` gleichen nur einen Katalog ab, den die App schon mit dieser Liste
  zusammengebracht hat. Testkataloge bleiben so für sich. In einem Vermerk von
  Folio 0.11.0 oder älter fehlt den Zeilen `input`; sie zählen als `original`, sonst
  gälte jeder Entwickler als auf beiden Seiten geändert.
- **Einstellungen an drei Orten.** Was die Kommandozeile auch wissen muss, steht
  im Katalog (`setting`: Sidecar-Schalter, Bildanalyse-Schalter;
  `externalDeveloper`). Was nur die App angeht, steht in `UserDefaults` (Sprache,
  Vorschau-Grenzen, Backup-Zeitplan, Export-Vorgaben, aufgeklappte Bereiche). Die
  Entwicklungsvorgaben und externen Entwickler stehen in der gemeinsamen Liste.

## 5. Vom Ordner zum Bild: die Abläufe

**Import.** Einzelne Fotos aus dem Dateidialog übergibt die App an
`Importer.addSelection`. Ist ein Ordner dabei, öffnet `AppModel.chooseAmong` erst die
Importvorschau und gibt die angehakten Fotos an `addFiles`. `Scanner.scan(selection:)`
liest nur ausgewählte Ordner rekursiv und zählt überlappende Pfade einmal. Mit Folio
geöffnete Fotos gehen ohne Vorschau an `addSelection`, die CLI nutzt `addFolder`, externe
Entwickler `addFiles`. Alle verwenden dieselbe Stapelverarbeitung.

**Importvorschau.** `ImportCandidates.find` listet die Fotos einer Auswahl mit dem, was der
Katalog von ihnen weiß: neu, geändert, im Katalog oder ausgeschlossen. Es liest nur und darf
deshalb `Folder.findOrCreate` nicht verwenden, sonst ließe eine abgebrochene Vorschau Ordner
in der Seitenleiste zurück. Import und Vorschau teilen sich `Scanner.scan(selection:)`,
`ExcludedFile.names(of:among:)` und `ImageReader.thumbnail`, damit sie sich nicht
widersprechen. Die Dateien stehen in der Reihenfolge des Ordnerbaums; so ist jeder Ordner mit
allem darunter ein Bereich. `ImportPreview` hält die Häkchen und zählt sie mit laufenden
Summen, `ImportPreviewGrid` ist ein `NSCollectionView`, weil ein Ordner so groß sein kann wie
eine Bibliothek. Die Miniaturen leben nur so lange wie das Fenster, und höchstens sechs
entstehen gleichzeitig: Ein RAW von Sony muss ganz dekodiert werden. 12.100 Dateien auf der
internen Platte durchzusehen dauerte 0,7 s.

**Kopieren** (`PhotoCopier`, `Importer.addCopies`). Die Vorschau oder `import --copy-to`
übergibt Fotos und ein `CopyDestination`. `PhotoCopier.shots` fasst sie nach Ordner und Namen
zusammen, damit RAW, JPEG und Sidecars denselben Ordner und dieselbe Nummer bekommen. Eine
Aufnahme nach der anderen wird kopiert; nach je 64 Fotos laufen die Kopien durch dasselbe
`add` wie jeder Import.

- `KnownContent` grenzt die Kandidaten nach Größe und Teil-Hash ein und lässt die
  Quellkarten aus. Nach der Datenbankabfrage vergleicht `ImportCandidates.forCopying`
  die Dateien über `PictureWork` mit `PhotoCopier.isSame` Byte für Byte. Erst eine
  zweite lesbare Datei mit gleichem Inhalt zählt. Bei Bedarf werden alle Kandidaten
  geprüft. Ausdrückliche Ausschlüsse gelten weiter.
- Der Ordner heißt nach `ExifDate.day`, dem Text in der Datei und nicht `captureTime`:
  Dasselbe Foto muss auch auf einem Mac in einer anderen Zeitzone im selben Ordner landen,
  sonst würde ein abgebrochener Import es zweimal kopieren.
- Eine Kopie entsteht als `Folio-<UUID>.partial` am Zwischenspeicher vorbei, wird auf die
  Platte geschrieben, zurückgelesen und per SHA-256 mit dem verglichen, was aus der Quelle
  kam, und bekommt deren Daten. Erst dann wird sie umbenannt. Der Name ist nicht versteckt,
  weil FAT dieses Attribut behielte. Reste, die älter als ein Tag sind, verschwinden, wenn ein
  Lauf den Ordner wieder benutzt.
- `RENAME_EXCL` schützt vorhandene Dateien. exFAT und FAT können das nicht (an Disk-Images
  gemessen: `ENOTSUP`); dort belegt eine leere, mit `O_EXCL` angelegte Datei den Namen, und die
  Kopie ersetzt diese. Ein einfaches Umbenennen würde überschreiben.
- `freeStem` nimmt einen Namen an, wenn jede Datei, die ihn schon trägt, Byte für Byte einer
  der Aufnahme gleicht. So geht ein abgebrochener Lauf weiter. Ein Sidecar darf neben einem
  gleichen Foto abweichen, weil Folio es geschrieben haben kann, und wird nie ersetzt.
- Mit einem `NamePattern` kommt der Name aus `NumberedName`: das ausgefüllte Muster mit einer
  Nummer dort, wo `{seq}` steht, sonst dahinter. `NameTemplate.fill` ersetzt die Platzhalter
  auch für den Export. Die nächste Nummer ist die höchste im Ordner plus eins, nie eine Lücke.
  Für die höchste zählen Namen mit jedem Datum und jeder Uhrzeit (`series`), aber nur der
  eigene `{name}` des Fotos: Sonst hielte `{name}_{seq}` `IMG_4711` für die Nummer 4711.
- Ein umbenanntes Foto findet ein fortgesetzter Lauf nicht mehr am Namen. Der Kopierer sucht
  eine Datei gleicher Größe und gleichen Datums (`Stamp`), deren Name zum Muster passt, und
  vergleicht erst dann Byte für Byte. Ein Vergleich mit jeder nummerierten Datei läse viel zu
  viel: Unkomprimierte RAWs einer Kamera sind alle gleich groß.
- `PhotoCopier.joiningResults` stellt „IMG_1-DxO.dng“ hinter den neuen Namen von `IMG_1`, weil
  `ResultStacker` das RAW am Namen findet.
- Das Importfenster fragt den Kopierer selbst nach seinem Beispiel (`CopyDestination.example`)
  und zeigt so, was geschehen wird. Das Muster und die gesicherten stehen wie das Ziel in
  `UserDefaults`.
- Abbrechen und Fehler, die jedes Foto träfen (Platte voll, Laufwerk weg), beenden den Lauf
  mit `ImportProgress.stop`. Was kopiert ist, kommt vorher noch in den Katalog, in einem
  eigenen Task, den der Abbruch nicht erreicht.
- Dateiflags und erweiterte Attribute der Quelle bleiben zurück: Ein in der Kamera gesperrtes
  Foto kommt von einer FAT-Karte als `uchg`, und die Kopie ließe sich nicht einmal umbenennen.

**Apple Fotos** (`ApplePhotos`, `LibraryOriginals`, `AppModel.chooseFromApplePhotos`). Im
`PHPickerViewController` wählt der Nutzer aus, zurück kommen Kennungen. `ImportPreview` lädt
dann die Originale in einen temporären Ordner, und von da an sind sie Fotos eines Ordners,
die sich nur kopieren lassen. Das Paket der Mediathek wird nie geöffnet.

- Das Auswahlfenster allein käme ohne Erlaubnis aus, gibt das Foto aber bearbeitet heraus. Das
  Original kommt aus `PHAssetResource`: `.photo`, dazu `.alternatePhoto` für die andere Datei
  eines Paars aus RAW und JPEG. Das braucht Zugriff auf die Mediathek, und den gibt es nur als
  `.readWrite`.
- macOS beendet einen Prozess, der ohne `NSPhotoLibraryUsageDescription` in der `Info.plist`
  fragt, und lehnt einen mit Hardened Runtime ohne das Recht aus `scripts/Folio.entitlements`
  ab. `scripts/release.py` setzt beides und prüft es. `swift run Folio` hat keines davon,
  deshalb hält `ApplePhotos.isAvailable` es vorher auf; `folio-cli` hat aus demselben Grund
  keinen solchen Befehl.
- `LibraryOriginals` gibt jedem Foto einen eigenen Ordner, nummeriert nach Aufnahmezeit. Zwei
  Fotos namens `IMG_1` gälten sonst als eine Aufnahme, und ein Paar mit verschiedenen
  Dateinamen kommt unter einen. 5.000 Ordner durchzusehen dauert im Debug-Build 1,3 s.
- Ein Foto kommt ganz oder gar nicht. Eine volle Platte beendet den Lauf, jeder andere Fehler
  betrifft nur dieses Foto.
- `ApplePhotos.Transfer` schreibt die Daten, wie sie kommen, weil sich nur `requestData`
  abbrechen lässt. PhotoKit kann antworten, bevor es die Nummer der Anfrage zurückgibt, oder
  noch nach dem Ende; das erste Ende zählt.
- Der Ordner gehört der Vorschau, bis `takeOriginals` ihn dem Import übergibt. Wer ihn hat,
  löscht ihn. Beim Start löscht `removeLeftovers` die von Prozessen, die nicht mehr laufen.
- Die Tests setzen einen eigenen `PhotoLibraryAccess` an die Stelle von Apple Fotos.

Beim Durchsuchen der Ordner bleiben versteckte Dateien, Pakete und
`.folio`-Kataloge außen vor. Dateien, deren Größe und
Änderungsdatum (auf 1 s) unverändert sind, werden übersprungen, weshalb ein
abgebrochener Import einfach noch einmal gestartet wird. Der Rest läuft in Stapeln
von 64: Eine `TaskGroup` liest je Datei Metadaten, rechnet den Teil-Hash und
schreibt die Miniatur, dann speichert ein einziger Schreibvorgang den Stapel, in
der Reihenfolge der Dateinamen.

- Der Teil-Hash ist SHA-256 über Größe, erstes und letztes Megabyte, gekürzt auf
  16 Bytes. Er dient der Suche nach Duplikaten, nicht der Integrität.
- `OriginalCheck.run(_:depth:)` vergleicht die Länge der Datei mit dem, was sie enthalten
  soll (siehe „Originale auf Schäden prüfen“). Eine unvollständige Datei kommt trotzdem
  herein, mit `file.damage`: Was von ihr da ist, kann alles sein, was es noch gibt. Eine
  geänderte Datei wird neu beurteilt, eine als beschädigt bekannte gründlich.
- Die Miniatur eines Kamera-RAW zeigt, was die Lupe zeigt (`PreviewRenderer.picture`,
  siehe „Ein Bild in jeder Größe“). Ein unvollständiges RAW behält seine eingebettete
  Vorschau, weil ImageIO ein abgeschnittenes RAF ganz schwarz zeigt. Alle anderen Dateien
  nehmen die eingebettete Vorschau. Dekodiert wird bei ihnen nur, wenn die zu klein ist
  (160 px oder weniger, die übliche EXIF-Miniatur) oder nicht das Seitenverhältnis des
  Bildes hat (`ImageReader.hasProportions`). Lässt sich das Bild nicht dekodieren, genügt
  die kleine Vorschau doch. Die Vorschau vor einem Import (`ImportCandidates`) nimmt immer
  die eingebettete, weil ganze RAWs von einer Speicherkarte zu lange dauern.
  `ImageReader.writeThumbnail` schreibt unter einem vorläufigen Namen und benennt um.
- `asset.orientation` ist die EXIF-Lage der Datei oder, wenn eine Canon dort nur
  „aufrecht“ meldet, die Lage aus ihren Kameradaten (siehe „Lage von Canon-RAWs“).
- `captureTime` fällt auf das Änderungsdatum der Datei zurück, wenn EXIF kein
  Datum hat.
- Eine Position von genau 0°/0° ist kein Ort: Canon-Kameras schreiben sie ohne
  GPS-Empfang, mit `GPSStatus` „V“. Der Status allein entscheidet nicht, denn kurz nach
  dem Verlust des Empfangs schreiben sie auch den letzten bekannten Ort mit „V“. In einem
  echten Bestand lagen diese Orte höchstens 0,8 km vom nächsten gültigen entfernt. Ein
  Export mit Ort übernimmt den GPS-Block des Originals, wie er ist.
- Stichwörter kommen aus IPTC, eingebettetem XMP und einem Sidecar. Der Import
  fügt Stichwörter nur hinzu und entfernt nie eines.
- `Importer.keywords` sind die, die der Benutzer für diesen Import eingegeben hat, in der
  Vorschau oder mit `--keywords`. Der Stapel, der die Fotos speichert, weist sie zu; ein
  abgebrochener Import hinterlässt also kein Foto ohne sie. Sie werden vor denen der
  Dateien angelegt: Bei einem neuen Stichwort zählen Schreibweise und Platz in der
  Hierarchie, wie sie eingegeben sind. Ein neu eingelesenes Foto bekommt sie auch, eine
  bearbeitete Kopie eingeschlossen; ein übersprungenes nicht.
- Titel, Beschreibung und Personen kommen aus dem eingebetteten XMP (Titel und
  Beschreibung sonst aus IPTC) und aus dem Sidecar, das vorgeht. Sie füllen nur,
  was Folio noch nicht hat.
- Bei erneutem Import behält ein Foto seine UUID, also auch den Pfad seiner
  Miniatur.

Ein Durchlauf, in dem einzelne Fotos scheitern können, liefert ein `BatchResult`.
Dessen `BatchErrors` zählt jeden Fehler, behält die ersten 50 Meldungen und
formuliert die Fehlerzahl für die Zusammenfassung. Eigene Grenzen oder Texte
braucht kein Durchlauf.

**Ausgeschlossene Fotos** (`ExcludedFile`). `Catalog.excludeRejected` löscht die
Katalogzeilen abgelehnter Fotos samt Vorschauen und merkt sich jede Datei mit Größe,
Datum und Teil-Hash. Es fasst keine Datei an. `Importer.addFolder` lässt eine Datei aus,
solange `ExcludedFile.covers` zutrifft: gleiche Größe und gleiches Datum oder derselbe
Teil-Hash mit anderem Datum, etwa nach dem Zurückholen aus einem Backup. Ein neues Foto
unter dem alten Namen kommt herein. Eine selbst ausgewählte Datei (`addSelection`,
`addFiles`), `includesExcluded` und `addExcluded` holen Fotos zurück, und das Speichern
löscht den Vermerk. Auch `ExternalCollector` prüft die Vermerke, damit es ein
ausgeschlossenes Ergebnis nicht erneut abholt.

**Lage von Canon-RAWs** (`CameraOrientation`). Mit abgeschalteter automatischer
Bilddrehung schreibt eine Canon in jede Datei die EXIF-Lage 1, auch ins Hochformat.
ImageIO und `CIRAWFilter` glauben ihr, und ImageIO gibt die Angabe, die stimmt,
nicht heraus. `CameraOrientation.read(from:)` liest deshalb die ersten 1 MB der
Datei selbst: TIFF-Verzeichnis → Exif → MakerNote → Feld `0x000D` (CameraInfo). Die
Stelle darin hängt vom Modell ab, ihre Umgebung nicht: Der Block beginnt mit
`AA AA`, es folgt irgendwann `BB BB`, dahinter in Viererschritten die Zahl `0x101`,
und 8 Byte nach deren Anfang steht 0 (aufrecht), 1 (EXIF 6) oder 2 (EXIF 8). Ein DNG
aus DxO PureRAW oder Adobes DNG Converter trägt dieselbe MakerNote in
`DNGPrivateData`.

- Die Angabe gilt nur, wenn die EXIF-Lage 1 ist oder fehlt. Steht dort etwas
  anderes, hat die Datei recht.
- Gelesen werden nur `.cr2` und `.dng`. Ein JPEG bleibt, wie es ist: Ein Programm
  kann seine Pixel gedreht und die MakerNote mitgenommen haben.
- **Wer ein Original dekodiert, muss die Lage anwenden**, sonst zeigen zwei
  Ansichten dasselbe Foto verschieden. Für Bilder aus ImageIO tut das
  `CameraOrientation.upright(_:from:)` (Miniatur, Vorschauen, Motivmaske), für den
  RAW-Decoder setzen `RenderSource` und `CoreImageRawDecoder` `CIRAWFilter.orientation`.
- Geprüft an CR2 aus EOS-1D X und 5D Mark III und den PureRAW-DNGs daraus. Eine
  Datei, deren EXIF-Lage stimmt, belegt die Zuordnung der Werte.

**Größere Vorschauen** sind ein zweiter Durchgang. Der Import setzt Fotos auf die
Liste `PreviewRequest`, `PreviewGenerator.run` arbeitet sie ab: Er überspringt,
was es gibt, lässt Fotos auf nicht angeschlossenen Laufwerken auf der Liste, und
hört auf, wenn der Platz für Standard-Vorschauen erreicht oder die Platte fast
voll ist. Ein abgebrochener Lauf lässt die Liste stehen. `PreviewRenderer`
dekodiert für den Generator und für die Lupe; `store` schreibt unter einem
vorläufigen Namen und benennt um, damit niemand eine halbe Vorschau liest.

**Ein Bild in jeder Größe.** Eine Kamera bettet in ein RAW ein JPEG ein, das sie selbst
entwickelt. Sony und Fujifilm betten ein kleines ein und hellen es auf, in den Beispielen
im Mittel bis auf das 1,8-Fache dessen, was macOS aus den RAW-Daten macht. Zeigt das
Raster dieses Bild und die Lupe das RAW, springt die Helligkeit. `PreviewRenderer.picture`
verlangt deshalb von ImageIO in jeder Größe das Bild selbst, mit
`kCGImageSourceCreateThumbnailFromImageAlways`. ImageIO nimmt dann von allein das
eingebettete JPEG, wo es die volle Größe hat, etwa bei einem CR2 oder einem DNG aus DxO
PureRAW: Die Miniaturen von 494 CR2 waren auf beiden Wegen bis auf das Pixel gleich und
dauerten je 24 ms. Ein ARW oder RAF zu dekodieren dauert etwa 150 ms.

**Entwickeln.** Die App speichert `DevelopSettings` als JSON in `edit`.
`EditRenderer.run` macht danach Miniatur und Standard-Vorschau jeder offenen
Entwicklung neu, damit Raster und Lupe das entwickelte Bild zeigen.

**Originale auf Schäden prüfen** (`OriginalChecker.run(assetIds:progress:)`). Weder ImageIO
noch `CIRAWFilter` meldet einen Schaden: Ein RAW, dem das Ende fehlt, zeigt seine
eingebettete Vorschau, und eines mit überschriebenen Blöcken wird ohne Fehler zu einem
schwarzen Bild. `OriginalCheck` sieht deshalb selbst nach, in zwei Tiefen:

- `.structure` folgt allen TIFF-Verzeichnissen (CR2, ARW, NEF, DNG, TIFF) oder liest den
  Kopf eines RAF und prüft, ob alles, worauf sie zeigen, vor dem Dateiende liegt. Das sind
  wenige Lesezugriffe am Dateianfang; der Import macht es bei jeder Datei. 69.525 RAWs
  auf einer externen SSD dauerten 8 s.
- `.everything` liest zusätzlich die RAW-Daten, soweit sie verlustfreies JPEG sind (CR2
  und die meisten DNGs). `LosslessJPEG.isUndamaged` dekodiert sie nicht, sondern zählt:
  Jeder Code sagt, wie viele Bits er und seine Differenz belegen, und nach so vielen
  Werten, wie der Kopf nennt, müssen die Daten zu Ende sein. Ein fremder Block bringt die
  Zählung durcheinander, gleich was darin steht. Regeln für Nullen, Text oder verbotene
  Marker genügten nicht: Blöcke aus einem anderen Foto halten sich an sie. Geprüft an 400
  Kopien von 40 CR2, in denen je 4 KB aus einem anderen CR2 standen: alle erkannt, keines
  der 40 heilen gemeldet. In einem
  echten Bestand aus 69.525 RAWs und TIFFs (1,8 TB) fand der Lauf genau die vier Dateien,
  die schon beim vollständigen Entwickeln aufgefallen waren, zwei abgeschnittene und zwei
  überschriebene. Er dauerte 2.152 s auf einem ausgelasteten M4 Pro, begrenzt vom
  Prozessor.

Drei Eigenheiten echter Dateien sind dabei berücksichtigt: PowerShot-Kameras geben für
unkomprimierte Pixel die Kompression 6 (JPEG) an, deshalb gilt in einem CR2 nur das
Verzeichnis als RAW, auf das der Kopf zeigt. Lange Nullfolgen sind kein Schaden, sondern
ebene Flächen. Und eine Kachel darf bis zu drei Füllbytes nach dem Endmarker haben.

Gelesen wird mit `FileHandle` und nicht über `mmap`: Fällt das Laufwerk aus, gibt es einen
Fehler statt eines Absturzes. Ein Lesefehler sagt nichts über die Datei und ändert
`file.damage` nicht. Ebenso spricht `.structure` eine Datei nicht frei, die als `corrupt`
bekannt ist.

**Miniaturen neu erstellen** (`ThumbnailRebuilder.run(assetIds:)`). Ein Import
überspringt unveränderte Dateien, und kein Aufräumen fasst Miniaturen an. Wer eine
Miniatur ersetzen will, deren Datei sich nicht geändert hat, braucht deshalb
diesen Weg: für die gestauchten Miniaturen, die 0.6.0 von Sony-ARW geschrieben
hat, oder für eine, die das falsche Bild zeigt. Eine, die sich nicht dekodieren lässt,
lässt das Raster von selbst neu erstellen (`PreviewGenerator.ensure`).

- Ein Foto, wie es aufgenommen wurde, bekommt die Miniatur, die ein Import
  schreibt (`ImageReader.writeThumbnail`).
- Ein entwickeltes Foto bekommt Miniatur und Standard-Vorschau aus einem Rendern
  (`EditRenderer.writeDeveloped`). Seine Zeile in `edit` bleibt unverändert.
- Stehen bei einem älteren kleinen DNG die Maße der Miniatur in `asset.width`
  und `asset.height`, übernimmt der Lauf die Maße des ganzen Hauptbilds.
  Ändert sich die Geometrie, entfallen die 1:1- und die Smart-Vorschau sowie
  eine alte Standard-Vorschau. Die gerade neu erstellte Standard-Vorschau
  eines bearbeiteten Fotos bleibt erhalten.
- Ein DNG, bei dem `RenderSource.needsMoreExposure` zutrifft, verliert ebenso seine
  größeren Vorschauen und seine Smart-Vorschau: Bis 0.13.0 entstanden sie zu dunkel.
- Ein Foto auf einem nicht angeschlossenen Laufwerk wird übersprungen und gezählt
  (`offline`). Fehlt das Original oder ist es nicht lesbar, zählt das Foto als
  Fehler. In beiden Fällen bleibt die alte Miniatur.
- Nennt `CameraOrientation` eine andere Lage, als im Katalog steht, schreibt der Lauf
  sie nach `asset.orientation` und entfernt die größeren Vorschauen und die
  Smart-Vorschau: Sie zeigen das Foto noch liegend. So kommen Fotos in Ordnung, die
  0.7.0 oder älter importiert hat.
- Fotos mit neuer Miniatur verlieren ihre Zeile in `analysis`, wie nach dem Import
  einer geänderten Datei: Die Analyse hat das alte Bild gesehen.
- Einige Fotos laufen gleichzeitig, jedes über `PictureWork.run`.

**Export** (`Exporter.run`). Rendert jedes Foto mit seinen Einstellungen (16 Bit für
TIFF und DNG, für PNG auf Wunsch, `ExportOptions.isDeep`) und schreibt JPEG, HEIC,
TIFF, PNG oder DNG. Er überschreibt nie, säubert den Namen, damit eine Vorlage den
Ordner nicht verlassen kann, schreibt in eine vorläufige Datei und benennt um. Ein HEIC
muss sich vorher dekodieren lassen (`HEICFile`, [Abschnitt 7](#7-nebenläufigkeit)). Fehlt
das Original, nimmt er die Smart-Vorschau. Für DNG rendert er in linearem Rec. 2020
(`LinearDNG.colorSpace`, das Farbprofil der Optionen gilt dafür nicht) und gibt das
Bild `LinearDNG.write`, denn ImageIO liest DNG, schreibt es aber nicht. Die
Metadaten gehen zweifach mit: als Eigenschaften (EXIF, TIFF, IPTC, GPS) und als XMP
(`Exporter.xmp`: Titel, Beschreibung, Stichwörter mit Hierarchie, Bewertung,
Personen), zusammen über `CGImageDestinationAddImageAndMetadata`. HEIC kennt keinen
IPTC-Block; dort stehen die Stichwörter nur im XMP.

Zum privaten Teilen liefert `ExportOptions.effective` eine Kopie mit laufenden
Nummern, ohne Wasserzeichen und ohne Metadaten aus Original oder Katalog. Der
Stapelexport nutzt sie vor der Abfrage von Personen und Stichwörtern und vor der
Namenswahl. Auch der direkte Einzelbildexport wendet sie an. Die ursprünglichen
Optionen bleiben erhalten. Farben und Bildkodierung ändern sich nicht. TIFFs für
externe Programme nutzen eigene Optionen.

**DNG lesen.** `ImageReader` und `RenderSource`
nutzen beide `DNGInput`. Es blendet die klassische TIFF-Datei in den Speicher
ein, liest ausgewählte Felder mit einer Größenbegrenzung und sucht in IFD0
nach `DNGVersion`, auch bei `.tif` und `.tiff`. Es findet das CFA- oder
LinearRaw-Hauptbild in IFD0 oder einem SubIFD und prüft Anzahl und Bytebereiche
der Streifen oder Kacheln sowie die Mindestgröße unkomprimierter Daten. Dabei
werden die Bilddaten nicht dekomprimiert. Bei unkomprimiertem LinearRaw mit
vorzeichenlosen 8-Bit-Werten gibt es eine Fehlermeldung, da Core Image ein
weißes Bild liefern kann. Die 8-Bit-Miniatur und verlustbehaftetes JPEG haben
eigene Kodierungen.

Bei einem LinearRaw-Hauptbild mit SampleFormat 3 (Tag 339) lehnt `DNGInput`
24 oder 32 Bit pro Wert (BitsPerSample, 258) ab. ImageIO liefert mitunter
keine Maße und Core Image kann das Bild nicht entwickeln. Bei 16 Bit lehnt
Folio Deflate (Compression 259 = 8) ab, wenn Predictor (317) fehlt oder
den Wert 1 hat. Unter macOS 27.0.1 können sonst ohne Fehlermeldung schwarze
oder verzerrte Bilder entstehen. Im Test lieferten unkomprimierte Float16-Daten
und Float16 mit Deflate und Prädiktor 3 identische Bilder.
Die gemeinsame Prüfung für Import, Vorschau und Export schützt auch ältere
Kataloge und muss keine Bilddaten dekodieren.

Bei TIFF-Endungen übergibt `RenderSource.rawFilter` die
eingeblendeten Daten mit DNG-Typangabe, damit Core Image das Hauptbild wählt.
Außerdem setzt es `BaselineExposure` (50730) eines DNG mit Sensordaten, wenn die Datei
mehr als eine halbe Blende über dem Wert von macOS verlangt. macOS 27.3 hat für jede
Kamera, die es kennt, einen eigenen Wert (0,25 für eine EOS-1D X ab ISO 100) und übergeht
den in der Datei, gleich was dort steht; nach der Datei geht es bei unbekannten Kameras
und in linearen DNGs. Die beiden weichen ab, wenn die Kamera mit Absicht knapper belichtet
hat. Das tut Canons Tonwert-Priorität, und Lightroom schreibt dann 1,0 in das DNG. ImageIO
lässt sich das nicht sagen, deshalb nimmt `PreviewRenderer.picture` ein solches DNG aus der
Pipeline (`RenderSource.needsMoreExposure`), außer es bettet eine Vorschau in voller Größe
ein. Geprüft an einer echten Datei: mittlere Helligkeit 29 statt 20, ihr CR2 hat 33.
Unterhalb der Mindestgröße des RAW-Decoders von 1 % verkleinert
`DevelopPipeline` das ganze Bild vor Masken und Geometrie ein zweites Mal.

**Kleine entwickelte DNGs.** Unter macOS
27.0.1 wählen ImageIO und Core Image bei Dateien unter 100 KiB selbst mit
RAW-Typangabe mitunter die 8-Bit-TIFF-Miniatur. Streifen und Kacheln gegen
die ursprüngliche Dateilänge prüfen. Erst danach ergänzt `DNGInput` bei
einem kleinen entwickelten LinearRaw-Bild eine Kopie im Speicher auf
102.400 Byte. Für die ImageIO-Eigenschaften, die Größenbestimmung und die
RAW-Dekodierung dieselben Daten verwenden. Das Original bleibt unverändert.

Fehlt bei ImageIO `OffsetTimeOriginal`, liefert das EXIF-IFD den Wert. Beim
Schreiben kommt er zusammen mit `DateTimeOriginal` in die Datei. Tag 50827
enthält den bekannten Kamera-Dateinamen nur mit Metadaten und bei verfügbarem
Original. Beim erneuten Export gilt der im DNG überlieferte Originalname.
Bei einzeln übergebenem und zusammengeführtem XMP enthält Tag 700 genau ein
UTF-8-Paket. Die Länge in `BYTE` schließt beide `xpacket`-Marken ein. Für
ExifTool schreibt Folio IPTC in Tag 33723 als TIFF-Feld vom Typ `LONG`.
Die Reihenfolge der IIM-Bytes bleibt erhalten. Folio füllt den Block am Ende
mit bis zu drei Nullbytes auf und teilt die Länge für die Anzahl der Werte
durch vier.

Fehler beim Serialisieren lassen den Export fehlschlagen. Bei Bewertungen aus der Datei
und aus Sidecars verwirft `Int(exactly:)` Brüche, nicht endliche und zu große
Werte vor der Prüfung auf 1 bis 5 Sterne. Die CLI meldet Dateifehler nach dem
ganzen Stapel mit Status 1, auch bei unerreichbaren Originalen ohne
Smart-Vorschau beim Export. Unveränderte Dateien beim Import zählen als Erfolg.

Bei neuen Dateien zählt `LinearDNG.write` nach dem Komprimieren die Bytes
der Verzeichnisse und der auf gerade Längen ergänzten Bilddaten. Fehlende
Bytes fügt Folio vor der Miniatur ein und passt die Datenpositionen an.
Die Größenangaben der einzelnen Bilder bleiben gleich. LibRaw und dcraw
springen vorzeitig in die nächste Zeile, wenn eine Kachel breiter als das
ganze Bild ist. Die größte Zweierpotenz bis 256 wählen, die in die Bildbreite
passt, mindestens aber 16 Pixel (TIFF 6.0 §15). Die Höhe bleibt bei 256 Pixeln.
Für Tag 322, Kachelraster, Zeilenlänge im Speicher und verlustfreies JPEG
dieselbe Breite verwenden.

Die Grenze von 22 Pixeln liegt an den Leseprogrammen. [LibRaw 0.22.2](https://github.com/LibRaw/LibRaw/blob/0.22.2/src/metadata/identify.cpp#L1152-L1168)
und [dcraw in RawTherapee 5.13](https://github.com/RawTherapee/RawTherapee/blob/5.13/rtengine/dcraw.cc#L11310-L11312)
lehnen Bilder mit weniger als 22 Pixeln Breite oder Höhe vor dem Dekodieren
ab. Die gewünschten Maße im IFD des Hauptbilds und in `DefaultCropSize`
beibehalten. Füllt man das Bild auf 22 Pixel auf, zeigen beide Programme
die zusätzlichen Pixel. Begrenzt man `ActiveArea` auf die Originalgröße,
lehnen sie das Bild wieder ab. Für RawTherapee lässt sich der gleiche
Ausschnitt als 16-Bit-TIFF in sRGB in Originalgröße exportieren (EXP-17).

**DNG schreiben** (`LinearDNG`, `LosslessJPEG`, `TIFFDirectory`). Die Datei ist ein
TIFF mit drei Verzeichnissen: zuerst eine kleine Miniatur mit allen Metadaten und
DNG-Angaben, darunter das Bild (16 Bit je Farbe, `PhotometricInterpretation`
34892 „linear raw“, Kacheln bis 256 × 256 px, verlustfreies JPEG nach ITU-T T.81 mit
Prädiktor 1 und einer Huffman-Tabelle je Kachel) und eine JPEG-Vorschau bis
2560 px; so baut auch DxO PureRAW seine DNGs. Die Metadaten serialisiert ImageIO:
Es schreibt ein TIFF von einem Pixel in den Speicher, `TIFFReader` liest dessen
Felder, und Exif- und GPS-Verzeichnis werden übernommen. Hersteller und Modell
stehen nur im XMP (`tiff:Make`, `tiff:Model`), nicht in den TIFF-Feldern 271 und
272: RawTherapee sucht die Kamera dort und ersetzt dann die Farbmatrix der Datei
durch die der Kamera, was die Fotos einer 5D Mark III rosa und grün färbte. ImageIO
liest beides aus dem XMP, Folio findet die Kamera also weiter. Die Farbangaben sagen,
dass die Datei ein fertiges Bild ist: Farbmatrix für Rec. 2020, Neutral 1, 1, 1,
eine gerade Tonkurve (`ProfileToneCurve`), `DefaultBlackRender` 1,
`ColorimetricReference` 1 und als Kameramodell `Folio Linear Rec.2020`, das kein
Programm mit einem Kameraprofil verwechselt.

**Wiedergabe in anderen Programmen.** Die
Kodierung bleibt gleich. `LinearDNG.headroom` skaliert die linearen Werte
mit `2^(-0.5)`. Weiß liegt damit bei 46340 von 65535. `BaselineExposure` (50730)
gibt +0,5 EV vor. Ohne diesen Abstand machte Apples Lichterrekonstruktion
beim erneuten Import aus Cyan (0, 255, 255) den Wert (37, 251, 255).
`WhiteLevel` auf 46340 zu senken hatte denselben Effekt.

- Unter macOS 27.0.1 wurde aus sRGB-Blau (0, 0, 255) mit den RAW-Vorgaben
  von Core Image (86, 86, 191). Nur die Kontrastverstärkung abzuschalten
  ließ das Blau gedämpft. Bei 256 sRGB-Farbfeldern sank die größte Abweichung
  eines Kanals auf einer Skala von 0 bis 255 von 118,6 auf 4,4, sobald die
  Farbumfangsanpassung aus war. Folio schaltet bereits beides ab
  (`isGamutMappingEnabled` und `boostAmount`) und kam auf 1,1. Andere
  Primärfarben oder der Verzicht auf die Vorwärtsmatrix halfen nicht.
  Quick Look nahm im Test für die 512-Pixel-Miniatur das eingebettete JPEG.
  Daraus lässt sich nicht auf das Vollbild in Vorschau oder Fotos schließen.
- RawTherapee 5.13 [setzt die Grundbelichtung bei Ganzzahlwerten auf null](https://github.com/RawTherapee/RawTherapee/blob/5.13/rtengine/rawimage.cc#L1024-L1026).
  Mit „Neutral“ blieben die Mitteltöne auch bei geändertem Tag eine halbe
  Blende zu dunkel. Das [Teilprofil](../profiles/rawtherapee/Folio-Neutral-Plus-0.5.pp3)
  korrigierte die Helligkeit bei acht Exporten aus vier Kamera-RAWs und den
  zugehörigen DNGs aus DxO PureRAW 4. Auf der sRGB-Tafel betrug die größte
  Abweichung 0,7.
  Bei der Display-P3-Tafel beschnitt die sRGB-Ausgabe mit +0,5 EV kräftige
  Farben. Mit `RTv4_Rec2020` als Ausgabeprofil sank die größte Abweichung
  auf derselben Skala von 116,9 auf 4,1.

**Warum Folio D65 beibehält.** Adobes DNG SDK
1.7.1 warnt bei `ColorimetricReference` 1 vor `AsShotNeutral`, verwirft den
Wert und verwendet D50. Bei acht Kamera-RAWs und vier daraus erzeugten DNGs
aus DxO PureRAW 4 mit einer Exportgröße von 1024 Pixeln betrug die mittlere
absolute Abweichung je Kanal gegenüber dem Bild vor dem Export 8,449
(Display P3, 0–255). Zwei D50/D65-Versuchsprofile senkten sie auf 0,007.
Die Warnung entfiel. Die dekodierten RGB-Werte und die Pixel der Vorschaubilder
waren bei allen drei Varianten identisch.

Beide Versuche ließen `AsShotNeutral` weg. Jede Farbmatrix bildete ihren
eigenen Weißpunkt auf gleiche RGB-Werte ab. Beide verwendeten dieselbe
D50-Vorwärtsmatrix. Die Interpolation nach [DNG 1.4, Kapitel 6](https://www.kronometric.org/phot/processing/DNG/dng_spec_1.4.0.0.pdf#page=79)
hob dadurch die Wirkung des Temperaturreglers weitgehend auf. Bei 5000, 5800
und 6500 K mit Tönung 10 stieg auf einem grauen Feld in Folio die Differenz
zwischen Rot und Blau mit D65 von −29,37 über −11,01 auf −0,03. Mit dem
Doppelprofil stieg sie von −0,09 auf +1,30 und fiel wieder auf −0,03.
Auch im SDK kehrte sich die Richtung um. Änderungen am Weißabgleich vor
dem Export blieben erhalten.

Ohne `AsShotWhiteXY` begann Core Image bei etwa 5502 K. Ein festes D50 in
Folio korrigierte die Ausgangsfarbe, doch die Richtungsumkehr blieb. Erhielt
Core Image nur D65, funktionierte der Regler wieder wie zuvor, allerdings
nur in Folio. Mit ausdrücklich gesetzten D50-xy-Koordinaten lag die mittlere
Abweichung in RawTherapee 5.13 mit dcraw trotz des Profils für +0,5 EV bei
7,675, mit LibRaw bei 0,016. Apples Farbraumanpassung und der
Belichtungsunterschied in RawTherapee blieben bei beiden Varianten bestehen.
Bei neun archivierten Testbildern und zwölf mit dem Exportcode von 0.9.3
nachgestellten Exporten lieferten beide Lesevarianten dieselben Ergebnisse
wie Folio, auch mit gespeichertem Weißabgleich.

**Lineare DNGs verkleinern.** Bei 1024 Pixeln
an der langen Kante misst die kurze Kante eines 3:2-Bildes 682⅔ Pixel.
Bei vier Dateien aus DxO PureRAW 4 ließ `CIRAWFilter` eine Spalte teilweise
durchsichtig. Je nachdem, ob die Spalte vor oder nach der Umrechnung von
linearem Rec. 2020 nach sRGB deckend wurde, wichen die Messwerte schon vor
der Kompression um bis zu 44,4 Stufen ab. Selbst eine gleichmäßig graue
Fläche konnte einen dunklen Rand bekommen.

`CoreImageRawDecoder.decode` wählt den nächsten Maßstab mit zwei ganzzahligen
Seitenlängen (Vielfache des Kehrwerts des größten gemeinsamen Teilers von
Breite und Höhe). Für 1024 × 683 Pixel dekodiert Folio 1026 × 684 Pixel,
setzt die Randpixel nach außen fort und verkleinert das gesamte Bild vor
Masken, Schärfen und Ausschnitt. Auch beim Ausrichten bleiben gerundete
Ecken durch fortgesetzte Randpixel gedeckt. Bei denselben vier Exporten wich
das Ergebnis einschließlich der Ränder in Folio um höchstens 0,77 Stufen vom
direkt gerenderten Bild ab, in RawTherapee mit dem Profil um höchstens 0,22.

Bei 6001 × 4001 Pixeln wäre erst die Originalgröße exakt. Um Speicher zu
sparen, dekodiert Folio höchstens mit dem doppelten angeforderten Maßstab
nach Anwendung der Untergrenze von 1 %. Die kurze Seite erhält dabei
mindestens drei Pixel, soweit die Originalgröße das zulässt. Bei gebrochenen
Seitenlängen bleiben die teilweise bedeckten Pixel und je ein weiteres Pixel
auf jeder Seite beim Fortsetzen des Randes außen vor. Die Transformation
bezieht sich weiter auf das ganze aufgerichtete Bild. Feine Details können
sich mit dem Abtastraster ändern.

**Sidecars** (`SidecarWriter.run`). Arbeitet `sidecarPending` nur ab, solange der
Schalter an ist. Er fügt Bewertung, Stichwörter, Markierung, Entwicklung, Titel,
Beschreibung und Personen in das XMP ein, das schon da ist, und lässt ein Sidecar,
das er nicht lesen kann, unangetastet.

**Personen im XMP** (`XMPPeople`). Die Namen stehen in
`Iptc4xmpExt:PersonInImage`, die Gesichter als Regionen der Metadata Working Group
(`mwg-rs:Regions`, Typ `Face`). Drei Dinge sind leicht falsch zu machen:

- Die Rahmen beziehen sich nach MWG 2.0 auf das gespeicherte Bild, vor der
  EXIF-Lage, Mittelpunkt und Größe in Anteilen. Folio hält Gesichter auf dem
  aufrechten Bild von links oben; `ExifOrientation.stored` und `shown` rechnen um.
  Ein Export ist schon aufrecht und schreibt mit Lage 1.
- Rahmen werden nur geschrieben, solange die Entwicklung den Bildrahmen lässt
  (`AssetFile.keepsFrame`: kein Ausschnitt, keine Drehung). Sonst passen die Lagen
  aus der Analyse nicht mehr, und nur die Namen gehen mit. Vorhandene Rahmen, deren
  `AppliedToDimensions` ein anderes Seitenverhältnis hat (mehr als 5 %), werden
  weder gelesen noch geändert.
- Was andere Programme eingetragen haben, bleibt. Im Sidecar merkt sich Folio in
  `folio:people`, welche Namen es geschrieben hat; ersetzt oder entfernt werden nur
  diese und die Namen, die das Foto im Katalog trägt. Ohne diese Liste würde ein
  Foto, das vor 0.9.3 importiert wurde, die Gesichter eines anderen Programms
  verlieren.

ImageIO schreibt verschachtelte Strukturen nur über
`CGImageMetadataTagCreate` mit `.structure` (ein Wörterbuch von Tags) und
`.arrayUnordered`, liest Pfade mit Punkt (`mwg-rs:Regions.mwg-rs:RegionList`) und
schreibt Sprachvarianten (`dc:title`) nur über den Pfad `dc:title[x-default]`.

**Externe Entwickler.** `ExternalSender.plan` bestimmt die Dateien für Rückfrage, Probelauf und Ausführung. Beim Ausführen wird der Plan wegen möglicher Änderungen und getrennter Laufwerke neu berechnet. `ExternalSender.send` ruft `/usr/bin/open -a <App>
<Dateien>` und notiert die Übergabe. `ExternalCollector.collect` sieht in die
Ergebnisordner, nimmt nur Dateien, die nach der Übergabe entstanden und seit 5
Sekunden unverändert sind, ordnet jede einem Original zu (`ResultMatcher`),
importiert sie und stapelt sie auf ihr Original. Was in `editedCopy` steht, lässt er
in Ruhe.

**Ergebnisse ohne Übergabe.** `Importer.addFolder` und `addSelection` enden mit
`ResultStacker.stack`. Es bringt die gerade gelesenen Fotos mit RAWs im Katalog
zusammen, in beiden Richtungen. Ein Ergebnis ist eine Datei, deren TIFF-Eintrag
`Software` einen eingerichteten RAW-Entwickler oder DxO PureRAW nennt (`ResultMakers`).
Name und Aufnahmezeit allein passten auch auf ein JPEG der Kamera oder einen Export;
Folios eigene Exporte nennen Folio. Gib einer Testdatei, die ImageIO schreibt, auch den
Hersteller der Kamera mit: Ohne ihn fehlt `Software` beim Zurücklesen. Unter gleich gut
passenden RAWs gewinnt eines im selben Ordner oder in dem darüber
(`ResultMatcher.match(…, near:)`). Ein Foto mit `derivedFromId` bleibt unberührt, ein
aufgelöster Stapel also aufgelöst. `Importer.addFiles`, das der Collector benutzt,
stapelt nicht von selbst. `collectAll` lässt den Stacker über den ganzen Katalog laufen;
ein JPEG mit genau dem Namen des RAWs im selben Ordner überspringt er dort, statt es zu
öffnen. Bei 100.000 erfundenen Fotos im Katalog dauerte der Import eines weiteren JPEGs
insgesamt 0,6 s und `collect --all`, wenn es nichts zu finden gab, 0,9 s (Release-Build,
ausgelasteter Mac).

**Öffnen mit Folio.** `scripts/release.py` meldet die unterstützten Fototypen mit dem
Rang `Alternate` an: Folio wird angeboten, und die Standard-App bleibt, welche sie war.
Apps in temporären Ordnern führt macOS nicht auf; prüfe das mit einem Bundle anderswo.
`application(_:open:)` gibt die Dateien an `AppModel.open`. Das öffnet einen Katalog
oder stellt Fotos in `openedPhotos` an, bis ein Katalog offen ist und kein Import läuft.
PureRAW benutzt denselben macOS-Aufruf wie `open -a`. Unter `swift run` gibt es kein
Bundle und damit nichts, womit sich etwas öffnen ließe.

**Bildbearbeitungen.** Ein Entwickler mit `input == .developed` bekommt kein Original.
`ExternalSender.send` lässt `EditedCopyMaker` jedes Foto über `Exporter` als TIFF mit
16 Bit in Display P3 schreiben, importieren und stapeln (`EditedCopy.record`) und
öffnet die Dateien erst dann. Eine Übergabe, auf die gewartet würde, gibt es nicht. Ein
Foto, das schon eine bearbeitete Kopie ist, wird geöffnet, wie es ist, denn ein
erneuter Export würde seine Ebenen zusammenrechnen. `EditedCopyTracker.refresh`
vergleicht Größe und Änderungszeit jeder Zeile in `editedCopy` mit der Datei und lässt
`Importer` die geänderten neu lesen. Dabei übernimmt `Importer` nur das Bild und seine
Größe: Was sonst in der Datei steht, hat Folio einst selbst hineingeschrieben, oder es
ist Affinitys Dateiname als Titel. Eine Datei, die sich vor weniger als 2 Sekunden
geändert hat, wartet, und eine unlesbare gilt eine Minute lang als unfertig. In der App
beobachtet `EditedCopyFollower` die Ordner mit FSEvents und ruft `refresh` beim Start,
beim Anschließen eines Laufwerks und nach Änderungen auf. Solange hält er App Nap fern
(`AppNapPause`): Die Bildbearbeitung verdeckt Folios Fenster, macOS bremst verdeckte
Apps, und auf einem ausgelasteten Mac war ein gesichertes TIFF nach fünf Minuten noch
nicht gelesen; jetzt dauert es vier Sekunden. An `PhotoDetail.fileStamp` erkennt die
Lupe, dass die Datei eine andere ist.

**Bildanalyse** (`PhotoAnalyzer.run`). Sieht sich die Miniatur jedes Fotos ohne
Zeile in `analysis` an: Merkmalsvektor mit Vision, vier Fotos gleichzeitig.
Gesichter sucht sie in der Standard-Vorschau, wo es eine gibt, sonst in der
Miniatur; der Ausschnitt jedes Gesichts, an jeder Seite um ein Viertel größer,
bekommt einen eigenen Merkmalsvektor, wenn er mindestens 24 px misst. Ein zweiter
Durchgang nimmt die Fotos, die vor 0.9.0 analysiert wurden (`analysis.facesKept`
falsch, `People.pendingFaces`). Sie braucht kein Original. Gesichter nur aus
`PreviewRenderer.facePicture` ausschneiden, das die Pixel einer 10-Bit-Vorschau
selbst hält: ImageIO liest hinter das Ende eines dekodierten HEIC mit 10 Bit, wenn
ein Ausschnitt bis in dessen rechte untere Ecke reicht, und stürzt dabei ab und zu
ab.

## 6. Die Entwicklungs-Pipeline

`RenderSource` prüft Datei und Decoder-Fähigkeiten. Nur RAW-Dateien
laufen über `RawDecoding`. Eingaben sind die Quelle und der `DecodeKey`
der Sitzung. Neue Decoder-Eingaben gehören in diesen Schlüssel.
`CoreImageRawDecoder` liefert das aufrechte lineare Bild vor Masken und
Geometrie. Rasterdateien wie Smart-Vorschauen bleiben bei ImageIO.

`DevelopPipeline.image` baut aus einer `RenderSource` und ihren `DevelopSettings`
einen Core-Image-Graphen, immer in derselben Reihenfolge:

1. **Dekodieren.** Ein RAW bekommt Weißabgleich, Belichtung und Rauschminderung
   schon im `CIRAWFilter`. Andere Dateien bekommen sie danach als Filter
   (`adjustRaster`). Ein lineares DNG, für das der Decoder keine Rauschminderung
   anbietet (`decoderReducesNoise`, etwa aus DxO PureRAW), bekommt sie als Filter
   nach dem Dekodieren. Ein DNG mit fertigem Bild (`isRendered`, die von Folio
   exportierten) dekodiert ohne Apples Grundkontrast (`boostAmount` 0) und ohne
   dessen Zähmung kräftiger Farben (`isGamutMappingEnabled` aus); sonst sähe ein
   reimportiertes DNG anders aus als die Entwicklung, aus der es kam.
2. **Lichter und Tiefen.**
3. **Eine Farbtabelle** für Weiß, Schwarz, Kontrast, Kurven, HSL, Dynamik und
   Sättigung (`ColorGrade`, zwischengespeichert in `CubeCache`). Jede Maske mit
   eigenem Kontrast, eigener Sättigung oder Kurve braucht eine weitere. Ist die Grenze
   in Byte erreicht, verwirft `TableCache` die am längsten nicht benutzte Tabelle. Bei
   voller Tabellengröße passen 16 hinein.
4. **Lokale Anpassungen** (Verläufe, Motiv, Himmel, Pinsel und Luminanzmasken).
5. **Schärfen.**
6. **Geometrie:** Vierteldrehung, Ausrichten, Ausschnitt.

`RenderOptions` legt die lange Kante fest, `draft` für einen Regler, der gerade
bewegt wird, und `wholeFrame` für das Freistellen-Werkzeug. Das Ergebnis hat genau
die Größe, die `DevelopPipeline.outputSize` nennt. Der Decoder rundet die Größe
eines verkleinerten Bildes auf. Die Geometrie misst den Ausschnitt anhand von
Bildgröße und Maßstab. Lineare DNGs haben nach dem Verkleinern schon die
gewünschte Größe. Bei anderen Bildern ohne Ausschnitt schneidet `finish`
überzählige Pixel ab. Am dekodierten Bild gemessen kam ein
Export von 2048 mit 2049 Pixeln heraus (behoben in 0.9.1). `RenderEngine.shared`
rendert (`develop`, `render`; 16 Bit mit `deep`). `DevelopSession` behält das
dekodierte Bild, damit ein bewegter Regler nicht neu dekodiert. Eine
`RenderSource` ist das Original oder eine Smart-Vorschau, die für es einsteht
(`isStandIn`). Sie weiß auch, ob ein RAW ein lineares DNG ist (`isLinearRaw`), ob
es ein fertiges Bild enthält (`isRendered`) und welche Rauschminderung der Decoder
anbietet (`decoderReducesNoise`, `decoderReducesColorNoise`; der Regler
„Farbrauschen“ erscheint nur, wo es sie gibt). Vorschauen eines DNG mit fertigem
Bild nimmt `PreviewRenderer` aus derselben Pipeline statt aus ImageIO, das es wie
ein Kamera-RAW behandeln würde.

`DevelopSettings` ist versioniertes JSON (`process_version`). Beim Speichern
bleibt weg, was dem Standard entspricht, sodass ein unberührtes Foto fast nichts
speichert.
Ohne Versionsangabe gilt dauerhaft v1. Unbekannte oder ungültige Versionen
behalten ihr ursprüngliches JSON. Decoder, Cache-Schlüssel der Sitzung und
abschließende Verarbeitung nutzen `DevelopSettings.Process`. Export und
Vorschauaufträge prüfen die Kompatibilität vor dem Schreiben. Nicht unterstützte
Bearbeitungen bleiben offen, die übrigen Fotos werden weiterverarbeitet.

Bei alten, nicht neutralen Rezepten bleibt die Versionsangabe bis zur
Bestätigung leer. Für die Rücknahme zählt der gespeicherte Wert, für den
Decoder-Cache die wirksame Version. Eine spätere Änderung der Bildberechnung
braucht eine eigene Vorschau und Umstellung. Hier wird nur v1 festgehalten.

`Edit.adopt` fügt beim Import nur fehlende Bearbeitungen ein. Änderungen
prüfen in der Schreibtransaktion sowohl das neue als auch das gespeicherte
Rezept. Vor dem Zurücksetzen prüft Folio bearbeitete Zeilen in Blöcken.
Inkompatible Rezepte und beschädigte Einträge bleiben schreibgeschützt.
Gemeinsame Vorgaben behalten den Originaltext. Nicht unterstützte Vorgaben
lassen sich nicht überschreiben.

Gespeicherte Rezepte mit `DevelopSettings(storedJSON:)` lesen und mit `.json`
schreiben. Jeder `recipeContainer` vergleicht die Schlüssel eines Objekts mit
seinen Kodierschlüsseln. Bei unbekannten Feldern oder Enum-Werten bleibt das
gesamte Rezept im Originaltext erhalten, auch bei Zahlen jenseits der Genauigkeit
von Double. Generisches Kodieren geschützter Rezepte bricht mit einem Fehler ab.

**Himmelsmasken (seit 0.11.0).** `DevelopModel.selectSky()`
prüft die aktuelle Quelle über `PictureWork`, bevor es eine neutrale Maske
anlegt. `SkyMask` dekodiert das aufrechte Bild mit neutralen Einstellungen
und bis zu 1536 Pixeln Kantenlänge. Vision filtert wahrscheinliche Innenaufnahmen
heraus. Core ML berechnet eine Maske mit 384 × 384 Pixeln. Core Image nutzt beim
Vergrößern die Kanten des Fotos. Katalog und
XMP speichern nur die Einstellungen. `SkyMask` und `SubjectMask` halten je bis zu
zwölf Ergebnisse in einem `MaskCache`, nach Pfad, Dateigröße und Änderungszeit.
Er durchsucht ein Bild nur einmal, auch wenn mehrere Renderings es gleichzeitig
brauchen, und verschiedene Bilder nebeneinander. Die Himmelserkennung hat
zusätzlich eine eigene Sperre und läuft seriell. Die Pipeline zeichnet die Kante vor
Drehung und Zuschnitt weich. Fehlt der Himmel, bleibt die Auswahl auch beim
Umkehren leer. Ein Modellfehler bricht das Rendern ab.

SwiftPM kopiert das [Modell](https://github.com/xiongzhu666/Sky-Segmentation-and-Post-processing/tree/1f7811b32b64ddc957269defff84bc87a3f0b74f)
und die [MIT-Lizenz](../Sources/FolioRender/SkyModel/LICENSE.txt) in
`Folio_FolioRender.bundle`. Beim Verpacken gehört das Bundle in
`Contents/Resources` der App oder neben die eigenständige CLI. Folio kompiliert
das Modell beim ersten Einsatz. Die Erkennung läuft ohne Netzwerkzugriff.
Zum Neuerstellen des Modells das [Konvertierungsskript](../scripts/convert-sky-model.py)
mit Python 3.12 und coremltools 9.0 ausführen. Es lädt die festgelegten
Quelldateien und prüft ihre SHA-256-Werte. Danach
`swift test --filter 'SkyMaskTests|WindowTests/skySelection'` ausführen.

**Luminanzmasken.** Grundlage ist die
[Tonwertauswahl von Tony Kuyper](https://goodlight.us/writing/luminositymasks/luminositymasks-5.html).
`DevelopPipeline.finish` berechnet alle Masken am selben global korrigierten
Bild vor lokalen Änderungen, Schärfen und Geometrie. Im linearen sRGB-Arbeitsraum
die Luminanz nach Rec. 709 auf [0, 1] begrenzen und mit der sRGB-Kennlinie
in L umrechnen. Auf Stufe k gilt n = 2^(k − 1). Lichter = L^n, Tiefen = (1 − L)^n
und Mitteltöne = (1 − Lichter) × (1 − Tiefen). Bei Bedarf das Ergebnis umkehren.
Die Gewichte gehen direkt in die Mischung ein. Nur die Vorschau von
`DevelopSession.frame` rechnet sie für die Anzeige in lineare Grauwerte zurück,
überspringt das Schärfen und verwendet die übliche Geometrie. `tones` und
`level` stehen in der Maske, die Vorschau-ID bleibt im Arbeitsspeicher.
Prüfung mit `swift test --filter LuminosityMaskTests`.

**Schwarzweiß und Auswahl.** In
[`TonalTools.swift`](../Sources/FolioCore/TonalTools.swift) speichern
`monochrome` für das ganze Bild und `effect.mix` für die Maske dieselben
Einstellungen. Standardwerte fehlen im JSON. Die acht Farbkorrekturen
laufen vor dem Kanalmixer durch die vorhandene Farbtabelle. Die Gewichte im
linearen sRGB ergeben 100 %. Die Stärke interpoliert von der neutralen
Mischung aus, die Helligkeit verstärkt unabhängig davon. Die Teiltonung
lässt Schwarz und Weiß unverändert.

Vor lokalen Anpassungen bleiben zwei Bilder verfügbar. Luminanz folgt der
globalen Mischung. Farbkanäle, Farbton und Buntheit nutzen das global
korrigierte Farbbild. Sättigung misst den Abstand zwischen größtem und
kleinstem Kanalwert im kodierten sRGB. Dynamik betont mittlere Abstände.
Zonen fallen weich ab. Die beiden Grenzen eines Bereichs teilen sich die
Übergangsbreite. Räumliche Masken multiplizieren die Tonwertauswahl.
Über die UUID lässt sich eine frühere Maske einrechnen, auch bei
ausgeblendeter Wirkung. Die Pipeline berechnet die Kette in einem Durchgang.
Die Schnittmenge multipliziert Gewichte. Addieren kehrt das Produkt der
Gegenwerte um. Abziehen multipliziert mit dem Gegenwert. Die Differenz
ist der Betrag des Unterschieds.

`DevelopModel` hält Pipette, Overlay und Mischvorschau aus dem Katalog
heraus. Jeder Strich speichert seine Pinselspitze. Deckkraft begrenzt den
ganzen Strich, Fluss summiert sich in gleichmäßigen Abständen und Härte
bestimmt den festen Radius. Die Pinselmaske bleibt auf 2048 px begrenzt.
`RenderEngine.writeMask` schreibt die Deckung mit der Geometrie des Fotos
in einen Graukanal mit 16 Bit. Dieser Weg bleibt vom Fotoexport getrennt.
Aus asynchronem Code über `PictureWork.run` aufrufen.

## 7. Nebenläufigkeit

Diese Regeln sind aus Fehlern entstanden und im Code nicht von selbst zu sehen.

- **Bildarbeit läuft nie im Aufgaben-Pool von Swift.** Dekodieren, Rendern und
  Kodieren blockieren. Aus asynchronem Code gehen sie durch `PictureWork.run`,
  das die Arbeit auf einen Dispatch-Thread legt, und nie durch `Task { }` oder
  `Task.detached`. Der Grund: Der RAW-Decoder des Systems gibt einen Teil eines
  Renderings an eine Dispatch-Queue und wartet. Belegen RAW-Renderings alle
  Threads des Aufgaben-Pools, bekommt diese Queue keinen Thread mehr. 28
  RAW-Renderings als Tasks werden nie fertig; dieselben 28 über `PictureWork`
  brauchen zwei Sekunden.
- **Höchstens 16 Bildarbeiten laufen gleichzeitig** (`PictureWork.limit`). Auch
  Dispatch hat eine Decke: Ab etwa 64 blockierten Threads startet es keine neuen,
  und die Queue des RAW-Decoders wartet wieder für immer. Die Testsuite kam mit 70
  gleichzeitigen Renderings dorthin (`sample` meldete „Dispatch Thread Soft Limit:
  70 reached“). Was über der Grenze liegt, wartet in `PictureWork`, ohne einen
  Thread zu belegen.
- **`DevelopSession` hat eine eigene serielle Queue** aus demselben Grund und ist
  kein Actor.
- **Rendern läuft nie auf dem Hauptthread.**
- **Core Image wird mit `deferred: false` um Bilder gebeten.** Sonst schiebt es
  ein großes Rendering (ab etwa 4000 px) auf, bis das Bild gezeichnet wird, und
  wiederholt es bei jedem Zeichnen, auf dem Thread, der zeichnet.
- **`AppModel` ist `@MainActor` und `@Observable`.** Seitenleiste und Raster folgen
  der Datenbank über `ValueObservation` von GRDB, sodass die Oberfläche mitläuft,
  während ein Import schreibt. `CatalogSession` verwaltet die Tasks in
  `CatalogObservations`. Dieser Dienst führt die GRDB-Abfragen aus, überspringt
  gleiche Ergebnisse und erstellt Raster-Snapshots abseits des Hauptthreads.
  `AppModel` leitet Ergebnisse an Fenster und Aufträge weiter. Sidecar-Fehler
  haben eine eigene Statusmeldung.
  Beobachtete Abfragen laufen nach einer Änderung auf einer Leseverbindung, nie im
  Commit. Ohne festen Bereich führt GRDB sie auf der Schreibverbindung aus. Bei
  100.000 Fotos warteten ein Import und jede Bewertung daneben dann auf Zeitleiste,
  Menüs und Zähler der Seitenleiste. `CatalogObservations.Tracking` legt fest,
  welchen Commits eine Abfrage folgt. `sameTables` passt, wenn sie unabhängig vom
  Inhalt immer dieselben Tabellen liest. Bestimmen ihre Zeilen, was sie als Nächstes
  liest, wie die Regeln intelligenter Sammlungen, braucht sie `everyCommit`.
  Während des Imports merkt sich das Raster nur die letzte Meldung über
  Datenbankänderungen und wartet vor der nächsten SQL-Abfrage. Filterwechsel,
  erfolgreiche Schreibaufträge und der Beginn oder das Ende eines Imports
  ersetzen den Leser sofort. Bei gleicher Abfrage bleibt die Generation der
  Auswahl erhalten.
  Eine neue Abfrage bricht die vorige ab. Nach Abbruch
  werden Ergebnisse und Fehler verworfen. Das Raster prüft nach dem Aufbau des
  Snapshots zusätzlich die Fenstergeneration. Bewertungen, Markierungen und
  Farbetiketten warten nicht auf diese Abfrage: `LibraryWindow.show` setzt sie gleich
  nach ihrem Commit in den Snapshot ein und behält sie auf Ergebnissen, deren Abfrage
  früher begann. Welche Fotos der Filter zeigt, entscheidet weiterhin die nächste
  Abfrage. Erst nach erfolgreichem Neustart
  wartet Folio beim Beenden auf alle Leser, auch auf ersetzte Tasks. Die Freigabe
  der Sitzung bricht die Tasks ebenfalls ab.
- **Wie viel gleichzeitig läuft, entscheidet sonst der Aufrufer.** Der
  Vorschau-Generator, das Neuerstellen der Miniaturen, die Smart-Vorschauen und
  die Analyse arbeiten in Gruppen von höchstens vier, Export und Entwickeln ein
  Foto nach dem anderen. Nur der Import liest mehr Dateien gleichzeitig (siehe
  unten). So bleibt die App unter der Grenze von `PictureWork`, und
  die Lupe wartet nicht hinter einem Lauf im Hintergrund. `PictureWork.forEach`
  übernimmt das für eine Liste von Fotos: Es meldet jedes Ergebnis, sobald es da
  ist, und beginnt nach einem Abbruch nichts Neues mehr. `PictureWork.map` liefert
  alle Ergebnisse in der Reihenfolge der Fotos. Nimm eines von beiden statt einer
  eigenen Task-Gruppe.
- **`PictureWork` läuft mit niedriger Priorität, wenn du keine andere angibst.** Auf
  einem ausgelasteten Mac verdrängen andere Programme die Arbeit dann sekundenlang.
  Gib `qos: .userInitiated` an, wo jemand auf das Ergebnis wartet, wie bei Lupe,
  Raster, Import und Analyse; ein Import wartet auf das Ende einer abgebrochenen
  Analyse.
  `PictureWork.runUnlessCancelled` überspringt Arbeit, deren Task abgebrochen wurde,
  bevor sie an der Reihe war: Das Raster nutzt es für die Miniaturen von Zellen, an
  denen schon vorbeigescrollt wurde.
  Die Lupe nutzt `PictureWork.runForLoupe` für Standardvorschauen und volle
  Auflösung. Beim Bildwechsel entfallen wartende Aufträge. Warten beide
  Gruppen, kommen Lupe und übrige Arbeit abwechselnd zum Zug. Laufende
  Dekodierungen enden regulär. Die Ansicht verwirft veraltete Ergebnisse.
  Die Lupe liest die Standardvorschau schon, bevor die Fotodetails da sind, und zeigt
  sie, sobald diese sie als aktuell ausweisen. `PreviewStore.fileNumber` zeigt, ob
  noch dieselbe Datei im Cache liegt. Wenn nicht, liest die Lupe sie neu. Das setzt
  die Reihenfolge beim Schreiben voraus: Die neue Vorschau liegt bereit, bevor
  `Edit.markRendered` das Foto als gerendert vermerkt.
  `PreviewRenderer.cached` dekodiert in ein IOSurface. Ein HEIC direkt aus ImageIO
  dekodiert Core Animation beim Übergeben der Ebene noch einmal. Das hielt den
  Hauptthread bei jedem Foto 20 bis 30 ms auf. Bleibt ein Bild dabei leer, ist die
  Vorschau beschädigt und wird neu erstellt.
  `PreviewRenderer.thumbnail` macht dasselbe für das Raster. Dort kostete das zweite
  Dekodieren bei schnellem Scrollen ein Viertel der Arbeit des Hauptthreads. Normaler
  Speicher statt eines IOSurface hilft nicht: Core Animation kopiert ihn, was nach
  schnellem Scrollen 1 GB mehr belegte.
- **Eine verdeckte App wird gebremst, was auch immer `qos` sagt.** App Nap drosselt den
  ganzen Prozess. Bisher hält ihn nur die Arbeit für eine Bildbearbeitung fern
  (`AppNapPause`); Import, Vorschauen und Export hinter einem anderen Fenster tun es
  nicht.

Der Import schickt 64er-Stapel in zwei Runden über `PictureWork`. In der ersten liest er
bis zu `PictureWork.readLimit` Dateien gleichzeitig: zehn oder so viele, dass vier Kerne
frei bleiben, aber nie weniger als `backgroundLimit`. JPEGs und RAWs, die ein JPEG in
voller Größe einbetten (CR2 laut `EmbeddedPicture`, DNG laut `DNGInput.embedsFullSize`),
bekommen dort ihre Miniatur. Die anderen warten auf die zweite Runde, die höchstens vier
gleichzeitig dekodiert. Gemessen auf einem M4 Pro mit 14 Kernen neben der Lupe
(`ImportSpeedTests`, 29. Dezember 2026):

| Dateien | 4 gleichzeitig | 10 gleichzeitig | Lupe ohne Import, mit 4, mit 10 |
| --- | --- | --- | --- |
| 494 CR2 und ein ARW, externe SSD, nicht im Speicher | 70 je Sekunde | 141 je Sekunde | 57 ms (im Speicher), 55 ms, 67 ms |
| 192 JPEGs mit 18 Megapixeln | 81 | 140 | 38 ms, 39 ms, 39 ms |
| 64 ARW, alle zehn auf einmal dekodiert | 16 | 14 | 293 ms, 306 ms, 760 ms |
| 96 HEICs, alle zehn auf einmal dekodiert | 12 | 11 | 70 ms, 186 ms, 479 ms |

Wegen der letzten beiden Zeilen hat das Dekodieren seine eigene Grenze: Die Decoder von
macOS nutzen schon für ein einzelnes Bild den ganzen Mac.

`PreviewRenderer.writeHEIC` veröffentlicht Miniaturen,
Vorschauen und Smart-Vorschauen atomar, und nur Dateien, die sich dekodieren lassen:
Bei einem Probeimport von 69.597 Fotos meldete der Encoder von macOS (27.3) einmal
Erfolg für eine Miniatur, die sein eigener Decoder nicht lesen kann. ImageIO nennt bei
so einer Datei keinen Fehler. Es liefert ein Bild der richtigen Größe, das nichts
zeichnet und dessen `dataProvider?.data` nil ist. Darauf achtet `HEICFile.write` und
lässt das Bild noch einmal kodieren, insgesamt höchstens dreimal. Auch der Export
schreibt seine HEIC-Dateien darüber. `XMPList` kodiert Listen für Export und Sidecars.

## 8. Die App

- **`CatalogSession`** öffnet den Katalog im Hintergrund und verwaltet den
  Vertrauensstatus und die gemeinsamen Einstellungen. Ein eingeschränkter Katalog
  nutzt bis zur Bestätigung seine eigenen Listen. `AppModel` stellt die Sitzung
  nach dem Öffnen bereit. `LibraryWindow` hält
  Filter, Abfragegeneration und Auswahl des Fensters. Es gleicht importierte
  Fotos, bearbeitete Kopien und den Fokus der Lupe mit dem aktuellen Raster ab.
  Eine neue Abfrage verwirft vorgemerkte Auswahlen. Bei geändertem Fokus
  aktualisiert `AppModel` Details und benachbarte Vorschauen einmal.
  `GridSnapshot` erstellt den Index abseits des Hauptthreads. Raster und Modell
  teilen ihn, solange die Reihenfolge gleich bleibt. Die Lupe beobachtet die
  aktuelle Foto-ID. Das Ausschließen abgelehnter Fotos wartet auf eine passende
  Generation und den aktuellen Suchtext.
- **Aufträge.** `CatalogJobs` koordiniert die Hintergrundarbeit des Katalogs.
  Der Import wartet vor dem Ersetzen der Miniaturen auf das Ende der Analyse.
  Ausgabe und Bildbearbeitung laufen unabhängig. Verspätete Fortschrittsmeldungen
  früherer Läufe werden verworfen. Beim Beenden brechen laufende Stapel ab.
  Wartungsaufträge enden vor den letzten Änderungen, Sidecars und dem Backup.
  Bei einem fehlgeschlagenen Neustart werden die Warteschlangen wieder geöffnet.
  `CatalogWrites` ordnet Speichern, Rückgängig und Wiederholen je Sitzung.
  Der Importtest setzt `InteractionStage.record` für einen einzelnen Befehl.
  Bei GRDB und abgelösten Tasks muss der tasklokale Callback explizit
  übergeben werden. Zeiten für diese Abschnitte erfasst nur der Test.
  `LibraryChange` erfasst die bisherigen Werte der ursprünglichen IDs in derselben
  Transaktion. Rückgängig wird sofort registriert und liest diese Werte erst,
  wenn es an der Reihe ist. Rendern wartet auf offene Schreibvorgänge, Beenden
  auch auf dadurch ausgelöste weitere Änderungen. `finishImport` erneuert Miniaturen
  nach Import und externer Abholung und wartet vor der Analyse auf Entwicklungen.
- **Duplikate.** `Duplicates.rejectVerified` vergleicht SHA-256 der vollständigen
  Dateien außerhalb der Transaktion. Bei Abweichungen in Texten, Einstellungen
  oder Personen bleibt die Gruppe erhalten. Vor dem Schreiben prüft Folio erneut
  die Gruppen und ihre Metadaten.
- **`AppModel.filter` ist die eine Quelle** dafür, was das Raster zeigt. Die
  Seitenleiste setzt den Bereich (`applyScope`), `FilterBar` und `CaptureTimeline`
  den Rest. Die Zeitleiste wird ohne den Zeitraum abgefragt, damit sie alle Monate
  zeigt.
- **Das Raster** ist ein `NSCollectionView` in einem `NSViewRepresentable`
  (`ThumbnailGrid`). Es bleibt AppKit; ein SwiftUI-Raster hält bei 100.000
  Einträgen nicht mit. In 0.10.0 nutzt der Filmstreifen
  dieselbe Ansicht in horizontaler Richtung. Beide teilen sich Rasterdaten,
  Auswahl und Miniaturenspeicher. `LibraryLayout.swift` und `PhotoInspector.swift`
  speichern die Sichtbarkeit der Abschnitte mit `@AppStorage`. Navigator und
  Histogramm folgen der aktuellen Miniatur. Die Pixel vor der Übergabe an
  `Histogram` in RGBA8 umwandeln.
- **Größe der Kacheln.** `GridTiles` macht aus der Einstellung des Reglers und dem
  sichtbaren Bereich des Rasters eine Kachel. Die Einstellung (`gridSize`) ist eine
  Breite in Punkten. Das rechte Ende des Reglers steht dort als `GridTiles.largest`,
  damit das Raster auch nach einer Änderung des Fensters 2 × 2 Fotos zeigt. Zwei Zeilen
  passen immer: Mit nur quadratischen Kacheln würden die Fotos in einem breiten Fenster
  auf der letzten Stufe wieder kleiner.
- **Aufbau des Fensters.** `LibraryToolbar` ist der einzige Kopf: Schalter für die
  Seitenleisten, Ansichtswahl, Import und Export. `AppModel.scopeTitle` und
  `scopeSubtitle` füllen die Titelleiste. Jede Ansicht hat unten eine eigene
  Leiste. `FilterBar` und `CaptureTimeline` stehen über Raster und Karte.
  `PanelKey` enthält die Schlüssel für `@AppStorage`, die sich Ansichten und Menüs
  teilen. Der Filmstreifen hat zwei davon, einen für das Raster (anfangs aus) und
  einen für Lupe und Entwickeln. Knöpfe in diesen Leisten nutzen `BarButtonStyle`.
  Jede Leiste bei 900 × 600 auf Deutsch prüfen.
- **Zeilen der Bibliothek brauchen eigene Kennungen.** Alle Abschnitte teilen sich
  eine Liste, und jede Tabelle des Katalogs zählt ab 1. Jedes `ForEach` bekommt
  deshalb die `SidebarSelection` der Zeile als Kennung (`sidebarRow`), sonst
  verdrängt eine Sammlung den Ordner mit derselben Nummer. Anzahlen zeigt
  `countBadge`, denn `badge(_: Int)` gliedert Ziffern nach der Region des Macs.
  Sammlungsgruppen verschachteln `DisclosureGroup`; welche zugeklappt sind, steht für
  jeden Katalog unter seinem Pfad (`collapsedCollectionGroups`).
- **`SteadyList` statt `List` verwenden.** SwiftUI lässt NSTableView die Zeilenhöhen
  schätzen. Die Tabelle liest sie in Blöcken von höchstens 200 benachbarten Zeilen und
  braucht nach jedem Block die Höhe der letzten Zeile, um ihre Größe anzupassen. Ist diese
  noch unbekannt, liest die Tabelle sie mitten in der ersten Abfrage. macOS 27.3
  protokolliert dann „reentrant operation in its NSTableView delegate“ und kündigt für
  eine spätere Version einen Abbruch an. Das geschieht, wenn eine Liste mit mehr als 200
  Zeilen beginnt, etwa beim Wiedereinblenden der Seitenleiste eines großen Katalogs, und
  wenn Zeilen zugleich am Ende und an anderer Stelle dazukommen. `SteadyList` beginnt mit
  einer leeren letzten Zeile, deren Höhe feststeht, bevor die anderen dazukommen.
  `ListReentryTests` sucht die Warnung im Protokoll des Prozesses. Die Liste übernimmt
  ihre Zeilen fertig, wie `List`. Hielte sie die Closure fest und riefe sie erst später
  auf, entgingen der umgebenden Ansicht Änderungen an einem `@State`, das nur die Zeilen
  lesen.
- **Ziehen in der Seitenleiste** nutzt `.itemProvider`, das der Liste den Klick lässt,
  und ein `CollectionDrop` für jede Zeile. `CollectionDrag.item` merkt sich, was
  aufgenommen wurde, damit eine Zeile es schon ablehnen kann, während der Zeiger sich
  noch bewegt. macOS verwirft ein Ziehen, dessen Typ keine App anmeldet:
  `CollectionDrag.type` steht in der `Info.plist`, die `release.py` schreibt, und unter
  `swift run` bewirkt Ziehen nichts. Dort hilft „Verschieben nach“ oder ein Bundle mit
  diesem Eintrag. `LibraryChange.collectionPlace` und `groupPlace` nehmen beides zurück.
- **Das Raster bleibt hinter Lupe, Entwickeln und Karte bestehen** und behält so
  seine Position. Für Bedienungshilfen ist es dort verborgen. Das gilt auch für
  jede neue Ansicht.
- **Leisten und Anzeige in 0.10.0.** `ResizablePanel` speichert beim Loslassen
  die gewünschte Größe in Punkten. Bei wenig Platz nur die Anzeige begrenzen.
  `ClippingWarnings` markiert Anzeigekopien in Display P3. Originale und
  gespeicherte Vorschauen bleiben unverändert. Raster und Lupe nutzen
  `LibraryChange.rotate` für Rückgängig, Entwickeln dieselbe Umrechnung des
  Ausschnitts in der laufenden Sitzung. Farbmarkierungen unterstützen
  Smart-Filter und Rückgängig. Duplikatgruppen mit verschiedenen Farben bleiben
  zur manuellen Prüfung erhalten.
- **Miniaturen im Speicher.** `ThumbnailLoader` hält die zuletzt gezeigten
  Miniaturen, unter dem Dateipfad und dem `renderStamp` des Fotos. Der Stempel
  ändert sich, wenn `EditRenderer` eine Entwicklung neu gerendert hat. Schreibt
  etwas anderes eine Miniatur unter ihrem alten Namen neu, ändert sich nichts, woran
  das Raster das sähe. Dafür gibt es `AppModel.thumbnailsChanged`: Es leert den
  Speicher und zählt `thumbnailGeneration` hoch, woraufhin `ThumbnailGrid` die
  Miniaturen der sichtbaren Zellen neu liest. „Miniaturen neu erstellen“
  (`rebuildThumbnails`) ruft es während des Laufs alle paar Sekunden und am Ende.
- **Große Kacheln** brauchen mehr als die 320 px einer Miniatur. `ThumbnailItem` richtet
  sich nach seiner eigenen Größe, zeigt die Miniatur und danach die Standard-Vorschau,
  verkleinert auf 640, 1280 oder 2560 px (`GridTiles.pixels`). Diese Bilder liegen in
  einem eigenen, nach Bytes begrenzten Speicher. Fehlt die Standard-Vorschau, erstellt
  `AppModel.makeGridPreview` sie, wenige zugleich und nur für Kacheln, die im Blick
  bleiben. Der Filmstreifen bleibt bei Miniaturen.
- **Text auf Kacheln** gehört in ein `TileLabel`, nicht in ein `NSTextField`. Sobald das
  Scrollen Zeilen erreicht, die noch nicht zu sehen waren, zeichnet AppKit jede View des
  Dokuments neu, die sich selbst zeichnet, auch wenn sie ganz im Blick bleibt (gemessen
  unter macOS 27.3). Bei 667 Kacheln waren das 2.000 Beschriftungen pro Bild. `TileLabel`
  füllt seinen Layer in `updateLayer`. Solche Views lässt AppKit in Ruhe, bis sich Text,
  Farbe oder Größe ändern. Eine View mit `draw(_:)` auf einer Kachel bringt die Kosten zurück.
- **Gesichter im Speicher.** `FaceCrops` hält die letzten 300 Gesichter, jedes in ein
  eigenes kleines Bild gezeichnet. Ein Ausschnitt nur aus `cropping(to:)` hält die
  ganze Vorschau im Speicher: 240 Gesichter belegten 5 GB. Gesichter eines Fotos
  teilen sich das Dekodieren seiner Vorschau.
- **Die Lupe** (`LoupeView`) ist ein vergrößerndes `NSScrollView`, das sich über
  das Raster legt; das Raster lebt darunter weiter und behält seine Position. Ihr
  Dokument hat immer die Größe des vollen Bildes, sodass Vergrößerung 1 immer
  100 % heißt, gleich welche Stufe geladen ist: Miniatur, Standard-Vorschau,
  1:1-Vorschau.
- **Befehle.** Raster und Lupe machen aus Tasten, Klicks und Menüpunkten einen
  `PhotoCommand`, den `AppModel.perform` ausführt: im Raster für die Auswahl, in
  der Lupe für das gezeigte Foto.
- **Menüs.** `MenuCommands` baut sie auf. „Darstellung“ ändert, was das Fenster
  zeigt, „Foto“ wirkt auf die ausgewählten Fotos, „Entwickeln“ auf deren
  Einstellungen. Tasten ohne ⌘ stehen im Menütitel in Klammern. `ShortcutsSheet`
  führt alle Tasten auf.
- **Tasten ohne ⌘** (0 bis 5, P, X, U, K, T, ?, Entf) werden im `keyDown` der Ansichten
  behandelt und sind absichtlich keine Tastenkürzel von Menüpunkten. Sonst
  verschluckten die Menüs Ziffern, die jemand ins Suchfeld tippt.
- **Abschnitte beim Entwickeln.** `DevelopSection` weiß, welche Einstellungen zu
  einem Abschnitt der Leiste gehören, auch die Masken der Lokalen Anpassungen. Der
  Punkt in der Überschrift und der Pfeil, blass ohne Änderung, nutzen `isEdited`; ein
  Klick auf den Pfeil ruft `reset` auf.
- **Entwickeln.** `DevelopModel` hält die Einstellungen des gezeigten Fotos:
  `change` rendert einen Entwurf, während ein Regler bewegt wird, `commit`
  speichert und meldet den Schritt beim `UndoManager` des Fensters an, `apply` tut
  beides in einem Schritt. `DevelopTrack` wartet beim ersten
  Klick auf die Reglerbahn ab, ob AppKit einen Doppelklick erkennt. Beim
  Zurücksetzen speichert Folio den exakten Ausgangswert einmal, auch wenn
  die Schrittweite beim Ziehen den Weißabgleich oder die Kanalgewichte
  runden würde.
- **Sprache.** Texte werden gelesen, wenn eine Ansicht gebaut wird. `FolioApp`
  gibt dem Fensterinhalt deshalb `.id(model.language)`; ein Wechsel der Sprache
  baut Ansichten und Menüs sofort neu.
- **Beenden.** `AppDelegate` wartet auf `finishForTermination`. Die Methode beobachtet laufende Aufträge, wartet vor dem Backup auf Änderungen und Sidecars und stoppt Leser erst nach erfolgreichem Neustart.
- **Ein Katalog je Lauf.** Der Prozess verwaltet eine Sitzung. Deshalb
  startet Folio beim Wechseln neu (`CatalogHistory.swift`): `open(catalogAt:)` sieht
  sich den Katalog mit `Catalog.check` an, das nichts umstellt, merkt sich
  `nextCatalog` und beendet Folio, und `AppDelegate` startet die neue Instanz,
  bevor es die alte gehen lässt. Ein misslungener Start ändert so nichts. Der neueste
  Eintrag von `recentCatalogs` in `UserDefaults` ist der, den der nächste Start öffnet.
  Nur `CatalogHistory.Start.create` darf einen Katalog anlegen: beim allerersten Start
  und für `FOLIO_CATALOG`. Überall sonst `Catalog.open(existing:)` nehmen, denn
  `Catalog.init` legt einen leeren Katalog an, wo keiner ist, auch in einer leeren oder
  fremden Datenbank. `NSApp.terminate` aus einem Task nur über die Run-Loop aufrufen,
  wie `AppModel.quit` es tut: Es wartet auf Arbeit im Main-Actor und bliebe hängen. `scripts/release.py`
  meldet den Typ `.folio` an; ohne das, wie bei `swift run`, zeigt der Finder einen
  Ordner.

## 9. Regeln

1. **Jeder Text, den der Anwender sieht, hat beide Sprachen an Ort und Stelle:**
   `L10n.text("Ordner", en: "Folders")`, Deutsch zuerst. Das gilt für Oberfläche,
   Ausgaben der Kommandozeile und Fehlerbeschreibungen. Kein blankes
   Zeichenketten-Literal, das der Anwender zu sehen bekommt.
2. **Zahlen und Daten** werden mit `L10n.locale` formatiert, Anzahlen in der App mit
   `Texts.number`, `Texts.position` oder `Texts.photoCount`.
3. **Bezeichner und Kommentare sind Englisch**, das README auch, weil es die
   Seite auf GitHub ist. Die Handbücher gibt es auf Deutsch und auf Englisch
   (`Handbuch.md` und `Manual.md`, `Testhandbuch.md` und `TestManual.md`,
   `Entwicklerhandbuch.md` und `DeveloperGuide.md`); eine Änderung kommt im selben
   Commit in beide Fassungen. Changelog und Commit-Nachrichten sind Deutsch.
4. **Das Schema ändert nur eine neue Migration.** `v1-core` und alle anderen
   bestehenden Schritte bleiben, wie sie sind.
5. **Gespeichertes JSON muss lesbar bleiben.** Ein neues Feld in `PhotoFilter`
   wird mit `decodeIfPresent` gelesen, ein neues Feld in `DevelopSettings` mit
   `value(_:default:)`. Sonst laden gespeicherte Smart-Sammlungen, Entwicklungen
   und Sidecars nicht mehr.
6. **Originale werden nicht angefasst.** Kein neuer Code verschiebt oder beschreibt eine
   Bilddatei, und keiner löscht eine oder legt sie in den Papierkorb. Nur `PhotoCopier`
   kopiert Fotos, und er ersetzt nie eine Datei. Was `LibraryOriginals` löscht, sind eigene
   temporäre Dateien.
7. **Dateien entstehen unter vorläufigem Namen** und werden umbenannt: Vorschauen,
   Exporte, Sidecars.
8. **Bildarbeit geht durch `PictureWork.run`** (Abschnitt 7).
9. **Das Raster bleibt AppKit.**
10. **Tests nutzen Swift Testing**, nicht XCTest, und halten die Grenzen aus
    Abschnitt 11 ein.
11. **Was der Anwender sieht, gehört ins Handbuch**, in beide Sprachen, und, wenn
    es den Stand ändert, ins README und ins Changelog.

## 10. Handgriffe

### Einen Text hinzufügen

```swift
Button(L10n.text("Jetzt sichern", en: "Back Up Now")) { … }
```

Texte, die an mehreren Stellen vorkommen, stehen in `Sources/Folio/Texts.swift`.
Mit eingesetzten Werten:

```swift
L10n.text("\(count) Fotos exportiert", en: "\(count) photos exported")
```

### Ein Feld im Katalog

1. In `Catalog.swift` einen neuen Schritt `registerMigration("v23-…")` anhängen.
2. Den Datensatz in `Records.swift` oder der Datei des Themas erweitern.
3. Lesemodelle in `Queries.swift` anpassen, wenn die Oberfläche das Feld zeigt.
4. Soll das Feld durchsucht werden: in die Sicht `assetSearchSource` aufnehmen,
   einen Trigger für seine Tabelle anlegen und den Index in derselben Migration
   neu aufbauen (`SearchIndex.rebuild`).
5. Soll es im Sidecar stehen: Trigger für `sidecarRequest` ergänzen und
   `SidecarWriter` und `Sidecar.content` erweitern.
6. Einen Test schreiben, der einen Katalog im alten Schema öffnet und die
   Migration durchläuft (Muster: `existingCatalogsGetTheKeywordTables`).

### Ein Filter

1. In `PhotoFilter` die Eigenschaft anlegen und in `init(from:)` mit
   `decodeIfPresent` lesen.
2. In `appendConditions` die Bedingung für die WHERE-Klausel ergänzen und in
   `takenApart` den Teil; ohne ihn ließe der Regeleditor ihn fallen. Ein älteres Folio
   übergeht einen unbekannten Schlüssel, also auch `envelopeCount` ergänzen.
3. Entscheiden, zu welcher Schicht der Filter gehört. Ein Teil des Bereichs kommt
   in `scope`, ein Teil der Filterleiste in `narrowsWithinScope`.
4. In `FilterBar` das Bedienelement ergänzen, dazu ein `RuleCriterion` mit seinem
   Bedienelement in `RuleEditor` und die Worte in `ruleSummary`.
5. Tests: der Filter selbst, die Verbindung mit anderen Filtern, und dass eine
   Regel, die vor dem neuen Feld gespeichert wurde, noch lädt (Muster:
   `rulesFromBeforeAFilterPartExistedStillLoad`).

### Ein Regler der Entwicklung

1. In `DevelopSettings` das Feld anlegen, mit Standardwert, und beim Lesen
   `value(_:default:)` verwenden. Beim Schreiben bleibt der Standardwert weg.
   Den Standardwert nur einmal schreiben, in der Eigenschaft: Lesen, Schreiben
   (`unless: standard.…`) und das Zurücksetzen des Reglers nehmen ihn von dort. Einen
   Standardwert später nie ändern. Jedes Foto, bei dem das Feld fehlt, sähe sonst
   anders aus.
2. In `DevelopPipeline` an der Stelle der Reihenfolge einbauen, an die er gehört.
   Wirkt er auf Farbe oder Ton als Ganzes, gehört er in `ColorGrade` und damit in
   die Farbtabelle.
3. In `DevelopPanel` den Regler ergänzen; `change` beim Ziehen, `commit` beim
   Loslassen. Das Feld in seinen `DevelopSection` aufnehmen, in `isEdited` und in
   `reset`. Ein Regler einer Maske ist ein `MaskEdit.slider`; andere Änderungen an
   einer Maske gehen über `settings.updateMask(id)`, das nichts tut, wenn es die Maske
   nicht mehr gibt. Den Ausschnitt mit `cropOrFull` lesen: `crop` bleibt nil, bis
   einer gesetzt ist.
4. Prüfen, ob `Edit.paste` und Vorgaben das Feld übertragen sollen (der Ausschnitt
   wird nicht übertragen).
5. Tests in `RenderTests` (die Wirkung an einem erzeugten Bild) und in
   `DevelopSettingsTests` (Speichern und Lesen).
6. Ändert sich, wie ein gespeicherter Wert gerendert wird, steigt
   `process_version`.

### Ein Befehl der Kommandozeile

Für Abfragen und Exporte `CatalogOptions.inspect()` verwenden, für Änderungen am
vorhandenen Katalog `open()` und nur zum Importieren `openForImport()`. Zum Lesen
braucht Folio das aktuelle Schema und die vorhandene Sperrdatei. Fehlt das WAL
nach einem Checkpoint, kann SQLite unter macOS das schreibgeschützte Öffnen
verweigern. Erst dann versucht es `CatalogLock.openReader` mit einer Immutable-URI
unter exklusiver Sperre erneut, sofern keine Journaldatei vorliegt.

Einen `AsyncParsableCommand` in der passenden Themendatei ergänzen und in
`FolioCLI.swift` eintragen. Dateinamen oder UUIDs in derselben Transaktion über
`Asset.resolve` auflösen. Nach `swift build` mit `python3 Tests/cli-regression.py` prüfen. Die Auswahl von Fotos nimmt `SelectionOptions` (`--search`,
`--min-rating`, `--picked`, `--all`). Ausgaben gehen durch `L10n.text`. Der Befehl
gehört ins README und ins Handbuch.

### Ein Befehl in der App

1. Einen Fall in `PhotoCommand` anlegen und in `AppModel.perform` ausführen. Ein
   Befehl, der im Hintergrund über viele Fotos läuft (Vorschauen, Smart-Vorschauen,
   Miniaturen), ruft stattdessen eine eigene Methode des Modells
   (`requestPreviews`, `requestSmartPreviews`). Sie nimmt ihre Fotos aus
   `targetsOrAll` und fragt bei vielen Fotos oder ohne Auswahl erst.
2. Den Menüpunkt in `MenuCommands` ergänzen. Ein Kürzel mit ⌘ kann ein
   Menü-Tastenkürzel sein; eine Taste ohne ⌘ gehört ins `keyDown` von Raster und
   Lupe.
3. Ins Kontextmenü des Rasters, wenn er dorthin passt (`makeGridContextMenu`).
4. Ins Handbuch, auch in die Tabelle der Tastenkürzel, und die Taste in
   `ShortcutsSheet`.

### Icon und Logo ändern

`Branding/make-branding.swift` zeichnet das App-Icon (`AppIcon.svg`, `Folio.icns`)
und das helle und das dunkle Logo (`folio-logo-light.svg`, `folio-logo-dark.svg`).
Ändere das Skript und erzeuge alle Grafiken zusammen neu.

```bash
swift Branding/make-branding.swift                 # zeichnet alle Grafiken neu
swift Branding/make-branding.swift /tmp/branding   # dazu PNG-Vorschauen und das Iconset
./scripts/check-branding.sh                       # mit den eingecheckten Grafiken vergleichen
./scripts/package-branding.py                     # eingecheckte Grafiken und README-Banner verpacken
python3 Tests/branding-regression.py               # Grafikprüfung und ZIP-Erstellung testen
```

In 0.10.0 führt die [Grafikprüfung](../scripts/check-branding.sh)
eine Kopie des Generators in einem leeren temporären Ordner aus. Sie vergleicht
die Dateinamen und Inhalte bytegenau mit `Branding/` in `HEAD` und meldet auch
lokale Änderungen an versionierten Grafiken. Bei beabsichtigten Änderungen
prüfe die Grafiken, nimm sie zusammen mit dem Generator in einen Commit auf
und starte die Prüfung erneut. Die optionalen Vorschauen bleiben außerhalb von Git.

Das [Skript für das Archiv](../scripts/package-branding.py) liest die neun
Grafiken aus `Branding/`, das README-Banner und das passende Vorschaubild mit
Kamera aus `docs/assets/` direkt aus demselben Commit (`HEAD`).
Es schreibt `Folio-Branding.zip` ins Stammverzeichnis des Projekts oder in den
als Argument übergebenen Ordner. Unter `Folio-Branding/` aktualisiert es elf
Dateien in `Banners`, `Icons` und `Social`. Lokale Änderungen an den Grafiken
bleiben auch dann außen vor, wenn sie für den Commit vorgemerkt sind. Vor dem
Ersetzen des Archivs übernimmt das Skript alle anderen Einträge aus der
Zieldatei, darunter lokale Exporte. Für ein Archiv mit ausschließlich
eingecheckten Dateien gib einen leeren Zielordner an.

Die [Regressionstests](../Tests/branding-regression.py) führen die Grafikprüfung
mit einem kleinen Swift-Generator in temporären Git-Repositories aus. Mit
`core.autocrlf=true` hat die SVG-Datei im Arbeitsverzeichnis CRLF-Zeilenenden,
im Commit dagegen LF. Nur die erzeugte SVG-Datei mit LF darf die Prüfung bestehen.

- Das Icon folgt Apples Raster: Der Körper ist 824 der 1024 Pixel groß, mittig,
  mit den fließenden Ecken der macOS-Icons und dem Schatten der Vorlage.
- Bis 32 Pixel fallen die dunklen Kacheln weg, damit das F lesbar bleibt.
- Der Schriftzug „Folio“ besteht aus Strichen und Ringen, nicht aus einer Schrift,
  und sieht deshalb überall gleich aus.
- Die README zeigt im hellen und dunklen Modus dasselbe [Banner](assets/folio-banner.png).
  Um das Banner zu ändern, ersetze die PNG-Datei direkt.

In 0.10.0 zeichnet das Skript auch das
[transparente Logo](../Branding/folio-logo-transparent.svg) mit einem Schriftzug,
der sich dem Farbschema der Seite anpasst, die [sieben Kacheln allein](../Branding/folio-mark.svg)
und das Favicon als [SVG](../Branding/favicon.svg) und [ICO](../Branding/favicon.ico)
(16, 32 und 48 px). Es zeichnet auch ein [alternatives Vorschaubild](../Branding/github-social-preview.png).

Lade passend zum README-Banner das [Vorschaubild mit Kamera](assets/github-social-preview-camera.png)
(PNG mit 1280 × 640 Pixeln) auf GitHub unter **Settings → Social preview** hoch.
GitHub speichert das Bild separat. Lade es nach Änderungen an der Datei erneut hoch.

SwiftPM baut kein App-Bundle, `swift run Folio` zeigt deshalb das allgemeine Icon.
Ein Bundle bekommt das Icon über `Contents/Resources/Folio.icns` und den Eintrag
`CFBundleIconFile` mit dem Wert `Folio` in seiner `Info.plist`.

### Bildschirmfotos neu aufnehmen

Die Bilder der Handbücher liegen in [assets/screens](assets/screens/README.md), je Sprache
eine Datei. Nimm die neu auf, die etwas zeigen, was du geändert hast, immer in beiden Sprachen.

1. Verwende nur Fotos, die veröffentlicht werden dürfen. Die [Liste](assets/screens/README.md)
   nennt die CC0-Fotos der jetzigen Bilder. Wikimedia Commons gibt höchstens rund zehn
   Originale am Stück her; die 1920 px breiten Fassungen dort sind groß genug. Kopiere die
   Fotos mit sprechenden Namen in einen Ordner je Sprache.
2. Importiere sie in einen Wegwerfkatalog namens `Folio.folio`, denn die Titelleiste zeigt
   diesen Namen. Vergib Bewertungen, Markierungen, Stichwörter, Sammlungen und eine Gruppe.
3. Starte die App mit `FOLIO_CATALOG` und `FOLIO_LANGUAGE` und hole sie nach vorn, damit
   die Titelleiste nicht blass ist. Das englische Fenster ist 1360 × 860 Punkte groß, das
   deutsche 1440 × 910, denn ein schmaleres fasst die Filter zu einem Knopf zusammen.
4. Nimm das Fenster ohne Schatten auf und wandle das Bild um:

   ```bash
   screencapture -o -w fenster.png
   cwebp -q 88 fenster.png -o docs/assets/screens/loupe-de.webp
   ```

   Bei einem Dialog schneide das Bild auf den Dialog und einen schmalen Rand zu. Das
   Importfenster in `import-de.webp` gehört zu einem Katalog, der nur einen Teil der Ordner
   kennt, und zwar von einem anderen Ort. So zeigt es neue Fotos und einige „Kopie bestätigt“.
5. Die Nummern in `window-de.webp` und `window-en.webp` entsprechen der Liste in
   Abschnitt 3 des Handbuchs. Ändere beides zusammen.

### Der Commit im Über-Dialog

Der Über-Dialog (`AboutPanel`) nimmt Version, Copyright und Lizenz aus `AppInfo`,
nicht aus der `Info.plist`, damit sie auch unter `swift run` stimmen. `AboutInfo`
sammelt die Angaben und den Text, den „Angaben kopieren“ übernimmt. Lass dort alles
Persönliche weg: Benutzernamen, Ordner, Seriennummern.

Vor jedem Build der App startet das Plugin `BuildCommit`
[write-build-commit.sh](../scripts/write-build-commit.sh). Es schreibt den Commit in
`BuildCommit.swift` im Build-Ordner, nie in den Checkout, und nur, wenn sich etwas
geändert hat; ein unveränderter Commit übersetzt also nichts neu. `isModified` ist
wahr, wenn `Package.swift`, `Package.resolved`, `Plugins` oder `Sources` vom Commit
abweichen. `Context.gitInformation` in `Package.swift` ist kein Ersatz: SwiftPM
merkt sich das ausgewertete Manifest und würde weiter einen alten Commit nennen.

Ohne Git, in einem ausgepackten Quellarchiv oder innerhalb eines anderen Repositorys
bleibt der Commit leer. Dann zeigt der Dialog den Eintrag `FolioCommit` aus der
`Info.plist`, den `release.py` schreibt, und ohne ihn „unbekannt“.

## 11. Tests schreiben

Wie die Tests laufen und was sie abdecken, steht im
[Testhandbuch](Testhandbuch.md#4-automatische-tests). Für neue Tests gilt:

- Swift Testing: `import Testing`, `@Suite`, `@Test`, `#expect`.
- Jeder Test arbeitet in einem temporären Ordner mit einem eigenen Katalog. Die
  Importer-Tests erzeugen ihre JPEGs mit EXIF selbst.
- Mit vollständigem Xcode `./scripts/check-architecture.sh` aufrufen.
  Die lokale Prüfung und Pull Requests starten das Skript automatisch.
  SwiftPM liefert den Abhängigkeitsgraphen. SwiftParser und SwiftSyntax
  aus Xcode prüfen Importe und direkte Aufrufe für Papierkorb, Verschieben
  oder Löschen benannter Quelldateien, blockierende Bildarbeit in Tasks,
  Pflichtfelder in gespeicherten Einstellungen, feste SwiftUI-Titel und `List`
  außerhalb von `SteadyList`.
  Positive und negative Beispiele laufen zuerst. Indirekte Aufrufe und
  Aliase bleiben unerkannt. Dateivergleiche in `ExclusionTests.swift` beibehalten.
- Kein Test startet ein Programm. `ExternalSender` bekommt einen eigenen
  `launch`-Abschluss.
- Gesichter werden mit `People.keep` und selbst gebauten Merkmalsvektoren
  (`PhotoAnalysis.pack`) geschrieben, statt Vision laufen zu lassen.
- Die Motivmaske wird mit `SubjectMask.set(_:for:)` gesetzt, statt die Erkennung
  laufen zu lassen.
- Ein Test, der rendert, tut das über `PictureWork.run`. Die Tests laufen selbst im
  Aufgaben-Pool, für sie gilt dieselbe Regel wie für die App.
- Ein Test der App, der auf etwas wartet, tut das mit `waitUntil`. Eine Zeitgrenze ist
  für das da, was nie kommt, und großzügig: Sie zählt auch die Zeit mit, die ein Test
  hinter anderen Tests und Programmen ansteht.
- Tests mit echten RAW-Dateien stehen in den beiden `RawSampleTests` und sind mit
  `.enabled(if:)` an Dateien in `assets/RAW` gebunden, die mit PureRAW-DNGs an
  Dateien in `assets/PureRAW…`. Sie lesen die Dateien nur und prüfen am Ende, dass
  die Ordner unverändert sind. In einem Git-Worktree, der keinen `assets`-Ordner
  hat, setzt `FOLIO_ASSETS` den Ordner. Aus `assets/RAW` nehmen sie je Kamera,
  Dateityp und Art der Lage-Angabe die erste und die letzte Datei
  (`RawSamples.files`), mit `FOLIO_ALL_SAMPLES=1` alle (`RawSamples.allFiles`).
  Ein Test importiert genau diese Dateien, nie den ganzen Ordner. Beide Dateien
  haben ihre eigene Kopie von `RawSamples`; wer eine ändert, ändert die andere mit.
- `ScaleTests` (in `FolioCatalogTests`) legt einen Katalog mit erfundenen Fotos an
  und misst, was die App nach jeder Änderung liest, dazu Filter, Suche, Personen,
  Änderungen an vielen Fotos und das Backup. Er läuft nur mit `FOLIO_SCALE` (der
  Zahl der Fotos); `FOLIO_SCALE_CATALOG` hebt den Katalog für den nächsten Lauf
  auf, und `FOLIO_SCALE_LIMIT` (1000 ms) ist die Zeit, ab der ein Lesen nach jeder
  Änderung den Test scheitern lässt. Gemessen wird im Release-Build
  (`swift test -c release -Xswiftc -enable-testing`): Der Debug-Build ist dort, wo
  Swift-Schleifen laufen, um ein Mehrfaches langsamer, und die Werte im
  [Testhandbuch](Testhandbuch.md#lasttest-mit-100000-fotos) sind Release-Werte.
- Ein Test einer Migration baut einen alten Katalog mit
  `Catalog.migrator.migrate(_:upTo:)` auf einer eigenen `DatabaseQueue`. Ab
  `v4-search` braucht deren Verbindung `SearchIndex.foldFunction`, sonst scheitern
  die Such-Trigger. Was der alte Katalog enthalten soll, schreibt der Test mit SQL
  oder mit Funktionen, die das alte Schema kennen: Die heutigen kennen womöglich
  Spalten, die es noch nicht gibt (`CaptionTests`).
- Testnamen sagen, was gelten soll: `aStackNeverHidesAPhotoTheFilterLooksFor`.
- `DocumentationTests` prüft die Handbücher: Die deutsche und die englische Fassung
  haben dieselben Überschriften in derselben Ordnung und dieselben Prüfpunkte, und
  jeder Verweis in README, `AGENTS.md` und `docs/` führt zu einer Datei und einer
  Überschrift, die es gibt. Wer einen Abschnitt hinzufügt, fügt ihn in beiden
  Fassungen hinzu.

`swift test` startet die App nicht. Eine Änderung an der Oberfläche wird in der
laufenden App angesehen, mit einem Wegwerf-Katalog.

## 12. Fehlersuche

- **Den Katalog ansehen:** `sqlite3 <Katalog>.folio/catalog.sqlite` liest alles.
  Schreiben in Tabellen mit Such-Triggern scheitert dort an `folio_fold`; das ist
  gewollt.
- **Zahlen zum Katalog:** `folio-cli stats --catalog <Pfad>`.
- **Ein Hänger:** mit `sample <Prozessnummer>` festhalten, worauf die Threads
  warten, bevor der Prozess beendet wird. Warten Threads des Aufgaben-Pools auf
  die Queue des RAW-Decoders, ist Bildarbeit an `PictureWork` vorbeigelaufen.
  Wartet die Queue des Decoders (`RawCamera-Provider-Render-Queue`) in
  `dispatch_group_wait` und meldet `sample` „Dispatch Thread Soft Limit“, laufen zu
  viele Renderings gleichzeitig.
- **Ein Ladesymbol, das bleibt:** Stehen alle Threads in `open` auf einer Datei
  eines externen Laufwerks, wartet vermutlich macOS auf die Antwort zur Frage nach
  dem Zugriff auf Wechselmedien. Beobachtet wurde das bei einer Kopie der App in
  einem eigenen Bündel, nicht beim Start aus dem Terminal; den Dialog selbst hat
  dabei niemand gesehen. Mit Fotos auf der internen Platte trat es nicht auf.
- **Langsam beim ersten Regler:** Der Debug-Build baut eine Farbtabelle in 0,4 bis
  1,4 Sekunden. Tempo beurteilt man am Release-Build.
- **Eine Vorschau sieht falsch aus:** Die Datei liegt unter
  `previews/<Stufe>/ab/cd/<UUID>.heic` und lässt sich direkt öffnen. Eingebettete
  Vorschauen sind je Kamera verschieden; siehe
  [Testhandbuch, Abschnitt 7](Testhandbuch.md#7-neue-kamera-neues-dateiformat).

## 13. Ein Release erstellen

Seit 0.10.1 enthält jedes Release `Folio-X.Y.Z-macOS-arm64.zip` und
`SHA256SUMS`. Verwende einen sauberen Checkout auf einem Mac mit Apple Silicon,
vollständigem Xcode und der GitHub CLI. Lege die Release-Notizen außerhalb des
Checkouts ab.

1. Aktualisiere das deutsche Changelog, `AppInfo.version`, das README-Badge,
   die Links zur App und zur Prüfsumme sowie alle Handbücher in beiden Sprachen.
   Hat sich [LICENSE](../LICENSE) geändert, passe auch `AppInfo.license` und die
   Zusammenfassungen im README und in beiden Handbüchern für Anwender an.
   Arbeite die [Prüfliste](Testhandbuch.md#11-freigabe-vor-einem-release) ab.
2. Wähle das vollständige Xcode und starte `python3 scripts/release_report.py`.
   Das Skript führt `./scripts/check-local.sh` mit erzeugten Daten aus und verlangt
   in beiden Builds Nachweise für Migration, Wiederherstellung, Datenschutz,
   Originalschutz, Offline-Export, Bildvergleich und Dokumentation sowie den
   CLI-Probelauf. Danach baut `python3 scripts/release.py build` das Paket ohne
   Veröffentlichung. Prüfe Commit, Umgebung, Ergebnisse und Lücken in
   `.build/release-report.json`. Prüfe private Beispiele und manuelle Fälle separat.
   Nach Veröffentlichung wiederholt `python3 scripts/release_report.py --verify vX.Y.Z`
   vom sauberen Release-Tag die Tests und prüft statt des Builds die veröffentlichte
   Signatur, Beglaubigung, Gatekeeper-Bewertung und Prüfsumme. Sichere den Bericht
   nach jedem Lauf, da der nächste ihn ersetzt.
   Entpacke das Archiv aus `.build/distribution/` und teste die App mit einem
   Wegwerfkatalog. Das Skript baut die festgelegten Abhängigkeiten, bindet das
   Icon, Lizenztexte und Swift-Ressourcen ein, signiert ad hoc und prüft die
   entpackte App. Nach jedem ad hoc signierten Build kann macOS erneut nach dem Zugriff auf
   Apple Fotos fragen: Es kennt eine solche App nur an ihrem Inhalt.
3. Führe die Änderungen in `main` zusammen. Markiere den Release-Commit und
   veröffentliche von diesem Stand aus. Nenne in den Notizen Änderungen,
   Hinweise zum Umstieg, Testergebnisse und Einschränkungen.

   ```bash
   git tag -a vX.Y.Z -m "Folio X.Y.Z"
   git push origin vX.Y.Z
   python3 scripts/release.py publish vX.Y.Z --notes /pfad/zu/notizen.md
   ```

4. Das Skript prüft das Tag auf GitHub und lädt vor der Veröffentlichung beide
   Dateien hoch. Der Workflow **Folio Mac release** prüft auch direkt auf GitHub
   veröffentlichte Releases. Er hat nur Lesezugriff und verlangt eine
   beglaubigte App samt passender Prüfsumme. Ergänze fehlende Dateien lokal
   vom sauberen Release-Tag mit `python3 scripts/release.py ensure vX.Y.Z`.
   Kontrolliere den Lauf, lade beide Dateien herunter und prüfe sie
   mit `shasum -a 256 -c SHA256SUMS`. Ein manueller Workflow-Lauf baut und prüft
   das Paket ohne Veröffentlichung.
5. Erzeuge die [zweisprachige Website](https://github.com/HendrikReh/Folio/tree/gh-pages)
   aus diesem Checkout neu und prüfe beide Download-Buttons.
6. Bringe die [Wissensbasis](../knowledge/index.md) auf den Stand des Releases.
   Vergleiche jede Seite mit den Änderungen seit dem Commit, den sie nennt, richte
   Links und Zeilenangaben auf den Release-Commit aus und ergänze den
   [Verlauf](../knowledge/log.md). Kein Test prüft diese Seiten.

Die Versionsnummern folgen Semantic Versioning: Korrekturen erhöhen die dritte
Stelle, neue Funktionen die zweite.

### Developer ID einmalig einrichten

Installiere das Zertifikat „Developer ID Application“ samt privatem Schlüssel
im Anmeldeschlüsselbund. Erstelle ein anwendungsspezifisches Passwort für die
Beglaubigung. Führe in Folio `python3 scripts/configure_macos.py` aus und gib
deine Apple-Account-Adresse und das Passwort ein. Bei mehreren Teams gib
die Team-ID als erstes Argument an. Das geprüfte Profil `HendrikReh-Notary`
bleibt im Schlüsselbund. In `~/.config/hendrikreh/macos-team-id` steht nur
die Team-ID. Diese Einrichtung gilt auf dem Mac für Folio, Fireshark,
NeonDojo und Hopper Investigations. Halte den privaten Schlüssel und
das Passwort von GitHub fern.

Testpakete bleiben ad hoc signiert. Veröffentlichung und Ergänzung
erfordern einen eingerichteten Mac, Hardened Runtime, Zeitstempel,
Apples Freigabe und ein angeheftetes Ticket. Das Skript entpackt das
fertige ZIP, prüft es mit Gatekeeper und berechnet danach SHA-256.
Fehler stoppen den Upload. GitHub prüft die veröffentlichten Downloads.
Veröffentliche immer mit dem lokalen Befehl, damit App und Prüfsumme
ab der Veröffentlichung bereitstehen.

## 14. Bekannte Lücken

**Bildberechnung wiederholen.** Die v1-Tafel in `RenderReferenceTests`
wurde unter macOS 27.3 (26C62) auf einem Apple M4 Pro gemessen. Der native
Decoder nutzt die installierte Kameraunterstützung von Core Image. Eine
Prozessnummer ruft keinen älteren macOS-Decoder auf. Neue Sensorprofile
können trotz gleicher Reglerwerte Demosaicing oder Weißabgleich verändern.
Kameradateien getrennt von erzeugten linearen DNGs prüfen, bei denen das
Demosaicing entfällt.

Abschnitt 5 beschreibt frühere Versuche mit macOS 27.0.1 und RawTherapee
5.13 sowie die Grenzen von LibRaw 0.22.2. Bei Abweichungen zwischen Programmen zunächst
die Grundbelichtung von +0,5 EV und die Farbraumanpassung prüfen.
Beim Systemwechsel die alte Referenz behalten und den
[Vergleichsablauf](Testhandbuch.md#7-neue-kamera-neues-dateiformat)
verwenden.

Damit niemand sie für erledigt hält:

- An echten RAW-Dateien sind rund 65.000 einmal importiert und mit `CIRAWFilter`
  vollständig dekodiert: CR2 aus Canon EOS-1D X, 5D Mark III, PowerShot G10 und S95, ARW
  aus Sony ILCE-7 und ILCE-7M2, RAF aus Fujifilm X100S. Das zeigt, dass sie sich öffnen
  lassen, nicht, dass ihre Farben stimmen; genau angesehen sind nur wenige, dazu vier
  DNGs aus DxO PureRAW 4. Keine Datei der EOS-1D X Mark II, kein CR3.
- `OriginalCheck` erkennt nicht jeden Schaden. Überschriebene RAW-Daten findet es nur in
  verlustfreiem JPEG, also in CR2 und den meisten DNGs; bei ARW, RAF, NEF und
  unkomprimierten Daten nur, dass das Ende fehlt; bei CR3, ORF, RW2, JPEG, HEIC und PNG
  nichts. In den verkleinerten RAWs einer Canon (sRAW, mRAW) und in Daten mit
  Restart-Markern zählt es nicht, sondern sucht nur verbotene Marker. NEF ist an keiner
  echten Datei ausprobiert. Der Import sucht überschriebene Daten nicht, weil er dafür
  jede Datei ganz lesen müsste.
- Die Ansicht „Duplikate“ geht nach Größe, erstem und letztem Megabyte (`PartialHash`)
  und unterscheidet geprüfte Gruppen nicht von anderen; ihre Kopfzeile spricht von
  möglichen Duplikaten. In einer von rund 4.300 Gruppen eines echten Bestands war eine
  Kopie dazwischen beschädigt. `rejectVerified` vergleicht die ganzen Dateien und lässt
  eine solche Gruppe in Ruhe; wer Dateien von Hand löscht, hat diese Prüfung nicht.
- Smart-Vorschauen sind HEIC und nicht das lineare DNG, das die Spezifikation
  nennt. `LinearDNG` könnte sie inzwischen schreiben; umgestellt ist es nicht.
- DNG-Exporte enthalten das entwickelte 16-Bit-Bild. Werte über Weiß sind
  abgeschnitten. Für die Sensordaten braucht man das Kamera-RAW. Farbe und
  Helligkeit hängen von Programm und Bearbeitungsprofil ab. Lightroom und
  Adobe Camera Raw sind ungeprüft.
- Das Kopieren beim Import ist mit Disk-Images in FAT32 und exFAT erprobt, nicht mit einer
  echten Karte im Lesegerät, einer mittendrin herausgezogenen Karte oder einem Netzlaufwerk.
- Der Import aus Apple Fotos ist mit zwei JPEGs aus einer echten Mediathek erprobt. Ein Paar
  aus RAW und JPEG, ein Live Photo und das Laden aus iCloud sind damit nicht bestätigt.
- Keine KI-Rauschminderung.
- Die Vorschläge für Gesichter vergleichen Visions allgemeinen Bild-Merkmalsvektor
  (`VNGenerateImageFeaturePrintRequest`) des Gesichtsausschnitts, kein
  Gesichtsmodell. An 495 RAW-Beispielen sahen sich zwei Menschen auf demselben Foto
  oft ähnlicher als Serienbilder eines Menschen; die Regel, dass niemand zweimal auf
  einem Foto ist, fängt davon nur einen Teil ab. Gesichter werden in der
  Standard-Vorschau gesucht, ohne sie in der Miniatur, wo kleine fehlen.
- Die Schwelle für „ähnlich“ (`defaultMinimumSimilarity`, 0,7) stammt von einigen
  Dutzend Fotos, nicht von einem großen Bestand.
- Gesichtsrahmen gehen nur bei Fotos ohne Ausschnitt und Drehung in Sidecars und
  Exporte. Ob Lightroom, digiKam und andere Programme Folios Rahmen lesen, ist
  nicht ausprobiert. Ein Sidecar, das sich nach dem Import ändert, wird nicht neu
  gelesen, solange das Foto unverändert ist.
- Von den Bildbearbeitungen ist nur Affinity 3.2.3 ausprobiert. Einer Kopie, die unter
  anderem Namen gesichert oder im Finder umbenannt wurde, folgt Folio nicht.
- Stichwörter wandern mit „Verschieben nach“ im Kontextmenü, nicht durch Ziehen. Fotos
  lassen sich nicht auf eine Sammlung ziehen.
- Miniaturen, die Version 0.6.0 von Sony-ARW gestaucht geschrieben hat, ersetzt
  Folio nicht von selbst. Der Anwender muss „Miniaturen neu erstellen“ oder
  `folio-cli thumbnails` aufrufen; nichts erkennt eine gestauchte Miniatur.
- Dasselbe gilt für Hochformate einer Canon, die 0.7.0 oder älter liegend importiert
  hat. Wer ein solches Foto schon im Freistellen-Werkzeug gedreht hat, sieht seine
  Drehung jetzt zusätzlich; Folio nimmt sie nicht zurück.
- Die Lage aus den Kameradaten ist an keiner Datei der EOS-1D X Mark II geprüft, und
  CR3 liest `CameraOrientation` nicht.
- „Miniaturen neu erstellen“ merkt sich nicht, welche Fotos es übersprungen hat,
  weil ihr Laufwerk fehlte. Der Befehl wird später noch einmal aufgerufen.
- Auch die Miniaturen von 160 px, die 0.12.0 oder älter von JPEGs behalten hat, meist von
  Fotos in 4:3, ersetzt Folio nicht von selbst; sie wirken im Raster unscharf.
  `ImageReader.thumbnail` dekodiert ein solches Bild jetzt selbst, und „Miniaturen neu
  erstellen“ geht denselben Weg.
- Ein RAW sieht in Raster und Lupe gleich aus, in der Entwicklung aber manchmal anders: Wo
  eine Datei ein JPEG in voller Größe einbettet, zeigen Raster und Lupe dieses und die
  Entwicklung die RAW-Daten. Bei einem CR2 war die mittlere Helligkeit 117 gegen 98.
- Bettet eine Kamera ein JPEG zwischen 2048 px und der vollen Größe ein, nahm die Lupe bis
  0.13.0 dieses. „Miniaturen neu erstellen“ lässt solche Standard-Vorschauen im
  Zwischenspeicher; ihn in den Einstellungen zu leeren entfernt sie. Eine solche Kamera
  ist nicht ausprobiert.
- Der Import von RAWs mit kleinem eingebettetem Bild dauert etwa dreimal so lange, seit sie
  dekodiert werden: 18 Dateien von Sony und Fujifilm kamen mit 9 statt 28 pro Sekunde
  herein, auf einem ausgelasteten M4 Pro von der internen Platte.
- Der Encoder von macOS schrieb eine von rund 70.000 Miniaturen als HEIC, das sich nicht
  dekodieren lässt. Neue Dateien prüft `HEICFile` ([Abschnitt 7](#7-nebenläufigkeit)),
  nach solchen Bildern aus 0.12.0 oder älter sucht Folio aber nicht. „Miniaturen neu
  erstellen“ ersetzt sie.
- Der Import dekodiert andere RAWs als CR2 und DNG auch dann nur zu viert, wenn sie ein
  JPEG in voller Größe einbetten, wie es das NEF einer Nikon tun kann: `EmbeddedPicture`
  erkennt das nicht. Wie viele Dateien gleichzeitig die Lupe verträgt, ist nur auf einem
  M4 Pro mit 14 Kernen gemessen und nicht mit dem echten Bestand unten: Der kam mit vier
  gleichzeitig herein.
- Der Katalog ist mit 100.000 erfundenen Fotos gemessen (`ScaleTests`) und mit einem
  echten Bestand von rund 70.000 Fotos auf einer externen SSD. Dort importierte ein
  M4 Pro 58 Fotos je Sekunde, machte 16 Standard-Vorschauen und analysierte rund 96; das
  Raster brauchte 0,1 s. In dieser Größe nicht ausprobiert: Smart-Vorschauen, Export,
  Netzlaufwerke und langsamere Macs. In der App sind die Filtermenüs und die Zeitleiste
  damit nicht angesehen worden.
