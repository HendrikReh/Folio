# Changelog

Alle nennenswerten Änderungen an Folio stehen in dieser Datei. Der Aufbau folgt
[Keep a Changelog](https://keepachangelog.com/de/1.1.0/), die Versionsnummern folgen
[Semantic Versioning](https://semver.org/lang/de/).

## [Unveröffentlicht]

## [0.14.0] – 2027-01-02

Beim ersten Öffnen mit 0.14.0 ist ein vorhandener Katalog eingeschränkt, weil Folio nur
Katalogen vertraut, die es selbst angelegt hat. „Katalog vertrauen …“ gibt Export, Sidecars,
externe Programme und gemeinsame Einstellungen wieder frei. Das Datenbankschema ist
dasselbe wie in 0.13.0.

### Hinzugefügt

- „Privat teilen“ im Exportdialog nummeriert die Dateien und lässt Metadaten aus Foto und
  Katalog sowie das Wasserzeichen weg. Im Terminal geht es mit `folio-cli export --private`.
  Folio merkt sich die Einstellungen erst, wenn der Zielordner bestätigt ist.
- Fremde und wiederhergestellte Kataloge öffnen sich eingeschränkt. Externe
  Schreibzugriffe, Programme und gemeinsame Einstellungen brauchen erst „Katalog
  vertrauen …“, im Terminal `--trust-catalog` für einen Aufruf.
- Bei älteren Bearbeitungen lässt sich die bisher implizite Prozessversion 1 nach
  Bestätigung festhalten und mit ⌘Z wieder entfernen. Das Bild ändert sich dabei nicht.
- Der Probelauf `folio-cli external send --dry-run` zeigt Originale, neue und vorhandene
  TIFFs sowie unerreichbare Fotos, ohne etwas zu schreiben oder ein Programm zu starten.

### Geändert

- Das Raster scrollt flüssiger. Folio dekodiert jede Miniatur nur noch einmal und zeichnet
  den Text auf einer Kachel nur neu, wenn er sich ändert. Auf einem M4 Pro scrollt ein
  bildschirmfüllendes Fenster (3840 × 2160) mit kleinen Kacheln mit 60 Bildern pro Sekunde.
  Auch beim schnellen Scrollen erreicht es sie meistens, vorher waren es rund 21. Nach
  langem Scrollen belegt das Raster dafür bis zu 250 MB mehr Speicher.
- Sterne, Markierungen und Farbetiketten erscheinen im Raster, sobald sie gespeichert sind,
  auch während eines Imports. Bei 100.000 Fotos auf einem M4 Pro dauerte das bisher 640 bis
  705 ms, jetzt unter 40 ms (p95). Abfragen für Zeitleiste, Filtermenüs und Seitenleiste
  halten das Schreiben in den Katalog nicht mehr auf.
- Die Lupe zeigt Fotos mit vorhandener Vorschau schneller. Sie liest die Vorschau gleich
  beim Bildwechsel und dekodiert sie nur noch einmal. Beschädigte Vorschauen erkennt Folio
  dabei und erstellt sie neu. Beim schnellen Blättern entfallen überholte Leseaufträge.
- Der Import von JPEGs und Canon-RAWs (CR2) ist auf einem Mac mit vielen Kernen bis zu
  doppelt so schnell: Folio liest bis zu zehn solcher Dateien gleichzeitig statt vier. Auf
  einem M4 Pro kamen 141 statt 70 CR2 pro Sekunde herein, ohne dass die Lupe daneben
  spürbar langsamer wurde. RAWs, die dekodiert werden müssen, und HEICs bleiben bei vier,
  weil mehr davon nichts bringt. Auf Macs mit acht Kernen ändert sich nichts.
- Der Import von RAWs, die nur ein kleines Bild einbetten, etwa von Sony und Fujifilm,
  dauert etwa dreimal so lange, weil Folio für die Miniatur das RAW dekodiert. Bei Canon
  ändert sich nichts.
- Beim Import liest Folio das Raster höchstens einmal pro Sekunde neu ein. Eigene
  Änderungen und Filterwechsel lösen sofort eine Abfrage aus.
- Beim Kopieren erklären Vorschau und Kommandozeile, ob eine Kopie bestätigt wurde, fehlt
  oder nicht geprüft werden konnte.
- Folio prüft die Prozessversion vor dem Rendern. Nicht unterstützte Bearbeitungen bleiben
  beim Öffnen, Einfügen, Drehen und Zurücksetzen geschützt, „Entwickeln“ zeigt den Grund an,
  und der Export meldet sie und fährt mit den anderen Fotos fort.
- Folio bewahrt unbekannte Einstellungen auch in verschachtelten Masken und in XMP-Dateien,
  wenn sich eine Bewertung ändert.
- Folio steht jetzt unter der Folio Noncommercial License 1.1. Sie nennt ausdrücklich, was
  eine gesonderte Erlaubnis braucht: bezahlte Aufträge, Fotos für den Verkauf oder für
  bezahlte Lizenzen und bezahlte Kurse. Für frühere Versionen gilt weiter die Lizenz, mit
  der sie erschienen sind.
- Die Handbücher erläutern, wie weit sich eine RAW-Entwicklung nach einem Systemwechsel
  wiederholen lässt und wie man das prüft. Die CLI-Beispiele beider Sprachen werden
  automatisch gegen das Programm geprüft.
- Für die Entwicklung: Pull Requests laufen auf einem GitHub-Mac mit erzeugten Testdaten.
  Ein wöchentlicher Lauf misst 100.000 erzeugte Fotos und prüft Cache, Parallelität und
  Wiederherstellung. Ein lokaler Release-Bericht erfasst Commit, Umgebung, Prüfungen und
  offene Punkte. Modulgrenzen und ausgewählte Swift-Aufrufe werden am Syntaxbaum geprüft.

### Behoben

- Beim Kopierimport vergleicht Folio die ganze Datei mit einer erreichbaren zweiten
  Datei außerhalb der Karte. Fehlende Kopien und Unterschiede in der Dateimitte
  führten bisher dazu, dass Folio ein Foto beim Kopieren überspringen konnte.
- Raster und Lupe zeigen ein RAW gleich hell. Die Miniatur kam bisher aus dem Bild, das
  die Kamera einbettet. Sony und Fujifilm hellen es auf, manchmal auf fast das Doppelte.
  Für Fotos, die schon im Katalog sind: „Foto › Vorschauen › Miniaturen neu erstellen“.
- DNGs aus Canon-Fotos mit Tonwert-Priorität, zum Beispiel aus Lightrooms Rauschminderung,
  waren in Lupe, Entwicklung und Export eine Dreiviertelblende zu dunkel. macOS übergeht
  dort die Belichtung, die in der Datei steht; Folio setzt sie jetzt selbst. Solche Fotos
  sehen auch mit vorhandener Entwicklung heller aus als bisher.
- Die Ansicht „Duplikate“ spricht von möglichen Duplikaten statt von gleichem Inhalt. Sie
  geht nur nach Größe, erstem und letztem Megabyte; eine der Dateien kann dazwischen
  beschädigt sein. Die ganzen Dateien vergleicht erst „Überzählige ablehnen“; das sagt
  jetzt auch die Rückfrage.
- Nach einer Wiederherstellung zeigt Folio keine Vorschauen späterer Bearbeitungen mehr.
- Eine Miniatur, die sich nicht dekodieren lässt, erstellt Folio neu, sobald das Raster
  das Foto zeigt und das Original erreichbar ist. Bisher blieb die Kachel leer.
- Nur `folio-cli import` legt bei Bedarf einen neuen Katalog an. Ein Tippfehler im
  Pfad ließ `stats` bisher einen leeren Katalog anzeigen. Lesende Befehle ändern
  das Schema nicht und führen keine vorgemerkte Wiederherstellung aus.
- Beim Katalogwechsel berücksichtigt Folio auch TIFFs, externe Programme und Sidecars. Beim
  Beenden wartet es auf laufende Schreibvorgänge.
- Lange Listen lösen in macOS 27 keine Warnung vor verschachtelten Zugriffen mehr aus, etwa
  beim Wiedereinblenden der Seitenleiste mit mehr als 200 Zeilen. Apple kündigt an, dass
  Programme an dieser Stelle künftig abbrechen.

## [0.13.0] – 2026-12-29

### Hinzugefügt

- Wer einen Ordner hinzufügt, sieht erst seine Fotos und wählt aus, welche in den Katalog
  kommen. Neue Fotos sind angehakt, ganze Unterordner lassen sich mit einem Klick
  auslassen. Fotos, die schon im Katalog, geändert, ausgeschlossen oder nicht lesbar sind,
  sind gekennzeichnet. Einzeln ausgewählte Fotos kommen wie bisher sofort dazu, ebenso
  alles, was man aus dem Finder mit Folio öffnet.
- Beim Hinzufügen eines Ordners lassen sich Stichwörter für alle Fotos dieses Imports
  eingeben, auch mit Ebenen wie „Orte > Island“. Sie kommen zu denen aus den Dateien dazu;
  Fotos, die schon im Katalog sind, bleiben unverändert. Im Terminal geht es mit
  `folio-cli import --keywords`.
- Beim Import kann Folio die Fotos in einen Ordner kopieren, auf Wunsch in Unterordner nach
  Aufnahmetag, und die Kopien in den Katalog aufnehmen. Für Speicherkarten ist das
  voreingestellt; deren Fotos zeigt Folio immer erst zur Auswahl. Was dem Inhalt nach schon
  im Katalog ist, wird erkannt, auch unter anderem Namen. RAW, JPEG und XMP-Dateien gleichen
  Namens bleiben zusammen, jede Kopie wird mit der Quelle verglichen, und keine vorhandene
  Datei wird ersetzt. Im Terminal geht es mit `folio-cli import --copy-to`.
- Beim Kopieren kann Folio die Kopien nach einem Muster benennen: freier Text mit
  Originalname, Datum, Uhrzeit und laufender Nummer samt Startwert und Stellenzahl. Das
  Fenster zeigt den fertigen Namen des ersten Fotos, und Muster lassen sich sichern, ändern
  und löschen. Im Terminal geht es mit `folio-cli import --copy-to … --rename`.
- „Ablage › Aus Apple Fotos kopieren …“ holt ausgesuchte Fotos aus der Mediathek von Apple
  Fotos: die unbearbeiteten Originale, bei einem Paar RAW und JPEG, bei Bedarf aus iCloud
  geladen. Sie werden wie von einer Speicherkarte kopiert, auf Wunsch mit neuen Namen und
  Stichwörtern. macOS fragt beim ersten Mal nach dem Zugriff; Folio ändert an der Mediathek
  nichts.
- Ein laufender Import lässt sich unten im Fenster abbrechen.
- Sammlungen und Gruppen lassen sich in der Seitenleiste mit der Maus umordnen: auf
  eine Gruppe gezogen, landen sie darin, auf eine Sammlung gezogen, daneben, und auf
  der Überschrift „Sammlungen“ wieder auf der obersten Ebene. Ein Rahmen zeigt, wohin
  es geht. ⌘Z nimmt das Verschieben zurück, auch das über „Verschieben nach“.
- „Ablage › Ausgeschlossene wieder hinzufügen …“ und `folio-cli import --include-excluded`
  holen Fotos zurück, die aus dem Katalog ausgeschlossen wurden.
- Folio findet beschädigte Originale. Der Import nennt RAW-Dateien (CR2, ARW, NEF, RAF),
  denen das Ende fehlt, etwa nach einem abgebrochenen Kopieren; bisher fielen sie nicht auf,
  weil ihre eingebettete Vorschau heil ist. „Foto › Originale auf Schäden prüfen“ und
  `folio-cli check` prüfen auch, was schon im Katalog ist, und lesen dabei die RAW-Daten von
  CR2 und verlustfrei komprimierten DNGs ganz. Betroffene Fotos stehen in der Seitenleiste
  unter „Beschädigte Dateien“ und lassen sich in Smart-Sammlungen verwenden. Folio 0.12.0
  zeigt eine solche Smart-Sammlung leer. Beim Kopieren gilt ein heiles Foto als neu, wenn die
  Datei im Katalog als beschädigt vermerkt ist.

### Geändert

- Der Regler für die Miniaturgröße reicht im Raster jetzt so weit, dass vier Fotos das
  Fenster füllen, gleich wie groß es ist. Bisher endete er bei 240 Punkten. Große
  Miniaturen zeigen die Standard-Vorschau und sind damit scharf; fehlt sie, erstellt
  Folio sie für die Fotos im Blick.
- Folio legt keine Fotos mehr in den Papierkorb. Abgelehnte Fotos schließt es nach einer
  Rückfrage nur noch aus dem Katalog aus; ihre Dateien und XMP-Dateien bleiben
  unverändert, wo sie sind. Wer den Ordner erneut hinzufügt, sieht sie ohne Häkchen als
  ausgeschlossen. Ein solches Foto kommt wieder, sobald man es selbst anhakt. Das
  Laufwerk muss zum Ausschließen nicht angeschlossen sein. Folio 0.12.0 kennt
  ausgeschlossene Fotos nicht und liest sie wieder ein.
- Die Suche findet ein Foto auch unter den Stichwörtern, die über seinen eigenen
  stehen: „Orte“ findet ein Foto mit „Island“, und ein Minus davor schließt es aus.
  Das gilt auch für Suchbegriffe in Smart-Sammlungen. Beim ersten Öffnen baut Folio
  dafür den Suchindex des Katalogs neu auf; bei 100.000 Fotos dauert das wenige
  Sekunden, davor legt es wie immer ein Backup an.
- Das Handbuch zeigt Folio jetzt in Bildern, auf Deutsch und auf Englisch: das leere
  Fenster beim ersten Start, das Bibliotheksfenster mit Nummern zu jedem Bereich, die
  Lupe, die Regel einer Smart-Sammlung, die Ansicht Entwickeln und den Exportdialog.

### Behoben

- Die Bildanalyse stürzt nicht mehr ab, wenn ein Gesicht bis in die rechte untere Ecke
  eines Fotos mit mehr als 8 Bit je Farbe reicht, etwa eines bearbeiteten TIFF mit
  16 Bit. Der Absturz war Zufall und konnte sich bei jedem Öffnen des Katalogs
  wiederholen. Auch die Ansicht „Personen“ schneidet Gesichter jetzt sicher aus.
- Fotos, die ohne GPS-Empfang entstanden sind, liegen auf der Karte nicht mehr bei 0°/0°
  im Meer vor Westafrika. Canon-Kameras schreiben dann Nullen statt eines Ortes; Folio
  zählt solche Fotos jetzt als Fotos ohne Ort. Bestehende Kataloge berichtigt es beim
  ersten Öffnen und legt davor wie immer ein Backup an.
- JPEGs im Format 4:3 sind im Raster nicht mehr unscharf. Viele Kameras legen ihnen eine
  Miniatur von 160 × 120 Pixeln bei, und Folio nahm sie, statt das Bild selbst zu
  verkleinern. Für Fotos, die schon im Katalog sind, stellt „Foto › Vorschauen ›
  Miniaturen neu erstellen“ oder `folio-cli thumbnails` das richtig.
- Keinem Foto fehlt mehr das Bild, weil sich seine Miniatur nicht öffnen lässt. macOS
  schreibt sehr selten, im Probelauf einmal bei 70.000 Fotos, eine HEIC-Datei, die es
  selbst nicht lesen kann, und meldet keinen Fehler. Folio prüft jetzt jede Miniatur und
  jede Vorschau nach dem Schreiben und schreibt sie bei Bedarf noch einmal. Was schon im
  Katalog ist, stellt „Foto › Vorschauen › Miniaturen neu erstellen“ richtig.
- Auch beim Export prüft Folio jede HEIC-Datei nach dem Schreiben und schreibt sie bei
  Bedarf noch einmal. Lässt sie sich auch dann nicht öffnen, nennt Folio das Foto als
  Fehler, statt eine unbrauchbare Datei als exportiert zu melden.

## [0.12.0] – 2026-12-25

### Hinzugefügt

- „Foto › Bearbeiten in › Affinity“ öffnet das entwickelte Foto in der
  Bildbearbeitung: Folio schreibt daneben ein TIFF mit 16 Bit in Display P3, stapelt
  es sofort auf das Foto und öffnet es. Ein installiertes Affinity trägt Folio selbst
  ein; andere Bildbearbeitungen lassen sich unter „Einstellungen › Externe
  Entwickler“ mit „Bekommt: das entwickelte Foto als TIFF“ einrichten.
- Sichert die Bildbearbeitung das TIFF, zeigt Folio das neue Bild von selbst, auch
  Wochen später. Was geschah, während Folio geschlossen war, holt es beim nächsten
  Start nach. Bewertung, Stichwörter und Texte aus Folio bleiben dabei, wie sie sind.
  „Bearbeiten in“ für ein solches TIFF öffnet es selbst wieder, mit seinen Ebenen.
- `folio-cli external send` und `collect` können das auch. `external list` sagt, was
  eine App bekommt.
- Fotos und Ordner lassen sich mit Folio öffnen: aus dem Finder mit „Öffnen mit“ und
  aus Programmen, die ihre Ergebnisse an eine App übergeben, etwa DxO PureRAW mit
  „Export to application“. Folio importiert sie und geht in ihren Ordner. Fotos wählt
  es dort aus.
- Ergebnisse von DxO PureRAW und anderen eingerichteten RAW-Entwicklern stapelt Folio
  beim Import von selbst auf ihr RAW, auch wenn das RAW erst später dazukommt. Es
  erkennt sie am Programmnamen in der Datei, am Dateinamen und an der Aufnahmezeit.
- „Foto › Ältere Ergebnisse suchen“ stapelt, was schon im Katalog oder in den
  Ergebnisordnern liegt.
- Die Regel einer Smart-Sammlung lässt sich zusammenstellen und später ändern:
  „Ablage › Neue Smart-Sammlung …“ und „Smart-Sammlung bearbeiten …“. Fotos erfüllen
  alle Bedingungen, mindestens eine oder keine davon. Sterne gelten mindestens, genau
  oder höchstens, mehrere Farben in einer Bedingung, das Aufnahmedatum auf den Tag
  genau. Der Dialog zählt die passenden Fotos mit. Vorhandene Smart-Sammlungen bleiben,
  wie sie sind. Eine ältere Version von Folio zeigt Sammlungen mit neuen Regeln leer.
- Nach P, X, U und den Tasten 0 bis 5 springt Folio auf Wunsch zum nächsten Foto: mit
  „Foto › Automatisch weiter“ immer, sonst solange die Feststelltaste an ist.
- Sammlungen und Smart-Sammlungen lassen sich in Gruppen ordnen, Gruppen auch ineinander:
  „Neue Sammlungsgruppe …“ im +-Menü und „Verschieben nach“ im Kontextmenü. Eine Gruppe
  zeigt die Fotos aller Sammlungen darin. Löschst du sie, bleiben die Sammlungen. Eine
  ältere Version von Folio zeigt alle Sammlungen in einer Liste.
- ⌘Ö und ⌘Ä drehen die ausgewählten Fotos nach links und rechts, auf einer amerikanischen
  Tastatur ⌘[ und ⌘] wie in Lightroom.
- PNG lässt sich auch mit 16 Bit je Farbkanal exportieren: im Export-Dialog unter
  „Farbtiefe“ und mit `folio-cli export --format png --png-depth 16`. Ohne diese
  Wahl bleibt es bei 8 Bit.

### Geändert

- „Neue Smart-Sammlung …“ ersetzt „Neue Smart-Sammlung aus Filter …“. Gesetzte Filter
  stehen weiterhin schon als Bedingungen da.
- „Bearbeiten in“ für ein RAW-Programm geht jetzt auch von einem TIFF aus der
  Bildbearbeitung bis zum ersten Original zurück, also bis zum RAW und nicht nur bis
  zum DNG davor.
- Das Ergebnis eines RAW-Entwicklers übernimmt vom RAW auch Farbmarkierung, Titel und
  Beschreibung, soweit es selbst keine hat.
- `folio-cli external collect --all` sucht auch unter allen Fotos im Katalog und lässt
  Entwickler nicht mehr aus, die ihre Ergebnisse neben das Original legen.

### Behoben

- Stellst du die Sprache um, wechseln auch die Menüs sofort. Bisher blieben sie in der
  alten Sprache, bis sich in ihnen etwas anderes änderte.

## [0.11.0] – 2026-12-24

### Hinzugefügt

- Der Release-Mac signiert die App mit Developer ID, lässt sie von Apple
  beglaubigen und prüft das fertige Paket mit Gatekeeper.
- Das Release-Skript baut und prüft die Mac-App und liefert das ZIP mit
  SHA-256-Prüfsumme aus. GitHub prüft die Dateien bei jeder Veröffentlichung.
- Unter „Entwickeln › Lokale Anpassungen“ wählt „Himmel“ den Himmel auf
  dem Mac aus. Das magentafarbene Overlay zeigt die Auswahl vor der ersten
  Korrektur. Beim Einfügen von Einstellungen ermittelt Folio die Auswahl
  für jedes Foto neu. Erkennt Folio keinen Himmel, bleibt das Foto auch
  bei umgekehrter Himmelsmaske unverändert.
- Folio kann mehrere Kataloge führen. Im Menü „Ablage“ legst du neue an, öffnest
  andere und wechselst zu den zuletzt benutzten. Ein Doppelklick auf einen Katalog
  im Finder öffnet ihn. Zum Wechseln startet Folio neu; es beginnt mit dem Katalog,
  der zuletzt offen war. Der Fenstertitel nennt seinen Namen.
- Fehlt der letzte Katalog, etwa weil sein Laufwerk nicht angeschlossen ist, fragt
  Folio nach, statt einen leeren anzulegen.
- Vor dem Wechseln prüft Folio, ob sich der andere Katalog öffnen lässt. Ist er
  beschädigt oder kein Folio-Katalog, sagt Folio das, und der offene bleibt offen.
- „Folio › Über Folio“ nennt jetzt auch Build-Art, macOS, Mac und Katalogschema.
  „Angaben kopieren“ übernimmt alles als Text für eine Fehlermeldung.
- Die Taste ? und „Hilfe › Tastaturkürzel“ zeigen alle Tastaturkürzel auf einen Blick.
- Beim Entwickeln zeigt ein Punkt neben der Überschrift, in welchem Abschnitt
  etwas geändert ist. Ein Pfeil in jeder Überschrift setzt nur diesen Abschnitt
  zurück; er ist blass, solange dort nichts geändert ist. Bei „Lokale Anpassungen“
  entfernt er alle Masken.
- Die Fotodetails nennen oben das Foto oder die Zahl der ausgewählten Fotos und
  sagen, welche Änderungen für alle gelten.

### Geändert

- „Folio › Über Folio“ kennt den Commit auch bei `swift build` und `swift run`, nicht
  nur im fertigen Paket. Enthielt der Build nicht eingecheckte Änderungen, steht
  „danach geändert“ dabei, ohne Git steht dort „unbekannt“.
- Entwicklungsvorgaben gelten jetzt für alle Kataloge auf diesem Mac statt nur für
  einen. Folio übernimmt die vorhandenen Vorgaben beim Öffnen eines Katalogs. Gleich
  benannte Vorgaben mit verschiedenen Einstellungen bleiben beide erhalten. Jeder
  Katalog und seine Backups enthalten weiterhin eine Kopie.
- Auch externe Entwickler gelten für alle Kataloge auf diesem Mac. Was du in den
  Einstellungen hinzufügst, änderst oder entfernst, übernimmt ein anderer Katalog,
  sobald Folio ihn öffnet. Wartet er noch auf Ergebnisse eines entfernten
  Entwicklers, behält er ihn bis dahin.
- Das Fenster hat nur noch eine Kopfleiste. Sie nennt den gewählten Ordner oder
  die Sammlung und zählt die Fotos. Die Ansichtswahl bleibt in der Mitte. Import
  und Export stehen rechts oben statt unten in der Bibliothek.
- Suche, Filter und Zeitleiste stehen über dem Raster und auch über der Karte.
  Gesetzte Filter sind farbig hervorgehoben. In schmalen Fenstern nennt der
  Knopf „Filter“ ihre Zahl.
- Der Filmstreifen erscheint auch beim Entwickeln. Im Raster ist er zunächst
  ausgeblendet und hat dort einen eigenen Schalter.
- Lupe und Entwickeln haben je eine Leiste unter dem Foto, in der auch Drehen
  und Zoom stehen. Im schmalen Fenster fallen weniger wichtige Knöpfe weg.
- Das Menü „Foto“ ist aufgeteilt: Ansichten, Zoom und Leisten stehen unter
  „Darstellung“, Einstellungen und Vorgaben unter „Entwickeln“, die Vorschauen im
  Untermenü „Foto › Vorschauen“.
- Aufnahmedaten sind beschriftet und von Anfang an aufgeklappt. Ein leerer
  Katalog bietet das Hinzufügen von Fotos direkt an.
- Folio erstellt bis zu vier Smart-Vorschauen gleichzeitig statt eine nach
  der anderen.
- Import, Vorschauen und Miniaturen halten nach einem Abbruch früher an: Folio
  beendet nur die Fotos, an denen es gerade arbeitet. Der Import nennt Fehler
  in der Reihenfolge der Dateien.
- Der Import läuft auch dann zügig, wenn andere Programme den Mac auslasten.
- Beim schnellen Scrollen liest Folio keine Miniaturen mehr für Fotos, die
  schon nicht mehr zu sehen sind.
- Folio liest die Vorschau eines Fotos nur noch einmal, um alle Gesichter
  darauf zu zeigen, und behält davon nur die Ausschnitte im Speicher.
- Folio sucht nur noch in der Lupe nach Namen für Gesichter, nicht mehr bei jedem
  Foto, das im Raster ausgewählt wird. Die Lupe zeigt die Gesichter sofort und
  ergänzt die Vorschläge.

### Behoben

- In der Bibliothek verdrängen sich Ordner, Sammlungen und Personen nicht mehr
  gegenseitig. Bisher konnte eine Sammlung in der Zeile eines Ordners stehen
  oder ein Ordner in der Zeile einer Sammlung.
- VoiceOver findet die Fotos des Rasters nicht mehr hinter Lupe, Entwickeln
  und Karte.
- Folio gliedert die Anzahl der Fotos überall nach der gewählten Sprache:
  „2.081 Fotos“ auf Deutsch, „2,081 photos“ auf Englisch.
- In schmalen Fenstern öffnen sich die Filter nach unten und verdecken die
  Ansichtswahl nicht mehr.
- Die Lupe bereitet die Vorschau eines Nachbarfotos auch dann vor, wenn das
  Laufwerk des anderen Nachbarfotos nicht angeschlossen ist.
- Scheitert ein Export oder eine Smart-Vorschau beim letzten Schritt, bleibt
  keine versteckte temporäre Datei mehr im Ordner zurück.
- Kann Folio die Entwicklungsvorgaben nicht aus dem Katalog lesen, erscheint
  eine Fehlermeldung statt einer leeren Liste.
- `folio-cli stats` nennt Fotos ohne Kameramodell auf Englisch „unknown“ statt
  „unbekannt“.
- Beim Abholen externer Ergebnisse zählt Folio alle Dateien, die es nicht lesen
  kann. Bisher hörte die Zählung bei 50 Fehlern auf.
- Startet gerade ein anderes Programm, etwa ein externer Entwickler, meldet Folio
  nicht mehr fälschlich, dass bereits Sidecars geschrieben werden oder der Katalog
  geöffnet ist.
- Zwei deutsche Hinweise siezten: der zu den lokalen Anpassungen und der zu den
  vorgeschlagenen Gesichtern. Folio duzt jetzt überall.

## [0.10.1] – 2026-12-18

### Hinzugefügt

- Folio ist als fertige Mac-App für Apple Silicon ab macOS 15 verfügbar.

### Behoben

- In „Entwickeln“ setzt ein Doppelklick auf den Regler, seinen Namen oder
  den Zahlenwert die jeweilige Einstellung zurück. ⌘Z stellt den Wert vor
  dem Doppelklick wieder her. Temperatur und Tönung lassen sich einzeln
  auf die Aufnahmewerte zurücksetzen. Bei einer Smart-Vorschau ohne
  erreichbares Original nutzt Folio die gespeicherten Kamerawerte.

## [0.10.0] – 2026-12-18

Folio entwickelt Fotos in Schwarzweiß und grenzt lokale Korrekturen nach
Helligkeit und Farbe ein. Beim ersten Öffnen eines Katalogs aus 0.9.3
sichert Folio die Datenbank vor der Umstellung. Neue Masken und Mischungen
sollten mit Version 0.10.0 oder neuer bearbeitet werden.

### Hinzugefügt

- Schwarzweißmixer für das ganze Foto und einzelne Masken, mit Farbfiltern,
  gespeicherten Mischungen, Farbhelligkeit und Teiltonung.
- Auswahl nach Zone, Tonwertbereich, Farbton, Sättigung und Struktur. Pipette,
  Overlay, verknüpfte Masken, lokale Gradationskurven, Mischmodi,
  Farbverläufe, Pinselvorgaben und
  Ausgabe einer Maske als Graustufen-TIFF mit 16 Bit.
- Luminanzmasken unter „Entwickeln › Lokale Anpassungen“. Für Lichter,
  Mitteltöne und Tiefen gibt es je fünf Stufen und eine Graustufenvorschau.
- Einzelne Fotos und ganze Ordner im selben Importdialog auswählen.
- Seitenleisten und Filmstreifen in der Übersicht ein- und ausblenden und
  ihre Größe per Maus ändern. Folio merkt sich die Aufteilung.
- Fotos drehen, zoomen und ins Fenster einpassen, in der Lupe den Hintergrund
  wechseln und im Histogramm Warnungen für beschnittene Tonwerte einschalten.
- Fünf Farbmarkierungen zum Filtern und für intelligente Sammlungen.
- [Skript für Folio-Branding.zip](scripts/package-branding.py) zum Verpacken
  der neun Grafiken aus `Branding/`, des README-Banners und des passenden
  Vorschaubilds mit Kamera aus demselben Commit.
  Weitere Dateien im vorhandenen Archiv bleiben erhalten.
- Die lokalen Prüfungen erzeugen die Grafiken in einem temporären Ordner
  und vergleichen sie bytegenau mit den eingecheckten Dateien. Die
  [Grafikprüfung](scripts/check-branding.sh) lässt sich auch einzeln starten.
- [Banner für die README](docs/assets/folio-banner.png) und passendes
  [Vorschaubild für GitHub](docs/assets/github-social-preview-camera.png).
- [Transparentes Folio-Logo](Branding/folio-logo-transparent.svg), einzelnes Kachel-F,
  Favicon und [alternatives Vorschaubild](Branding/github-social-preview.png).
- Optionales [Teilprofil für RawTherapee 5.13](profiles/rawtherapee/Folio-Neutral-Plus-0.5.pp3).
  Es gleicht bei Folio-DNGs ausgehend von „Neutral“ die fehlende halbe Blende
  aus. Die Handbücher erklären auch die Farbwiedergabe in Apples RAW-Decoder.
  Folio schreibt DNGs unverändert.

### Geändert

- Für diese Version gilt die [Folio Noncommercial License 1.0](LICENSE).
- Beim Verkleinern linearer DNGs, etwa aus DxO PureRAW, entfällt der dunkle
  Rand bei Kantenlängen wie 1024 Pixeln. Folio verkleinert das
  ganze Bild vor Masken und Ausschnitt. Die DNG-Kodierung bleibt unverändert.
- Backups pro Katalog getrennt, Wiederherstellung geprüft und bestätigte Änderungen
  aus dem SQLite-Schreibprotokoll in die Sicherung übernommen.
- Papierkorb nur bei aktuellem Filter freigegeben. Duplikate vor dem Ablehnen
  vollständig verglichen und abweichende Bearbeitungen zur Prüfung belassen.
- XMP-Aufträge versioniert, Fehler für einen neuen Versuch behalten und
  mehrdeutige Dateinamen in der Kommandozeile durch Foto-UUIDs auflösbar gemacht.
- Raster, Lupe und Miniaturen nach Änderungen aktualisiert. Bewertungen,
  Markierungen und Entwicklungsschritte lassen sich zurücknehmen.
- Ein Bibliotheksfenster mit anpassbarer Filterleiste, Tastatursteuerung für
  Kurve, Ausschnitt und Zeitleiste sowie gemeinsamer Aktivitätsanzeige.
- Regressionstests für App und Kommandozeile ergänzt. Die Prüfungen laufen
  lokal mit `./scripts/check-local.sh`. Den GitHub-Actions-Workflow entfernt.

### Behoben

- Der Rastertest wartet nach der Zeitmessung auf den Abschluss von Import und
  Vorschauen. Der Lasttest prüft zusätzlich große JPEGs.
- Ungültige XMP-Bewertungen in Dateien und Sidecars bringen den Import nicht mehr
  zum Absturz. Folio übernimmt nur ganze Sterne von 1 bis 5.
- Bei DNG prüft Folio die Streifen oder Kacheln des Hauptbilds vor dem Einlesen.
  Unkomprimierte lineare 8-Bit-DNGs meldet es als nicht unterstützt, weil der
  Systemdecoder weiße Bilder liefern kann. DNGs mit TIFF-Endung öffnet Folio in
  voller Auflösung mit den passenden RAW-Einstellungen.
- Folio meldet lineare Gleitkomma-DNGs mit 24 oder 32 Bit sowie Float16
  mit Deflate ohne Prädiktor oder mit Prädiktor 1 vor dem Dekodieren als
  nicht unterstützt. Float16 ohne Kompression oder mit Deflate und
  Prädiktor 3 bleibt lesbar.
- Sehr kleine RAW-Exporte behalten den gewählten Bildausschnitt.
- DNG-Import und -Export erhalten die Zeitverschiebung der Aufnahme gegenüber UTC.
  Beim erneuten Export bleibt der bekannte Name des Kamera-RAWs erhalten. Ohne
  Metadaten entfällt er. Der DNG-Schreiber übernimmt auch einzeln übergebenes XMP.
- Beim DNG-Export erhält XMP eine Pakethülle. Folio schreibt den IPTC-Block
  als TIFF-Feld vom Typ `LONG`. Damit entfallen beide Warnungen in ExifTool.
- Schmale DNG-Exporte erhalten kleinere Kacheln, damit LibRaw und RawTherapee
  die Zeilen richtig zuordnen. Folio schreibt mindestens 100 KiB je DNG und
  öffnet auch ältere kleine Exporte in voller Auflösung. „Miniaturen neu
  erstellen“ korrigiert im Katalog gespeicherte Miniaturmaße.
  Ist eine Seite kürzer als 22 Pixel, lehnen LibRaw 0.22.2 und RawTherapee
  5.13 das DNG weiterhin ab. Für RawTherapee bleibt beim Export als
  16-Bit-TIFF die gewünschte Größe erhalten.
- DNG-Regressionstests mit synthetischen Dateien prüfen auch den
  Rückgabewert der Kommandozeile bei Teilfehlern und unerreichbaren Originalen.

## [0.9.3] – 2026-12-16

Fotos bekommen Titel und Beschreibung, und die benannten Personen gehen mit ihren
Gesichtsrahmen in Sidecars und Exporte und kommen beim Import zurück.

### Hinzugefügt

- Titel und Beschreibung für jedes Foto: T, „Foto › Titel und Beschreibung …“, das
  Kontextmenü des Rasters oder die Sprechblase in der Infoleiste der Lupe. Bei
  mehreren Fotos bleibt ein Feld, das man nicht ändert, bei jedem Foto, wie es ist.
  Die Lupe zeigt den Titel, das Suchfeld findet beides. Migration `v13-captions`.
- Sidecars tragen Titel und Beschreibung (`dc:title`, `dc:description`), die Namen
  der Personen (`Iptc4xmpExt:PersonInImage`) und, solange das Foto ohne Ausschnitt
  und Drehung entwickelt ist, die Gesichtsrahmen nach dem Standard der Metadata
  Working Group (`mwg-rs:Regions`, auf das gespeicherte Bild bezogen wie
  vorgeschrieben). Personen und Rahmen anderer Programme bleiben stehen: Folio
  merkt sich im Sidecar (`folio:people`), welche Namen es geschrieben hat, und
  ändert nur diese und die, die es kennt. Rahmen für ein anders geformtes Bild
  bleiben unangetastet. Sind Sidecars schon eingeschaltet, kommen Fotos mit
  benannten Personen nach dem Update auf die Liste.
- Der Import liest Titel, Beschreibung und Personen mit Gesichtsrahmen aus der Datei
  (XMP, sonst IPTC) und aus dem Sidecar, wo Folio noch nichts hat. Ein Rahmen auf
  einem Gesicht, das die Bildanalyse gefunden hat, gibt diesem den Namen; sonst
  kommt ein Gesicht dazu, das die Analyse später mit Merkmalen versieht.
- Exporte tragen Titel und Beschreibung (XMP und IPTC), Stichwörter mit Hierarchie
  im XMP und, mit dem neuen Schalter „Personen mitgeben“, Namen und Gesichtsrahmen.
  Auch ein DNG-Export trägt das alles. `folio-cli export --no-people`.
- `folio-cli caption <Datei> [--title <Text>] [--description <Text>]` zeigt und setzt
  Titel und Beschreibung.

### Behoben

- Ein HEIC-Export trug keine Stichwörter: ImageIO schreibt dort keinen IPTC-Block.
  Sie stehen jetzt im XMP.

## [0.9.2] – 2026-12-16

Folio ist mit einem Katalog von 100.000 Fotos gemessen: Das Raster liest schneller, und
die Vorschläge für eine Person kommen in einem Bruchteil der Zeit.

### Hinzugefügt

- Ein Lasttest (`ScaleTests`, nur mit `FOLIO_SCALE`) legt einen Katalog mit
  100.000 erfundenen Fotos an, mit Stichwörtern, Sammlungen, Stapeln,
  Entwicklungen, Orten und 60.000 Gesichtern, und misst, was die App nach jeder
  Änderung liest, dazu Filter, Suche, Karte, Personen, Änderungen an vielen Fotos
  und das Backup. Im Release-Build blieb alles, was nach einer Änderung neu gelesen
  wird, unter 130 ms; die Werte stehen im Testhandbuch.

### Geändert

- Das Raster liest seine Fotos schneller: der ganze Katalog von 100.000 Fotos in
  129 statt 225 ms. Die App liest das Raster nach jeder Bewertung, Markierung und
  jedem Import-Schritt neu.
- Die Vorschläge für eine Person rechnen alle Vergleiche in einem Matrixprodukt:
  77 ms statt 0,94 s für eine Person mit 50 benannten Gesichtern unter 60.000. Der
  Gewinn wächst mit jedem benannten Gesicht.

## [0.9.1] – 2026-12-16

Ein freigestelltes Foto hat beim Export und in den Vorschauen wieder genau die bestellte
Größe.

### Behoben

- Ein freigestelltes Foto kam beim Export und in den Vorschauen oft ein Pixel größer
  heraus als bestellt, etwa 2049 statt 2048 an der langen Kante. Der Decoder rundet
  die Größe eines verkleinerten Bildes auf, und der Ausschnitt wurde an diesem Bild
  gemessen. Er geht jetzt von der rechnerischen Größe aus; ohne Ausschnitt wird das
  überzählige Pixel abgeschnitten.

## [0.9.0] – 2026-12-16

Folio ordnet Stichwörter in einer Hierarchie, malt Pinsel-Masken in der Entwicklung
und lässt Gesichter benennen, mit Vorschlägen, die man bestätigt.

### Hinzugefügt

- Stichwörter in einer Hierarchie: „Orte > Island“ im Stichwort-Dialog legt beide
  an und ordnet sie, die Seitenleiste zeigt sie als Baum mit „Neues
  Unterstichwort …“ und „Verschieben nach“ im Kontextmenü. Ein Stichwort zeigt
  auch die Fotos seiner Unterstichwörter, ein gelöschtes gibt sie nach oben ab.
  Sidecars schreiben und lesen die Hierarchie wie Lightroom
  (`lr:hierarchicalSubject`), `dc:subject` und der IPTC-Block eines Exports nennen
  die übergeordneten Stichwörter mit. Migration `v11-keyword-tree`.
- Pinsel-Masken in der Entwickeln-Ansicht: malen, mit Wahltaste oder „Radieren“
  wegnehmen, Größe mit [ und ], weiche Kante, jeder Strich mit ⌘Z zurücknehmbar.
  Die Striche liegen auf dem Foto und bleiben bei Ausschnitt und Drehung, wo sie
  gemalt wurden.
- Personen benennen: Die Bildanalyse merkt sich jedes Gesicht mit Lage und
  Merkmalen (aus der Standard-Vorschau, wo es eine gibt). Die Lupe zeigt die
  Gesichter des Fotos zum Benennen, mit „Name?“, ✓ und ✗, wo eines einer benannten
  Person ähnlich sieht. Personen stehen in der Seitenleiste, im Suchfeld und als
  Regel einer Smart-Sammlung; „Vorschläge prüfen …“ zeigt die ähnlichsten
  Gesichter ohne Namen. Folio ordnet nie selbst zu, und wer auf einem Foto benannt
  ist, wird für ein anderes Gesicht desselben Fotos nicht vorgeschlagen. Migration
  `v12-people`; Fotos, die schon analysiert waren, werden einmal auf Gesichter
  nachgesehen.
- `folio-cli people list|faces|name|suggest`, und `stats` zählt Gesichter und
  Personen.

### Geändert

- Die Tests mit echten RAW-Dateien nehmen aus `assets/RAW` nur noch eine Auswahl:
  von jeder Kamera, jedem Dateityp und jeder Art der Lage-Angabe die erste und die
  letzte Datei. Mit fast 500 Dateien im Ordner dauerte `swift test` sonst Stunden.
  `FOLIO_ALL_SAMPLES=1` nimmt alle.

## [0.8.1] – 2026-12-16

Die Lupe nimmt bei Fotos, die nie entwickelt wurden, wieder die Vorschauen aus dem
Zwischenspeicher und legt dort ab, was sie liest.

### Behoben

- Die Lupe hielt jedes Foto, das nie entwickelt worden war, für entwickelt und
  noch nicht neu berechnet (seit 0.6.0). Sie las darum bei jedem Besuch das Original,
  statt die Vorschau aus dem Zwischenspeicher zu nehmen, legte nichts von dem, was
  sie gelesen hatte, dort ab und berechnete die 100-%-Ansicht jedes Mal neu. Bei
  einem Foto, dessen Volume nicht angeschlossen war, zeigte sie in 100 % „Original
  nicht verfügbar“, auch wenn eine 1:1-Vorschau gespeichert war. Dasselbe galt für
  Fotos nach „Entwicklung zurücksetzen“.

## [0.8.0] – 2026-12-15

Folio exportiert lineares DNG und liest die DNGs von DxO PureRAW, Hochformate einer
Canon stehen auch bei abgeschalteter Bilddrehung aufrecht, und es gibt einen
Über-Dialog, ein App-Icon und die Handbücher auch auf Englisch.

### Hinzugefügt

- Die drei Handbücher gibt es jetzt auch auf Englisch: `docs/Manual.md`,
  `docs/TestManual.md` und `docs/DeveloperGuide.md`. Jede Fassung verweist oben auf
  die andere, die Übersicht `docs/README.md` ist zweisprachig.
  `DocumentationTests` prüft, dass beide Fassungen dieselben Überschriften und
  Prüfpunkte haben und dass jeder Verweis in den Dokumenten ankommt.
- „Folio › Über Folio“ zeigt Version, Copyright und, wenn die App aus einem
  Paket mit dieser Angabe kommt, den Commit, aus dem sie gebaut wurde.
- Badges in der README: Version, macOS, Apple Silicon, Swift, Sprachen,
  Dokumentation.
- App-Icon, ein F aus leuchtenden Miniaturen in einem Raster, und ein Logo für die
  README in heller und dunkler Fassung. Beides liegt in `Branding/` zusammen mit
  dem Skript, das es zeichnet (`swift Branding/make-branding.swift`).
- Export als DNG (im Export-Dialog und mit `folio-cli export --format dng`): das
  entwickelte Bild als lineares DNG mit 16 Bit je Farbe in Rec. 2020, verlustfrei
  komprimiert, mit JPEG-Vorschau, Metadaten und dem Namen des RAW, aus dem es
  entstand. macOS schreibt kein DNG, Folio setzt die Datei selbst zusammen. Folio
  liest sie farbgetreu zurück; RawTherapee zeigt sie eine halbe Blende dunkler,
  Apples Programme zeigen kräftige Farben etwas gedämpft. Die Sensordaten der
  Kamera enthält die Datei nicht.
- Tests mit den DNGs, die DxO PureRAW 4 aus den vier RAW-Beispielen gemacht hat:
  Import, Metadaten, Vorschauen, Zuordnung zum Original, Rauschminderung und der
  Weg über ein eigenes DNG. Die Beispiele liegen in `assets/PureRAW4`;
  `FOLIO_ASSETS` zeigt auf einen anderen `assets`-Ordner.
- Tests für JPEG mit jeder Endung (`.jpg`, `.JPG`, `.jpeg`), PNG im Import und den
  Export in jedes Format mit erneutem Import.

### Behoben

- Hochformate einer Canon, aufgenommen mit abgeschalteter automatischer Bilddrehung,
  lagen auf der Seite. Die Datei meldet dann „aufrecht“; Folio liest die Lage jetzt
  zusätzlich aus den Kameradaten, bei CR2 und bei DNGs daraus (DxO PureRAW). Fotos,
  die schon im Katalog sind, stellt „Foto › Miniaturen neu erstellen“ oder
  `folio-cli thumbnails` aufrecht. Wer ein solches Foto im Freistellen-Werkzeug
  selbst gedreht hat, muss es dort zurückdrehen.
- „Katalog prüfen“ meldete einen heilen Katalog als beschädigt und riet, ein Backup
  wiederherzustellen, wenn seit dem Start gesucht und danach importiert worden war
  oder folio-cli bei offener App in den Katalog geschrieben hatte
  (`fts5: checksum mismatch`). Die Prüfung läuft jetzt auf einer eigenen
  Verbindung. Wer deshalb ein Backup zurückgeholt hat: Der ersetzte Katalog liegt
  als `catalog-replaced-…` bei den Backups und lässt sich ebenso zurückholen. Die
  Meldung heißt bei einem Fund jetzt „1 Meldung“ statt „1 Meldungen“.

### Geändert

- Das README ist jetzt Englisch, ebenso die Beschreibung des Repositorys auf
  GitHub. Die Handbücher gibt es in beiden Sprachen, der Changelog bleibt
  Deutsch.
- Höchstens 16 Bildarbeiten (Dekodieren, Rendern, Kodieren) laufen gleichzeitig,
  der Rest wartet. Mit 70 gleichzeitigen RAW-Renderings blieb die Testsuite
  stehen, weil macOS keine weiteren Threads mehr startete; die App selbst kam
  nicht in die Nähe.
- Bei DNGs aus DxO PureRAW wirkt der Regler „Rauschen“ jetzt als eigener Filter;
  Apples RAW-Decoder bietet für solche linearen DNGs keine Rauschminderung an, der
  Regler tat bisher nichts. „Farbrauschen“ erscheint nur noch, wo der Decoder es
  anbietet.

## [0.7.0] – 2026-12-14

Miniaturen lassen sich neu erstellen, womit die gestauchten Sony-Miniaturen aus
0.6.0 zu ersetzen sind, und die Dokumentation hat ein Test- und ein
Entwicklerhandbuch bekommen.

### Hinzugefügt

- „Foto › Miniaturen neu erstellen“ und `folio-cli thumbnails`: Miniaturen entstehen
  aus den Originalen neu, auch wenn sich die Dateien nicht geändert haben, für die
  Auswahl oder alle gezeigten Fotos, auf der Kommandozeile mit `--search`,
  `--min-rating`, `--picked` oder `--all`. Damit lassen sich die gestauchten
  Miniaturen ersetzen, die Version 0.6.0 von Sony-ARW geschrieben hat. Entwickelte
  Fotos bekommen wieder die Miniatur ihrer Entwicklung; Fotos auf nicht
  angeschlossenen Laufwerken werden übersprungen und gezählt. Die Originale werden
  nur gelesen.
- Testhandbuch (`docs/Testhandbuch.md`): Testumgebung, was die automatischen Tests
  abdecken, Prüfplan von Hand, Freigabe-Liste.
- Entwicklerhandbuch (`docs/Entwicklerhandbuch.md`): Aufbau, Katalog, Abläufe,
  Regeln, Handgriffe, Release.
- Handbuch: Installieren und Starten, Abschnitt „Wenn etwas nicht stimmt“.
- Übersicht der Dokumentation (`docs/README.md`), im README verlinkt.

### Geändert

- Miniaturen werden unter einem vorläufigen Namen geschrieben und dann umbenannt,
  wie die größeren Vorschauen. Ein Schreiben, das scheitert, lässt die alte
  Miniatur stehen, und das Raster liest nie eine halbe Datei.

### Behoben

- Einstellungen: Beim Umstellen der Sprache blieb die Auswahl „1:1-Vorschauen
  behalten“ („1 Tag“, „7 Tage“, „30 Tage“) in der alten Sprache, bis man den Reiter
  wechselte. Sie wechselt jetzt sofort mit.

## [0.6.1] – 2026-12-14

Ergebnis der Prüfung mit echten RAW-Dateien (CR2 aus Canon EOS-1D X und
5D Mark III, ARW aus Sony ILCE-7M2).

### Behoben

- Miniaturen und Lupen-Vorschauen von Sony-ARW waren gestaucht: Die Datei bettet
  eine 16:9-Vorschau ein, die aus dem 3:2-Bild gequetscht ist. Eine eingebettete
  Vorschau mit falschem Seitenverhältnis wird jetzt verworfen und das Bild selbst
  dekodiert.
- Große Bilder (ab etwa 4000 px) wurden bei jedem Zeichnen neu gerendert, auf dem
  Thread, der zeichnet. Sie werden jetzt einmal gerendert.
- Viele RAW-Renderings gleichzeitig konnten für immer hängen bleiben, weil sie den
  Aufgaben-Pool von Swift blockierten, auf den der RAW-Decoder des Systems wartet.
  Dekodieren, Rendern und Kodieren laufen jetzt auf eigenen Threads (`PictureWork`).

### Hinzugefügt

- Tests mit echten RAW-Dateien für Pipeline, Import, Vorschauen, Export und
  Smart-Vorschauen. Sie laufen nur, wenn in `assets/RAW` Dateien liegen; das
  Repository enthält keine.
- Handbuch: Hinweis, wie ein Hochformat gedreht wird, das auf der Seite liegt.
- Dieses Changelog.

### Geändert

- README und `AGENTS.md` nennen, mit welchen RAW-Dateien geprüft ist und mit
  welchen nicht (EOS-1D X Mark II, CR3, DNG aus DxO PureRAW).

## [0.6.0] – 2026-12-14

Erste Veröffentlichung. Sie enthält alle sechs Meilensteine des Plans.

### Hinzugefügt

- **Katalog und Import (Meilenstein 1).** Katalog als `.folio`-Paket mit SQLite,
  Import ohne Verschieben oder Kopieren der Originale, Miniaturen, Raster für
  über 100.000 Fotos, `folio-cli` mit `import` und `stats`.
- **Sichten (Meilenstein 2).** Filterleiste und Zeitleiste, Lupe mit Zoom bis
  100 %, Bewertungen und Markierungen, Sammlungen und Smart-Sammlungen,
  Stichwörter, Volltextsuche, Aufräumen (Abgelehnte in den Papierkorb,
  Duplikate), Standard- und 1:1-Vorschauen mit begrenztem Cache.
- **Externe RAW-Entwickler und Stapel (Meilenstein 3).** Übergabe an Programme
  wie DxO PureRAW, Abholen der Ergebnisse, Stapel aus Original und entwickelter
  Fassung.
- **Entwickeln (Meilenstein 4).** Nicht-destruktive Entwicklung mit Core Image:
  Weißabgleich, Tonwerte, Präsenz, Gradationskurve, HSL, Details, Freistellen,
  lokale Anpassungen, Vorgaben, Histogramm, Vorher/Nachher.
- **Export und Offline (Meilenstein 5).** Export als JPEG, HEIC, TIFF und PNG
  mit Namensvorlage und Wasserzeichen, Smart-Vorschauen für Fotos auf nicht
  angeschlossenen Laufwerken, XMP-Sidecars, Katalog-Backups mit Prüfung und
  Wiederherstellung.
- **Nach Bedarf (Meilenstein 6).** Karte, ähnliche Fotos, Personen-Filter,
  Motivmaske.
- Oberfläche, CLI und Fehlermeldungen in Deutsch und Englisch.
- Benutzerhandbuch `docs/Handbuch.md`.

### Bekannte Lücken

- Smart-Vorschauen sind HEIC, kein lineares DNG; kein DNG-Export.
- Keine KI-Rauschreduzierung, keine Pinsel-Masken.
- Gesichter werden gezählt, Personen nicht benannt.
- Sidecars ohne Titel, Sammlungen ohne Sätze, Stichwörter ohne Hierarchie.

[Unveröffentlicht]: https://github.com/HendrikReh/Folio/compare/v0.14.0...HEAD
[0.14.0]: https://github.com/HendrikReh/Folio/releases/tag/v0.14.0
[0.13.0]: https://github.com/HendrikReh/Folio/releases/tag/v0.13.0
[0.12.0]: https://github.com/HendrikReh/Folio/releases/tag/v0.12.0
[0.11.0]: https://github.com/HendrikReh/Folio/releases/tag/v0.11.0
[0.10.1]: https://github.com/HendrikReh/Folio/releases/tag/v0.10.1
[0.10.0]: https://github.com/HendrikReh/Folio/releases/tag/v0.10.0
[0.9.3]: https://github.com/HendrikReh/Folio/releases/tag/v0.9.3
[0.9.2]: https://github.com/HendrikReh/Folio/releases/tag/v0.9.2
[0.9.1]: https://github.com/HendrikReh/Folio/releases/tag/v0.9.1
[0.9.0]: https://github.com/HendrikReh/Folio/releases/tag/v0.9.0
[0.8.1]: https://github.com/HendrikReh/Folio/releases/tag/v0.8.1
[0.8.0]: https://github.com/HendrikReh/Folio/releases/tag/v0.8.0
[0.7.0]: https://github.com/HendrikReh/Folio/releases/tag/v0.7.0
[0.6.1]: https://github.com/HendrikReh/Folio/releases/tag/v0.6.1
[0.6.0]: https://github.com/HendrikReh/Folio/releases/tag/v0.6.0
