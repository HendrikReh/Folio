# Folio – Handbuch

*English: [Manual](Manual.md)*

Folio verwaltet einen großen Bestand an Fotos auf dem Mac: sichten, bewerten,
verschlagworten, entwickeln und exportieren. Die Originale bleiben dabei, wo sie
liegen, und werden nie verändert. Dieses Handbuch beschreibt Version 0.14.0.

Wer Folio prüft oder am Code arbeitet, findet im [Testhandbuch](Testhandbuch.md)
und im [Entwicklerhandbuch](Entwicklerhandbuch.md), was hier fehlt.

Die [Folio Noncommercial License](../LICENSE) erlaubt nur die nichtkommerzielle
Nutzung. Bezahlte Aufträge, Fotos für den Verkauf oder für bezahlte Lizenzen und
bezahlte Kurse brauchen eine gesonderte Erlaubnis. Die Rechte an deinen Fotos
bleiben bei dir.

## Inhalt

1. [Das Wichtigste vorab](#1-das-wichtigste-vorab)
2. [Erste Schritte](#2-erste-schritte)
3. [Das Fenster](#3-das-fenster)
4. [Fotos finden](#4-fotos-finden)
5. [Sichten: Lupe, Bewertung, Markierung](#5-sichten-lupe-bewertung-markierung)
6. [Ordnen: Sammlungen, Stichwörter, Stapel](#6-ordnen-sammlungen-stichwörter-stapel)
7. [Aufräumen](#7-aufräumen)
8. [Entwickeln](#8-entwickeln)
9. [Externe RAW-Entwickler und Bildbearbeitungen](#9-externe-raw-entwickler-und-bildbearbeitungen)
10. [Karte, ähnliche Fotos, Personen](#10-karte-ähnliche-fotos-personen)
11. [Exportieren](#11-exportieren)
12. [Vorschauen und Arbeiten ohne Laufwerk](#12-vorschauen-und-arbeiten-ohne-laufwerk)
13. [XMP-Sidecars](#13-xmp-sidecars)
14. [Backups und Wiederherstellung](#14-backups-und-wiederherstellung)
15. [Einstellungen](#15-einstellungen)
16. [Tastenkürzel](#16-tastenkürzel)
17. [Kommandozeile](#17-kommandozeile)
18. [Wenn etwas nicht stimmt](#18-wenn-etwas-nicht-stimmt)
19. [Grenzen dieser Version](#19-grenzen-dieser-version)

## 1. Das Wichtigste vorab

- **Originale bleiben unberührt.** Folio verschiebt kein Foto und schreibt nie in eine
  Bilddatei. Beim Import lässt es die Fotos an ihrem Ort oder legt, wenn du willst,
  Kopien davon in einen Ordner deiner Wahl. Bewertungen, Stichwörter und Entwicklungen
  stehen im Katalog. Folio löscht auch kein Foto: Abgelehnte Fotos verschwinden auf
  Wunsch aus dem Katalog, ihre Dateien bleiben, wo sie sind.
- **Der Katalog** ist ein Paket, anfangs `~/Pictures/Folio/Folio.folio`. Darin liegen
  die Datenbank, die Vorschauen und die Backups. Du kannst
  [mehrere Kataloge](#3-das-fenster) führen.
- **Umstieg.** Öffnet diese Version einen älteren Katalog zum ersten Mal, sichert
  Folio die Datenbank und stellt sie dann um. Folio 0.12.0 kann den umgestellten
  Katalog noch öffnen, kennt aber ausgeschlossene Fotos nicht und nimmt sie wieder auf,
  wenn du ihren Ordner importierst. Smart-Sammlungen, die nach beschädigten Dateien
  suchen, zeigt es leer, siehe
  [Abschnitt 6](#6-ordnen-sammlungen-stichwörter-stapel). Ein Katalog, den du mit
  Version 0.13.0 oder älter benutzt hast, öffnet sich beim ersten Mal als
  **Eingeschränkter Katalog**. Wähle einmal **Katalog vertrauen …**, damit Export,
  Sidecars und externe Programme wieder gehen, siehe [Abschnitt 3](#3-das-fenster).
- **Laufwerke dürfen fehlen.** Folio merkt sich jedes Laufwerk an seiner Kennung,
  nicht an seinem Namen oder Pfad. Ist eines nicht angeschlossen, bleiben seine
  Fotos im Katalog sichtbar und lassen sich sichten. Wofür das Original nötig ist,
  steht in [Abschnitt 12](#12-vorschauen-und-arbeiten-ohne-laufwerk).
- **Sprache:** Deutsch oder Englisch, umstellbar in den Einstellungen (⌘,).

## 2. Erste Schritte

**[Folio für Mac laden](https://github.com/HendrikReh/Folio/releases/download/v0.14.0/Folio-0.14.0-macOS-arm64.zip)** · [SHA-256-Prüfsumme](https://github.com/HendrikReh/Folio/releases/download/v0.14.0/SHA256SUMS)

Du brauchst einen Mac mit Apple Silicon und macOS 15 oder neuer. Entpacke die
ZIP-Datei und ziehe `Folio.app` in den Ordner „Programme“. Die Mac-App ist mit einer Developer ID signiert und von Apple beglaubigt.

Wenn du Folio selbst aus dem Quellcode bauen möchtest, installiere Xcode 16
oder neuer und führe im Projektordner diesen Befehl aus.

```bash
swift run -c release Folio
```

![Das leere Fenster von Folio mit dem Knopf „Fotos oder Ordner hinzufügen“ in der Mitte und Import oben rechts](assets/screens/start-de.webp)

1. Folio öffnen. Ein neuer Katalog ist leer und sieht aus wie im Bild oben.
2. In der Mitte auf **Fotos oder Ordner hinzufügen …** oder oben rechts auf **+ Import**
   klicken oder ⇧⌘I drücken.
   Unter **Fotos oder Ordner hinzufügen** ein Foto auswählen oder
   mit gedrückter ⌘-Taste mehrere markieren. Im selben Dialog lassen sich auch
   Ordner auswählen. Auf **Hinzufügen** klicken. Einzeln ausgewählte Fotos kommen
   sofort dazu.
3. Bei einem Ordner und bei allem auf einer Speicherkarte zeigt Folio erst die Fotos, samt
   denen der Unterordner. Nimm das Häkchen weg, wo du ein Foto nicht willst, und klicke auf
   **… Fotos hinzufügen** oder **… Fotos kopieren**.
4. Die Fotos erscheinen schon während des Imports im Raster. Unten im Fenster
   läuft der Fortschritt mit. Das Raster fasst Importänderungen einmal pro Sekunde
   zusammen. Bewertungen und Filterwechsel lösen sofort eine Aktualisierung aus.
5. Ein Doppelklick zeigt ein Foto groß. P wählt es aus, 1 bis 5 geben ihm Sterne, D
   öffnet es zum Entwickeln, und G führt zurück ins Raster. Der nächste Abschnitt zeigt,
   wo du was findest.

**Aus einem Ordner auswählen.** Neue Fotos sind angehakt. Das Ansehen ändert am Katalog
nichts, und mit „Abbrechen“ bleibt alles, wie es war.

![Das Importfenster mit den Ordnern links, den angehakten Fotos in der Mitte und darunter der Wahl zwischen Hinzufügen und Kopieren, den neuen Namen und den Stichwörtern](assets/screens/import-de.webp)

- Das Häkchen eines Ordners links steht für alle Fotos darin und darunter. So lässt du
  zum Beispiel den Ordner eines anderen Programms aus. Ein Klick auf den Namen zeigt nur
  die Fotos dieses Ordners.
- „Alle“ und „Keine“ setzen oder entfernen die Häkchen der gezeigten Fotos.
- Mehrere auf einmal änderst du, indem du sie wie im Raster auswählst und eines ihrer
  Häkchen anklickst. Leertaste, P (Häkchen setzen) und X (entfernen) tun dasselbe.
- „Im Katalog“ steht an Fotos, die Folio schon hat. Sie lassen sich nicht anhaken, und
  „Fotos im Katalog ausblenden“ nimmt sie aus der Ansicht. „Geändert“ heißt, dass die
  Datei eine andere ist als die eingelesene; mit Häkchen liest Folio sie neu ein.
- „Ausgeschlossen“ steht an Fotos, die du aus dem Katalog genommen hast
  ([Abschnitt 7](#7-aufräumen)). Sie sind nicht angehakt, und „Alle“ lässt sie aus.
  Hake sie selbst an, wenn du sie zurückholen willst.
- Die Stichwörter im Feld unten bekommt jedes Foto, das du hinzufügst, zu denen aus der
  Datei dazu. Mehrere trennst du mit Komma, „Orte > Island“ legt Island unter Orte. Die
  Knöpfe daneben schlagen Stichwörter aus dem Katalog vor. Fotos, die schon im Katalog
  sind, bleiben, wie sie sind. Einzeln ausgewählte Fotos kommen ohne dieses Feld dazu;
  ihnen gibst du danach mit K Stichwörter ([Abschnitt 6](#6-ordnen-sammlungen-stichwörter-stapel)).

**Hinzufügen oder kopieren.** Unter den Fotos wählst du, was mit den Dateien geschieht.
**Hinzufügen** lässt sie, wo sie sind. **Kopieren** legt Kopien in einen Ordner von dir und
nimmt diese in den Katalog auf. Das ist das Richtige für eine Speicherkarte und dort schon
eingestellt.

- Den Ordner wählst du einmal, Folio merkt ihn sich. Er darf nicht auf der Karte liegen.
- Unterordner heißen nach dem Tag der Aufnahme, wie ihn die Uhr der Kamera zeigte:
  `2019/2019-09-29`, nur `2019-09-29`, oder keine.
- Folio zeigt „Kopie bestätigt“ und lässt das Häkchen weg, wenn es die ganze Datei mit
  einer zweiten, lesbaren Datei im Katalog außerhalb der Karte verglichen hat und
  beide übereinstimmen. Vorschau und Kommandozeile unterscheiden fehlende Kopien, getrennte Laufwerke, fehlgeschlagene Prüfungen und Dateien ohne gleiche Kopie. Willst du
  das Foto trotzdem kopieren, hake es an.
- Weicht die andere Datei ab, fehlt sie oder ist ihr Laufwerk getrennt und gibt es
  keine weitere passende Kopie, schlägt Folio das Foto zum Kopieren vor. Ausgeschlossene
  Fotos bleiben ausgeschlossen.
- Ein RAW, das JPEG gleichen Namens und ihre XMP-Dateien bleiben zusammen. Liegt im Ordner
  schon ein anderes Foto dieses Namens, bekommen alle eine Nummer: `IMG_0001-2.CR2`.
- Jede Kopie liest Folio wieder ein und vergleicht sie vollständig mit dem, was es von der
  Karte gelesen hat. Weicht sie ab, wird sie verworfen und gemeldet. Eine Datei in deinem
  Ordner ersetzt Folio nie.
- **Abbrechen** unten im Fenster beendet den Import nach dem laufenden Foto. Was bis dahin
  kopiert ist, steht im Katalog. Importiere die Karte noch einmal, um den Rest zu kopieren.

**Neue Namen für die Kopien.** Mit **Umbenennen** heißen die Kopien nach einem Muster aus Text
und Platzhaltern. Die Zeile darunter zeigt, wohin das erste angehakte Foto kommt und wie es
heißen wird. Die Dateien auf der Karte behalten ihre Namen.

- **Einfügen** setzt einen Platzhalter ein: `{name}` Originalname, `{date}` Datum, `{time}`
  Uhrzeit und `{seq}` laufende Nummer. `{date}_Island_{seq}` ergibt
  `2019-09-29_Island_0001.CR2`. Datum und Uhrzeit sind die der Kamerauhr, die Endung bleibt.
- Für die laufende Nummer wählst du den Startwert und die Stellenzahl. Gezählt wird in der
  Reihenfolge der Vorschau. Liegen im Ordner schon Fotos dieses Musters, geht es hinter der
  höchsten Nummer weiter.
- Ein RAW, sein JPEG und ihre XMP-Dateien bekommen denselben neuen Namen. Was ein Programm aus
  dem RAW gemacht hat, behält seinen Zusatz, wenn das RAW mitkopiert wird: Aus
  `IMG_1-DxO.dng` wird `Island_0001-DxO.dng`.
- Ohne `{name}` oder `{seq}` können Fotos gleich heißen. Sie bekommen dann eine Nummer:
  `Island.CR2`, `Island-2.CR2`.
- Das Menü am Ende der Zeile sichert das Muster unter einem Namen und holt gesicherte zurück.
  Zum Ändern wählst du eines, bearbeitest es und sicherst es unter demselben Namen. „Muster
  löschen“ entfernt eines.
- Den alten Namen merkt sich Folio nicht. Lass `{name}` im Muster, wenn du ihn noch brauchst.

Die Karte liest Folio nur. Es leert sie nicht und wirft sie nicht aus. Sieh dir das Ergebnis
an, bevor du sie formatierst: Fehler stehen unter „Aktivität“ unten im Fenster. Videos werden
nicht kopiert.

**Aus Apple Fotos.** Wähle **Ablage › Aus Apple Fotos kopieren …** und suche die Fotos in
Apples eigenem Fenster aus. Folio lädt dann ihre Originale, zeigt sie wie oben und kopiert
sie in deinen Ordner. Neue Namen und Stichwörter gehen genauso.

- Beim ersten Mal fragt macOS, ob Folio auf deine Fotos zugreifen darf. Einen Zugriff nur zum
  Lesen kennt macOS nicht, Folio ändert an der Mediathek aber nichts. Hast du abgelehnt,
  erlaube es in den Systemeinstellungen unter „Datenschutz & Sicherheit“ > „Fotos“.
- Du bekommst das Foto, wie es in Apple Fotos kam, ohne deine Bearbeitung dort. Von einem Paar
  aus RAW und JPEG bekommst du beide Dateien, von einem Live Photo das Bild ohne das Video.
- Originale, die nur in iCloud liegen, werden heruntergeladen. Das kann dauern; **Abbrechen**
  beendet es.
- Bis sie kopiert sind, liegen die Originale in einem temporären Ordner auf dem Startlaufwerk,
  das dafür Platz braucht. Nach dem Import oder beim Abbrechen löscht Folio den Ordner.
- Alben, Titel, Stichwörter, Favoriten und berichtigte Daten oder Orte bleiben in Apple Fotos.
- Dateitypen, die Folio nicht liest, etwa GIF, fehlen. Wie viele Fotos nicht geladen wurden,
  steht in der untersten Zeile; der Mauszeiger darauf zeigt, warum.

Beim Import liest Folio Aufnahmedaten, Kamera, Objektiv, Aufnahmeort und Stichwörter
aus der Datei und legt eine Miniatur an. Liegt eine XMP-Datei neben dem Foto
(`IMG_0001.xmp` zu `IMG_0001.CR2`), übernimmt Folio daraus Stichwörter, Bewertung
und, wenn sie von Folio stammt, Markierung und Entwicklung.

Hochformate stellt Folio aufrecht. Ist an einer Canon die automatische
Bilddrehung abgeschaltet, steht in der Datei „aufrecht“, auch wenn die Kamera
hochkant war. Bei RAW-Dateien (CR2) und den DNGs, die DxO PureRAW daraus macht,
sieht Folio dann in den Kameradaten nach, wie sie wirklich gehalten wurde.

Denselben Ordner später noch einmal hinzuzufügen ist der Weg, neue Fotos
nachzuziehen: Nur sie sind angehakt. Ein abgebrochener Import geht genauso weiter.

Fotos und Ordner kannst du auch aus dem Finder mit Folio öffnen („Öffnen mit“). Folio
fügt sie sofort dem geöffneten Katalog hinzu, auch einen Ordner, ohne sie zu kopieren, und
geht in ihren Ordner. Hast du Fotos statt eines Ordners geöffnet, sind sie ausgewählt.

Unterstützt werden RAW-Dateien (unter anderem CR2, CR3, ARW, DNG) sowie JPEG, HEIC,
TIFF und PNG, gleich ob die Endung groß oder klein geschrieben ist (`.jpg`, `.JPG`,
`.jpeg`). Versteckte Dateien und Pakete überspringt der Import. DNG-Dateien aus
DxO PureRAW und die DNG-Dateien, die Folio selbst exportiert, liest Folio wie jedes
RAW ([Abschnitt 8](#8-entwickeln) und [Abschnitt 11](#11-exportieren)).

**Unvollständige Dateien.** Bricht das Kopieren einer Karte ab, fehlt einem RAW das Ende.
Seine eingebettete Vorschau steht am Anfang und sieht trotzdem gut aus. Folio vergleicht
deshalb beim Import die Länge der Datei mit dem, was sie enthalten soll. Ein
unvollständiges RAW kommt dennoch in den Katalog; „Aktivität“ nennt seinen Namen und wie
viel mindestens fehlt. Ein DNG, dessen Hauptbild unvollständig ist, lehnt Folio ab.
[Abschnitt 7](#7-aufräumen) zeigt, wo du beschädigte Dateien findest und wie du auch die
RAW-Daten prüfst.

**DNG-Import.** Folio erkennt DNGs auch an ihrem
Inhalt, wenn sie auf `.tif` oder `.tiff` enden. Es prüft, ob die Streifen oder
Kacheln des Hauptbilds vollständig vorliegen, auch wenn die Vorschau intakt
aussieht. Der RAW-Decoder von macOS kann unkomprimierte lineare 8-Bit-DNGs weiß
anzeigen. Folio meldet diese Dateien als nicht unterstützt.

Bei **linearen DNGs mit Gleitkommawerten** liest Folio Float16 unkomprimiert
oder mit Deflate und Prädiktor 3. Ohne Vorhersage (Prädiktor fehlt oder hat
den Wert 1) kann Deflate schwarze oder verzerrte Bilder liefern. Folio lehnt
diese Kombination und Gleitkommadateien mit 24 oder 32 Bit ab, die macOS
nicht entwickeln kann. Das gilt auch beim Export aus älteren Katalogen.
Das Original aufbewahren und im ursprünglichen Programm eine Kopie als
lineares DNG mit 16-Bit-Ganzzahlen oder als 16-Bit-TIFF speichern. Folios
eigene DNG-Exporte verwenden 16-Bit-Ganzzahlen und sind davon unberührt.

Ungültige XMP-Bewertungen ignoriert Folio. Es übernimmt ganze Sterne von
1 bis 5, auch in der Schreibweise `4.0`.

## 3. Das Fenster

![Das Bibliotheksfenster im Raster. Nummern zeigen Bibliothek, Raster, Fotodetails, Filterleiste, Ansichten, Import und Export und den Knopf für den Filmstreifen](assets/screens/window-de.webp)

1. **Bibliothek** links. Wähle Alle Fotos, Abgelehnt, Duplikate, einen Ordner,
   eine Sammlung, ein Stichwort oder eine Person. „Beschädigte Dateien“ steht nur da,
   wenn Folio welche kennt. Beim Zuklappen bleibt die Auswahl erhalten. Der Navigator zeigt das aktuelle Foto.
2. **Raster** in der Mitte. Mit dem Regler unten rechts änderst du die Größe der
   Miniaturen. Ganz rechts füllen vier Fotos das Raster, gleich wie groß das Fenster
   ist. Unten links steht, wie viele Fotos ausgewählt sind.
3. **Fotodetails** rechts im Raster und in der Lupe. Die Überschrift nennt das Foto
   oder die Zahl der ausgewählten Fotos. Das Histogramm nutzt die
   gespeicherte Miniatur und funktioniert daher auch offline. Für feine Tonwerte
   nutze die Ansicht Entwickeln. Bewertung und Schnellentwicklung gelten im
   Raster für die Auswahl, in der Lupe für das aktuelle Foto. Hier kannst du auch
   Metadaten lesen und Stichwörter, Titel und Beschreibung bearbeiten.
4. **Filterleiste** über dem Raster und der Karte. Suche oder filtere nach Kamera,
   Objektiv, Stichwort, Bewertung und Markierung. Ein gesetzter Filter ist farbig
   hervorgehoben. Das Diagrammsymbol rechts öffnet die Zeitleiste unter der Leiste.
5. **Ansichten.** Wechsle zwischen Raster (G), Lupe (E), Entwickeln (D) und Karte (M).
6. **Import und Export.** Der Knopf daneben blendet die Fotodetails aus und ein.
7. **Filmstreifen** unten in der Lupe und beim Entwickeln. Scrolle durch die Fotos.
   Ein Klick wählt ein Foto aus, ein Doppelklick öffnet die Lupe. Das Filmsymbol
   blendet den Streifen ein und aus. Im Raster ist er zunächst
   ausgeblendet und hat einen eigenen Schalter.

Die Titelleiste nennt den Ordner, die Sammlung, das Stichwort oder die Person, die
du gerade siehst, und zählt die Fotos. Mit gesetzten Filtern steht dort „4 von
102 Fotos“. Dahinter folgt der Name des Katalogs.

**Aktivität** unten zeigt den Fortschritt. Öffne dort die Aufträge, um Fehler
zu lesen, einen Vorgang zu wiederholen oder abzubrechen. Bei einem XMP-Fehler
bleibt der laufende Export bedienbar.

Du klappst einen Abschnitt mit einem Klick auf
die Überschrift auf oder zu. Über die beiden Seitenleistensymbole oben blendest
du ganze Leisten ein und aus. Alle Leisten schaltest du auch im Menü
„Darstellung“ um. Ziehe am inneren Rand einer Seitenleiste oder an
der Oberkante des Filmstreifens, um die Größe zu ändern. Die Miniaturen wachsen
mit dem Filmstreifen. Die rechte Leiste in der Ansicht Entwickeln hat eine
eigene Breite. Folio merkt sich die Größen und die geöffneten Bereiche. Bei
wenig Platz begrenzt Folio die Größen vorübergehend, damit das Foto sichtbar bleibt.

Folio hat ein Bibliotheksfenster. Bei wenig Platz öffnet **Filter** die weiteren
Optionen und nennt die Zahl der gesetzten Filter, etwa „Filter (2)“. Suche und
Zurücksetzen bleiben in der Leiste. Über die Kalendertaste neben der Zeitleiste
wählst du den ersten und letzten Monat mit der Tastatur.

**Mehrere Kataloge.** Ein Katalog für alles ist der einfachste Weg: Suche, Personen und
Sammlungen gelten nur innerhalb eines Katalogs. Ein zweiter hilft, etwa Familie und
Arbeit zu trennen.

Folio vertraut lokal neu angelegten Katalogen. Andere Kataloge, auch nach
einer Wiederherstellung, öffnen sich eingeschränkt. Änderungen und Backups im
Katalog sind möglich. Externe Schreibzugriffe, Programme und gemeinsame
Einstellungen erfordern **Katalog vertrauen …** und eine Bestätigung. Vertraue
nur bekannten Quellen. In der Kommandozeile gilt `--trust-catalog` für einen
Aufruf. Prüfende Befehle bleiben auch damit schreibgeschützt. Ein Katalog auf einem
externen Laufwerk kann wieder eingeschränkt sein, wenn du das Laufwerk neu anschließt.
Bestätige ihn dann noch einmal.

- „Ablage › Neuer Katalog …“ fragt nach Name und Ort und legt einen leeren Katalog an.
- „Ablage › Katalog öffnen …“, „Ablage › Letzte Kataloge“ oder ein Doppelklick auf die
  `.folio`-Datei im Finder öffnet einen anderen.
- Zum Wechseln beendet sich Folio wie sonst auch, mit Backup, falls eines fällig ist,
  und startet neu. Warte mit dem Wechsel, bis Import, Export, Backup,
  Übergabe, Ergebnisabholung und Sidecar-Schreibvorgänge fertig sind. Beim
  Beenden stoppt Folio abbrechbare Aufträge, behält fertige Dateien und wartet
  auf ausstehende Änderungen. Misslingt der Neustart, kannst du weiterarbeiten.
- Ist der andere Katalog beschädigt oder kein Folio-Katalog, sagt Folio das und behält
  den offenen. Wie du ihn wiederherstellst, steht in
  [Abschnitt 14](#14-backups-und-wiederherstellung).
- Folio beginnt mit dem Katalog, der zuletzt offen war. Ist er nicht da, etwa weil sein
  Laufwerk nicht angeschlossen ist, sagt Folio das und fragt nach. Es legt nie einen
  leeren Katalog an seine Stelle. Sobald das Laufwerk da ist, öffnet es ihn von selbst.
- Vorgaben, externe Entwickler und die Einstellungen gelten für alle Kataloge.
  XMP-Sidecars und Bildanalyse schaltest du für jeden Katalog einzeln ein, und der
  Platz für Vorschauen zählt je Katalog.
- Liegt dasselbe Foto in zwei Katalogen, die beide XMP-Sidecars schreiben, teilen sie
  sich das eine Sidecar, und die letzte Änderung gilt. Schreibe Sidecars nur aus einem
  von beiden.
- Zum Verschieben oder Umbenennen eines Katalogs beende Folio und öffne ihn danach am
  neuen Ort.

## 4. Fotos finden

**Suchfeld (⌘F).** Sucht in Dateiname, Ordner, Kamera, Objektiv, Stichwörtern und
den Stichwörtern darüber, den Namen der Personen, Titel und Beschreibung.

| Eingabe | Wirkung |
| --- | --- |
| `island sony` | Beide Begriffe müssen vorkommen |
| `0042` | Findet auch mitten im Wort, etwa `DSC00042.ARW` |
| `"Kap Verde"` | Anführungszeichen halten Wörter zusammen |
| `island -sony` | Ein Minus schließt aus |

Groß- und Kleinschreibung, Umlaute und Akzente zählen nicht: `agypten` findet
„Ägypten“. Esc leert das Feld.

**Menüs.** Kamera, Objektiv, Stichwort, Bewertung (ab so vielen Sternen),
Markierung und Farbmarkierung. Alle Filter gelten gemeinsam. „Zurücksetzen“ hebt sie auf, der gewählte
Ordner bleibt.

**Zeitleiste.** Zeigt die Aufnahmen pro Monat. Ein Klick wählt einen Monat, Ziehen
einen Zeitraum, ein weiterer Klick hebt die Wahl auf. Das Diagrammsymbol in der
Filterleiste blendet die Zeitleiste ein und aus.

## 5. Sichten: Lupe, Bewertung, Markierung

**Lupe.** E, die Eingabetaste oder ein Doppelklick öffnen das Foto groß. Die
Pfeiltasten blättern. Leertaste, Z oder ein Klick wechseln zwischen eingepasst und
100 %, Ziehen verschiebt den Ausschnitt. G oder Esc führen zurück ins Raster.

Beim schnellen Blättern verwirft die Lupe wartende Aufträge für übersprungene Fotos.

![Die Lupe mit einem großen Foto, darunter die Leiste mit Bewertung, Markierung und Zoom, unten der Filmstreifen, rechts die Fotodetails](assets/screens/loupe-de.webp)

Mit dem halb schwarzen Kreis in der Leiste unter dem Foto oder über Darstellung ›
Weißer Lupenhintergrund wechselst du zwischen schwarzem und weißem Hintergrund.
Folio merkt sich die Wahl. Bei wenig Platz zeigt die Leiste weniger Knöpfe. Die
übrigen Befehle findest du in den Menüs.

**Zoom.** Nutze die Lupensymbole unter dem Foto oder + und −. Im Raster öffnet sich
die Lupe. **Einpassen** (⌘0) hält das ganze Foto sichtbar, auch wenn du die Größe
der Ansicht änderst. Auch beim Entwickeln kannst du zoomen und das Foto verschieben.
Beim Freistellen und Malen bedienst du durch Ziehen das jeweilige Werkzeug.

**Drehen.** Die gebogenen Pfeile in der unteren Leiste oder Foto › Links drehen (⌘Ö) und
Rechts drehen (⌘Ä) rotieren das Foto um 90°. Auf einer amerikanischen Tastatur sind es ⌘[
und ⌘], das Menü zeigt die richtigen Tasten. Der Ausschnitt dreht sich mit. Im Raster gilt
das für die Auswahl, in der Lupe und beim Entwickeln für das angezeigte Bild.
⌘Z macht die Drehung rückgängig. Der Export übernimmt die Drehung. Das Original bleibt unverändert.

**Farbmarkierungen.** Wähle im Bereich Bewertung Rot, Blau, Gelb, Grün oder Cyan.
Der durchgestrichene Kreis entfernt die Farbe. Dieselbe Auswahl findest du unter
Foto › Farbmarkierung und im Kontextmenü des Rasters. Filtere nach Farbe oder
speichere den Filter als Smart-Sammlung. Die Farbmarkierungen gehören zum Katalog
und seinen Sicherungen. Folio schreibt sie weder in XMP noch in exportierte Dateien.

**Bewerten.** Die Tasten 1 bis 5 vergeben Sterne, 0 nimmt sie weg.

**Markieren.** P markiert als ausgewählt, X als abgelehnt, U entfernt die Markierung.

**Weiter zum nächsten Foto.** Schalte „Foto › Automatisch weiter“ ein, dann geht Folio
nach jeder dieser Tasten zum nächsten Foto. Ohne den Schalter tut die Feststelltaste
dasselbe, solange sie an ist. Sind im Raster mehrere Fotos ausgewählt, bleibt die Auswahl.

**Titel und Beschreibung (T).** T, „Foto › Titel und Beschreibung …“ oder die
Sprechblase in der Infoleiste der Lupe öffnen zwei Felder: den Titel, eine Zeile,
und die Beschreibung, die mehrere Zeilen haben darf. Die Eingabetaste im Titel oder
⌘ und Eingabetaste sichern. Haben mehrere Fotos verschiedene Texte, steht
„Unterschiedlich“ im Feld; was du nicht änderst, bleibt bei jedem Foto, wie es ist,
und ein Feld, das du leerst, löscht den Text bei allen. Die Lupe zeigt den Titel in
der Infoleiste und die Beschreibung, wenn der Zeiger darauf ruht. Titel und
Beschreibung, die schon in einer Datei oder ihrem Sidecar stehen (IPTC oder XMP,
etwa aus Lightroom), übernimmt Folio beim Import, wo es selbst noch keine hat.

Im Raster gelten die Tasten für alle ausgewählten Fotos, in der Lupe für das
gezeigte. Dieselben Befehle stehen im Menü „Foto“. Die Taste ? zeigt alle
Tastaturkürzel.

## 6. Ordnen: Sammlungen, Stichwörter, Stapel

**Sammlungen** sind unabhängig von den Ordnern. Ein Foto kann in mehreren liegen.

- *Sammlung:* mit dem **+** neben „Sammlungen“ anlegen, Fotos über
  „Foto › Zur Sammlung hinzufügen“ hineinlegen. Die Entf-Taste nimmt ein Foto wieder
  heraus; es bleibt im Katalog.
- *Smart-Sammlung:* hat stattdessen eine Regel und zeigt immer die Fotos, die dazu
  passen. Lege sie mit „Ablage › Neue Smart-Sammlung …“ oder dem **+** an. Gesetzte
  Filter stehen dann schon als Bedingungen da.

**Die Regel einer Smart-Sammlung.** Wähle, ob Fotos alle Bedingungen erfüllen, mindestens
eine oder keine davon. Eine Bedingung betrifft die Bewertung (mindestens, genau oder
höchstens), die Markierung, eine oder mehrere Farben, ein Stichwort, eine Person,
Gesichter, das Aufnahmedatum, die Kamera, das Objektiv, einen Ordner, eine Sammlung, den
Suchtext, Duplikate oder beschädigte Dateien. + fügt eine Bedingung hinzu, − entfernt
eine. Unten steht, wie viele Fotos passen. Ein Ordner zählt ohne seine Unterordner, ein Stichwort mit denen
darunter. Später änderst du die Regel mit „Ablage › Smart-Sammlung bearbeiten …“ oder
„Bearbeiten …“ im Kontextmenü. Ein Ort von der Karte oder eine Regel in der Regel bleibt
eine einzelne Bedingung, die du nur entfernen kannst. Folio 0.11 und älter zeigt eine
Sammlung mit neuen Teilen in der Regel leer, Folio 0.12 eine mit beschädigten Dateien; der
Tooltip in der Seitenleiste nennt den Grund.

![Die Regel einer Smart-Sammlung mit drei Bedingungen, unten links die Zahl der passenden Fotos](assets/screens/collection-de.webp)

**Sammlungsgruppen.** Eine Gruppe enthält Sammlungen und weitere Gruppen, etwa „Reisen“ mit
einer Gruppe für jede Reise. Lege sie mit „Neue Sammlungsgruppe …“ im **+**-Menü an, in einer
anderen Gruppe über deren Kontextmenü. Eine Gruppe zeigt die Fotos
aller Sammlungen darin, auch die aus den Gruppen in ihr. Ein Foto, das in mehreren davon
liegt, zählt einmal. Der Pfeil klappt eine Gruppe zu. Löschst du eine Gruppe, geht sonst
nichts verloren: Ihr Inhalt rückt eine Ebene höher. Die Befehle im Menü „Ablage“ legen eine
Sammlung in der ausgewählten Gruppe an. Folio 0.11 und älter zeigt alle Sammlungen in einer
Liste.

**Sammlungen und Gruppen verschieben.** Ziehe sie in der Seitenleiste. Ein Rahmen zeigt,
wohin sie kommen:

- auf eine Gruppe: hinein,
- auf eine Sammlung: daneben, also in dieselbe Gruppe,
- auf die Überschrift „Sammlungen“: zurück auf die oberste Ebene.

Eine Gruppe nimmt alles mit, was in ihr liegt. In sich selbst oder in eine Gruppe darin
lässt sie sich nicht legen. „Verschieben nach“ im Kontextmenü macht dasselbe ohne Ziehen,
und ⌘Z nimmt beides zurück.

Die Menüs „Ablage“, „Bearbeiten“ und „Darstellung“ liefert macOS. Sie heißen
„File“, „Edit“ und „View“, wenn das System auf Englisch läuft.

**Stichwörter.** K öffnet für die ausgewählten Fotos den Stichwort-Dialog: Namen
eintippen (mehrere mit Komma getrennt), Vorschläge übernehmen, vorhandene
entfernen. „Island“ und „island“ sind dasselbe Stichwort. Die Seitenleiste listet
alle Stichwörter. Umbenennen gilt für alle Fotos; gibt es den neuen Namen schon,
legt Folio beide zusammen.

**Stichwörter in einer Hierarchie.** Ein Stichwort kann unter einem anderen stehen,
etwa „Island“ unter „Orte“:

- Im Stichwort-Dialog legt „Orte > Island“ beide an und ordnet sie so. Ein
  Stichwort, das schon einen Platz hat, behält ihn.
- In der Seitenleiste legt das Kontextmenü eines Stichworts ein Unterstichwort an
  („Neues Unterstichwort …“) oder ordnet es anders ein („Verschieben nach“).
  „Ablage › Neues Stichwort …“ legt eines unter dem gewählten an.
- Ein Stichwort zeigt auch die Fotos seiner Unterstichwörter, und seine Zahl in der
  Seitenleiste zählt sie mit. Das Suchfeld findet sie auch: „orte“ findet ein Foto
  mit „Island“.
- Ein gelöschtes Stichwort gibt seine Unterstichwörter an das darüber ab.
- Sidecars und Exporte nennen ein Foto mit „Island“ auch unter „Orte“. In den
  Sidecars steht die Hierarchie so, wie Lightroom sie schreibt und liest, und ein
  Import übernimmt sie von dort.

**Stapel** fassen zusammengehörige Fotos zu einem Platz im Raster zusammen, etwa
ein RAW und seine entwickelte Fassung.

- ⌘G stapelt die ausgewählten Fotos, ⇧⌘G löst Stapel auf.
- S klappt alle Stapel auf und wieder zu.
- Ein Filter findet auch Fotos im Inneren eines Stapels: Passt das oberste Foto
  nicht, zeigt Folio das erste passende.

## 7. Aufräumen

**Abgelehnt.** Der Eintrag in der Seitenleiste sammelt alle mit X abgelehnten Fotos.
U nimmt eine Ablehnung zurück. „… aus dem Katalog ausschließen …“ und eine Rückfrage
nehmen die gezeigten Fotos aus dem Katalog, samt Bewertungen, Stichwörtern, Sammlungen
und Entwicklungen. Die Dateien und ihre XMP-Dateien bleiben unverändert auf dem
Laufwerk. Es muss dafür nicht angeschlossen sein.

Ausgeschlossene Fotos bleiben draußen, auch wenn du ihren Ordner erneut hinzufügst; dort
sind sie gekennzeichnet und nicht angehakt. So holst du sie zurück:

- Hake sie beim Hinzufügen ihres Ordners an oder öffne das Foto selbst mit Folio.
- „Ablage › Ausgeschlossene wieder hinzufügen …“ liest alle ein, deren Laufwerk
  angeschlossen ist.
- `folio-cli import --include-excluded` tut das für einen Ordner.

Sie kommen mit dem zurück, was in den Dateien und ihren XMP-Dateien steht. Was du ihnen
nur in Folio gegeben hattest, ist weg. Liegt unter demselben Namen inzwischen ein anderes
Foto, liest Folio es ganz normal ein.

Warte vor dem Ausschließen, bis Suche und Seitenleiste aktualisiert sind. Folio merkt
sich die Fotos, die bei der Rückfrage zu sehen waren, und prüft ihre Ablehnung nochmals.

**Duplikate** zeigt mögliche Duplikate: Dateien, bei denen Größe, erstes und letztes
Megabyte übereinstimmen. Eine davon kann dazwischen trotzdem beschädigt sein. Lösche also
keine Kopie im Finder, nur weil sie hier steht. „Überzählige ablehnen“ vergleicht die
vollständigen Dateien im gesamten Katalog. Fehlende, unlesbare oder verschiedene
Dateien und Gruppen mit unterschiedlicher Entwicklung, Beschriftung oder
benannten Gesichtern bleiben zur Prüfung unter „Aktivität“ stehen. In bestätigten
Gruppen übernimmt die verbleibende Kopie Stichwörter, Sammlungen und beste Bewertung.

**Beschädigte Dateien** steht in der Seitenleiste, sobald Folio welche kennt. Hier liegen
Fotos, deren Datei unvollständig ist oder deren RAW-Daten beschädigt sind. Was zutrifft,
sagen die Fotodetails unter „Zustand“. Das Bild im Raster ist oft nur noch die
eingebettete Vorschau. Reparieren kann Folio solche Dateien nicht: Hole sie aus einem
Backup an denselben Ort und wähle „Erneut prüfen“. Ist die Datei heil, verschwindet der
Vermerk.

Der Import sieht nur nach, ob neue Dateien vollständig sind. „Foto › Originale auf Schäden
prüfen“ liest auch die RAW-Daten, für die Auswahl oder, wenn kein Foto ausgewählt ist, für
alle gezeigten Fotos. Damit prüfst du auch, was schon lange im Katalog ist. Die Dateien
werden nur gelesen, ihr Laufwerk muss angeschlossen sein. Bei
einem großen Bestand dauert das: 69.525 RAWs und TIFFs auf einer externen SSD brauchten auf
einem Mac mit M4 Pro, der nebenher viel zu tun hatte, 36 Minuten. Unter „Aktivität“ kannst
du die Prüfung abbrechen; was schon geprüft ist, bleibt vermerkt.

| Format | Ist die Datei vollständig? | Sind die RAW-Daten heil? |
| --- | --- | --- |
| CR2, verlustfrei komprimiertes DNG | wird geprüft | wird geprüft |
| ARW, NEF, RAF, TIFF, andere DNGs | wird geprüft | nicht prüfbar |
| CR3, ORF, RW2, JPEG, HEIC, PNG | nicht prüfbar | nicht prüfbar |

## 8. Entwickeln

D öffnet die Entwickeln-Ansicht für das gewählte Foto. Jede Änderung ist nur eine
Einstellung im Katalog: Das Original bleibt, wie es ist, und jeder Schritt lässt
sich zurücknehmen (⌘Z) oder ganz zurücksetzen.

Folio verwendet Prozessversion 1, auch für ältere Bearbeitungen ohne
Versionsnummer. Benötigt eine Bearbeitung eine andere Version, kann Folio
sie nicht berechnen. Der Export meldet das Foto und fährt mit den übrigen
fort. Öffne den Katalog zum Exportieren in einer passenden Folio-Version.
Entwickeln zeigt einen Hinweis und schützt die Einstellungen vor Änderungen.
Enthält eine Auswahl ein solches Foto, bleiben beim Einfügen, Drehen und
Zurücksetzen alle ausgewählten Fotos unverändert. Auch Vorgaben mit nicht
unterstützten Einstellungen lassen sich nicht überschreiben.

Neue Bearbeitungen speichern die aktuelle Version. Bei älteren Bearbeitungen
ohne Nummer wähle in Entwickeln unter den Vorgaben **Version 1 festhalten …**.
Das Bild verwendet bereits Version 1 und bleibt gleich. Abbrechen lässt die
Bearbeitung unverändert. Bestätigen ergänzt die Nummer, ⌘Z entfernt sie wieder.
Vorgaben und eingefügte Einstellungen behalten die Version des Zielfotos bei.

**Sieht ein Bild immer gleich aus?** Die Prozessversion legt fest, wie
Folio die Regler auswertet. Das RAW dekodiert weiterhin Core Image auf
dem Mac. Nach einem macOS-Update oder bei einem anderen Kameramodell
können Rauschminderung, Helligkeit und Farben abweichen. Vergleiche
dasselbe Original bei gleicher Größe und mit demselben Farbprofil.
Eine Smart-Vorschau enthält bereits eine Tonwertkurve.

Ein von Folio exportiertes lineares DNG enthält entwickelte Bildpunkte. Andere Programme können
eine eigene Tonwertkurve anwenden oder die Belichtung anders auslegen.
Wenn es bei der Weitergabe auf das Aussehen ankommt, bewahre zusätzlich
ein 16-Bit-TIFF in voller Größe mit Farbprofil auf. Prüfe vor einem
Systemwechsel einige typische Fotos.

Auch unbekannte Einstellungen innerhalb einer Bearbeitung sind geschützt,
selbst bei Version 1. Der Import behält das ursprüngliche Rezept. Beim
Ändern von Bewertungen oder Stichwörtern in einer XMP-Datei bleibt ein dort
vorhandenes unbekanntes Rezept erhalten. Kann Folio den Bildausschnitt nicht
prüfen, lässt es die Positionen von Gesichtern weg.

![Die Ansicht Entwickeln mit dem Foto in der Mitte und Histogramm und Reglern rechts](assets/screens/develop-de.webp)

Unter **Kurvenpunkte** kannst du Punkte mit der Tastatur hinzufügen und entfernen
sowie Eingang und Ausgang ändern. An den beiden Enden bleibt der Eingang fest.
**Ausschnitt in Prozent** ändert den linken und oberen Rand, Breite und Höhe.
Eine Größenänderung stellt das Seitenverhältnis auf Frei. ⌘Z und ⇧⌘Z gelten auch
für Bewertung, Markierung, Einfügen und Zurücksetzen. Nach einem Filterwechsel
wirkt jeder Schritt auf die ursprünglich gewählten Fotos.

**Regler rechts.** Ein Klick auf eine Überschrift klappt den Bereich auf oder zu.
Ein Doppelklick auf den Griff, die Reglerbahn, den Namen oder den Zahlenwert
setzt nur diesen Regler zurück. Wenn du etwa **Schärfen** zurücksetzt, bleibt
der **Radius** unverändert. Mit ⌘Z machst du das Zurücksetzen rückgängig.

**Temperatur** und **Tönung** kehren einzeln zu ihrem Ausgangswert zurück.
Bei einer Smart-Vorschau nutzt Folio die Kamerawerte, sofern sie mit der
Bearbeitung gespeichert wurden. **Wie Aufnahme** setzt beide Regler zurück.

| Bereich | Regler |
| --- | --- |
| Weißabgleich | Temperatur, Tönung, „Wie Aufnahme“ |
| Tonwerte | Belichtung, Kontrast, Lichter, Tiefen, Weiß, Schwarz |
| Präsenz | Dynamik, Sättigung |
| Schwarzweiß | Filtervorgaben, Kanalmixer, Farbhelligkeit und Teiltonung |
| Gradationskurve | Für alle Kanäle oder Rot, Grün, Blau. Ziehen an der Kurve setzt einen Punkt und verschiebt ihn; aus dem Feld herausgezogen verschwindet er |
| Farbe (HSL) | Farbton, Sättigung und Luminanz für acht Farben |
| Details | Schärfen mit Radius, Rauschen, Farbrauschen |
| Lokale Anpassungen | Verlauf, Radial, Motiv, Himmel, Pinsel und Luminanzmaske, siehe unten |

**DNG aus DxO PureRAW.** Diese Dateien sind schon entrauscht und nicht mehr in
einzelne Farbpunkte des Sensors zerlegt (lineares DNG). Der Regler „Rauschen“
wirkt bei ihnen als eigener Filter, „Farbrauschen“ fehlt, weil Apples RAW-Decoder
es für solche Dateien nicht anbietet. Meist braucht ein PureRAW-DNG keines von
beiden.

**Beschnittwarnungen.** Ein gefülltes Dreieck im Histogramm zeigt beschnittene
Tonwerte an. Klicke links, um beschnittene Tiefen blau zu markieren, oder rechts,
um beschnittene Lichter rot zu markieren. Ein weiterer Klick schaltet die jeweilige
Warnung aus. Folio merkt sich beide Einstellungen. Die Warnungen prüfen einzelne
RGB-Kanäle der angezeigten Vorschau. Treffen beide zu, hat Rot Vorrang. Im Raster
erscheinen die Warnungen auf der aktuellen Miniatur. Der Export bleibt frei davon.

Eine Änderung beendet den Vergleich **Vorher**, damit du die Bearbeitung siehst.
HSL wirkt nur im gewählten Farbbereich. Erhöhe zuerst die Schärfe, um den Radius
einzustellen. Zoome hinein, um feine Details zu beurteilen.

**Schwarzweiß.** Wähle **S/W** für ein
Schwarzweißbild oder **Farbe**, um die Helligkeit bei erhaltener Farbe zu
ändern. Mit **Aus** vergleichst du das Ergebnis mit dem Foto vor der Umwandlung.

1. Probiere bei einer Landschaft mit weißen Wolken **Orange**, um den blauen
   Himmel abzudunkeln. Vergleiche mit **Blau**, um die Zeichnung im Himmel zu
   beurteilen. **Neutral** nutzt die Luminanz. Cyan, Magenta und Gelb mitteln je
   zwei Kanäle. Der **IR-Look** simuliert helles Laub mit mehr Grün. Er kann
   kein Infrarotlicht zurückholen, das die Kamera nicht aufgenommen hat.
2. **Stärke** reicht von neutral bei 0 über die aktuelle Mischung bei 100 bis
   zu stärker getrennten Tonwerten darüber. Im **Kanalmixer** ergeben die
   Gewichte immer 100 %. Mit **Helligkeit** verschiebst du auch Grauwerte in
   Blendenstufen. Achte besonders bei negativen Gewichten auf die Warndreiecke.
3. Unter **Farben aufhellen oder abdunkeln** stimmst du acht Farbbereiche ab.
   Beginne bei der **Teiltonung** mit Sepia, Kühl oder Kalt / warm. Stelle
   Stärke und Farbton für Tiefen und Lichter getrennt ein. Bei Stärke null
   entfällt der jeweilige Farbton.
4. **Variante** probiert eine andere Mischung. Vergleiche die Varianten mit
   Rückgängig und Wiederholen. Das Lesezeichen speichert nur die Mischung
   unter einem Namen auf diesem Mac. Für alle Einstellungen zusammen nimm
   eine Entwicklungsvorgabe. **Zurücksetzen** setzt diesen Mixer zurück.

**Freistellen (R).** Blendet den Rahmen ein: an den Griffen ziehen, ein
Seitenverhältnis wählen (Frei, Original, 1 : 1, 3 : 2, 4 : 3, 5 : 4, 16 : 9), mit
„Ausrichten“ den Horizont gerade stellen, in Vierteldrehungen drehen. Eingabetaste,
Esc oder „Fertig“ schließen das Werkzeug. Hier drehst du auch ein Hochformat, das
auf der Seite liegt, weil Folio in der Datei keine Angabe zur Lage findet:
„Links drehen“ oder „Rechts drehen“, dann „Fertig“.

**Lokale Anpassungen** ändern nur einen Teil des Bildes, jeweils mit Belichtung,
Kontrast, Sättigung und Wärme:

- *Verlauf:* läuft von einem Punkt (volle Wirkung) zu einem zweiten (keine), etwa
  für einen zu hellen Himmel.
- *Radial:* eine Ellipse mit weicher Kante.
- *Motiv:* Folio erkennt das Motiv im Vordergrund selbst. „Umkehren“ wirkt
  stattdessen auf den Hintergrund.
- *Himmel* erkennt den Himmel auf deinem Mac.
  Prüfe das magentafarbene **Overlay** am Horizont. Anfangs stehen alle
  Korrekturen auf null. Senke die **Belichtung** etwas, um Details in den
  Wolken hervorzuheben. **Weiche Kante** glättet den Übergang. **Umkehren**
  wählt den Rest des Fotos aus. **Maske** zeigt die Auswahl in Graustufen,
  **Foto** das Ergebnis.
- *Pinsel:* Du malst die Maske mit der Maus. Der Kreis zeigt die Größe, die Tasten
  [ und ] oder der Regler „Größe“ ändern sie, „Weiche Kante“ den Übergang. Mit
  gedrückter Wahltaste oder mit „Radieren“ nimmt der Pinsel Gemaltes wieder weg,
  „Leeren“ nimmt alles weg. Esc beendet das Malen, „Malen“ setzt es fort. Jeder
  Strich lässt sich mit ⌘Z zurücknehmen. Die Striche liegen auf dem Foto, nicht
  auf dem Ausschnitt: Ein späterer Ausschnitt oder eine Drehung verschiebt sie
  nicht.

**Himmelsauswahl prüfen.** Achte auf feine Äste, Spiegelungen und offene
Wasserflächen, besonders wenn der Horizont außerhalb des Bildes liegt.
Erkennt Folio keinen Himmel, legt es keine Maske an. Du kannst den Bereich
mit dem **Pinsel** auswählen. Beim Einfügen von Einstellungen sucht Folio
den Himmel auf jedem Foto neu. Wo es keinen erkennt, bleibt die Himmelsmaske
auch mit **Umkehren** wirkungslos. Hast du mit einer Smart-Vorschau gearbeitet,
prüfe die Auswahl noch einmal am Original. Öffne diese Bearbeitungen mit
0.11.0 oder neuer. Version 0.10.1 kann eine Himmelsmaske als Verlauf deuten.

**Luminanzmaske.** Um in einem hellen Himmel
mehr Zeichnung sichtbar zu machen, öffne **Lokale Anpassungen › Luminanzmaske**.
Zuerst siehst du die Auswahl in Graustufen. Bei Weiß wirkt die Anpassung voll,
bei Schwarz gar nicht, bei Grau anteilig. Eine neue Maske lässt das Foto zunächst
unverändert.

1. Wähle **Lichter** und probiere Stufe **2** oder **3**. Je höher die Stufe,
   desto stärker beschränkt sich die Auswahl auf die hellsten Stellen.
   **Tiefen** funktioniert entsprechend für dunkle Schatten. **Mitteltöne**
   wirkt anfangs sanft und erfasst bei höheren Stufen einen breiteren Bereich.
   **Umkehren** kehrt die Auswahl um.
2. Senke die **Belichtung** etwas. Sobald du einen Regler bewegst, siehst du
   wieder das Foto. Mit **Maske** prüfst du die Auswahl erneut.
   Die Warnfarben für beschnittene Tonwerte bleiben in der Maskenvorschau aus.
3. Prüfe auch andere helle Stellen. Die Maske folgt der Helligkeit im ganzen
   Bild. Globale Tonwertänderungen verschieben die Auswahl, lokale Anpassungen
   lassen sie unverändert. Beim Übertragen auf ein anderes Foto berechnet
   Folio die Auswahl für dieses Foto neu.

**Auswahl nach Helligkeit oder Farbe.** Wähle **Foto**, **Maske**
oder **Overlay**. Magenta zeigt die ausgewählten Pixel. Bei Verlauf, Motiv, Himmel und
Pinsel schränkt **Ton- oder Farbauswahl** die Form weiter ein.

- Als **Quelle** dienen die globale Mischung, die Luminanz vor S/W, ein Farb-
  oder Komplementärkanal, Sättigung, Dynamik, Farbton, Kanten oder Struktur.
  Wähle **Farbton** und klicke mit der Pipette ins Farbbild. Stelle die Toleranz
  ein. Das geht auch bei einem Schwarzweißbild. **Quellfarbe verwenden** holt
  in der Auswahl die Farbe aus dem Bild vor den lokalen Änderungen zurück.
- **Stufen** nutzt die fünf Stärken von oben. **Zone** wählt die Helligkeit
  um eine Mitte aus. Wähle eines von elf Feldern oder nimm die Helligkeit mit
  der Pipette auf und stelle die Breite ein. **Bereich** wählt zwischen zwei
  Grenzen aus. **Übergang** macht die Ränder weich. **Maske verfeinern** ändert
  Deckung und Weichzeichnung. Umkehren wirkt auf die gesamte Auswahl.
- **Mit Maske** verbindet die Auswahl mit einer früheren Maske. Bilde die
  Schnittmenge, addiere, ziehe ab oder bilde die Differenz. Um nur helle
  Stellen eines Gesichts aufzuhellen, erstelle eine Motivmaske, blende ihre
  Wirkung mit dem Auge aus und bilde die Schnittmenge mit einer neuen
  Lichtermaske. Die Auswahl der ausgeblendeten Maske bleibt verfügbar.
  Löschen entfernt die Verknüpfung. Das Doppelfenster dupliziert eine Maske.
- Mit **Im Foto ziehen** legst du einen Verlauf fest. Bei Radial ziehst du vom
  Mittelpunkt zur Ecke des Rechtecks um die Ellipse. Probiere ein weiches Band
  oder einen gespiegelten Verlauf und verschiebe den Mittelpunkt. Für einen
  Verlauf in die Transparenz wähle unter **Farbfläche** Schwarz, Weiß oder eine Farbe.
- Beim Pinsel begrenzt **Deckkraft** jeden Strich. **Fluss** bestimmt den
  Farbauftrag innerhalb des Strichs, **Härte** den Rand. Umschalt-Klick verbindet
  mit dem letzten Punkt. Die nummerierten Plätze speichern Größe und Pinselspitze
  auf diesem Mac. Klicke auf einen leeren Platz zum Sichern, auf einen belegten
  zum Laden. Über das Menü überschreibst oder löschst du ihn.
- Unter **Mischmodi vergleichen** zeigt der Mauszeiger die Vorschau. Klicken
  übernimmt den Modus. Du kannst dir je Modus die Deckkraft merken lassen.
  **Lokales Schwarzweiß** bietet der Auswahl einen eigenen Mixer. Mit der
  **lokalen Gradationskurve** änderst du den Kontrast in der Maske. Nutze
  **Quellfarbe verwenden** für eine zweite Umwandlung in einem Schwarzweißbild.

**Maske als TIFF sichern …** schreibt die gedrehte und zugeschnittene Auswahl
als eigene Graustufendatei mit 16 Bit. Ist das Original offline, begrenzt die
Smart-Vorschau die Auflösung. Beim normalen Export erscheint das bearbeitete
Foto. Folio speichert die Einstellungen bei der Entwicklung und auf Wunsch
im XMP-Sidecar. Ältere Versionen können die neuen Masken und Mischungen
übergehen oder falsch darstellen. Öffne sie mit derselben oder einer neueren
Version.

**Vergleichen.** M oder die Taste `\` gedrückt halten zeigt das Foto, wie es kam.

Ein Punkt neben dem Namen eines Abschnitts zeigt, dass du dort etwas geändert
hast. Der gebogene Pfeil rechts setzt nur diesen Abschnitt zurück, auch wenn er
zugeklappt ist. Ist dort nichts geändert, ist der Pfeil blass. Bei „Lokale
Anpassungen“ entfernt er alle Masken. ⌘Z holt die Einstellungen wieder.

**Auf andere Fotos übertragen.**

- „Kopieren“ (⇧⌘C) und „Einfügen“ (⇧⌘V) übertragen die Einstellungen auf das
  gezeigte oder die ausgewählten Fotos. Der Ausschnitt wird nicht übertragen.
- *Vorgaben* sind benannte Einstellungen: „Als Vorgabe sichern …“ und „Vorgabe
  anwenden“ im Menü „Entwickeln“ oder im Menü „Vorgaben“ über den Reglern. Sie gelten
  für jeden Katalog auf diesem Mac. Folio übernimmt die Vorgaben eines Katalogs, wenn
  du ihn öffnest. Haben zwei denselben Namen, aber verschiedene Einstellungen, behält
  Folio beide und nummeriert eine davon.
- „Entwicklung zurücksetzen“ setzt die Fotos auf den Stand der Aufnahme.

Entwickelte Fotos tragen im Raster ein Zeichen ◐. Miniatur und Vorschau folgen der
Entwicklung kurz nach dem Verlassen der Ansicht.

## 9. Externe RAW-Entwickler und Bildbearbeitungen

Folio kann Fotos an ein anderes Programm übergeben und zurückholen, was es daraus
macht. Es gibt zwei Arten von Programmen. Sie unterscheiden sich darin, was sie
bekommen:

| | Bekommt | Beispiel |
| --- | --- | --- |
| RAW-Entwickler | das Original | DxO PureRAW |
| Bildbearbeitung | das entwickelte Foto als TIFF | Affinity |

**Einrichten.** Einstellungen › Externe Entwickler › „App hinzufügen …“. „Bekommt“
sagt, zu welcher Art das Programm gehört. Ein installiertes DxO PureRAW und ein
installiertes Affinity trägt Folio selbst ein. Die Liste gilt für alle Kataloge auf
diesem Mac; ein anderer Katalog übernimmt Änderungen, wenn Folio ihn öffnet. Wartet er
noch auf Ergebnisse eines entfernten Entwicklers, behält er ihn bis dahin.

**Übergeben.** „Foto › Bearbeiten in“ oder das Kontextmenü im Raster.

**RAW-Entwickler.** Folio übergibt immer das Original, auch wenn eine entwickelte
Fassung ausgewählt ist. In den Einstellungen steht, wo das Programm seine Ergebnisse
ablegt (Unterordner beim Original, neben dem Original oder ein fester Ordner) und welche
Dateitypen zählen. Solange Übergaben offen sind, beobachtet Folio die Ergebnisordner
und holt fertige Dateien von selbst ab. „Foto › Ergebnisse abholen“ tut dasselbe auf
Knopfdruck. Das Ergebnis kommt in den Katalog, wird mit seinem Original gestapelt, liegt
oben und übernimmt Bewertung, Markierung, Farbe, Titel, Beschreibung und Stichwörter,
soweit es selbst keine hat. Deine Entwicklung übernimmt es nicht, denn die war für das
RAW gemacht; mit ⇧⌘C und ⇧⌘V kopierst du sie.

**In PureRAW anfangen.** Du musst nicht in Folio beginnen. Wähle in PureRAW für die
fertigen Fotos „Export to application“ (an eine App übergeben), dann „Select software“
und Folio. Folio holt die Ergebnisse in den Katalog, geht in ihren Ordner und wählt sie
aus. Entwickelst du gerade ein Foto, bleibt Folio dort und importiert nur.

**Stapeln beim Import.** Folio stapelt das Ergebnis eines RAW-Entwicklers auf sein RAW,
sobald es eines von beiden importiert, in jeder Reihenfolge und aus jedem Ordner. Drei
Dinge müssen passen: Die Datei nennt das Programm, das sie geschrieben hat, ihr Name
beginnt mit dem des RAWs (`IMG_0042-DxO.dng` zu `IMG_0042.CR2`), und die Aufnahmezeit
ist dieselbe. Passen mehrere RAWs gleich gut, stapelt Folio nichts und sagt es dir.
„Foto › Ältere Ergebnisse suchen“ tut dasselbe für Fotos, die schon im Katalog sind,
und sieht auch die Ergebnisordner durch.

**Bildbearbeitungen.** Folio schreibt das Foto so, wie du es entwickelt hast, in ein
TIFF mit 16 Bit in Display P3 und voller Größe, nennt es `…-Edit.tif` und öffnet es. Wo
diese Dateien liegen, steht in den Einstellungen; anfangs liegen sie neben dem Original.
Das TIFF wird sofort mit seinem Foto gestapelt, liegt oben und übernimmt Bewertung,
Markierung, Farbe und Stichwörter.

- **Jedes Sichern kommt an.** Sicherst du in der Bildbearbeitung, zeigt Folio das neue
  Bild ein paar Sekunden später, egal wie lange das Öffnen her ist. Was du sicherst,
  während Folio geschlossen oder das Laufwerk nicht da ist, liest es beim nächsten Start
  oder sobald das Laufwerk wieder da ist.
- **Ebenen behalten.** Affinity fragt beim ersten Sichern nach. Wähle „Save with
  layers“ (mit Ebenen sichern): Das schreibt in dieselbe Datei. Einer Datei, die du
  unter anderem Namen oder als Affinity-Dokument sicherst, folgt Folio nicht.
- **Weiterbearbeiten.** „Bearbeiten in“ für ein solches TIFF öffnet die Datei selbst,
  mit ihren Ebenen. Nimm dafür das TIFF und nicht das Foto darunter, denn daraus
  entsteht eine weitere Kopie, `…-Edit-2.tif`.
- **Was Folio behält.** Aus der gesicherten Datei kommt nur das Bild. Bewertung,
  Stichwörter, Titel und Beschreibung bleiben, wie sie in Folio sind.
- **Eine Kopie entwickeln.** Auch das TIFF lässt sich in Folio entwickeln. Die
  Bildbearbeitung sieht davon nichts: Sie bekommt die Datei, wie sie ist, und deine
  Einstellungen bleiben in Folio obenauf.

Ein TIFF aus einem Foto mit 24 Megapixeln hat etwa 145 MB, mit Ebenen mehr. Bei mehr
als zehn Fotos auf einmal fragt Folio vorher nach. Ein Foto, dessen Original auf einem
nicht angeschlossenen Laufwerk liegt, lässt sich nicht in einer Bildbearbeitung öffnen.

## 10. Karte, ähnliche Fotos, Personen

**Karte (M).** Zeigt, wo die Fotos aufgenommen wurden, die gerade zum Filter
passen. Nahe beieinander liegende Fotos teilen sich eine Marke mit ihrer Anzahl;
beim Hineinzoomen teilen sich die Marken auf. Ein Klick auf eine Marke zeigt ihre
Fotos im Raster. In der Filterleiste steht dann „Ort“, ein Klick darauf hebt die
Wahl auf. Auf der Karte erscheinen nur Fotos, in denen die Kamera den Aufnahmeort
gespeichert hat; ein Foto, das ohne GPS-Empfang entstanden ist, hat keinen Ort. Die
Karte braucht eine Internetverbindung.

**Bildanalyse.** „Ähnliche Fotos“ und alles über Personen brauchen die
Bildanalyse. Sie ist anfangs aus. Eingeschaltet (Einstellungen › Allgemein ›
Bildanalyse) sieht sich Folio einmal die Miniatur jedes Fotos an und merkt sich,
wie es aussieht. Gesichter sucht es in der Standard-Vorschau, wo es eine gibt,
sonst in der Miniatur; dort entgehen ihm kleine Gesichter. Das geschieht im
Hintergrund auf diesem Mac, nichts wird übertragen. Neue Fotos kommen nach jedem
Import dazu.

**Ähnliche Fotos zeigen** (Menü „Foto“). Zeigt zum gewählten Foto die Fotos des
ganzen Katalogs, die ihm ähnlich sehen: dasselbe Motiv, dieselbe Szene, eine
Serie. In der Filterleiste steht dann „Ähnliche Fotos“.

**Personen benennen.** Die Lupe zeigt über der Infoleiste die Gesichter des Fotos,
von links nach rechts; die Taste mit dem Personensymbol in der Infoleiste blendet
sie aus und ein. Ein Klick auf ein Gesicht fragt nach dem Namen: eintippen oder
eine schon benannte Person wählen. Sieht ein Gesicht einer benannten Person
ähnlich, steht darunter „Name?“ mit ✓ und ✗. ✗ heißt „nicht diese Person“, und
Folio fragt danach nicht mehr.

- Folio ordnet nie selbst zu, es schlägt nur vor. Seine Merkmale beschreiben, wie
  ein Bildausschnitt aussieht, nicht ein Gesicht im Besonderen: Licht und
  Umgebung zählen mit, zwei Menschen auf demselben Foto sehen sich darin oft
  ähnlicher als ein Mensch auf zwei Fotos. Prüfe jeden Vorschlag.
- Wer auf einem Foto schon benannt ist, wird für ein anderes Gesicht desselben
  Fotos nicht vorgeschlagen.
- Die Seitenleiste listet unter „Personen“ alle Benannten mit der Zahl ihrer Fotos.
  Ein Klick zeigt ihre Fotos, der Name findet sie auch im Suchfeld, und eine
  Smart-Sammlung kann eine Person zur Regel haben.
- Im Kontextmenü einer Person zeigt „Vorschläge prüfen …“ die Gesichter ohne Namen,
  die ihr am ähnlichsten sehen, mit ✓ und ✗ an jedem. Dort stehen auch
  „Umbenennen …“ (ein Name, den es schon gibt, legt beide zusammen) und
  „Löschen …“ (die Gesichter verlieren den Namen, die Fotos bleiben).
- Sidecars und Exporte nennen die Personen eines Fotos (IPTC „Person im Bild“) und,
  solange das Foto ohne Ausschnitt und Drehung entwickelt ist, wo ihre Gesichter
  sind: als Gesichtsrahmen nach dem Standard der Metadata Working Group, den auch
  Lightroom und digiKam schreiben. Ob diese Programme Folios Rahmen lesen, ist noch
  nicht ausprobiert.
- Nennt eine Datei oder ihr Sidecar beim Import schon Personen mit Gesichtsrahmen,
  übernimmt Folio sie. Liegt ein Rahmen auf einem Gesicht, das die Bildanalyse
  gefunden hat, bekommt dieses den Namen; sonst kommt ein Gesicht dazu.

Das Menü „Personen“ in der Filterleiste zeigt Fotos mit oder ohne Gesichter.

## 11. Exportieren

„Ablage › Exportieren …“ (⇧⌘E) exportiert die ausgewählten Fotos, ohne Auswahl alle
gezeigten, so wie sie entwickelt sind.

![Der Exportdialog mit „Privat teilen“, Format, Qualität, Größe und Metadaten](assets/screens/export-de.webp)

| Einstellung | Bedeutung |
| --- | --- |
| Format | JPEG, HEIC, TIFF (16 Bit), PNG oder DNG |
| Qualität | Für JPEG und HEIC |
| Farbtiefe | Für PNG: 8 Bit je Farbkanal fürs Web, 16 Bit zum Weiterbearbeiten |
| Farbprofil | sRGB für Web und Druckdienste, Display P3 für Apple-Geräte; nicht für DNG |
| Größe | Originalgröße oder eine lange Kante in Pixeln |
| Nachschärfen | Gleicht die Unschärfe des Verkleinerns aus |
| Privat teilen | Dateien ab 0001 nummerieren und Metadaten aus Foto und Katalog sowie das Wasserzeichen weglassen. Gesichter und Orte können im Bild erkennbar bleiben. |
| Metadaten mitgeben | Aufnahmedaten, Kamera, Stichwörter, Bewertung, Titel und Beschreibung |
| Aufnahmeort mitgeben | Abschalten, bevor ein Foto ins Netz geht |
| Personen mitgeben | Die Namen der Personen und, ohne Ausschnitt und Drehung, wo ihre Gesichter sind. Abschalten, wenn Fremde nicht erfahren sollen, wer auf dem Foto ist |
| Dateiname | Vorlage mit Platzhaltern, siehe unten |
| Wasserzeichen | Text unten rechts im Bild |

**Privat teilen** ist anfangs ausgeschaltet. Beim Ausschalten kehren deine
Einstellungen für Metadaten, Dateinamen und Wasserzeichen zurück. Folio merkt
sich die Auswahl einschließlich „Privat teilen“ erst nach Bestätigung des
Zielordners. Abbrechen im Exportdialog verwirft Änderungen. Zurücksetzen stellt
die Vorgaben im Dialog wieder her.

Platzhalter im Dateinamen: `{name}` Originalname, `{date}` Datum, `{time}` Uhrzeit,
`{seq}` laufende Nummer, `{rating}` Sterne. Beispiel: `{date}_{name}` ergibt
`2025-03-02_IMG_0042.jpg`.

**PNG mit 16 Bit** enthält dasselbe Bild wie ein TIFF, verlustfrei komprimiert. Bei
18 Megapixeln hat eine Datei rund 100 MB statt 27 MB mit 8 Bit, und ein Foto
dauert etwa drei Sekunden. JPEG und HEIC haben immer 8 Bit je Farbkanal, TIFF und
DNG 16.

**DNG** ist zum Weiterbearbeiten in einem RAW-Entwickler gedacht. Geprüft ist das
mit RawTherapee; Lightroom und Adobe Camera Raw lesen lineare DNGs ebenfalls, mit
Folios Dateien ausprobiert ist das noch nicht. Folio schreibt das entwickelte Bild
als lineares DNG: 16 Bit je Farbe, verlustfrei komprimiert, mit einer Vorschau im
JPEG-Format. Weißabgleich, Belichtung, Ausschnitt und alle anderen Einstellungen
sind darin schon angewandt; die Sensordaten der Kamera enthält die Datei nicht, sie
ersetzt das RAW also nicht. Mit „Metadaten mitgeben“ kann die Datei Kamera,
Aufnahmedaten, Stichwörter, Bewertung, Titel, Beschreibung und Personen enthalten.

Beim Import und Export eines DNG bleibt die
Zeitverschiebung der Aufnahme gegenüber UTC erhalten. Mit Metadaten übernimmt
Folio den bekannten Namen des Kamera-RAWs, auch beim erneuten Export eines DNG.
Bei einer Smart-Vorschau entfällt der Name. Ohne Metadaten lässt Folio auch
dieses Feld weg. Soll der Name des Originals auch im Dateinamen der Ausgabe
verborgen bleiben, als Vorlage `{seq}` wählen. Auch sehr kleine RAW-Exporte
zeigen den ganzen gewählten Ausschnitt oder das ganze Bild. Bei neu exportierten
DNGs entfallen die Warnungen von ExifTool zur fehlenden XMP-Pakethülle und
zum Feldtyp der IPTC-Daten.

Beim Verkleinern eines linearen DNGs, etwa aus DxO PureRAW, vermeidet Folio
jetzt den dunklen, ein Pixel breiten Rand, der bei Größen wie 1024 × 683
auftreten konnte. Wenn ein älterer Export diesen Rand hat, exportiere das
Original mit denselben Einstellungen erneut.

**Kleine DNGs.** LibRaw und RawTherapee 5.13
zeigen neue schmale Exporte wie ein Hochformat mit 213 × 320 Pixeln ohne
Zeilenversatz. Zeigt ein älterer Export dort Streifen, exportiere das Bild
erneut aus Folio.

LibRaw 0.22.2 und RawTherapee 5.13 benötigen für DNGs **mindestens 22 Pixel
an jeder Seite**. Ein DNG mit 32 × 22 Pixeln öffnen beide. Schon 32 × 21
oder 21 × 32 Pixel sind zu klein. Folio behält die gewünschten Maße bei
und öffnet das DNG bis hinunter zu 1 × 1 Pixel.

Wähle für RawTherapee in Folio **TIFF** und **sRGB** und behalte Ausschnitt
und Exportgröße bei. Folio schreibt 16 Bit je Farbkanal. Hast du bereits
ein so kleines DNG, öffne es in Folio und exportiere es in Originalgröße
als TIFF. Wähle in RawTherapee **Neutral** und lass das DNG-Profil mit
+0,5 EV weg. RawTherapee behielt im Test alle 102 Bildgrößen bei.
LibRaw selbst kann diese TIFFs nicht lesen.

Folio schreibt DNGs mit mindestens 100 KiB, damit macOS das Hauptbild erkennt.
Auch ältere, kleinere Exporte öffnet Folio in voller Auflösung, ohne die Datei
zu verändern. Hat ein früherer Export bereits nur die Miniatur gespeichert,
exportiere das Bild erneut aus dem unversehrten Original.

- Beim erneuten Öffnen dieser Exporte schaltet Folio Apples Farbumfangsanpassung
  und Kontrastverstärkung aus. Andere Programme können mit Apples Voreinstellungen
  kräftige Farben dämpfen. Eine Miniatur kann das eingebettete JPEG zeigen.
- Soll das Bild in mehreren Programmen möglichst gleich aussehen, exportiere
  ein 16-Bit-TIFF mit Farbprofil und öffne es in einem Programm mit Farbmanagement.
- Was im entwickelten Bild heller als Weiß ist, ist abgeschnitten, wie bei TIFF.
- Eine DNG-Datei in voller Größe ist etwa dreimal so groß wie das RAW, bei 18 bis
  24 Megapixeln 65 bis 100 MB: so groß wie die DNGs von DxO PureRAW und gut halb
  so groß wie ein TIFF. Ein Foto braucht rund zwei Sekunden.

**Weißabgleich.** Folio behält das D65-Profil.
Wenn du ein Folio-DNG wieder öffnest, stellt „Wie Aufnahme“ die Farben
des Exports wieder her. Den ursprünglichen Weißabgleich der Kamera änderst
du am Kamera-RAW. Mit dem aktuellen Profil zeigte Adobes DNG SDK einen
Farbstich. Ein Versuchsprofil mit zwei Weißpunkten (D50 und D65) beseitigte
ihn. Dann hatte der Temperaturregler zwischen 5000 und 6500 K in Folio und
im SDK aber kaum noch Wirkung. Lightroom und Adobe Camera Raw sind weiterhin
ungeprüft.

**RawTherapee 5.13.** Mit dem Bearbeitungsprofil „Neutral“ erscheinen
Folio-DNGs eine halbe Blende zu dunkel. Mit dem optionalen Teilprofil
kannst du die Helligkeit vor der Bearbeitung an Folio angleichen.

1. Speichere [Folio-Neutral-Plus-0.5.pp3](../profiles/rawtherapee/Folio-Neutral-Plus-0.5.pp3)
   als `.pp3`-Datei. Wähle auf GitHub „Download raw file“.
2. Öffne ein frisch exportiertes Folio-DNG und wähle unter „Bearbeitungsprofile“
   **Neutral**. Lass die Taste zum Auffüllen fehlender Werte ausgeschaltet.
   Wähle über „Profil aus Datei laden“ die gespeicherte `.pp3`-Datei. Sie
   setzt die Belichtungskorrektur auf **+0,5 EV**, schaltet die automatische
   Belichtung und den Histogrammabgleich aus und wählt für die Ausgabe
   `RTv4_Rec2020`, damit kräftige Farben erhalten bleiben.
3. Für das Web wandle das Ergebnis in sRGB um. Für ein TIFF mit großem
   Farbumfang lass das gewählte Ausgabeprofil eingebettet.

Die Korrektur ist nur für DNG-Exporte aus Folio gedacht.
„Auto-Matched Curve“ passt jedes Bild einzeln an. Eine zusätzliche halbe
Blende kann das Bild zu hell machen.

Folio überschreibt nie eine vorhandene Datei, sondern hängt eine Nummer an
(`…-2.jpg`). Die Statuszeile nennt am Ende, wie viele Fotos exportiert wurden;
„Im Finder zeigen“ öffnet den Ordner.

## 12. Vorschauen und Arbeiten ohne Laufwerk

Folio hält vier Arten von Vorschauen im Katalog:

| Vorschau | Größe | Wozu |
| --- | --- | --- |
| Miniatur | 320 px | Raster. Entsteht bei jedem Import und bleibt immer |
| Standard | 2560 px | Lupe und große Miniaturen im Raster |
| 1:1 | volle Auflösung | 100-%-Ansicht in der Lupe |
| Smart-Vorschau | 2560 px | Entwickeln und Exportieren ohne Original |

Standard- und 1:1-Vorschauen entstehen nach dem Import im Hintergrund (je nach
Einstellung), beim Ansehen in der Lupe oder groß im Raster oder über „Foto › Vorschauen ›
Standard-Vorschauen erstellen“ und „1:1-Vorschauen erstellen“. Standard-Vorschauen
belegen höchstens den eingestellten Platz; ist er voll, gehen die am längsten nicht
angesehenen. 1:1-Vorschauen werden einige Tage nach dem letzten Ansehen gelöscht.

**Smart-Vorschauen** entstehen nur auf Wunsch: „Foto › Vorschauen › Smart-Vorschauen
erstellen“, für die Auswahl oder für alle gezeigten Fotos. Sie brauchen etwa 1 MB je
Foto und werden nie von selbst gelöscht.

**Miniaturen** schreibt Folio beim Import und danach nur, wenn sich die Datei ändert
oder das Foto entwickelt wird. Die Miniatur eines RAW ist so hell wie das Foto in der
Lupe. Die Vorschau vor einem Import zeigt dagegen das Bild, das die Kamera eingebettet
hat; es kann heller sein. Stimmt eine Miniatur nicht, etwa weil sie gestaucht
oder beschädigt ist oder auf der Seite liegt, erstellt „Foto › Vorschauen ›
Miniaturen neu erstellen“ sie aus dem Original neu: für die Auswahl oder, wenn kein
Foto ausgewählt ist, nach einer Rückfrage für alle gezeigten Fotos. Das Raster zeigt
die neuen Miniaturen sofort. Eine Miniatur, die sich gar nicht dekodieren lässt,
erstellt Folio von selbst neu, wenn das Raster das Foto zeigt und das Original
erreichbar ist.

- Die Originale werden dafür gelesen und nicht verändert.
- Ein entwickeltes Foto bekommt wieder die Miniatur seiner Entwicklung.
- Zeigt der Katalog bei einem älteren DNG die Maße der Miniatur an, etwa
  256 × 46 statt 320 × 58 Pixel, schließe das Laufwerk mit dem Original an.
  Wähle das Bild und dann „Foto › Vorschauen › Miniaturen neu erstellen“. Folio korrigiert
  die Maße und entfernt veraltete Vorschauen. Erstelle bei Bedarf die
  Smart-Vorschau erneut.
- Ein Hochformat einer Canon, das Version 0.7.0 oder älter liegend eingelesen hat,
  steht danach aufrecht. Seine größeren Vorschauen und seine Smart-Vorschau
  entfernt Folio dabei, weil sie das liegende Bild zeigen. Standard- und
  1:1-Vorschau entstehen beim Ansehen neu, die Smart-Vorschau erstellst du bei
  Bedarf noch einmal.
- Ein DNG aus einem Canon-Foto mit Tonwert-Priorität, etwa aus Lightrooms
  Rauschminderung, war in der Lupe bis Version 0.13.0 zu dunkel. Auch seine größeren
  Vorschauen und seine Smart-Vorschau entfernt Folio; neu entstehen sie wie eben
  beschrieben.
- Fotos, deren Laufwerk nicht angeschlossen ist, werden übersprungen; die
  Statuszeile nennt ihre Zahl, und ihre Miniatur bleibt, wie sie ist. Dasselbe gilt
  für ein Foto, dessen Original fehlt oder nicht lesbar ist.
- Die Arbeit läuft im Hintergrund und lässt sich in der Statuszeile abbrechen. Was
  fertig ist, bleibt.
- Ist die Bildanalyse eingeschaltet, sieht sie sich diese Fotos danach noch einmal
  an.

Was ohne angeschlossenes Laufwerk geht:

| Aufgabe | Ohne Laufwerk möglich? |
| --- | --- |
| Suchen, filtern, bewerten, verschlagworten | Ja |
| In der Lupe ansehen | Ja, mit der größten vorhandenen Vorschau |
| Entwickeln | Ja, wenn es eine Smart-Vorschau gibt |
| Exportieren | Ja, mit Smart-Vorschau, bis 2560 px |
| An einen externen Entwickler oder eine Bildbearbeitung übergeben | Nein |
| Miniaturen neu erstellen | Nein, solche Fotos werden übersprungen |
| Abgelehnte Fotos ausschließen | Ja, zum Zurückholen braucht es das Laufwerk |

## 13. XMP-Sidecars

Ein Sidecar ist eine kleine XMP-Datei neben dem Original, in der Bewertung,
Stichwörter, Titel, Beschreibung und Personen für andere Programme lesbar stehen. Folio schreibt Sidecars nur, wenn
du es einschaltest: Einstellungen › Sichern › „XMP-Sidecars schreiben“.

Eingeschaltet schreibt Folio nach jeder Änderung Bewertung, Markierung,
Stichwörter, Entwicklung, Titel, Beschreibung und die benannten Personen in
`IMG_0001.xmp` (bei RAWs) oder `IMG_0001.jpg.xmp` (bei anderen Dateien). Dabei gilt:

- Was ein anderes Programm in das Sidecar geschrieben hat, bleibt erhalten, auch
  Personen und Gesichtsrahmen: Folio ändert und entfernt nur die Namen, die es
  selbst geschrieben hat oder im Katalog kennt.
- Wo ihre Gesichter sind, schreibt Folio nur, solange das Foto ohne Ausschnitt und
  Drehung entwickelt ist, und nur, wenn vorhandene Gesichtsrahmen zur Bildgröße
  passen. Rahmen, die ein Programm für ein anders geformtes Bild geschrieben hat,
  bleiben, wie sie sind.
- Ein Sidecar, das Folio nicht lesen kann, bleibt unangetastet.
- Fotos, über die Folio nichts davon weiß, bekommen kein Sidecar.
- Fotos auf nicht angeschlossenen Laufwerken werden nachgeholt, sobald das Laufwerk
  wieder da ist.
- Ausgeschaltet bleiben vorhandene Sidecars, wie sie sind.

Folio übernimmt benannte Personen aus passenden Gesichtsregionen. Namen allein,
etwa nach Beschnitt oder Drehung, reichen dafür nicht aus. Behalte Katalog-Backups.
Fehlgeschlagene Schreibvorgänge bleiben vorgemerkt. Folio versucht es nach einem
Fehler einmal erneut und prüft beim Anschließen eines Laufwerks wieder. Nach der
Korrektur von Dateien oder Zugriffsrechten wähle unter „Sichern“ **Erneut versuchen**
oder starte `folio-cli sidecars write`. Bei Teilfehlern ist der Rückgabewert ungleich
null. Änderungen während des Schreibens bleiben für den nächsten Durchgang vorgemerkt.

## 14. Backups und Wiederherstellung

Ein Backup ist eine Kopie der Katalog-Datenbank: Bewertungen, Stichwörter,
Sammlungen und Entwicklungen. Fotos und Vorschauen gehören nicht dazu, eine Kopie
deiner Vorgaben und externen Entwickler schon.

Einstellungen › Sichern:

- **Automatisch sichern:** nie, einmal am Tag, einmal in der Woche (Vorgabe) oder
  bei jedem Beenden. Das Backup entsteht beim Beenden von Folio.
- **Backups behalten** gilt nur für registrierte Backups dieses Katalogs.
  An einem gemeinsamen Ziel hat jeder Katalog seinen eigenen Ordner. Ältere,
  nicht registrierte Backups bleiben erhalten. Übergib ihren Dateipfad an
  `backup verify` oder `backup restore`.
- **Ordner:** Vorgabe ist der Katalog selbst. Ein Ordner auf einem anderen Laufwerk
  schützt auch vor dem Ausfall dieses Laufwerks.
- **Jetzt sichern** schreibt sofort ein Backup.
- **Katalog prüfen** prüft die Datenbank auf Schäden.

Vor jeder Umstellung der Datenbank durch eine neue Folio-Version schreibt Folio von
selbst ein Backup.

**Wiederherstellen.** In der Liste der Backups „Wiederherstellen …“ wählen. Folio
prüft das Backup, beendet sich und arbeitet beim nächsten Start mit dem Katalog von
damals. Was seither bewertet, verschlagwortet, entwickelt oder importiert wurde,
fehlt dann. Der bisherige Katalog bleibt mit den zuletzt gespeicherten Änderungen
bei den Backups liegen. Beende vorher andere Instanzen und CLI-Aufträge. Folio
prüft vor dem Einsetzen, ob die Datenbank ein unterstütztes Folio-Schema hat.
Seither gesicherte Vorgaben bleiben, und was das Backup zusätzlich hat, kommt zurück.
Die externen Entwickler bleiben, wie sie jetzt sind.
Veraltete Vorschauen verschiebt Folio in einen Ordner `recovery-previews-…` im Katalog. Sichtbare Miniaturen kommen zuerst zurück. Eine passende Smart-Vorschau funktioniert offline. Ohne beide Quellen bleibt das Feld leer.

**Wenn sich ein Katalog nicht mehr öffnen lässt**, kommst du an seine Liste der Backups
nicht heran. Beende Folio und nimm die [Kommandozeile](#17-kommandozeile):
`folio-cli backup restore <Datei> --catalog <Katalog>`. Ohne eigenen Ordner liegen die
Backups im Katalog selbst: Klicke ihn im Finder mit der rechten Maustaste an, wähle
„Paketinhalt zeigen“ und öffne `backups`. Dort bleibt auch die beschädigte Datenbank.

## 15. Einstellungen

„Folio › Über Folio“ nennt die Version, den Commit, aus dem die App gebaut wurde, die
Build-Art, macOS, den Mac und seinen Chip, das Katalogschema, das Copyright und die
Lizenz. „Angaben kopieren“ übernimmt alles außer Copyright und Lizenz als Text für
eine Fehlermeldung. Der Text enthält keine Namen und keine Ordner. „danach geändert“
hinter dem Commit heißt, dass der Build nicht eingecheckte Änderungen enthielt;
„unbekannt“ heißt, dass er ohne Git entstand.

Die Einstellungen (⌘,) haben drei Reiter.

**Allgemein**

- Sprache: Deutsch oder Englisch.
- Vorschauen: welche ein Import erstellt, Platz für Standard-Vorschauen, wie lange
  1:1-Vorschauen bleiben.
- Bildanalyse: ein- und ausschalten, Stand, „Neu analysieren“.
- Belegter Speicherplatz je Vorschau-Art, mit „Leeren …“.

**Externe Entwickler:** siehe
[Abschnitt 9](#9-externe-raw-entwickler-und-bildbearbeitungen).

**Sichern:** Backups und Sidecars, siehe die Abschnitte [13](#13-xmp-sidecars) und
[14](#14-backups-und-wiederherstellung).

## 16. Tastenkürzel

| Taste | Wirkung |
| --- | --- |
| G | Raster |
| E, Eingabetaste, Doppelklick | Lupe |
| D | Entwickeln |
| M | Karte (in der Entwickeln-Ansicht: Vorher zeigen, solange gedrückt) |
| Esc | Zurück ins Raster |
| Pfeiltasten | Nächstes und voriges Foto |
| Leertaste, Z | Lupe: eingepasst oder 100 % |
| +, −, ⌘0 | Vergrößern, verkleinern, einpassen |
| 0 bis 5 | Sterne |
| P, X, U | Ausgewählt, abgelehnt, Markierung entfernen |
| Feststelltaste an | Nach 0 bis 5, P, X und U weiter zum nächsten Foto |
| K | Stichwörter |
| T | Titel und Beschreibung |
| S | Stapel auf- und zuklappen |
| ⌘Ö, ⌘Ä | Links, rechts drehen (⌘[, ⌘] auf einer amerikanischen Tastatur) |
| ⌘G, ⇧⌘G | Stapeln, Stapel auflösen |
| Entf | Aus der gezeigten Sammlung entfernen |
| R | Entwickeln: Freistellen |
| [ und ] | Entwickeln, Pinsel: kleiner, größer |
| ⇧⌘C, ⇧⌘V | Entwicklung kopieren und einfügen |
| ⌘Z, ⇧⌘Z | Bewertungen, Markierungen, Entwicklungsschritte und das Verschieben von Sammlungen und Gruppen zurücknehmen oder wiederholen |
| ⌘F | Suchfeld |
| ⇧⌘I | Fotos oder Ordner hinzufügen |
| ⇧⌘E | Exportieren |
| ⌘, | Einstellungen |
| ? | Alle Tastaturkürzel zeigen |

Die Tasten ohne ⌘ wirken nur, wenn der Cursor nicht im Suchfeld steht.

## 17. Kommandozeile

`caption`, `similar`, `people faces` und `people name` nehmen Dateinamen oder
Foto-UUIDs an. Bei mehreren Treffern nennt Folio die Pfade und UUIDs und beendet
den Befehl ohne Änderung. Wiederhole ihn mit der gewünschten UUID. Skripte
sollten den Rückgabewert auch bei Teilerfolgen prüfen.

`folio-cli` erledigt dieselben Aufgaben ohne Fenster, etwa für große Importe oder
Skripte. Ohne `--catalog` arbeitet es mit dem Katalog `~/Pictures/Folio/Folio.folio`,
gleich welcher Katalog in der App offen ist.

Nur `import` legt automatisch einen Katalog an. Meldet `stats` einen fehlenden
Katalog, prüfe den Pfad. Abfragen, Export und `external send --dry-run` lesen die
aktuelle Datenbank, ohne ein vorgemerktes Backup einzuspielen oder das Schema
zu ändern. Öffne ältere Kataloge zuerst in Folio. `external list` und der Probelauf
zeigen die im Katalog gespeicherten Entwickler. Beim Übergeben und Abholen kann
Folio die gemeinsame Liste abgleichen. Der Probelauf nennt für RAW-Entwickler jedes Original nur einmal. Für Bildbearbeitungen zeigt er, welche TIFFs neu entstehen oder erneut geöffnet werden. Unerreichbare Dateien stehen getrennt. Es entstehen keine Kopien und keine App startet.

Die Befehle `import` und `export` arbeiten den
Stapel ab und zeigen die Zusammenfassung. Bei mindestens einem Dateifehler
liefern sie den Status 1. Beim Export gilt das auch für unerreichbare Originale
ohne Smart-Vorschau. Übersprungene unveränderte Dateien beim Import und
erfolgreiche Exporte aus Smart-Vorschauen zählen als Erfolg.

Mit `export --private` nummeriert Folio die Dateien ab 0001 und lässt in allen
Formaten Metadaten aus Foto und Katalog weg. Dabei ignoriert Folio `--name`
und `--watermark`. Gesichter und Orte können erkennbar bleiben. Mit
`--no-metadata` allein bleiben Dateinamen und Wasserzeichen wie gewählt.

Setze für die Backup-Beispiele `backup` auf den von `backup create` ausgegebenen Dateipfad.
Beende Folio vor der Wiederherstellung. Übergib Fotos nur aus einem vertrauenswürdigen Katalog.

```bash
folio-cli import /Volumes/Fotos/2016            # Ordner einlesen, mit Zeitmessung
folio-cli import --include-excluded /Volumes/Fotos/2016   # auch ausgeschlossene Fotos
folio-cli import --keywords "Orte > Island, Reise" /Volumes/Fotos/2016   # mit Stichwörtern für alle
folio-cli import --copy-to ~/Pictures/Archiv /Volumes/KARTE/DCIM   # erst kopieren, nach 2019/2019-09-29
folio-cli import --copy-to ~/Pictures/Archiv --subfolders day /Volumes/KARTE/DCIM   # oder nach Tagen, oder none
folio-cli import --copy-to ~/Pictures/Archiv --rename "{date}_Island_{seq}" --start 1 --digits 3 /Volumes/KARTE/DCIM   # mit neuen Namen
folio-cli stats                                 # Zahlen zum Katalog
folio-cli previews --level standard             # fehlende Vorschauen erstellen
folio-cli thumbnails --search sony              # Miniaturen neu erstellen
folio-cli check --all                           # Originale auf Schäden prüfen
folio-cli smart --min-rating 4                  # Smart-Vorschauen für die besten Fotos
folio-cli export --to ~/Desktop/Auswahl --picked --long-edge 2048 --name "{date}_{name}"
folio-cli export --to ~/Desktop/Teilen --picked --private --long-edge 2048
folio-cli export --to ~/Desktop/DNG --min-rating 4 --format dng   # lineare DNGs
folio-cli export --to ~/Desktop/PNG --picked --format png --png-depth 16   # PNGs mit 16 Bit
folio-cli sidecars on                           # Sidecars einschalten
folio-cli sidecars write --all                  # alle Sidecars neu schreiben
folio-cli backup create --keep 10               # Backup schreiben, zehn behalten
folio-cli backup verify                         # laufenden Katalog prüfen
folio-cli backup verify "$backup"               # Backupdatei prüfen
folio-cli backup restore "$backup"              # bei beendetem Folio wiederherstellen
folio-cli analyze                               # Bildanalyse für alle Fotos
folio-cli similar IMG_0042.CR2                  # ähnliche Fotos nennen
folio-cli people faces IMG_0042.CR2             # Gesichter eines Fotos, nummeriert
folio-cli people name IMG_0042.CR2 1 Anna       # das erste davon benennen
folio-cli people suggest Anna                   # Gesichter, die Anna ähnlich sehen
folio-cli people list                           # alle Personen
folio-cli caption IMG_0042.CR2 --title "Am Strand"   # Titel setzen, ohne Option zeigen
folio-cli export --to ~/Desktop/Netz --picked --no-location --no-people   # ohne Ort und Personen
folio-cli external list                         # externe Entwickler und offene Übergaben
folio-cli external send --developer Affinity --picked --dry-run   # Vorschau ohne Start von Affinity
folio-cli external send --developer Affinity --picked   # entwickelte Fotos in Affinity öffnen
folio-cli external collect                      # Ergebnisse abholen, gesicherte TIFFs neu lesen
folio-cli external collect --all                # auch ältere Ergebnisse suchen
```

`export`, `smart`, `thumbnails` und `check` wählen Fotos mit `--search <Text>` (wie das
Suchfeld), `--min-rating <n>`, `--picked` oder `--all`. `folio-cli <Befehl> --help`
nennt alle Optionen.

`thumbnails` erstellt Miniaturen aus den Originalen neu, auch wenn sich die Dateien
nicht geändert haben; ein erneuter Import täte das nicht, weil er unveränderte
Dateien überspringt. Der Befehl zählt mit, nennt am Ende, wie viele Miniaturen neu
sind, wie viele Fotos er übersprungen hat, weil ihr Laufwerk nicht angeschlossen
ist, und was nicht lesbar war. Einzelheiten stehen in
[Abschnitt 12](#12-vorschauen-und-arbeiten-ohne-laufwerk).

`check` prüft Originale wie „Foto › Originale auf Schäden prüfen“ und nennt die
beschädigten ([Abschnitt 7](#7-aufräumen)). Mit `--quick` sieht es nur nach, ob die Dateien
vollständig sind, und braucht dafür auch bei Zehntausenden nur Sekunden. Es liefert den
Status 1, wenn eine Datei beschädigt ist, fehlt oder auf einem nicht angeschlossenen
Laufwerk liegt. `import` nennt unvollständige Dateien auch, liefert ihretwegen aber nicht
den Status 1.

## 18. Wenn etwas nicht stimmt

| Was du siehst | Was hilft |
| --- | --- |
| Ein Hochformat einer Canon (CR2 oder DNG daraus) liegt auf der Seite | Version 0.7.0 oder älter hat es eingelesen. Laufwerk anschließen, in der Filterleiste unter „Kamera“ die Canon wählen und, ohne ein Foto auszuwählen, „Foto › Vorschauen › Miniaturen neu erstellen“ |
| Ein anderes Hochformat liegt auf der Seite | Folio findet in der Datei keine Angabe zur Lage. D, dann R, „Links drehen“ oder „Rechts drehen“, „Fertig“ |
| Ein Hochformat, das du früher selbst gedreht hast, liegt jetzt auf der anderen Seite oder auf dem Kopf | Folio stellt es inzwischen selbst aufrecht, deine Drehung kommt dazu. D, dann R, zurückdrehen, „Fertig“. Einen Ausschnitt und Masken danach prüfen |
| Miniaturen von Sony-RAWs sind gestaucht | Sie stammen aus Version 0.6.0. Laufwerk anschließen, in der Filterleiste unter „Kamera“ die Sony wählen und, ohne ein Foto auszuwählen, „Foto › Vorschauen › Miniaturen neu erstellen“. Für den ganzen Bestand von der Kommandozeile: `folio-cli thumbnails --all`. Zeigt auch die Lupe ein Foto gestaucht, zusätzlich die Standard-Vorschauen in den Einstellungen leeren |
| Ein RAW ist im Raster heller als in der Lupe | Version 0.13.0 oder älter hat es eingelesen, und die Miniatur zeigt das Bild, das die Kamera eingebettet hat. Das betrifft unter anderem Sony und Fujifilm und manche DNGs aus Lightroom. Laufwerk anschließen, die Fotos auswählen und „Foto › Vorschauen › Miniaturen neu erstellen“ wählen |
| Manche JPEGs, meist in 4:3, sind im Raster unscharf, in der Lupe aber scharf | Version 0.12.0 oder älter hat sie eingelesen und die Miniatur von 160 Pixeln aus der Datei behalten. Laufwerk anschließen, die Fotos auswählen und „Foto › Vorschauen › Miniaturen neu erstellen“ wählen. Für den ganzen Bestand von der Kommandozeile: `folio-cli thumbnails --all` |
| Eine Miniatur ist leer, beschädigt oder zeigt ein anderes Bild | Foto auswählen, „Foto › Vorschauen › Miniaturen neu erstellen“ ([Abschnitt 12](#12-vorschauen-und-arbeiten-ohne-laufwerk)) |
| Ein RAW sieht im Raster gut aus und ist in Entwickeln schwarz, einfarbig oder voller Streifen | Die Datei ist wahrscheinlich beschädigt. „Foto › Originale auf Schäden prüfen“ sagt es. Dann die Datei aus einem Backup holen ([Abschnitt 7](#7-aufräumen)) |
| Die Lupe bleibt unscharf | Das Laufwerk mit dem Original fehlt und es gibt nur die Miniatur. Laufwerk anschließen; beim nächsten Mal vorher Standard-Vorschauen erstellen |
| Entwickeln meldet „Original nicht verfügbar“ | Laufwerk anschließen, oder vorher eine Smart-Vorschau erstellen ([Abschnitt 12](#12-vorschauen-und-arbeiten-ohne-laufwerk)) |
| Die Zifferntasten vergeben keine Sterne | Der Cursor steht im Suchfeld. Esc oder ein Klick ins Raster |
| In der Filterleiste fehlt „Personen“ | Die Bildanalyse ist aus: Einstellungen › Allgemein › Bildanalyse |
| Die Karte zeigt „Keine Fotos mit Ort“ | Die Fotos, die zum Filter passen, haben keinen Aufnahmeort gespeichert |
| Die Karte bleibt leer oder grau | Sie braucht eine Internetverbindung |
| Ergebnisse eines externen Entwicklers kommen nicht an | „Foto › Ergebnisse abholen“. Hilft das nicht, in den Einstellungen prüfen, ob der Ergebnisordner stimmt |
| Ein Ergebnis liegt neben seinem RAW statt darauf | „Foto › Ältere Ergebnisse suchen“. Das Laufwerk mit dem Ergebnis muss angeschlossen sein, und das Programm muss PureRAW sein oder in den Einstellungen als RAW-Entwickler stehen |
| Folio zeigt nicht, was du in der Bildbearbeitung gesichert hast | Wurde in dasselbe `…-Edit.tif` gesichert? „Foto › Ergebnisse abholen“ sieht noch einmal nach |
| Ein Foto, das es noch gibt, fehlt im Raster | Filter zurücksetzen. Liegt es im Inneren eines Stapels, klappt S die Stapel auf |
| Folio meldet „Katalog … nicht gefunden“ | Das Laufwerk mit dem Katalog anschließen. Hast du den Katalog verschoben oder umbenannt, wähle „Katalog öffnen …“ ([Abschnitt 3](#3-das-fenster)) |
| Folio meldet, ein Katalog sei beschädigt oder kein Folio-Katalog | Auf der Kommandozeile ein Backup wiederherstellen ([Abschnitt 14](#14-backups-und-wiederherstellung)) |
| Der Katalog verhält sich seltsam oder meldet Fehler | Einstellungen › Sichern › „Katalog prüfen“. Meldet die Prüfung Schäden, ein Backup wiederherstellen ([Abschnitt 14](#14-backups-und-wiederherstellung)) |

Bleibt ein Fehler, hilft eine Meldung mit den Angaben aus dem
[Testhandbuch, Abschnitt 10](Testhandbuch.md#10-fehler-melden).

## 19. Grenzen dieser Version

- Smart-Vorschauen sind HEIC-Dateien mit 2560 px, kein lineares DNG. Für starke
  Korrekturen an Belichtung und Weißabgleich bieten sie weniger Spielraum als das
  RAW.
- Ein DNG-Export enthält das entwickelte Bild. Hebe für die Sensordaten das
  Original-RAW auf. Unterschiede zwischen Programmen und das optionale
  RawTherapee-Profil erklärt [Abschnitt 11](#11-exportieren).
- Schäden an RAW-Daten erkennt Folio nur in CR2 und verlustfrei komprimierten DNGs, eine
  unvollständige Datei auch in ARW, NEF, RAF und TIFF ([Abschnitt 7](#7-aufräumen)).
- Keine KI-Rauschreduzierung; dafür lässt sich ein externer Entwickler einbinden.
- Personen benennst du selbst. Folio schlägt nach allgemeinen Bildmerkmalen vor,
  nicht nach einem Gesichtsmodell, und liegt dabei oft daneben.
- Wo die Gesichter sind, steht in Sidecars und Exporten nur bei Fotos ohne
  Ausschnitt und Drehung. Ob Lightroom und andere Programme Folios Gesichtsrahmen
  lesen, ist noch nicht ausprobiert.
- Ein Sidecar, das sich nach dem Import ändert, liest Folio erst wieder, wenn sich
  auch das Foto ändert.
