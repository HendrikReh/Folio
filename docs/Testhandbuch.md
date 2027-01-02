# Folio – Testhandbuch

*English: [Test Manual](TestManual.md)*

Für alle, die Folio prüfen: vor einem Release, nach einer Änderung oder mit einer
neuen Kamera. Das Handbuch beschreibt, wie man eine sichere Testumgebung aufbaut,
was die automatischen Tests abdecken und was von Hand zu prüfen ist. Es gilt für
Version 0.13.0.

Wie Folio bedient wird, steht im [Handbuch](Handbuch.md). Wie der Code aufgebaut
ist, steht im [Entwicklerhandbuch](Entwicklerhandbuch.md).

## Inhalt

1. [Drei Regeln](#1-drei-regeln)
2. [Testumgebung einrichten](#2-testumgebung-einrichten)
3. [Testfotos](#3-testfotos)
4. [Automatische Tests](#4-automatische-tests)
5. [Was die automatischen Tests nicht prüfen](#5-was-die-automatischen-tests-nicht-prüfen)
6. [Prüfplan von Hand](#6-prüfplan-von-hand)
7. [Neue Kamera, neues Dateiformat](#7-neue-kamera-neues-dateiformat)
8. [Tempo messen](#8-tempo-messen)
9. [Wenn Folio hängt](#9-wenn-folio-hängt)
10. [Fehler melden](#10-fehler-melden)
11. [Freigabe vor einem Release](#11-freigabe-vor-einem-release)

## 1. Drei Regeln

1. **Nie mit dem echten Katalog testen.** Der echte Katalog liegt in
   `~/Pictures/Folio/Folio.folio`. Jeder Test läuft mit einem eigenen Katalog, den
   man danach wegwerfen kann (Abschnitt 2).
2. **Nie mit den einzigen Originalen testen.** Folio verändert, verschiebt und löscht
   keine Originale, aber ein Test soll ja gerade zeigen, ob das stimmt. Arbeite darum
   mit Kopien. Auch Sidecars schreibt Folio neben die Originale, sobald der Schalter
   an ist.
3. **Aufschreiben, was nicht geprüft wurde.** Ein Prüfbericht nennt auch die
   Punkte, die ausgelassen wurden. Eine nicht geprüfte Funktion gilt nicht als in
   Ordnung.

## 2. Testumgebung einrichten

Voraussetzung sind macOS 15 oder neuer auf Apple Silicon und Xcode 16 oder neuer.

```bash
swift build -c release
```

Meldet der Build, dass er kein Xcode findet, zeigt `xcode-select` auf die
Kommandozeilen-Werkzeuge statt auf Xcode. Dann vor jedem Befehl den Pfad setzen:

```bash
export DEVELOPER_DIR="/Applications/Xcode.app/Contents/Developer"
```

**App mit Testkatalog starten.** Die Umgebungsvariable `FOLIO_CATALOG` legt den
Katalog für diesen Start fest, `FOLIO_LANGUAGE` die Sprache (`de` oder `en`). Den
Katalog legt Folio an, wenn es ihn nicht gibt.

```bash
FOLIO_CATALOG=~/Desktop/Test.folio FOLIO_LANGUAGE=de swift run -c release Folio
```

**Kommandozeile mit Testkatalog.** Jeder Befehl von `folio-cli` nimmt `--catalog`:

```bash
swift run -c release folio-cli import --catalog ~/Desktop/Test.folio ~/Desktop/Testfotos
swift run -c release folio-cli stats --catalog ~/Desktop/Test.folio
```

**Aufräumen.** Den Testkatalog löscht man als Ganzes; er ist ein Ordner, der im
Finder wie eine Datei aussieht.

Zu beachten:

- Die Einstellungen der App (Sprache, Vorschau-Grenzen, Backup-Zeitplan,
  Export-Vorgaben) liegen nicht im Katalog, sondern in den Benutzereinstellungen
  von macOS. Sie gelten für jeden Katalog, auch für den echten. Wer sie für einen
  Test ändert, stellt sie danach zurück.
- Im Katalog selbst liegen dagegen der Schalter für Sidecars und der Schalter für
  die Bildanalyse. Sie sind in einem neuen Testkatalog im Anfangszustand.
- Vorgaben und externe Entwickler teilen sich alle Kataloge, aber ein mit
  `FOLIO_CATALOG` genannter Katalog nutzt nur seine eigenen. Wer das Teilen testet,
  setzt auch `FOLIO_SHARED` auf eine eigene Datei, zum Beispiel
  `FOLIO_SHARED=~/Desktop/Shared.sqlite`.
- Fotos auf einem externen Laufwerk: Startet Folio aus dem Terminal, hat es die
  Rechte des Terminals. Eine eigens gebaute Kopie der App hat sie nicht. Bei einer
  solchen Kopie blieb in der Entwickeln-Ansicht das Ladesymbol stehen, weil jeder
  Zugriff auf eine Datei des Laufwerks wartete, vermutlich auf die Antwort zur
  Frage von macOS nach dem Zugriff auf Wechselmedien. Für Tests eignen sich Fotos
  auf der internen Platte besser.

## 3. Testfotos

Ein brauchbarer Satz Testfotos liegt in einem eigenen Ordner auf der internen
Platte und enthält:

| Was | Wozu |
| --- | --- |
| JPEGs mit Aufnahmedaten, einige mit Aufnahmeort | Import, Filter, Zeitleiste, Karte |
| RAW-Dateien der eigenen Kameras | Entwickeln, Vorschauen, Seitenverhältnis |
| Hoch- und Querformat | Ausrichtung in Raster, Lupe und Export |
| Eine Datei doppelt, unter zwei Namen | Duplikate |
| Ein Foto mit XMP-Datei daneben (Stichwörter, Bewertung) | Sidecars lesen |
| Ein Unterordner | Rekursiver Import, Ordner in der Seitenleiste |
| Fotos mit und ohne Gesichter | Filter „Personen“ |
| Eine Serie ähnlicher Fotos | „Ähnliche Fotos zeigen“ |

**RAW-Beispiele für die automatischen Tests** liegen in `assets/RAW` im
Projektordner, DNGs aus DxO PureRAW in `assets/PureRAW4` (je Version ein Ordner,
dessen Name mit `PureRAW` beginnt). Der Ordner `assets` wird von git ignoriert,
das Repository enthält keine Kameraoriginale. Die Tests lesen die Dateien nur. Ein
Git-Worktree hat keinen eigenen `assets`-Ordner; dort zeigt die
Umgebungsvariable `FOLIO_ASSETS` auf den des Projektordners:

```bash
FOLIO_ASSETS="/Pfad/zum/Projektordner/assets" swift test --filter RawSample
```

In `assets/RAW` dürfen Hunderte Dateien liegen. Jeden Test über jede davon laufen
zu lassen, dauerte Stunden; deshalb nehmen die Tests eine Auswahl: von jeder
Kamera, jedem Dateityp und jeder Art, wie die Datei sagt, wo oben ist (im
Lage-Tag, nur in den Kameradaten, gar nicht, weil quer aufgenommen), die erste und
die letzte nach Namen. Alle Dateien nehmen sie mit `FOLIO_ALL_SAMPLES=1`, etwa
nachdem eine neue Kamera dazukam:

```bash
FOLIO_ALL_SAMPLES=1 swift test --filter RawSample
```

Stand der Prüfung mit echten RAW-Dateien:

| Kamera | Format | Geprüft |
| --- | --- | --- |
| Canon EOS-1D X | CR2 | Ja |
| Canon EOS 5D Mark III | CR2 | Ja |
| Sony ILCE-7M2 | ARW | Ja |
| Canon PowerShot G10 und S95 | CR2 | Einmal importiert und dekodiert, Farben nicht angesehen |
| Sony ILCE-7 | ARW | Einmal importiert und dekodiert, Farben nicht angesehen |
| Fujifilm X100S | RAF | Einmal importiert und dekodiert, Farben nicht angesehen |
| Canon EOS-1D X Mark II | CR2 | Nein |
| Kameras mit CR3 | CR3 | Nein |
| DxO PureRAW 4 (aus den drei CR2 und dem ARW oben) | lineares DNG | Ja |

## 4. Automatische Tests

Im Pull Request unter **Checks → macOS checks with generated fixtures**
steht der erste fehlgeschlagene Befehl. Der Lauf prüft Dokumentation und
Kommandozeile sowie die Debug- und Release-Tests. Für Kameradateien und
optionale Lasttests sind eigene lokale Läufe nötig.

Vor dem Push `./scripts/check-local.sh` ausführen. Das Skript
[vergleicht zuerst die Grafiken](Entwicklerhandbuch.md#icon-und-logo-ändern)
mit den eingecheckten Dateien. In temporären Git-Repositories testet es die
Grafikprüfung selbst mit umgewandelten Zeilenenden, geänderten Grafiken und
fehlenden oder zusätzlichen Ausgabedateien. Die ZIP-Tests prüfen, ob das
Skript die eingecheckten Grafiken und das Banner verwendet, bei wiederholten
Läufen bytegleiche Archive erzeugt und lokale Exporte behält. Bei Fehlern
muss das bisherige Archiv erhalten bleiben. Tests in temporären Git-Repositories
prüfen auch [den Commit im Über-Dialog](Entwicklerhandbuch.md#der-commit-im-über-dialog).
Dann baut das Skript Folio,
startet die Debug-Tests, prüft die Kommandozeile mit Python 3 und führt die
Release-Tests aus. Während der Entwicklung lassen sich die Prüfungen einzeln starten.

```bash
./scripts/check-branding.sh                                             # Grafiken im temporären Ordner erzeugen und vergleichen
python3 Tests/branding-regression.py                                    # Grafikprüfung und ZIP-Erstellung testen
python3 Tests/build-commit-regression.py                                # den in die App geschriebenen Commit testen
swift test                                                               # alle Debug-Tests
swift test --filter FolioImportTests                                     # ein Testziel
swift build
python3 Tests/cli-regression.py .build/debug/folio-cli
swift test --filter ImporterTests/importsJPEGsWithMetadataAndThumbnails  # ein Test
swift test --filter RawSample                                            # nur die RAW-Tests
swift test --filter "LinearDNG|LosslessJPEG|PureRaw|ImporterTests/dng"   # DNG schreiben und lesen
```

Am Ende meldet jedes Testziel eine Zeile „Test run with … tests … passed“. Mit
RAW-Beispielen in `assets/RAW` und PureRAW-DNGs in `assets/PureRAW4` laufen
im Normalfall 722 der 734 Tests. Einer braucht eine private RAW-Referenz (Abschnitt 7). Fünf der anderen sind Lasttests und brauchen
`FOLIO_SCALE`, einer misst den Import und braucht `FOLIO_IMPORT_FIXTURE`,
vier messen Rasterabfrage, Raster, Lupe und Entwickeln mit `FOLIO_INTERACTION_FIXTURE`,
einer misst den Bildcache mit `FOLIO_CACHE_PROFILE=1`
([Abschnitt 8](#8-tempo-messen)). Ohne Beispiele entfallen weitere 26 Tests
mit echten Dateien.

| Testziel | Tests | Was geprüft wird |
| --- | --- | --- |
| `FolioCoreTests` | 64 | EXIF-Datum, EXIF-Lage von Rahmen (alle acht Lagen, gegen ImageIO geprüft), Dateiformate, Ablage und Aufräumen der Vorschauen, Entwicklungseinstellungen (Speichern, der gespeicherte Text jedes Felds, Standardwerte bleiben weg, Lesen alter Stände, Ausschnitt, eine Maske ändern, Pinselstriche und der Weg vom gezeigten Bild zurück aufs Foto), Sprache, jedes Laufwerk nur einmal suchen, Grenze für gleichzeitige Bildarbeit, Versionsnummer in Changelog, README, Badge und Dokumenten, Copyright und Lizenz wie in `LICENSE`, deutsche und englische Fassung der Handbücher gleich gegliedert, jeder Verweis in den Dokumenten führt zu einer Datei und Überschrift, die es gibt |
| `FolioCatalogTests` | 202 | Schema und Migrationen, Kataloge anlegen und öffnen, beschädigte und fremde ablehnen, wo ein Original liegt, Auswahlen, die nicht in eine Anweisung passen, Filter, Zeitleiste, Sammlungen und Smart-Sammlungen, Regeln mit allen, einer oder keiner ihrer Bedingungen, Regeln, die eine ältere Version nicht lesen kann, Sammlungsgruppen (was sie zeigen, Verschieben ohne Kreis, Verschieben zurücknehmen, Löschen, Kataloge von vorher), Stichwörter und ihre Hierarchie (Pfade, Verschieben ohne Kreis, Löschen, Zusammenlegen, Sidecar-Liste), Personen (Benennen, Filter, Suche, erneute Analyse behält Namen, Vorschläge, „nicht diese Person“, niemand zweimal auf einem Foto, Personen aus einer Datei übernehmen), Titel und Beschreibung (Bereinigen, Suche, gemischte Auswahl, Import füllt nur Leeres), Sidecar-Liste bei Text und benannten Gesichtern, auch nach der Migration eines alten Katalogs, Volltextsuche, auch über die Stichwörter über denen eines Fotos, Duplikate, beschädigte Dateien, Stapel, externe Entwickler, der Weg von einer bearbeiteten Kopie zurück zum RAW, Liste der Vorschauen, Backups und Wiederherstellung, auch während ein Programm startet, Vorgaben und externe Entwickler für alle Kataloge, Karte und Ähnlichkeit, viele Merkmale auf einmal vergleichen; mit `FOLIO_SCALE`: Lasttest mit einem erfundenen Katalog |
| `FolioRenderTests` | 104 | Himmelserkennung, Umkehren, Zuschnitt und Masken-TIFF, wann ein Bild erneut nach Motiv oder Himmel durchsucht wird, jeder Regler der Entwicklung an erzeugten Bildern, Kurve und Farbtabelle, welche Farbtabellen erhalten bleiben, Ausschnitt und Drehen, genau die bestellte Kantenlänge auch mit Ausschnitt, Masken, auch der Pinsel auf einem gedrehten und beschnittenen Bild; DNG schreiben: verlustfreie JPEG-Kompression Bit für Bit, TIFF-Verzeichnisse, Farbmatrizen, ein Würfel kräftiger Farben, der unverändert zurückkommt, Metadaten, Rauschminderung bei linearen DNGs; Lage von Canon-RAWs aus nachgebauten Kameradaten, auch beschädigten; abgeschnittene und überschriebene Originale erkennen, mit fremden Blöcken jeder Art, ebenen Flächen, die kein Schaden sind, und Verzeichnissen, die irgendwohin zeigen; mit RAW-Beispielen: Dekodieren, Weißabgleich der Kamera, volle Auflösung, viele Renderings gleichzeitig; mit PureRAW-DNGs: lineares DNG, aufrecht, Rauschminderung, der Weg über ein eigenes DNG und zurück |
| `FolioImportTests` | 226 | Fehler zählen und die ersten Meldungen behalten, Import mit Metadaten und Miniaturen (JPEG mit jeder Endung, PNG, eine zu kleine EXIF-Miniatur von 160 px, auch wenn sich das Bild nicht dekodieren lässt), erneuter Import, Sidecars lesen und schreiben, auch während ein Programm startet, auch Lightrooms Stichwort-Hierarchie, Titel, Beschreibung und Personen mit Gesichtsrahmen auf dem gespeicherten Bild (gedrehtes Hochformat, Personen und Rahmen anderer Programme bleiben, auch unberührt, wenn Folio nichts daran ändert, Rahmen für ein anders geformtes Bild bleiben unberührt, beschnittenes Foto ohne Rahmen), Titel, Beschreibung und Personen aus der Datei selbst (XMP und IPTC), Export mit Titel, Beschreibung, Stichwörtern und Personen in jedem Format und ohne Personen, alte Export-Einstellungen, Vorschauen und ihre Grenzen, eine Miniatur noch einmal schreiben, die sich nicht dekodieren lässt, auch wenn das Raster sie zeigt, Miniaturen neu erstellen (falsche Miniatur, fehlendes Laufwerk, entwickeltes Foto), Entwickeln bis zur Vorschau, ein RAW im Raster so hell wie in der Lupe (nicht, wenn es abgeschnitten ist), ein DNG, das mehr Belichtung verlangt, als macOS ihm gibt, Export in jedes Format und wieder zurück in den Katalog, ein HEIC noch einmal exportieren, das sich nicht dekodieren lässt, PNG mit 16 Bit, DNG-Export mit Stichwörtern und Bewertung, Smart-Vorschauen, externe Entwickler, Ergebnisse in jeder Reihenfolge und auch nachträglich auf ihr RAW stapeln, importierte Dateien wiederfinden, TIFFs für eine Bildbearbeitung und was sie hineinsichert, abgelehnte Fotos ausschließen, ohne ihre Dateien anzufassen, sie beim nächsten Import auslassen und zurückholen, einen Ordner vor dem Import durchsehen, ohne den Katalog zu ändern, abgeschnittene Dateien nennen, wie viele Dateien gleichzeitig gelesen und dekodiert werden, Originale auf Schäden prüfen und den Vermerk zurücknehmen, sobald sie heil sind, Bildanalyse; mit RAW-Beispielen: Import, Schäden in Kopien davon, Seitenverhältnis, gestauchte Miniatur ersetzen, liegende Hochformate einer Canon aufrecht in jeder Ansicht und in einem alten Katalog, Export auch als DNG; mit PureRAW-DNGs: Import, Vorschauen, Zuordnung zum Original, Stapeln darauf beim Import |
| `FolioTests` | 138 | Fehlerzahlen in den Zusammenfassungen aller Durchläufe in beiden Sprachen, was Export, Smart-Vorschauen und Miniaturen melden, während sie laufen, am Ende und nach einem Abbruch, Befehle ohne Auswahl, leere Himmelsauswahl, Einstellungen des Importdialogs, ausgewählte Fotos und Ordner, die Importvorschau mit ihren Häkchen für Fotos und Ordner, Filterwechsel und Ausschließen abgelehnter Fotos, Raster, Filmstreifen, Histogramm und Lupe, die Größe der Kacheln bis zu vier Fotos in jedem Fenster und die schärferen Bilder in großen, Scrollen ohne neu gezeichneten Text auf Kacheln, die im Blick bleiben, Rückgängig, XMP-Aufträge, schmale Fenster, Titel des Fensters, jede Zeile der Bibliothek führt zu ihren eigenen Fotos, lange Listen öffnen sich und wachsen ohne Warnung von AppKit, das verdeckte Raster bleibt für VoiceOver unerreichbar, Anzahlen in beiden Sprachen, Zurücksetzen eines Entwicklungsabschnitts, die Regler jeder Art von Maske, Verläufe ziehen und Malen, Miniaturen nach erneutem Import und schnelle Bewertungen während des Imports, Miniaturen übersprungener Zellen, Beobachten des Katalogs, Bilder von Gesichtern, Gesichter und Vermutungen nur in der Lupe, Vorgaben und externe Entwickler in der gemeinsamen Liste, ein Foto in einer Bildbearbeitung öffnen und ihrem Sichern in Lupe und Entwickeln-Ansicht folgen, der Regeleditor der Smart-Sammlungen, Sammlungen und Gruppen in der Seitenleiste ziehen und der Eintrag in `Info.plist` dafür, nach einer Taste zum nächsten Foto gehen, mit Folio geöffnete Fotos vor und nach dem Öffnen des Katalogs, mit welchem Katalog Folio startet, Kataloge wechseln, die Angaben im Über-Dialog in beiden Sprachen, ihr Kopieren, ein Build ohne bekannten Commit |

**Zusagen im Handbuch.** Die Nummer führt zum Handbuch, die Aussage zum Test.
Die Nummer erscheint auch im Testprotokoll. Die automatischen Prüfungen mit
erzeugten Daten decken die genannte Aussage ab. Die Bedienung in Abschnitt 6
bleibt eine eigene Prüfung.

| Prüffall | Automatisch geprüfte Aussage |
| --- | --- |
| [IMP-12](Handbuch.md#2-erste-schritte) | [Kopieren lässt die Originale unverändert](../Tests/FolioImportTests/CopyTests.swift) |
| [VOR-4](Handbuch.md#12-vorschauen-und-arbeiten-ohne-laufwerk) | [Offline-Export nutzt die Smart-Vorschau](../Tests/FolioImportTests/ExportTests.swift) |
| [BAK-6](Handbuch.md#14-backups-und-wiederherstellung) | [Wiederherstellung archiviert die letzte bestätigte Änderung](../Tests/FolioCatalogTests/BackupTests.swift) |
| [EXP-20](Handbuch.md#11-exportieren) | [Private Exporte lassen identifizierende Metadaten weg](../Tests/FolioImportTests/ExportTests.swift) |
| [CLI-12](Handbuch.md#17-kommandozeile) | [Probeläufe lassen Katalog und Fotos unverändert](../Tests/cli-regression.py) |
| [BAK-7](Handbuch.md#1-das-wichtigste-vorab) | [Sicherung vor der Migration](../Tests/FolioCatalogTests/BackupTests.swift) |

**DNG-Regressionstests.** Für
`swift test --filter ImporterTests/dng` sind keine Kameradateien nötig.
Die Tests entpacken Testbilder aus `Tests/Fixtures/DNG` und prüfen ungültige
Bewertungen, abgelehnte 8-Bit-Dateien mit 16-Bit-Kontrollbildern, fehlende
Streifen oder Kacheln, weit hinten liegende Verzeichnisse, TIFF-Endungen,
kleine Bildgrößen mit Drehung, UTC-Versatz, Export ohne Metadaten,
Originalnamen und die XMP-Pakethülle mit und ohne weitere Metadaten.
Ein UTF-8-Stichwort prüft den IPTC-Feldtyp, die Byte-Reihenfolge und alle vier
möglichen Fülllängen. Die Tests starten auch `folio-cli` mit einem temporären
Katalog für teilweise und vollständige Fehlschläge und unerreichbare Dateien.

`swift test --filter ImporterTests/dngFloatingPoint` prüft, dass der Import
Float16 mit Deflate und fehlendem Prädiktor oder Prädiktor 1 sowie Float24
und Float32 auslässt, auch bei intakter Vorschau oder TIFF-Endung. Ersetzen
solche Dateien bereits katalogisierte Originale, darf keine Exportdatei
entstehen. Float16 ohne Kompression und mit Deflate und Prädiktor 3 muss die
erwarteten Grauwerte liefern und sich exportieren lassen.

`swift test --filter LinearDNGTests` prüft Kachelraster, JPEG-Abmessungen
und Bildränder schmaler Bilder sowie ein kleines Panorama mit und ohne EXIF.
Rote Miniaturen in den Importtests machen bei 102.399 und 102.400 Byte eine
Verwechslung mit dem Hauptbild auch bei gleichen Maßen sichtbar. Die Tests
prüfen auch fehlende Kacheldaten, die Katalogkorrektur mit und ohne
Ausschnitt und den erneuten Export.

Bei sehr kleinen DNGs prüfen die Rendertests die Maße des Hauptbilds,
den Standardausschnitt und jedes Pixel einer erzeugten Testtafel. Dazu
gehören 1 × 1 Pixel, ein Streifen mit 15 × 257 Pixeln über eine Kachelgrenze
hinweg sowie Hoch- und Querformat mit 21 und 22 Pixeln an der kurzen Seite.
Die Importtests schneiden das Testbild mit 32 × 22 Pixeln zu, drehen es
und importieren die exportierten DNGs erneut. Sie prüfen die Maße im Katalog
sowie Größe und Eckfarben der daraus exportierten 16-Bit-TIFFs.

In 0.10.0 prüft `swift test --filter LinearDNGTests/whiteBalance` den
Ausgangspunkt D65, den Anstieg von Rot minus Blau bei jedem Temperaturschritt
aus EXP-18 sowie die Wirkung der Tönung und des Zurücksetzens.
`swift test --filter ImporterTests/dngWhiteBalance` speichert für das ältere
graue Panorama 5000 K mit Tönung 35 in einem vorübergehenden Katalog und
vergleicht das wieder geöffnete DNG mit dem direkt entwickelten Bild.

`swift test --filter LinearDNGResizeTests` erzeugt graue und farbige DNGs.
Geprüft werden alle vier Ränder bei ganzzahligen und gebrochenen Seitenlängen,
Miniaturen und Panoramen, Ausschnitte, Vierteldrehungen, Ausrichten, Schärfen
und lokale Korrekturen sowie die Größenbegrenzung des Zwischenbilds. Mit
PureRAW-Beispielen vergleicht `swift test --filter PureRawSampleTests` auch
Ecken und Ränder der bearbeiteten Bilder mit 1200 und 1024 Pixeln mit den
erneut geöffneten DNGs.

Die Tests arbeiten nur in temporären Ordnern:

- Jeder Test legt seinen eigenen Katalog an und erzeugt seine JPEGs selbst.
- Kein Code ruft den Papierkorb von macOS auf; ein Test stellt das sicher.
- Die Tests für externe Entwickler starten kein Programm.
- Der Test der Motivmaske setzt die Maske von Hand, statt die Erkennung laufen zu
  lassen.

Ein Test, der hängen bleibt statt fehlzuschlagen, ist ein Befund, siehe
[Abschnitt 9](#9-wenn-folio-hängt).

## 5. Was die automatischen Tests nicht prüfen

- **Die Oberfläche als Ganzes.** `swift test` startet die App nicht. Raster, Lupe,
  Entwickeln-Ansicht, Menüs, Tastenkürzel und Einstellungen sind von Hand zu prüfen.
- **Die Karte.** Sie braucht MapKit und eine Internetverbindung.
- **Die Dateidialoge** von macOS: Fotos und Ordner auswählen, Exportordner, Backup-Ordner,
  App für externe Entwickler.
- **Einen echten externen Entwickler** wie DxO PureRAW.
- **Die Erkennung des Motivs** auf echten Fotos, das Finden der Gesichter und wie
  gut die Vorschläge für Personen sind. Die Tests geben Gesichter und Merkmale von
  Hand vor. An 40 RAW-Beispielen fand die Analyse auf 38 Fotos Gesichter; zwei
  Menschen auf einem Foto sahen sich dabei bis zu 87 % ähnlich.
- **Das Malen mit dem Pinsel.** Geprüft ist, dass Striche dort wirken, wo sie liegen,
  auch auf einem gedrehten und beschnittenen Bild, nicht die Maus.
- **Große Bestände mit echten Dateien.** Die Tests arbeiten mit einer Handvoll
  Fotos. Der Lasttest misst den Katalog mit 100.000 erfundenen Fotos
  (Abschnitt 8); Import, Vorschauen und Analyse für 100.000 echte RAWs sind nicht
  gemessen.
- **Kameras und Formate**, von denen keine Datei in `assets/RAW` liegt.
- **Andere Programme mit Folios DNG-Dateien.** Die Swift-Tests verwenden Apples
  Decoder. Andere Programme gesondert prüfen (EXP-8, EXP-13 bis EXP-15 und EXP-17).
- **Andere Programme mit Folios Gesichtsrahmen.** Die Tests lesen sie mit ImageIO
  zurück und rechnen die Lage gegen ImageIO nach. Ob Lightroom oder digiKam die
  Rahmen an derselben Stelle zeigen, ist von Hand zu prüfen (SID-7).

## 6. Prüfplan von Hand

Jeder Punkt nennt, was zu tun ist und was zu sehen sein muss. Die Kennung vorn
(etwa `IMP-2`) gehört in den Prüfbericht. Alles läuft mit einem Testkatalog und
Testfotos nach den Abschnitten 2 und 3.

### Import

| Nr. | Schritte | Erwartet |
| --- | --- | --- |
| IMP-1 | Ordner mit **+ Import** oder ⇧⌘I hinzufügen und die Vorschau mit der Eingabetaste bestätigen | Fotos erscheinen schon während des Imports im Raster; die Statuszeile zählt mit und nennt am Ende die Zahl der neuen Fotos |
| IMP-2 | Denselben Ordner noch einmal hinzufügen | Kein Foto kommt doppelt; alle werden als unverändert übersprungen |
| IMP-3 | Import abbrechen (Folio beenden), neu starten, Ordner noch einmal hinzufügen | Der Import geht weiter, am Ende sind alle Fotos da |
| IMP-4 | Ein Foto mit XMP-Datei daneben importieren | Stichwörter und Bewertung aus der XMP-Datei stehen am Foto |
| IMP-5 | Originale vor und nach dem Import vergleichen (Größe, Änderungsdatum) | Unverändert |
| IMP-6 | Hochformat und Querformat ansehen | Miniaturen stehen aufrecht und sind nicht gestaucht |
| IMP-7 | Ein CR2 im Hochformat importieren, das mit abgeschalteter automatischer Bilddrehung aufgenommen wurde (unter den RAW-Beispielen 45497 und 01347), dazu das PureRAW-DNG davon; Raster, Lupe, 100 % und Entwickeln ansehen, dann als JPEG exportieren | Überall und im Export aufrecht, dasselbe Bild ohne Sprung beim Wechsel der Ansicht |
| IMP-8 | Mit ⇧⌘I **Fotos oder Ordner hinzufügen** öffnen. Erst ein JPEG importieren, dann mit ⌘ ein PNG und ein CR2 gemeinsam auswählen. Ein weiteres Foto unmarkiert lassen. | Alle drei Dateien sind auswählbar und erscheinen mit Miniaturen. Das unmarkierte Foto bleibt außen vor. |
| IMP-9 | Einen Ordner mit Unterordnern, einem Foto aus dem Katalog und einer beschädigten Datei hinzufügen. Bei einem Unterordner das Häkchen entfernen, drei Fotos auswählen und mit X abhaken, dann den Rest hinzufügen | Die Vorschau zählt mit und kennzeichnet „Im Katalog“ und „Nicht lesbar“. Ist ein Unterordner nur zum Teil angehakt, hat der Ordner darüber einen Strich im Kästchen. Nur die angehakten Fotos kommen herein |
| IMP-10 | Einen Ordner auf einem externen Laufwerk mit mehr als 10.000 Fotos hinzufügen, darunter RAWs mehrerer Kameras, schnell durch die Vorschau blättern, dann abbrechen | Die Zahl der gefundenen Fotos zählt hoch, das Blättern bleibt flüssig, und die Miniaturen kommen nach. Nach „Abbrechen“ hat der Katalog kein neues Foto und keinen neuen Ordner |
| IMP-11 | Einen Ordner hinzufügen. In der Vorschau ein vorgeschlagenes Stichwort anklicken, gleich dahinter `, Orte > Schottland` tippen, ein Foto auswählen und X drücken, dann ins Stichwortfeld klicken und die Eingabetaste drücken | Das Getippte steht hinter dem übernommenen Stichwort und ändert kein Häkchen; X entfernt das Häkchen des Fotos und landet nicht im Feld. Die Eingabetaste fügt die angehakten Fotos hinzu, und jedes hat beide Stichwörter zu seinen eigenen dazu, Schottland unter Orte |
| IMP-12 | Eine Speicherkarte mit Paaren aus RAW und JPEG einlegen, ein Foto davon in der Kamera gesperrt, und auf **+ Import** klicken. Den Ordner `DCIM` der Karte auswählen, als Ziel einen Ordner der Testbibliothek wählen und kopieren. Karte und Kopien vergleichen (Größe, Datum, Prüfsumme), dann die Karte noch einmal importieren | **Kopieren** ist schon eingestellt. Die Kopien liegen in Ordnern nach Tagen, Paare nebeneinander, das gesperrte Foto lässt sich in der Kopie ändern, und auf der Karte ist nichts verändert. Beim zweiten Mal tragen alle „Im Katalog“, und keines ist angehakt |
| IMP-13 | Eine Karte mit mehreren hundert Fotos kopieren und auf halbem Weg auf **Abbrechen** klicken; bei einem weiteren Lauf die Karte herausziehen; dann auf ein fast volles Laufwerk kopieren | Jedes Mal stehen die bis dahin kopierten Fotos im Katalog, die Meldung nennt den Grund, und keine `.partial`-Datei bleibt übrig. Ein neuer Import der Karte kopiert nur den Rest |
| IMP-14 | Einen Ordner mit einem Paar aus RAW und JPEG kopieren und **Umbenennen** anhaken. Mit **Einfügen** `{date}_Test_{seq}` zusammensetzen, mit 5 und drei Stellen beginnen, das Muster sichern und kopieren. Einen zweiten Ordner mit dem gesicherten Muster an dasselbe Ziel importieren, dann das Muster ändern, unter demselben Namen sichern und löschen | Die Zeile unter dem Muster zeigt den Namen, den das erste Foto dann hat. Das Paar hat eine Nummer, und der zweite Ordner geht hinter der höchsten weiter. Ein unbekannter Platzhalter wie `{rating}` wird gemeldet und sperrt **Kopieren**. Im Menü steht das geänderte Muster einmal und nach dem Löschen nicht mehr |
| IMP-15 | In einem gepackten Folio **Ablage › Aus Apple Fotos kopieren …** wählen und den Zugriff erlauben. Ein dort bearbeitetes Foto, ein Paar aus RAW und JPEG, ein Live Photo, ein GIF und eines, das nur in iCloud liegt, aussuchen und kopieren. Dieselben noch einmal aussuchen. Dann den Zugriff in den Systemeinstellungen entziehen und den Befehl erneut wählen | macOS fragt einmal. Das bearbeitete Foto kommt ohne die Bearbeitung, das Paar mit beiden Dateien, das Live Photo ohne Video; das GIF zählt als nicht geladen. Beim zweiten Mal tragen alle „Im Katalog“. Apple Fotos ist unverändert, und in `$TMPDIR` bleibt kein Ordner `Folio-Originals-…`. Ohne Zugriff nennt eine Meldung die Einstellung |
| IMP-16 | Von der **Kopie** eines RAW nur den Anfang behalten (`head -c 5000000 Foto.CR2 > Kurz.CR2`), ihren Ordner hinzufügen | Das Foto erscheint mit Miniatur. Unter „Aktivität“ steht „1 beschädigt“ und beim Aufklappen der Dateiname mit der fehlenden Größe |
| IMP-17 | Eine Archivkopie aus IMP-12 im Finder umbenennen und die Karte erneut zum Kopieren auswählen | Das Foto ist wieder angehakt. Unveränderte Kopien werden erkannt. Die Karte bleibt unverändert. „Kopie fehlt“ und „Kopie bestätigt“ prüfen und eine bestätigte Kopie von Hand anhaken. |

### Finden

| Nr. | Schritte | Erwartet |
| --- | --- | --- |
| FIN-1 | Im Suchfeld (⌘F) einen Teil eines Dateinamens eingeben | Auch Treffer mitten im Wort |
| FIN-2 | Zwei Begriffe, dann einen mit Minus davor | Beide müssen vorkommen; das Minus schließt aus |
| FIN-3 | `agypten` suchen, wenn ein Ordner oder Stichwort „Ägypten“ heißt | Wird gefunden |
| FIN-4 | Menüs Kamera, Objektiv, Bewertung, Markierung kombinieren | Alle Filter gelten gemeinsam; „Zurücksetzen“ hebt sie auf, der Ordner bleibt gewählt |
| FIN-5 | In der Zeitleiste einen Monat anklicken, dann einen Zeitraum ziehen | Das Raster zeigt nur diese Zeit; die Zeitleiste zeigt weiter alle Monate |
| FIN-6 | Ziffern ins Suchfeld tippen | Die Ziffern landen im Feld und vergeben keine Sterne |
| FIN-7 | Ein Wort aus dem Titel, dann eines aus der Beschreibung eines Fotos suchen | Das Foto wird beide Male gefunden |
| FIN-8 | Ein Foto mit „Orte > Island“ verschlagworten, `orte` suchen; „Orte“ umbenennen und den neuen Namen suchen, dann `orte` | Die ersten beiden Suchen finden es, die letzte nicht |

### Sichten

| Nr. | Schritte | Erwartet |
| --- | --- | --- |
| SIC-1 | Foto mit E, Eingabetaste oder Doppelklick öffnen | Lupe zeigt das Foto eingepasst, erst unscharf, dann scharf |
| SIC-2 | Leertaste, Z oder Klick | Wechsel auf 100 %; unten steht kurz „100 % wird geladen …“, danach ist das Bild scharf |
| SIC-3 | Pfeiltasten | Nächstes und voriges Foto |
| SIC-4 | 1 bis 5, 0, P, X, U im Raster mit mehreren Fotos und in der Lupe | Im Raster für alle ausgewählten, in der Lupe für das gezeigte Foto |
| SIC-5 | G oder Esc | Zurück im Raster an derselben Stelle |
| SIC-6 | In der Lupe T, Titel und zwei Zeilen Beschreibung eingeben, ⌘ und Eingabetaste | Der Titel steht in der Infoleiste, die Beschreibung erscheint, wenn der Zeiger darauf ruht; die Sprechblase öffnet das Blatt wieder mit beiden Texten |
| SIC-7 | Zwei Fotos mit verschiedenen Titeln auswählen, T, nur die Beschreibung ändern, sichern | Das Titelfeld zeigt „Unterschiedlich“; danach hat jedes Foto seinen Titel und beide die neue Beschreibung |
| SIC-8 | Im Raster den Regler unten rechts langsam ganz nach rechts ziehen, dann das Fenster kleiner, größer und schmal ziehen und den Filmstreifen einblenden | Die Fotos werden mit jeder Stufe größer, nie kleiner. Am Ende füllen genau vier das Raster und bleiben es bei jeder Fenstergröße; sie sind nach kurzer Zeit scharf |
| SIC-9 | RAWs einer Sony oder Fujifilm importieren, vom Raster in die Lupe und auf 100 % gehen | Das Foto ist überall gleich hell |

### Ordnen

| Nr. | Schritte | Erwartet |
| --- | --- | --- |
| ORD-1 | Sammlung anlegen, Fotos hinzufügen, eines mit Entf herausnehmen | Das Foto bleibt im Katalog |
| ORD-2 | Filter setzen, „Ablage › Neue Smart-Sammlung …“ | Die Filter stehen als Bedingungen da. Die Sammlung zeigt, was dazu passt, auch nach neuen Importen |
| ORD-3 | K: Stichwörter vergeben, mehrere mit Komma | Stichwörter stehen in der Seitenleiste mit Anzahl |
| ORD-4 | Stichwort auf einen Namen umbenennen, den es schon gibt | Beide werden zusammengelegt |
| ORD-5 | Fotos mit ⌘G stapeln, S drücken, ⇧⌘G | Ein Platz im Raster mit Anzahl; S klappt auf und zu; ⇧⌘G löst auf |
| ORD-6 | Nach etwas filtern, das nur ein Foto im Inneren eines Stapels erfüllt | Das Foto wird gezeigt |
| ORD-7 | K, „Orte > Island“ eingeben | In der Seitenleiste steht „Island“ unter „Orte“; „Orte“ zeigt das Foto und zählt es mit |
| ORD-8 | Kontextmenü eines Stichworts › „Verschieben nach“ › ein anderes, dann „Oberste Ebene“ | Es wandert mit seinen Unterstichwörtern; unter sich selbst oder sein eigenes Unterstichwort lässt es sich nicht schieben |
| ORD-9 | Ein Stichwort mit Unterstichwörtern löschen | Die Unterstichwörter stehen danach eine Ebene höher |
| ORD-10 | Sidecars an, Foto mit „Orte > Island“ verschlagworten, die XMP-Datei ansehen | `dc:subject` enthält „Orte“ und „Island“, `lr:hierarchicalSubject` „Orte\|Island“ |
| ORD-11 | „Smart-Sammlung bearbeiten …“: eine Farbbedingung mit Rot und Blau, eine mit genau 3 Sternen; zwischen alle, mindestens eine und keine wechseln | Die Zahl unten folgt jeder Änderung; nach „Sichern“ zeigt das Raster sofort diese Fotos |
| ORD-12 | Für eine Bedingung „Stichwort“ wählen, aber kein Stichwort | „Eine Bedingung hat noch keinen Wert.“; „Sichern“ ist ausgegraut |
| ORD-13 | Nach „Ohne Markierung“ filtern, das erste Foto in der Lupe öffnen, Feststelltaste an, nacheinander P, X und U drücken | Jede Taste geht zum nächsten Foto, auch wenn das Foto die Ansicht verlässt |
| ORD-14 | Feststelltaste aus, „Foto › Automatisch weiter“ an, im Raster 3 drücken; dann mehrere Fotos auswählen und 4 drücken | Das nächste Foto ist ausgewählt; bei mehreren bleibt die Auswahl |
| ORD-15 | Mit **+** zwei Gruppen anlegen, eine davon über das Kontextmenü in der anderen, darin eine Sammlung und eine Smart-Sammlung; die äußere Gruppe anklicken | Sie zeigt die Fotos beider und zählt ein Foto, das in beiden liegt, einmal; die Filterleiste grenzt sie ein |
| ORD-16 | Kontextmenü einer Sammlung und einer Gruppe › „Verschieben nach“; dann die äußere Gruppe löschen | In sich selbst oder eine Gruppe darin lässt sich eine Gruppe nicht legen. Nach der Rückfrage ist die Gruppe weg, ihr Inhalt steht eine Ebene höher |
| ORD-17 | Eine Gruppe zuklappen, Folio neu starten, dann einen anderen Katalog öffnen | Die Gruppe ist noch zugeklappt; die Gruppen des anderen Katalogs sind offen |
| ORD-18 | In der fertigen App, nicht unter `swift run`: eine Sammlung auf eine Gruppe ziehen, auf eine Sammlung in einer anderen Gruppe und auf die Überschrift „Sammlungen“; eine Gruppe auf eine in ihr ziehen; mehrmals ⌘Z drücken | Beim Ziehen zeigt ein Rahmen den Platz. Die Sammlung kommt in die Gruppe, neben die Sammlung, nach oben; die Gruppe bleibt, wo sie ist. ⌘Z nimmt je ein Verschieben zurück |

### Aufräumen

Nur mit Kopien der Fotos, siehe [Regel 2](#1-drei-regeln).

| Nr. | Schritte | Erwartet |
| --- | --- | --- |
| AUF-1 | Fotos mit X ablehnen, „Abgelehnt“ wählen | Genau diese Fotos |
| AUF-2 | „… aus dem Katalog ausschließen …“, Rückfrage bestätigen | Die Fotos sind aus dem Katalog; ihre Dateien und XMP-Dateien liegen, wo sie waren, mit gleicher Größe und gleichem Datum; der Papierkorb von macOS ist unverändert |
| AUF-3 | Wie AUF-2, aber vorher mit der Filterleiste einen Teil ausblenden | Nur die gezeigten Fotos verlassen den Katalog |
| AUF-4 | Identische Kopien mit gleichen Bearbeitungen prüfen | Eine bleibt mit Stichwörtern, Sammlungen und bester Bewertung |
| AUF-5 | In „Abgelehnt“ schnell suchen, löschen und Ordner wechseln | Bis zur aktuellen Trefferliste ist das Ausschließen gesperrt. Später zurückgenommene Ablehnungen bleiben verschont |
| AUF-6 | Gleich große Dateien mit anderer Mitte, abweichenden Texten, Personen oder Bearbeitungen prüfen | Die Kopfzeile spricht von möglichen Duplikaten. Die Gruppen bleiben erhalten und stehen unter „Aktivität“ |
| AUF-7 | Nach AUF-2 den Ordner erneut hinzufügen und abbrechen, dann „Ablage › Ausgeschlossene wieder hinzufügen …“ | Die Vorschau kennzeichnet die Fotos als „Ausgeschlossen“, ohne Häkchen, auch nach „Alle“; danach sind sie wieder da, ohne die Bewertungen und Stichwörter, die nur in Folio standen |
| AUF-8 | Nach IMP-16 „Beschädigte Dateien“ in der Seitenleiste wählen. Danach das ganze Foto unter den Namen der gekürzten Datei kopieren und „Erneut prüfen“ | Genau dieses Foto; die Fotodetails nennen unter „Zustand“ den Schaden. Danach ist die Liste leer, und nach einem Wechsel zu „Alle Fotos“ fehlt der Eintrag in der Seitenleiste |
| AUF-9 | „Foto › Originale auf Schäden prüfen“ ohne Auswahl, unterwegs abbrechen, dann noch einmal ganz | „Aktivität“ zählt mit. Lupe und Raster bleiben bedienbar. Am Ende steht, wie viele geprüft, beschädigt und nicht prüfbar sind |

### Entwickeln

| Nr. | Schritte | Erwartet |
| --- | --- | --- |
| ENT-1 | RAW mit D öffnen | Bild und Histogramm erscheinen; bei einem RAW zeigt der Weißabgleich die Werte der Kamera, nicht 6.500 und 0 |
| ENT-2 | Belichtung, Temperatur, Tiefen ziehen | Das Bild folgt sofort; das Histogramm folgt |
| ENT-3 | Schärfen und Radius ändern. Auf die Reglerbahn von „Schärfen“ doppelklicken, ⌘Z drücken und auf den Griff von „Radius“ doppelklicken. Temperatur und Tönung ändern, auf den Temperaturwert doppelklicken und „Wie Aufnahme“ wählen. | Schärfen springt auf 0, der Radius bleibt erhalten. Einmal Rückgängig stellt die Schärfe wieder her. Der Radius springt auf 1. Die Temperatur lässt sich unabhängig von der Tönung zurücksetzen. „Wie Aufnahme“ setzt beides zurück. |
| ENT-4 | Kurve: Punkt setzen, ziehen, aus dem Feld ziehen | Bild folgt; der Punkt verschwindet |
| ENT-5 | HSL: Sättigung einer Farbe auf −100 | Nur diese Farbe wird grau |
| ENT-6 | R: Rahmen ziehen, Seitenverhältnis wählen, ausrichten, „Links drehen“, „Fertig“ | Der Ausschnitt gilt; ein liegendes Hochformat steht danach aufrecht |
| ENT-7 | Lokale Anpassung „Motiv“ hinzufügen, Sättigung ändern, „Umkehren“ | Erst ändert sich das Motiv, dann der Hintergrund |
| ENT-8 | M oder `\` gedrückt halten | Das Foto, wie es kam |
| ENT-9 | ⌘Z mehrfach, ⇧⌘Z | Jeder Schritt wird zurückgenommen und wiederholt |
| ENT-10 | „Kopieren“, anderes Foto, „Einfügen“ | Einstellungen sind übertragen, der Ausschnitt nicht |
| ENT-11 | Zurück ins Raster | Die Miniatur zeigt kurz darauf die Entwicklung und trägt das Zeichen ◐ |
| ENT-12 | „Als Vorgabe sichern …“, auf anderes Foto anwenden | Einstellungen sind übertragen |
| ENT-13 | „Entwicklung zurücksetzen“ | Foto und Miniatur sind wieder wie aufgenommen |
| ENT-14 | Lokale Anpassungen › „Pinsel“, über das Bild malen, Belichtung ändern | Nur die bemalte Fläche ändert sich; der Kreis folgt der Maus und zeigt die Größe |
| ENT-15 | Mit gedrückter Wahltaste über einen Teil malen, dann [ und ], dann ⌘Z | Gemaltes verschwindet unter dem Pinsel; die Größe ändert sich; ⌘Z nimmt genau einen Strich zurück |
| ENT-16 | Nach dem Malen R: Ausschnitt ändern und drehen, „Fertig“ | Die bemalte Stelle bleibt auf demselben Teil des Motivs |
| ENT-17 | Unter Lokale Anpassungen eine Luminanzmaske anlegen. Lichter, Tiefen und Mitteltöne von 1 bis 5 vergleichen. Umkehren ausprobieren. | Die Grauvorschau grenzt mit steigender Stufe die hellen oder dunklen Stellen ein. Die Mitteltöne werden breiter. Umkehren tauscht Weiß und Schwarz. |
| ENT-18 | Belichtung senken. Maske wählen und ein TIFF exportieren. Foto erneut öffnen. | Der Regler bringt das Foto zurück. Das TIFF zeigt auch während der Vorschau das bearbeitete Foto. Beim Öffnen bleiben die Einstellungen erhalten, die Vorschau ist aus. |
| ENT-19 | Schwarzweiß, S/W, Orange mit Blau vergleichen. Mischung sichern, Variante wählen und Mischung laden. | Farben trennen sich anders. Graufelder bleiben gleich hell. Das Lesezeichen lädt nur die Mischung. |
| ENT-20 | Im Schwarzweißbild Farbton und Pipette nutzen. Overlay und dann Quellfarbe verwenden wählen. | Die Pipette zeigt das Farbbild. Das Overlay markiert den Farbton. Nur die Auswahl bekommt Farbe zurück. |
| ENT-21 | Mit wenig Fluss und 50 % Deckkraft malen. Umschalt-Klick, auf Lichter beschränken und Schnittmenge mit Verlauf bilden. | Die Deckung ist je Strich begrenzt. Weitere Striche verstärken sie. Die Gerade folgt beiden Einschränkungen. |
| ENT-22 | Mischmodi mit der Maus prüfen und ohne Klick verlassen. Nach Drehung und Zuschnitt Maske als TIFF sichern. | Der vorherige Modus gilt wieder. Das TIFF hat einen Graukanal mit 16 Bit und folgt dem Ausschnitt. |
| ENT-23 | Landschaft mit Baumreihe öffnen. Unter „Lokale Anpassungen“ auf „Himmel“ klicken. Weiche Kante, Belichtung und Umkehren testen. Einstellungen in eine zweite Landschaft einfügen. „Himmel“ bei einer Innenaufnahme testen. | Das magentafarbene Overlay folgt vor der ersten Änderung der Baumreihe. Nach dem Einfügen folgt die Auswahl dem neuen Horizont. Erkennt Folio keinen Himmel, meldet es das und legt keine Maske an. |
| ENT-24 | Mit derselben Datei `FOLIO_SHARED` für alle Starts: im ersten Katalog eine Vorgabe sichern, beenden, mit einem zweiten Katalog starten. Die Vorgabe dort löschen, beenden, mit dem ersten starten | Der zweite Katalog bietet die Vorgabe an. Zurück im ersten ist sie weg |
| ENT-25 | Im Testkatalog eine ältere Bearbeitung ohne Versionsnummer mit geänderten Reglern öffnen. Version 1 festhalten … wählen, abbrechen, danach bestätigen und rückgängig machen. | Abbrechen lässt das Rezept unverändert. Bestätigen ergänzt nur die Version. Nach der Rücknahme fehlt sie wieder. Das Bild bleibt stets gleich. |
| ENT-26 | Kopie mit künftiger Prozessversion oder unbekanntem Maskenfeld in der Begleitdatei importieren. Entwickeln öffnen und zusammen mit einem unterstützten Foto exportieren. | Entwickeln meldet den Schreibschutz. Der Export meldet das inkompatible Foto und schreibt das unterstützte. Das unbekannte Rezept bleibt erhalten. |

### Externe Entwickler

| Nr. | Schritte | Erwartet |
| --- | --- | --- |
| EXT-1 | Einstellungen › Externe Entwickler | Ein installiertes DxO PureRAW ist eingetragen und bekommt das Original; ein installiertes Affinity ist eingetragen und bekommt das entwickelte Foto als TIFF |
| EXT-2 | „Foto › Bearbeiten in“ für ein RAW | Das Programm öffnet das Original |
| EXT-3 | Das Programm sein Ergebnis schreiben lassen | Folio holt es von selbst ab, stapelt es mit dem Original und legt es oben auf |
| EXT-4 | „Foto › Bearbeiten in“ für das Ergebnis | Übergeben wird das Original, nicht das Ergebnis |
| EXT-5 | Mit derselben Datei `FOLIO_SHARED` für alle Starts: im ersten Katalog eine App hinzufügen und ihren Ergebnisordner ändern, beenden, mit einem zweiten Katalog starten. Die App dort entfernen, beenden, mit dem ersten starten | Der zweite Katalog zeigt die App mit diesem Ordner. Zurück im ersten ist sie weg |
| EXT-6 | Ein Foto deutlich entwickeln (z. B. drehen), dann „Foto › Bearbeiten in › Affinity“ | `…-Edit.tif` öffnet sich in Affinity wie entwickelt; in Folio liegt es oben auf dem Stapel und bleibt ausgewählt |
| EXT-7 | In Affinity eine Anpassungsebene hinzufügen, File › Save, „Save with layers“. Folio bleibt dabei hinter Affinitys Fenster | Wenige Sekunden nach dem Sichern zeigt Folio das neue Bild in Raster und Lupe; Bewertung, Stichwörter und Titel sind unverändert |
| EXT-8 | Folio beenden, das TIFF in Affinity ändern und sichern, Folio starten | Kurz nach dem Start ist das neue Bild da |
| EXT-9 | „Foto › Bearbeiten in › Affinity“ für das `…-Edit.tif` | Dieselbe Datei öffnet sich mit ihren Ebenen; keine zweite Kopie |
| EXT-10 | „Foto › Bearbeiten in“ mit einem RAW-Entwickler für das `…-Edit.tif` | Übergeben wird das RAW Dasselbe Original erscheint bei `external send --dry-run` einmal. |
| EXT-11 | Die RAWs importieren, einem davon Bewertung, Farbe und Titel geben. In PureRAW einige davon verarbeiten, „Export to application“, „Select software“, Folio wählen (eine gepackte App, nicht `swift run`) | Folio zeigt die Ergebnisse in ihrem Ordner, jedes oben auf seinem RAW, die letzten ausgewählt. Ein Ergebnis hat Bewertung, Farbe und Titel, die sein RAW hatte |
| EXT-12 | Folio beenden und EXT-11 mit anderen Fotos wiederholen | Folio startet, öffnet den letzten Katalog und zeigt dann die Ergebnisse |
| EXT-13 | EXT-11 wiederholen, während ein Foto in „Entwickeln“ offen ist | Die Entwickeln-Ansicht bleibt; die Ergebnisse sind im Katalog und gestapelt |
| EXT-14 | Zuerst einen Ordner mit Ergebnissen aus PureRAW importieren, danach ihre RAWs | Nach dem zweiten Import liegt jedes Ergebnis oben auf seinem RAW |
| EXT-15 | Einen dieser Stapel auflösen, dann „Foto › Ältere Ergebnisse suchen“ | Die Meldung zählt, was gefunden wurde; der aufgelöste Stapel bleibt aufgelöst |
| EXT-16 | Im Finder „Öffnen mit“ für ein JPEG und ein CR2 | Folio wird angeboten, ist aber nicht die Standard-App |

### Karte, ähnliche Fotos, Personen

| Nr. | Schritte | Erwartet |
| --- | --- | --- |
| KAR-1 | M drücken | Karte mit Marken für die Fotos, die zum Filter passen und einen Aufnahmeort haben |
| KAR-2 | Hineinzoomen, Marke anklicken | Marken teilen sich auf; der Klick zeigt genau so viele Fotos im Raster, wie die Marke nennt; die Filterleiste zeigt „Ort“ |
| KAR-3 | Bildanalyse einschalten (Einstellungen › Allgemein) | Die Statuszeile zeigt „Analysiere Fotos: … von …“; in der Filterleiste gibt es jetzt „Personen“ |
| KAR-4 | „Personen“: mit Gesichtern, ohne Gesichter | Stimmt mit den Fotos überein; kleine Gesichter in weiten Aufnahmen können fehlen |
| KAR-5 | „Ähnliche Fotos zeigen“ für ein Foto einer Serie | Die Serie steht vorn |
| KAR-6 | Bildanalyse an, ein Foto mit Gesichtern in der Lupe | Über der Infoleiste stehen die Gesichter von links nach rechts; die Taste mit dem Personensymbol blendet sie aus und ein |
| KAR-7 | Auf ein Gesicht klicken, einen Namen eingeben, Eingabetaste | Der Name steht unter dem Gesicht; „Personen“ in der Seitenleiste nennt ihn mit 1 Foto; das Suchfeld findet das Foto unter dem Namen |
| KAR-8 | Dieselbe Person auf weiteren Fotos ansehen | Wo sie ähnlich genug aussieht, steht „Name?“ mit ✓ und ✗; ✓ benennt, ✗ fragt bei diesem Gesicht nicht mehr |
| KAR-9 | Kontextmenü der Person › „Vorschläge prüfen …“ | Gesichter ohne Namen, die ähnlichsten zuerst, keines von einem Foto, auf dem die Person schon benannt ist; ✓ und ✗ nehmen es aus der Liste |
| KAR-10 | Person umbenennen auf den Namen einer anderen, dann löschen | Beide werden eine Person; nach dem Löschen haben die Gesichter keinen Namen, die Fotos bleiben |
| KAR-11 | Ein Foto, in dessen Datei oder Sidecar ein anderes Programm Personen mit Gesichtsrahmen eingetragen hat, in einen Testkatalog importieren, Bildanalyse an | Die Lupe zeigt die Personen benannt, an der richtigen Stelle, auch bei einem Hochformat |

### Export

| Nr. | Schritte | Erwartet |
| --- | --- | --- |
| EXP-1 | ⇧⌘E, JPEG, lange Kante 2048 | Dateien mit dieser Größe, entwickelt wie in Folio, aufrecht |
| EXP-2 | TIFF | 16 Bit |
| EXP-3 | Zweimal in denselben Ordner exportieren | Nichts wird überschrieben; die zweite Datei heißt `…-2.jpg` |
| EXP-4 | „Aufnahmeort mitgeben“ aus | Die Datei enthält keinen Ort (im Finder oder in Vorschau unter „Informationen“ prüfen) |
| EXP-5 | Namensvorlage `{date}_{name}` und Wasserzeichen | Name und Text stimmen |
| EXP-6 | ⇧⌘E, DNG, Originalgröße, ein entwickeltes RAW | Das Farbprofil ist ausgeblendet, darunter steht, was ein DNG enthält; die Datei `….dng` entsteht |
| EXP-7 | Das DNG aus EXP-6 in einen Testkatalog importieren und in der Lupe neben dem Original ansehen | Gleiche Farben und Helligkeit wie die Entwicklung, aufrecht, Kamera und Aufnahmezeit stimmen |
| EXP-8 | Das DNG aus EXP-6 mit einem entsprechenden TIFF in Vorschau und weiteren verfügbaren Programmen vergleichen. Version und Bearbeitungsprofil festhalten. | Das Bild steht aufrecht. Kräftige Farben im Vollbild und in der Miniatur getrennt vergleichen. Apples RAW-Vorgaben können sie dämpfen, auch wenn das eingebettete JPEG dem TIFF entspricht. |
| EXP-9 | Ein Foto mit Titel, Beschreibung und einer benannten Person als JPEG exportieren, einmal mit, einmal ohne „Personen mitgeben“; beide Dateien in einen neuen Testkatalog importieren | Titel und Beschreibung kommen beide Male mit; die Person nur aus der ersten Datei, mit ihrem Gesicht an derselben Stelle |
| EXP-10 | Ein RAW mit Metadaten als DNG exportieren, erneut importieren und wieder exportieren. Ohne Metadaten mit der Namensvorlage `{seq}` wiederholen. `OriginalRawFileName` in ExifTool prüfen. | Beide Exporte mit Metadaten nennen die Kameradatei. Die nummerierte Datei enthält weder Originalnamen noch EXIF, GPS oder XMP. |
| EXP-11 | Ein großes RAW mit markanten Ecken über `folio-cli export` mit `--long-edge 32` exportieren. Danach eine Auswahl mit einem unerreichbaren Foto ohne Smart-Vorschau exportieren. | Im kleinen Bild bleiben alle vier Ecken sichtbar. Der gemischte Stapel schreibt die verfügbaren Bilder, zeigt die Zusammenfassung und endet mit Status 1. |
| EXP-12 | Ein Foto mit Bewertung und dem Stichwort „Küste & Meer“ als DNG mit Metadaten exportieren. `exiftool -validate -a -warning -error -XMP:Rating -XMP:Subject -IPTC:Keywords photo.dng` ausführen und die Datei erneut importieren. | ExifTool meldet `OK` und zeigt die Bewertung sowie dasselbe Stichwort in XMP und IPTC. Folio übernimmt Bewertung und Stichwort. |
| EXP-13 | Ein Foto mit Mitteltönen und kräftigen Farben mit denselben Einstellungen als DNG und 16-Bit-TIFF exportieren. In RawTherapee 5.13 „Neutral“ mit „Neutral“ plus [Folio-Profil](../profiles/rawtherapee/Folio-Neutral-Plus-0.5.pp3) vergleichen. | „Neutral“ ist etwa 0,5 EV dunkler. Die korrigierten Mitteltöne entsprechen in einem Programm mit Farbmanagement dem Referenz-TIFF. Das Ausgabeprofil ist `RTv4_Rec2020`. |
| EXP-14 | Ein PureRAW-DNG im Format 3:2 auf 1023, 1024 und 1025 Pixel verkleinern. Bei 1024 Pixeln mit einem Ausschnitt am Rand, einer Vierteldrehung und einer lokalen Korrektur wiederholen. Das erneut geöffnete DNG mit einem 16-Bit-TIFF mit denselben Einstellungen vergleichen. Ecken bei starker Vergrößerung in Folio und in RawTherapee mit dem Profil aus EXP-13 prüfen. | Die lange Kante stimmt mit der Vorgabe überein. Ohne Ausschnitt misst die kurze Kante 682, 683 bzw. 683 Pixel. Kein dunkler Streifen und keine leere Ecke. Die lokale Korrektur bleibt auf dem Motiv. |
| EXP-15 | Ein detailreiches Hochformat mit 213 × 320 Pixeln und ein einfarbiges Panorama mit 320 × 58 Pixeln als DNG exportieren. Beide mit `exiftool -validate -a -warning -error`, LibRaw und RawTherapee wie in EXP-13 prüfen. In Folio erneut öffnen und exportieren. | ExifTool meldet `OK`. Das Hochformat hat Kacheln mit 128 × 256 Pixeln und keinen Zeilenversatz. Das Panorama belegt mindestens 100 KiB und behält durchgehend 320 × 58 Pixel. |
| EXP-16 | Einen älteren Katalog öffnen, der ein DNG mit 320 × 58 Pixeln als 256 × 46 anzeigt. Laufwerk mit dem Original anschließen, Foto auswählen und „Foto › Vorschauen › Miniaturen neu erstellen“ wählen. | Der Katalog zeigt 320 × 58 Pixel. Bearbeitungen bleiben erhalten, das Original bleibt unverändert und die Lupe zeigt das ganze Bild. |
| EXP-17 | Eine Testtafel mit 32 × 21 und 32 × 22 Pixeln als DNG exportieren. Mit vertauschter Breite und Höhe wiederholen. Jedes DNG erneut in Folio importieren und in Originalgröße als 16-Bit-TIFF in sRGB exportieren. Die DNGs mit LibRaw 0.22.2 und beide Formate mit RawTherapee 5.13 prüfen. Für TIFF „Neutral“ ohne das Profil aus EXP-13 verwenden. | Folio behält alle vier Größen bei. Beide Leseprogramme lehnen die zwei DNGs mit einer kurzen Seite von 21 Pixeln ab und öffnen die beiden mit 22 Pixeln. RawTherapee öffnet alle vier TIFFs in der gewünschten Größe mit übereinstimmenden Eckfarben. |
| EXP-18 | Ein Folio-DNG mit einem grauen Feld wieder öffnen. Tönung auf 10 setzen und die Temperatur von 5000 über 5400, 5800 und 6100 auf 6500 K erhöhen. „Wie Aufnahme“ wählen, dann die Tönung ändern, als DNG exportieren und wieder öffnen. | Das Grau wird mit jedem Schritt wärmer. „Wie Aufnahme“ stellt die Ausgangsfarben wieder her. Im wieder geöffneten Export wirkt die Tönung genau einmal. |
| EXP-19 | ⇧⌘E, PNG. „Farbtiefe“ zwischen 8 und 16 Bit umschalten und ein entwickeltes Foto mit beiden exportieren. Ein anderes Format wählen, dann wieder PNG. | Die Einstellung erscheint nur bei PNG und bleibt gemerkt. `sips -g bitsPerSample *.png` nennt 8 und 16; beide Dateien sehen gleich aus, die mit 16 Bit ist mehrfach so groß. |
| EXP-20 | „Privat teilen“ mit eigener Namensvorlage und Wasserzeichen einschalten. Ordnerwahl und Dialog abbrechen. Wiederholen und bestätigen, neu starten und ausschalten. | Abbrechen erhält die vorige Auswahl. Bestätigen speichert „Privat teilen“. Dateien ab 0001 ohne Wasserzeichen oder ursprüngliche Metadaten. Ausschalten stellt Vorlage und Wasserzeichen wieder her. |

Für EXP-13 im Hauptordner des Repositorys diese
Befehle ausführen. `dir` auf den absoluten Pfad eines neuen Ordners mit dem
Folio-Export `input.dng` setzen. Ohne `-d` und `-s` beginnt RawTherapee mit
neutralen Einstellungen und wendet weder Standardprofil noch Sidecar an.

```bash
rawtherapee-cli -o "$dir/neutral.tif" -t -b16 -c "$dir/input.dng"
rawtherapee-cli -o "$dir/corrected.tif" \
  -p "$PWD/profiles/rawtherapee/Folio-Neutral-Plus-0.5.pp3" \
  -t -b16 -c "$dir/input.dng"
```

Für die Messung eine Testtafel mit sRGB-Grau 136 und Weiß 255 verwenden.
Beide TIFFs vor dem Messen in sRGB umwandeln. In der Mitte der Felder ergaben
sich mit „Neutral“ rund 116 und 219, mit dem Profil 136 und 255.

### Vorschauen und Arbeiten ohne Laufwerk

Dafür liegen die Testfotos auf einem externen Laufwerk oder einem Speicherstick.

| Nr. | Schritte | Erwartet |
| --- | --- | --- |
| VOR-1 | „Foto › Vorschauen › Standard-Vorschauen erstellen“ | Statuszeile zählt; die Einstellungen zeigen belegten Platz |
| VOR-2 | Laufwerk auswerfen | Fotos bleiben im Raster; suchen, bewerten, verschlagworten geht |
| VOR-3 | Foto in der Lupe öffnen | Zeigt die größte vorhandene Vorschau |
| VOR-4 | Vorher: „Smart-Vorschauen erstellen“. Ohne Laufwerk: entwickeln und exportieren | Beides geht; die Entwickeln-Ansicht zeigt unten „Smart-Vorschau“; der Export hat höchstens 2560 px |
| VOR-5 | Ohne Laufwerk und ohne Smart-Vorschau entwickeln | Meldung „Original nicht verfügbar“ mit dem Hinweis auf Laufwerk und Smart-Vorschau |
| VOR-6 | Laufwerk unter anderem Namen oder an anderem Anschluss wieder anschließen | Folio findet die Fotos wieder |
| VOR-7 | Ein Foto auswählen, „Foto › Vorschauen › Miniaturen neu erstellen“ | Keine Rückfrage; Statuszeile meldet „Miniatur für 1 Foto neu erstellt“; das Original hat Größe und Änderungsdatum wie zuvor |
| VOR-8 | Folio beenden, die Miniatur eines Fotos in `<Katalog>.folio/previews/thumb/…` durch ein anderes HEIC-Bild ersetzen, Folio starten. Kein Foto auswählen, „Miniaturen neu erstellen“ | Rückfrage nennt die Zahl der gezeigten Fotos; danach zeigt das Raster ohne Neustart wieder das richtige Bild |
| VOR-9 | Ein entwickeltes Foto auswählen, „Miniaturen neu erstellen“ | Die Miniatur zeigt weiter die Entwicklung und das Zeichen ◐ |
| VOR-10 | Laufwerk auswerfen, „Miniaturen neu erstellen“ für Fotos darauf | Statuszeile meldet sie als übersprungen; die Miniaturen bleiben, wie sie sind |
| VOR-11 | Mit angeschlossenem Laufwerk ein nie entwickeltes Foto ohne 1:1-Vorschau in der Lupe öffnen, auf 100 % gehen, zum Raster zurück, Laufwerk auswerfen, das Foto wieder öffnen und auf 100 % gehen | Nach dem ersten Mal liegt die 1:1-Vorschau unter `<Katalog>.folio/previews/full/`; beim zweiten Mal ist das Bild in 100 % auch ohne Laufwerk scharf |

### Sidecars

| Nr. | Schritte | Erwartet |
| --- | --- | --- |
| SID-1 | Schalter aus, Foto bewerten | Keine XMP-Datei entsteht |
| SID-2 | Schalter an, Foto bewerten, verschlagworten, entwickeln | `Name.xmp` neben einem RAW, `Name.jpg.xmp` neben einem JPEG |
| SID-3 | Eine XMP-Datei eines anderen Programms liegt schon da | Dessen Einträge bleiben erhalten |
| SID-4 | Ordner in neuen Katalog importieren | Bewertung, Markierung, Stichwörter, Entwicklung und Texte kommen zurück, Personen nur mit passenden Regionen |
| SID-5 | Bilddatei vor und nach SID-2 vergleichen | Unverändert |
| SID-6 | Schalter an, einem Foto Titel und Beschreibung geben und ein Gesicht benennen, die XMP-Datei ansehen | `dc:title`, `dc:description`, `Iptc4xmpExt:PersonInImage` mit dem Namen und `mwg-rs:Regions` mit einem Rahmen vom Typ `Face`; bei einem Foto mit Ausschnitt nur der Name |
| SID-7 | Den Ordner aus SID-6 in Lightroom oder digiKam öffnen, wenn vorhanden | Titel, Beschreibung und Person erscheinen; der Gesichtsrahmen liegt auf dem Gesicht, auch bei einem Hochformat |
| SID-8 | Während eines Exports ein unlesbares Sidecar korrigieren, erneut versuchen und Laufwerk wieder anschließen | Abbrechen bleibt beim Export erreichbar. Nach erneutem Schreiben steht der neueste Titel in der Datei |

### Backups

| Nr. | Schritte | Erwartet |
| --- | --- | --- |
| BAK-1 | Einstellungen › Sichern › „Jetzt sichern“ | Ein Backup steht in der Liste |
| BAK-2 | Ein Wort suchen, einen Ordner hinzufügen, dann „Katalog prüfen“ | Meldet einen heilen Katalog |
| BAK-3 | Fotos bewerten, dann das ältere Backup „Wiederherstellen …“ | Folio beendet sich; nach dem Start fehlen die neuen Bewertungen; der bisherige Katalog liegt als Datei bei den Backups Auch einen späteren Zuschnitt zurücknehmen. Raster offline mit und ohne Smart-Vorschau prüfen. |
| BAK-4 | Zeitplan „bei jedem Beenden“, Folio beenden | Ein neues Backup ist entstanden; ältere über der eingestellten Zahl sind weg |
| BAK-5 | Zwei Kataloge und eine fremde SQLite-Datei in einem Sicherungsordner, jeweils ein Backup behalten | Beide neuesten Sicherungen und die fremde Datei bleiben erhalten |
| BAK-6 | BAK-3 wiederholen und die archivierte Datei getrennt prüfen | Die neueste bestätigte Bewertung steht im Archiv. Fremde Datenbanken werden abgelehnt |
| BAK-7 | Eine Kopie eines älteren Testkatalogs mit Einträgen öffnen. Die Sicherung schreibgeschützt prüfen. | Die Sicherung enthält das alte Schema und die Daten. Im aktualisierten Katalog sind die Daten weiterhin vorhanden. |

### Kataloge

Ohne `FOLIO_CATALOG` starten, aber nur mit einer Kopie der App, die eine eigene
Bundle-Kennung hat. Sonst ist die Liste der letzten Kataloge die echte.

| Nr. | Schritte | Erwartet |
| --- | --- | --- |
| KAT-1 | „Ablage › Neuer Katalog …“, Name und Ort wählen | Folio startet neu mit einem leeren Katalog; die Titelleiste nennt ihn Eine Kopie öffnen. Eingeschränkten Modus prüfen und vor dem Einschalten von XMP das Vertrauen bestätigen. |
| KAT-2 | „Ablage › Letzte Kataloge“, den ersten wählen | Folio startet neu und zeigt dessen Fotos |
| KAT-3 | Beenden, den offenen Katalog im Finder umbenennen, starten | „Katalog … nicht gefunden“; es ist kein neuer Katalog entstanden. Nach dem Zurückbenennen öffnet „Erneut versuchen“ ihn |
| KAT-4 | Im Finder einen anderen Katalog doppelklicken, einmal bei beendetem und einmal bei laufendem Folio | Folio öffnet jedes Mal diesen Katalog |
| KAT-5 | Einen Export vieler Fotos starten, das Menü „Ablage“ öffnen | Die Katalogbefehle sind gesperrt, bis der Export fertig ist Mit TIFF-Erstellung, Abholung, XMP und Backup wiederholen. Beim Kopieren beenden und fertige Dateien prüfen. |
| KAT-6 | Einen Ordner `Broken.folio` mit einer Textdatei namens `catalog.sqlite` anlegen, ihn mit „Ablage › Katalog öffnen …“ öffnen | Folio meldet, er sei beschädigt oder kein Folio-Katalog. Der offene Katalog bleibt offen, und „Letzte Kataloge“ nennt den anderen nicht |

### Sprache

| Nr. | Schritte | Erwartet |
| --- | --- | --- |
| SPR-1 | In den Einstellungen auf Englisch und zurück stellen | Fenster und Menüs wechseln sofort, ohne Neustart |
| SPR-2 | Alle Ansichten in beiden Sprachen durchsehen | Kein Text bleibt in der anderen Sprache stehen; Zahlen und Daten folgen der Sprache |
| SPR-3 | `FOLIO_LANGUAGE=en folio-cli stats` | Englische Ausgabe |
| SPR-4 | „Folio › Über Folio“ in beiden Sprachen | Mittig, im hellen und dunklen Modus lesbar. Name, Beschreibung, Version, Commit, Build, macOS, Mac, Katalogschema, Copyright und Lizenz. „Angaben kopieren“ legt Version bis Katalogschema als Text in die Zwischenablage. Ein Wert lässt sich markieren. Der Commit entspricht `git rev-parse HEAD` beim Bauen, mit „danach geändert“ nach einem Build mit nicht eingecheckten Änderungen und „unbekannt“ ohne Git |
| UI-1 | Fenster 900 Punkte breit, lange Kamera und Objektiv, Zeitraum und alle Filter, beide Sprachen | Suche, Filter und Zurücksetzen sind erreichbar. D wählt „Entwickeln“ |
| UI-2 | Mit Tastatursteuerung und VoiceOver Zeitraum, Kurvenpunkte und Ausschnitt ändern | Namen und Werte werden vorgelesen, alle Schritte gelingen ohne Maus |
| UI-3 | Auswahl treffen, ⌘N drücken und Einstellungen öffnen. Nach Einfügen den Filter ändern, ⌘Z und ⇧⌘Z drücken | Es bleibt ein Bibliotheksfenster. Nur die ursprüngliche Auswahl ändert sich |
| UI-4 | Im Raster das letzte Foto eines Ordners wählen. Ordner zuklappen, Fenster auf 900 × 600 verkleinern, Lupe öffnen und in den Filmstreifen klicken. Im Raster den Filmstreifen einblenden, beide Seitenleisten umschalten und neu starten | Ordner bleibt aktiv. Raster und Filmstreifen folgen demselben Foto. Das Histogramm wechselt mit. Die Sichtbarkeit der Abschnitte und Leisten bleibt nach dem Neustart erhalten |
| UI-5 | Beide Seitenleisten und Filmstreifen ziehen. Fenster neu öffnen, verkleinern und vergrößern | Gewählte Größen kehren zurück. Der Filmstreifen bleibt einzeilig |
| UI-6 | Auswahl mit Ausschnitt drehen, mit den Pfeilen und mit ⌘Ö und ⌘Ä (⌘[ und ⌘] auf einer amerikanischen Tastatur), rückgängig machen, nach Farbe filtern, zoomen, einpassen und Lupenhintergrund wechseln | Ausschnitt dreht sich mit. Rückgängig stellt jedes Foto wieder her. Farbe und Markierung sind unabhängig. Hintergrundwechsel erhält den Zoom |
| UI-7 | Beide Histogrammwarnungen einzeln schalten. Aus Vorher Kurve, HSL und Schärfen ändern und exportieren | Blaue und rote Warnungen bleiben auf die Anzeige beschränkt. Bild reagiert auf Änderungen. Export ist frei von Warnungen |
| UI-8 | Einen Ordner wählen, dann nach Bewertung filtern und suchen | Die Titelleiste nennt den Ordner und zeigt „n von m Fotos“. Der gesetzte Filter und das Suchfeld sind farbig hervorgehoben. Fenster verkleinern: Auf dem Knopf steht „Filter (1)“, die Liste öffnet sich nach unten |
| UI-9 | Bei 900 × 600 Raster, Lupe, Entwickeln und Karte in beiden Sprachen öffnen | Die Ansichtswahl bleibt an ihrer Stelle. Kein Knopf und kein Stern ist abgeschnitten oder überlappt. Die Karte zeigt die Filterleiste |
| UI-10 | In der Lupe den Filmstreifen ausblenden, Raster und Entwickeln öffnen, dann jeweils Darstellung › Filmstreifen wählen | Lupe und Entwickeln teilen sich einen Schalter. Das Raster hat einen eigenen und startet ohne Streifen |
| UI-11 | Beim Entwickeln Belichtung und Dynamik ändern und zwei Masken anlegen. Tonwerte mit dem Pfeil in der Überschrift zurücksetzen und ⌘Z drücken. Dasselbe mit den zugeklappten Lokalen Anpassungen | Jede Überschrift hat einen Pfeil, blass, wo nichts geändert ist. Die drei geänderten Abschnitte zeigen einen Punkt. Nur der gewählte Abschnitt wird zurückgesetzt; die Lokalen Anpassungen verlieren beide Masken. ⌘Z stellt ihn jedes Mal wieder her |
| UI-12 | Im Raster und in der Lupe ? drücken, dann ? ins Suchfeld schreiben | Die Übersicht der Tastaturkürzel öffnet sich und schließt mit „Fertig“ oder Esc. Im Suchfeld erscheint das Zeichen |
| UI-13 | Im Raster mehrere Fotos auswählen und die Fotodetails ansehen | Die Überschrift nennt die Zahl und sagt, welche Änderungen für alle gelten |
| UI-14 | In einem neuen Katalog zwei Ordner importieren, zwei Sammlungen anlegen und jeden Eintrag der Bibliothek anklicken. Neu starten und wieder anklicken | Jeder Ordner und jede Sammlung behält Namen, Symbol und Anzahl und zeigt die eigenen Fotos |
| UI-15 | Mit VoiceOver durch Lupe, Entwickeln und Karte gehen | VoiceOver liest die Bedienelemente zum Foto und den Filmstreifen vor, nicht die Fotos des Rasters dahinter |

Die Menüs „Ablage“, „Bearbeiten“, „Darstellung“ und „Fenster“ liefert macOS. Sie folgen der
Sprache des Systems, nicht der von Folio; das ist kein Fehler.

### Kommandozeile

| Nr. | Schritte | Erwartet |
| --- | --- | --- |
| CLI-1 | `import`, dann `stats` | Zahlen passen zum Ordner |
| CLI-2 | `previews --level full` | Standard- und 1:1-Vorschauen für alle Fotos |
| CLI-3 | `export --to <Ordner> --all --long-edge 2000` | So viele Dateien wie Fotos |
| CLI-4 | `backup create`, `backup list`, `backup verify` | Backup steht in der Liste, Prüfung besteht |
| CLI-5 | `analyze`, dann `similar <Dateiname>` | Liste ähnlicher Fotos mit Prozentwert |
| CLI-6 | `sidecars status`, `on`, `write --all`, `off` | Schalter und Dateien folgen |
| CLI-7 | `thumbnails --all`; danach ohne Auswahl aufrufen | Zählt mit und nennt, wie viele Miniaturen neu sind; ohne Auswahl bittet der Befehl um `--search`, `--min-rating`, `--picked` oder `--all` |
| CLI-8 | `caption <Dateiname> --title "Test"`, dann `caption <Dateiname>`, dann `caption <Dateiname> --title ""` | Der Titel wird gesetzt, gezeigt und wieder entfernt („–“) |
| CLI-9 | Gleichnamige Fotos in zwei Ordnern mit `caption` und `people name` ansprechen | Beide Pfade und UUIDs erscheinen, Rückgabewert ungleich null. Nur die angegebene UUID ändert sich |
| CLI-10 | Nach IMP-16 `check --all --quick`, dann `check --all`, dann `stats` | Beide nennen die gekürzte Datei und liefern den Status 1. `stats` zählt sie unter „Beschädigte Dateien“ |
| CLI-11 | Bei `stats --catalog` und `export --all --to` einen nicht vorhandenen Katalog mit `--catalog` angeben | Beide Befehle melden einen Fehler. Am angegebenen Pfad entsteht kein Katalog. |
| CLI-12 | `external send --dry-run` mit einem RAW-Entwickler und einem Bildeditor ausführen. Ein Foto unerreichbar machen und erneut prüfen. | Der Plan nennt Quellen und fehlende Fotos. Katalog und Fotos bleiben gleich, es entsteht kein TIFF. |

## 7. Neue Kamera, neues Dateiformat

Jede Kamera bettet ihre Vorschau anders ein und schreibt die Lage des Bildes
anders. Vor dem Import eines großen Bestands einer neuen Kamera:

1. Einige Dateien in einen Testordner kopieren: Hoch- und Querformat, helle und
   dunkle Motive.
2. Importieren und die Miniaturen ansehen: aufrecht, nicht gestaucht, nicht
   unscharf, so hell wie in der Lupe.
3. `folio-cli previews --level full` laufen lassen und in der Lupe auf 100 %
   gehen: scharf bis in die Ecken, kein Rand.
4. In der Entwickeln-Ansicht prüfen, dass der Weißabgleich die Werte der Kamera
   zeigt und das Bild dem der Kamera entspricht.
5. Einmal exportieren und Größe und Ausrichtung prüfen.
6. Sind die Dateien in Ordnung, einige davon in `assets/RAW` legen, Hoch- und
   Querformat. Die RAW-Tests nehmen von jeder Kamera und Lage zwei Dateien mit,
   mit `FOLIO_ALL_SAMPLES=1` alle. DNGs aus einer neuen Version von DxO PureRAW kommen
   in einen eigenen Ordner `assets/PureRAW<Version>`.

**Referenzbilder.** Mit `swift test --filter RenderReferenceTests` starten.
Die Tafel für v1 prüft sechs sRGB-Felder in einem linearen DNG und in drei
Bearbeitungen eines PNG. Der Test nennt System, größte und mittlere absolute
Abweichung in 8-Bit-Kanalwerten. Wie in den übrigen Bildtests sind vier
Stufen für Umrechnung und Rundung erlaubt. Größere Abweichungen führen
auf jedem System zum Fehler.

Für den privaten Kameravergleich bei beiden Läufen dieselbe Stichprobe
über `FOLIO_ASSETS` wählen. `FOLIO_RAW_REFERENCE` auf einen absoluten Pfad
für eine neue lokale JSON-Datei außerhalb des Projekts setzen. Nur für den
ersten Lauf `FOLIO_RECORD_REFERENCE=1` setzen, danach entfernen und den
Befehl wiederholen. Vorhandene Dateien bleiben geschützt. Die Referenz
enthält Prüfsummen, Systemdaten, Abmessungen und ein sRGB-Raster von
4 × 4 Punkten je Bild mit 600 px Kantenlänge. Die Datei privat halten.
Eine andere Stichprobe braucht eine eigene Aufnahme. Die Grenze von
vier Stufen erfasst nur Änderungen an den Messpunkten.

**Nach System- oder Decoderwechsel.** Dateien, Rezepte, Ausgabeprofil,
Abmessungen und Programmeinstellungen beibehalten. Abweichungen mit
Commit, macOS-Build, GPU, Kamera und Programmversion festhalten. Zuerst
alten und neuen Commit auf demselben Mac vergleichen. Dann einen Commit
auf beiden Systemen prüfen. Unterschiede zwischen Commits auf einem System
deuten auf geänderten Code. Bei gleichem Commit das System untersuchen.
Weicht nur das DNG im anderen Programm ab, ein TIFF und das neutrale
Profil aus Abschnitt 5 des Entwicklerhandbuchs vergleichen. Alte Messwerte
bis zur Klärung aufheben. ENT-25 und ENT-26 wiederholen.

Bekannte Eigenheiten:

- Sony ARW bettet eine Vorschau von 1920 × 1080 ein, gestaucht aus dem 3:2-Bild.
  Folio verwirft sie seit Version 0.6.1 und dekodiert das Bild selbst. Manche betten
  stattdessen 1616 × 1080 im richtigen Seitenverhältnis ein. Die Kamera hellt es auf,
  deshalb nimmt Folio seit der Version nach 0.13.0 auch dieses nicht mehr. Bei Fujifilm
  mit 1920 × 1280 ist es genauso.
- Canon CR2 bettet ein JPEG in voller Größe ein, das Folio für Miniatur und
  Vorschau nimmt.
- DxO PureRAW schreibt lineare DNGs mit einem JPEG in voller Größe. Apples Decoder
  bietet für sie keine Rauschminderung an; Folio nimmt dafür einen eigenen Filter.
- Canon schreibt bei abgeschalteter automatischer Bilddrehung „aufrecht“ in jede
  Datei, auch ins Hochformat. Programme, die nur diese Angabe lesen, etwa die von
  Apple, zeigen solche Fotos liegend. Folio liest die Lage bei CR2 und bei DNGs
  daraus zusätzlich aus den Kameradaten. Geprüft ist das an einer EOS-1D X und einer
  5D Mark III. Von einer EOS-1D X Mark II lag noch keine Datei vor, CR3 wird nicht
  gelesen. Bei einer neuen Canon also ein Hochformat mit abgeschalteter Drehung
  prüfen, einmal nach links und einmal nach rechts gehalten.
- Wo es diese Angabe nicht gibt, bleibt ein Hochformat liegen; gedreht wird im
  Freistellen-Werkzeug.

## 8. Tempo messen

Die lokalen Prüfungen verwenden erzeugte Dateien und verfügbare RAW-Beispiele.
In einem Worktree verweist `FOLIO_ASSETS` auf den Ordner `assets` des Hauptprojekts.
Den Lasttest separat im Release-Build ausführen. Für die Zeit bis zur
Anzeige der Bewertung `FOLIO_GRID_FIXTURE` auf den erzeugten Lastkatalog setzen und
`swift test -c release -Xswiftc -enable-testing --filter rapidRatingsDuringImportReachTheGrid`
starten. In 0.10.0 importiert der Lasttest 66 erzeugte
JPEGs mit 80 × 60 Pixeln und wiederholt den Test mit 3200 × 2400 Pixeln auf einer
frischen Katalogkopie. Die normalen lokalen Prüfungen nutzen nur die kleinen Bilder.
Die Zeitmessung endet, sobald die Rasterzelle außerhalb des Bildschirms die letzte
Bewertung zeigt. Anschließend wartet der Test auf Import, Entwicklung und angeforderte
Vorschauen und prüft die Anzahlen. Pro Testfall gelten fünf Minuten als Obergrenze.
Nach dem Speichern der Bewertungen wartet der Test bis zu 60 Sekunden auf die
Aktualisierung des Rasters, damit er auf einem ausgelasteten Mac nicht scheitert.
Maßgeblich ist die gemeldete Zeit, nicht dass der Test besteht.

`folio-cli import` misst seine Zeit selbst und nennt am Ende Dauer und Bilder je
Sekunde. Gemessen wird mit dem Release-Build; der Debug-Build ist um ein
Mehrfaches langsamer.

```bash
swift run -c release folio-cli import --catalog ~/Desktop/Test.folio /Volumes/Fotos/2016
time swift run -c release folio-cli previews --catalog ~/Desktop/Test.folio --level standard
swift run -c release folio-cli stats --catalog ~/Desktop/Test.folio
```

Anhaltswerte aus der Prüfung vom 14. Dezember 2026 (Apple Silicon, Release-Build,
wenige Dateien, also keine Aussage über 100.000 Fotos):

| Messung | Wert |
| --- | --- |
| Import von 80 RAW-Dateien | etwa 35 Dateien je Sekunde |
| Standard- und 1:1-Vorschauen für 80 RAW-Dateien | 18,6 s |
| Miniatur aus der eingebetteten Vorschau (CR2) | etwa 20 ms |
| Miniatur aus dem dekodierten Bild (ARW) | etwa 150 ms |
| Ein Schritt eines Reglers bei 2000 px | etwa 65 ms |
| Alle automatischen Tests | etwa 15 s |

Zu einer Messung gehört immer: Zahl und Art der Dateien, wo sie liegen (intern,
extern, Netz), Release- oder Debug-Build, und ob es der erste Lauf war. Ein zweiter
Lauf ist schneller, weil macOS die Dateien noch im Speicher hält.

**Wöchentliche Prüfungen.** Montags um 04:17 UTC oder manuell unter Actions →
Weekly Folio regressions startet der GitHub-Mac `python3 -B scripts/weekly_checks.py`.
Die Zusammenfassung nennt ausgewählte Zeiten, Cache-Speicher und Ergebnisse
für die Verdrängung bei knappem Cache, parallele Bildarbeit und Wiederherstellung.
Derselbe Befehl gibt lokal Markdown aus. Jede Release-Testsuite erhält einen
eigenen temporären Ordner. Der Lasttest erzeugt 100.000 Fotos mit der Grenze
von 1000 ms. Alle Daten sind künstlich. Zeiten auf demselben Rechner bei
ähnlicher Last vergleichen. Die Prüfung belastet den Cache, ohne den
Arbeitsspeicher des Systems auszuschöpfen.

### Bildcache beim Blättern

Starte `FOLIO_CACHE_PROFILE=1 swift test -c release -Xswiftc -enable-testing --filter CacheProfileTests`
einzeln in einem neuen Prozess. Der Test erzeugt aus einem grauen JPEG mit
3200 × 2400 Pixeln 128 Einträge pro Größe und ruft sie wie beim Scrollen
vorwärts und rückwärts ab. Er wechselt zweimal zwischen Miniaturen mit
320 und großen Kacheln mit 1024 Pixeln. Er misst die Ladeanforderungen,
ohne ein Fenster zu zeichnen.

Pro Durchgang stehen Zeit, Treffer unter 256 Zugriffen, erneute Dekodierungen
und höchster nach einem Zugriff gemessener Speicherbedarf in Bytes im Protokoll.
Ein Treffer liefert dasselbe Bildobjekt. Schwache Referenzen halten es nicht
im Speicher. Danach folgen 21 Standard-Renderings mit wechselnder Belichtung
und der Höchstwert des gesamten Testprozesses einschließlich Vorbereitung.
Betriebssystem und Speicherdruck beeinflussen, wann der Cache Bilder freigibt.

### Reaktionszeit beim Import

Den Lastkatalog mit 100.000 Fotos wie im nächsten Abschnitt anlegen.
Die Tests einzeln auf einem sonst ruhigen Mac im Release-Build laufen lassen.

```bash
FOLIO_INTERACTION_FIXTURE=/tmp/Last.folio swift test -c release -Xswiftc -enable-testing --filter InteractionTests
```

Hat das temporäre Systemvolume weniger als die 5 GiB Reserve für Vorschauen,
`FOLIO_TEST_TMPDIR` auf ein beschreibbares Verzeichnis mit absolutem Pfad
auf einem Volume mit ausreichend Platz setzen. ImporterTests, WindowTests
und InteractionTests legen dort eigene temporäre Unterverzeichnisse an.
Für alle Vergleiche dasselbe Volume verwenden.

Jeder Fall prüft die Kopie des Lastkatalogs, startet den Import von 4096
erzeugten JPEGs (3200 × 2400, nur Miniaturen) und wartet auf die ersten
importierten Fotos. Endet der Import vor der Messreihe, ist der Lauf ungültig.
Danach bricht der Test den Import ab und verwirft die Kopie.

Die Zeilen mit `interaction` nennen Mac, System, Importfortschritt und Zeiten
in Millisekunden. Der erste Aufruf steht für sich. Das p95 ist der 19. von
20 aufsteigend sortierten Folgewerten. Der Systemcache bleibt unangetastet.
`database.grid` misst das Lesen und Aufbauen der Rasterzeilen mit geschlossenen
Stapeln in einer eigenen Abfrage, ohne Warten auf die Datenbankverbindung,
Indexaufbau für die Auswahl oder Anzeige im Fenster.

`window.rating`, `window.navigation` und `window.filter` messen vom Befehl
bis zur Änderung im sichtbaren Ausschnitt des Rasters. Das Testfenster
(1320 × 806 Punkte) bleibt außerhalb des Bildschirms. Der Test wechselt
zwischen vier und fünf Sternen, den ersten beiden Fotos oder fünf Sternen
als Mindestbewertung und allen Fotos. Er prüft die Sterne in der Zelle,
die Auswahl oder die erste Zelle samt Zeilenzahl. Die Zeiten schließen
die Beobachtung des Katalogs und das Layout ein. Die Abfrage im Abstand
von etwa einer Millisekunde kann die Messung verlängern. Die Ausgabe auf
dem Monitor ist nicht erfasst.

Bei Bewertung und Filter zerlegt jede `trace`-Zeile eine Antwort in
aufeinanderfolgende Zeiten in Millisekunden. Versuch 0 ist die erste Nutzung.
Bei Bewertungen stehen zuerst Befehl, Sitzungswarteschlange, Warten auf
Schreibzugriff, Transaktionsinhalt und Commit samt Rückkehr zum Main Actor.
Beide Befehle warten dann auf das erste Beobachtungssignal und die
Leseverbindung, lesen die Zeilen, starten und erstellen den Snapshot,
veröffentlichen ihn und aktualisieren das Fenster. Jedes Feld benennt das
Ende seines Abschnitts. Der letzte enthält auch die Abfrage der Anzeige.
Normalerweise zeigt Folio die Sterne gleich nach dem Commit, vor dem neuen Abonnement.
Dann umfasst `observed` die gesamte Zeit vom Ende des Transaktionsinhalts bis zur
Anzeige. Der Versuch zählt mit, ohne auf die Rückkehr des Schreibvorgangs zu
warten oder die spätere Abfrage der sichtbaren Änderung zuzurechnen.

Die Bildtests nutzen die neu importierten JPEGs. Für `window.loupe.miss`
und `window.loupe.hit` wechselt die Lupe zweimal durch dieselben 21 Fotos.
Der Test überspringt Nachbarn, deren Vorschau Folio vorab lädt, und prüft
vor jeder Auswahl, ob die Standardvorschau fehlt oder vorhanden ist. Die Zeit
endet, sobald die Bildebene der Lupe das neue Bild mit 2560 Pixeln zeigt.
`window.develop` wechselt die Belichtung im Entwurf zwischen −3 und +1 EV.
Der Test prüft die Helligkeit eines kleinen Ausschnitts in der Fenstermitte.
Das Zeichnen für diese Prüfung zählt mit.

Bei der Navigation trennt die Messung den Befehl von der Anzeige im Raster.
Bei der Lupe trennt sie Lesen und Übergabe der Details, Aktualisierung durch
SwiftUI und den Beginn des Ladens. `cacheReady` beendet das restliche Warten auf
die Vorschau, die die Lupe seit dem Bildwechsel liest. Fehlt diese, kommen Suche
und Einplanung des Originals sowie dessen Dekodierung hinzu.
Beim Entwickeln misst der Test die Rückkehr vom Regler und das erste erkannte
neue Bild vor der Helligkeitsprüfung. Dieser Abschnitt enthält neben der
Berechnung auch die Wartezeit und das Abfragen des Bilds.

Vergleiche mindestens zwei neue Läufe auf demselben Mac bei gleicher Last
und mit demselben Build. Sichere jeden erfolgreichen Lauf einzeln. Der Bericht
prüft die 20 Folgewerte gegen das ausgegebene p95 und zeigt die Spannweite
der p95-Werte über alle Läufe. Ziele in Millisekunden sind je 50 für Bewertung
und Navigation, je 100 für die Lupe mit Vorschau und Entwickeln sowie 250 für
Filter. `OVER` markiert Überschreitungen. Mit `--enforce` endet der Bericht
bei einer Überschreitung mit Status 1. Für Lupe ohne Vorschau und
Datenbankabfrage gibt es keine Grenze.

```bash
for run in 1 2; do
  FOLIO_INTERACTION_FIXTURE=/tmp/Last.folio swift test -c release -Xswiftc -enable-testing --filter InteractionTests >".build/interaction-$run.log" 2>&1 || break
done
python3 scripts/interaction_report.py .build/interaction-{1,2}.log
```

Mit `--stages` prüft der Bericht bei Protokollen mit Zeitmarken alle
Abschnitte gegen die jeweilige Gesamtzeit und zeigt den tatsächlichen
p95-Versuch jedes Laufs. Das längste Feld benennt das **Ende** des
Abschnitts. So steht `writing` für das Warten auf den Transaktionsbeginn
und `fetched` für das Lesen des Rasters. Die CPU-Prozente beziehen sich auf
alle aktiven Kerne, zwei Sekunden vor dem Vorbereiten der jeweiligen Testdaten
und während der 21 Versuche samt Import. Beide Lupendurchgänge haben denselben
Ausgangswert. Bei hoher Grundlast auf einem ruhenden Mac wiederholen.

### Lasttest mit 100.000 Fotos

`ScaleTests` legt einen Katalog mit erfundenen Fotos an und misst, was die App von
ihm verlangt: Raster, Zeitleiste, Filtermenüs und Seitenleiste, die sie nach jeder
Änderung neu liest, dazu Filter, Suche, Karte, ähnliche Fotos, Vorschläge für
Personen, Änderungen an vielen Fotos, Backup und Prüfung. Er läuft nur mit
`FOLIO_SCALE`; `FOLIO_SCALE_CATALOG` hebt den Katalog auf und nimmt ihn beim
nächsten Lauf wieder, sonst dauert allein das Anlegen gut eine Minute. Er schlägt
fehl, wenn etwas, das nach jeder Änderung läuft, länger braucht als
`FOLIO_SCALE_LIMIT` Millisekunden (1000, wenn nicht gesetzt).

```bash
FOLIO_SCALE=100000 FOLIO_SCALE_CATALOG=/tmp/Last.folio swift test -c release -Xswiftc -enable-testing --filter ScaleTests
```

Der erfundene Katalog umfasst zehn Jahre in 1525 Ordnern, drei Kameras, 201
Stichwörter in drei Ebenen, 25 Sammlungen in sechs Gruppen, 1493 Stapel, 10.450 entwickelte Fotos,
Orte bei drei von zehn Fotos und 60.104 Gesichter, davon 1000 auf 20 Personen
benannt. Werte vom 16. Dezember 2026 (Apple Silicon, Release-Build, Mac kaum
ausgelastet):

| Messung | Wert |
| --- | --- |
| Raster, ganzer Katalog | 129 ms |
| Filtermenüs, ganzer Katalog | 100 ms |
| Zeitleiste, ganzer Katalog | 64 ms |
| Stichwörter in der Seitenleiste | 67 ms |
| Suche mit zwei Begriffen (20.532 Treffer) | 75 ms |
| Ähnliche Fotos | 58 ms |
| Vorschläge für eine Person mit 50 benannten Gesichtern | 77 ms |
| Ein Stichwort auf 5000 Fotos | 353 ms |
| Backup (242 MB), „Katalog prüfen“ | 0,4 s, 0,8 s |

Der Import von 495 RAWs in diesen Katalog war vor 0.10.0 kaum langsamer als in einen
leeren (142 statt 149 Dateien je Sekunde). Zum heutigen Tempo siehe den nächsten Abschnitt.

Vor 0.9.2 brauchte das Raster 225 ms und die Vorschläge für eine Person 0,94 s; im
Debug-Build sind es 400 ms und 162 s. Die App selbst blieb mit diesem Katalog
flüssig: Start, Scrollen bis ans Ende, Bewerten und Suche.

### Import neben der Lupe

`ImportSpeedTests` importiert einen Ordner immer wieder in Kataloge auf Zeit und zeigt
dabei Fotos daraus. Für jede Zahl gleichzeitiger Dateien nennt der Test das Importtempo
und wie lange die Lupe, das Öffnen in der Entwicklung und ein Schritt eines Reglers
brauchen (Median, 90 %, längste Zeit). Die Fotos werden nur gelesen.

```bash
FOLIO_IMPORT_FIXTURE=/Pfad/zu/Kopien FOLIO_IMPORT_COLD=1 swift test -c release -Xswiftc -enable-testing --filter ImportSpeedTests
```

`FOLIO_IMPORT_COLD=1` nimmt die Dateien vor jedem Lauf aus dem Speicher, damit auch das
Laufwerk zählt. `FOLIO_IMPORT_LIMITS=0,4,10` bestimmt, wie viele Dateien gleichzeitig
(0: kein Import), `FOLIO_IMPORT_ROUNDS`, wie oft jede Zahl an der Reihe ist, und
`FOLIO_LOUPE_FIXTURE` einen zweiten Ordner mit Fotos für die Lupe. RansomWhere kann den
Lauf anhalten, weil er schnell viele Bilder schreibt. Die bisher gemessenen Werte stehen
im [Entwicklerhandbuch](Entwicklerhandbuch.md#7-nebenläufigkeit).

## 9. Wenn Folio hängt

Ein Hänger ohne Prozessorlast ist etwas anderes als ein langsamer Lauf. Bevor man
das Programm beendet, hält man fest, worauf es wartet:

```bash
pgrep -fl Folio            # Prozessnummer finden
sample <Prozessnummer> 3 -file ~/Desktop/folio-sample.txt
```

Die Datei gehört in die Fehlermeldung. Zwei Muster sind bekannt:

- Viele Threads stehen in `open` auf einer Datei eines externen Laufwerks:
  vermutlich wartet macOS auf die Antwort zur Frage nach dem Zugriff auf
  Wechselmedien (Abschnitt 2).
- Threads des Aufgaben-Pools von Swift warten auf die Queue des RAW-Decoders: der
  Fehler, den Version 0.6.1 behoben hat. Tritt er wieder auf, ist an einer neuen
  Stelle Bildarbeit im Aufgaben-Pool gelandet (siehe Entwicklerhandbuch,
  „Nebenläufigkeit“).

## 10. Fehler melden

Fehler kommen als Issue ins Repository auf GitHub. Eine brauchbare Meldung enthält:

- Der Text aus „Folio › Über Folio › Angaben kopieren“: Version, Commit, macOS und Mac.
- Schritte, die zum Fehler führen, vom Start an.
- Was erwartet war und was stattdessen geschah. Ein Bildschirmfoto hilft.
- Bei Fotos: Kamera, Dateiformat, Hoch- oder Querformat, und ob das Original auf
  einem externen Laufwerk liegt.
- Die Ausgabe von `folio-cli stats` für den Testkatalog.
- Bei einem Hänger die Datei aus Abschnitt 9.
- Die Kennung aus dem Prüfplan, wenn der Fehler dort auffiel.

Private Fotos gehören nicht in ein Issue. Reicht eine Beschreibung nicht, wird die
Datei auf anderem Weg weitergegeben.

Was in „Grenzen dieser Version“ im [Handbuch](Handbuch.md#19-grenzen-dieser-version)
steht, ist bekannt und kein Fehler.

## 11. Freigabe vor einem Release

- [ ] `swift build -c release` läuft ohne Fehler.
- [ ] `python3 scripts/release_report.py` ausführen und `.build/release-report.json` sichern.
      Commit und fehlende Prüfungen kontrollieren. Nach Veröffentlichung
      `python3 scripts/release_report.py --verify vX.Y.Z` vom sauberen Release-Tag ausführen. Für die folgenden
      Tests die entpackte App verwenden. Nach Veröffentlichung das Mac-ZIP und
      `SHA256SUMS` herunterladen und im Download-Ordner mit
      `shasum -a 256 -c SHA256SUMS` prüfen.
- [ ] `./scripts/check-local.sh` besteht, mit RAW-Beispielen in `assets/RAW` und PureRAW-DNGs in
      `assets/PureRAW…`.
- [ ] Die App startet mit einem neuen Testkatalog und mit der Kopie eines Katalogs
      der vorigen Version. Bringt das Release eine Migration mit, entsteht bei der
      Kopie vor der Umstellung ein Backup `…-pre-migration.sqlite`.
- [ ] Aus dem Prüfplan mindestens: IMP-1, IMP-2, SIC-1, SIC-2, ENT-1, ENT-2,
      ENT-11, EXP-1, BAK-1, SPR-1.
- [ ] Jede Funktion, die das Release ändert, ist mit ihren Punkten aus dem
      Prüfplan geprüft.
- [ ] Das Changelog nennt die Änderungen; README und Handbücher nennen die neue
      Version; was der Anwender sieht, steht im Handbuch, auf Deutsch und auf
      Englisch.
- [ ] Der Prüfbericht nennt, was nicht geprüft wurde.
