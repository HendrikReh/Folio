# Folio

Native Fotoverwaltung für macOS, als Eigenprojekt für den eigenen Bestand
(ca. 100.000 RAWs von Canon EOS-1D X Mark II und Sony Alpha).
Spezifikation und Plan: siehe Claude-Dokument „Folio – Technische Spezifikation und Implementierungsplan“.

## Stand: Meilenstein 1 (Katalog und Import)

- Katalog als Paket `~/Pictures/Folio/Folio.folio` (SQLite über GRDB, Miniaturen als HEIC).
- Import „Hinzufügen“: Ordner rekursiv einlesen, Originale bleiben am Ort.
  EXIF, Teil-Hash (SHA-256 über Größe, erstes und letztes MB) und 320-px-Miniatur
  aus der eingebetteten Vorschau. Unveränderte Dateien werden übersprungen,
  ein abgebrochener Import kann einfach neu gestartet werden.
- App mit Ordnerliste und Raster (`NSCollectionView`).
- Kommandozeile `folio-cli` für Import-Tests mit dem echten Bestand.

## Meilenstein 2 (Sichten), begonnen

- Filterleiste über dem Raster: Freitext (Dateiname, Ordner, Kamera, Objektiv),
  Kamera und Objektiv als Menü. Alle Filter lassen sich kombinieren.
- Zeitleiste: Aufnahmen pro Monat als Histogramm. Klicken wählt einen Monat,
  Ziehen einen Zeitraum, erneutes Klicken hebt die Auswahl auf.
- Lupe: ein Foto groß, mit Einpassen und 100-%-Ansicht. Öffnen mit E, Eingabetaste
  oder Doppelklick, zurück mit G oder Esc. Pfeiltasten blättern, Leertaste, Z oder
  Klick wechseln zwischen Einpassen und 100 %, Ziehen verschiebt den Ausschnitt.
  Ist das Laufwerk mit dem Original nicht angeschlossen, zeigt die Lupe die Miniatur.
- Bewertungen: Sterne mit den Tasten 0 bis 5, Markierung mit P (ausgewählt),
  X (abgelehnt) und U (entfernen). Im Raster gelten sie für alle ausgewählten Fotos,
  in der Lupe für das gezeigte. Dieselben Befehle stehen im Menü „Foto“.
- Die Filterleiste filtert zusätzlich nach Mindestbewertung und Markierung.
- Sammlungen in der Seitenleiste, unabhängig von den Ordnern. Eine Sammlung nimmt
  Fotos auf, die du hineinlegst (Foto › Zur Sammlung hinzufügen), ein Foto kann in
  mehreren Sammlungen liegen. Die Entf-Taste nimmt es wieder heraus, das Foto selbst
  bleibt im Katalog. Eine Smart-Sammlung merkt sich die gesetzten Filter als Regel
  (Ablage bzw. File › Neue Smart-Sammlung aus Filter) und zeigt immer, was dazu passt.
  Die Filterleiste grenzt beide Arten weiter ein.
- Stichwörter: K öffnet für die ausgewählten Fotos den Stichwort-Dialog. Dort
  lassen sich Stichwörter eintippen (mehrere durch Komma getrennt), aus Vorschlägen
  übernehmen und wieder entfernen. Groß- und Kleinschreibung unterscheidet nicht:
  „Island“ und „island“ sind dasselbe Stichwort. Die Seitenleiste listet alle
  Stichwörter, ein Klick zeigt die Fotos dazu. Die Filterleiste hat ein Menü
  „Stichwort“, und die Textsuche findet auch Stichwörter. Umbenennen gilt für alle
  Fotos; gibt es den neuen Namen schon, werden beide Stichwörter zusammengelegt.
- Beim Import übernimmt Folio Stichwörter aus der Datei (IPTC, XMP) und aus einem
  XMP-Sidecar daneben, etwa `IMG_0001.xmp` zu `IMG_0001.CR2`. Der Import fügt nur
  hinzu und entfernt nie ein Stichwort.
- Volltextsuche: Das Suchfeld (⌘F) sucht in Dateiname, Ordner, Kamera, Objektiv und
  Stichwörtern, über einen Index im Katalog, der auch bei 100.000 Fotos schnell
  bleibt. Mehrere Begriffe müssen alle vorkommen, ein Begriff darf mitten im
  Wort stehen (`0042` findet `DSC00042.ARW`). Anführungszeichen halten Wörter
  zusammen (`"Kap Verde"`), ein Minus schließt aus (`island -sony`). Groß- und
  Kleinschreibung, Umlaute und Akzente zählen nicht: `agypten` findet „Ägypten“,
  `strasse` findet „Straße“. Esc leert das Suchfeld.
- Aufräumen: Die Seitenleiste zeigt unter „Abgelehnt“ alle mit X abgelehnten Fotos
  des Katalogs gesammelt. U nimmt eine Ablehnung zurück. Erst die Schaltfläche
  „… in den Papierkorb legen“ und eine Rückfrage legen die Originaldateien der
  gezeigten Fotos samt XMP-Begleitdateien in den Papierkorb von macOS und nehmen
  die Fotos aus dem Katalog. Endgültig gelöscht wird nichts. Ist ein Laufwerk nicht
  angeschlossen, bleiben dessen Fotos unberührt.
- Duplikate: Unter „Duplikate“ stehen Fotos, deren Datei mehrfach im Katalog liegt
  (gleiche Größe, gleiches erstes und letztes Megabyte). Die Lupe zeigt dort den
  Ordner jeder Kopie. „Überzählige ablehnen“ markiert aus jeder Gruppe alle Kopien
  bis auf eine als abgelehnt; die verbleibende übernimmt Stichwörter, Sammlungen
  und die beste Bewertung. `folio-cli stats` nennt beide Zahlen.

## Sprache

Folio gibt es auf Deutsch und Englisch. Beim ersten Start gilt die Systemsprache
(Englisch, wenn das System weder Deutsch noch Englisch spricht). In der App lässt
sich die Sprache unter Einstellungen (⌘,) umstellen, die Oberfläche wechselt sofort.
`folio-cli` folgt der Systemsprache. Die Umgebungsvariable `FOLIO_LANGUAGE=de` oder
`FOLIO_LANGUAGE=en` legt die Sprache für einen Start fest, in der App wie in
`folio-cli`. Menüs, die macOS selbst liefert (Ablage, Bearbeiten, Fenster), folgen
der Systemsprache.

## Voraussetzungen

- macOS 15 oder neuer, Apple Silicon
- Xcode 16 oder neuer (Swift 6)

## Bauen, testen, starten

```bash
swift build
swift test

# App starten (oder Package.swift in Xcode öffnen, Schema „Folio“ wählen, ⌘R)
swift run Folio

# Import von der Kommandozeile, mit Zeitmessung
swift run -c release folio-cli import ~/Pictures/Raw/2016
swift run -c release folio-cli stats

# Eigener Katalog statt Standardpfad
swift run -c release folio-cli import --catalog ~/Desktop/Test.folio /Volumes/Fotos/2016

# App mit einem anderen Katalog starten
FOLIO_CATALOG=~/Desktop/Test.folio swift run Folio
```

## Aufbau

| Modul | Inhalt |
| --- | --- |
| `FolioCore` | Dateiformate, EXIF-Datum, Pfade der Vorschauen |
| `FolioCatalog` | Datenbankschema, Migrationen, Abfragen |
| `FolioImport` | Ordner-Scan, Metadaten, Teil-Hash, Miniaturen, Importer |
| `Folio` | SwiftUI-App mit AppKit-Raster |
| `folio-cli` | Kommandozeile: `import`, `stats` |
