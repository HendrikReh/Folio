<h1 align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Branding/folio-logo-dark.svg">
    <img src="Branding/folio-logo-light.svg" alt="Folio" width="360">
  </picture>
</h1>

<p align="center">
  <a href="CHANGELOG.md"><img src="https://img.shields.io/badge/Version-0.7.0-9B5DE5" alt="Version 0.7.0"></a>
  <img src="https://img.shields.io/badge/macOS-15%2B-263041?logo=apple&amp;logoColor=white" alt="macOS 15 oder neuer">
  <img src="https://img.shields.io/badge/Mac-Apple%20Silicon-263041?logo=apple&amp;logoColor=white" alt="Apple Silicon">
  <img src="https://img.shields.io/badge/Swift-6-F08A4B?logo=swift&amp;logoColor=white" alt="Swift 6">
  <a href="#sprache"><img src="https://img.shields.io/badge/Sprache-Deutsch%20%7C%20English-E0557A" alt="Sprache: Deutsch und Englisch"></a>
  <a href="docs/README.md"><img src="https://img.shields.io/badge/Doku-Handbuch-F6C453" alt="Dokumentation"></a>
</p>

Native Fotoverwaltung für macOS, als Eigenprojekt für den eigenen Bestand
(ca. 100.000 RAWs von Canon EOS-1D X Mark II und Sony Alpha).
Spezifikation und Plan: siehe Claude-Dokument „Folio – Technische Spezifikation und Implementierungsplan“.

## Was Folio kann

Das [Handbuch](docs/Handbuch.md) beschreibt alles im Einzelnen. Kurz:

- **Katalog und Import.** Der Katalog ist ein Paket `~/Pictures/Folio/Folio.folio`
  (SQLite über GRDB, Vorschauen als HEIC). Der Import liest Ordner rekursiv ein, die
  Originale bleiben am Ort und werden nie verändert. Unveränderte Dateien werden
  übersprungen, ein abgebrochener Import lässt sich einfach neu starten. Laufwerke
  erkennt Folio an ihrer Kennung, nicht am Pfad. Hochformate einer Canon stehen auch
  dann aufrecht, wenn die automatische Bilddrehung der Kamera abgeschaltet war (CR2
  und DNGs daraus).
- **Sichten.** Raster für 100.000 Fotos und mehr, Lupe mit 100-%-Ansicht,
  Zeitleiste, Filter nach Kamera, Objektiv, Stichwort, Bewertung und Markierung,
  Volltextsuche über Dateiname, Ordner, Kamera, Objektiv und Stichwörter.
- **Ordnen.** Sterne und Markierungen, Sammlungen und Smart-Sammlungen,
  Stichwörter, Stapel.
- **Aufräumen.** Abgelehnte Fotos nach Rückfrage in den Papierkorb von macOS,
  Duplikate finden und überzählige ablehnen.
- **Entwickeln.** Nicht-destruktiv mit Core Image: Weißabgleich, Tonwerte,
  Gradationskurve, HSL, Schärfen und Rauschen, Freistellen und Ausrichten, lokale
  Anpassungen als Verlauf, Radial und Motivmaske, Vorgaben, Kopieren und Einfügen,
  Rückgängig.
- **Externe RAW-Entwickler.** Übergabe an Programme wie DxO PureRAW; die Ergebnisse
  holt Folio von selbst ab und stapelt sie mit dem Original.
- **Karte, ähnliche Fotos, Personen.** Karte der Aufnahmeorte, „Ähnliche Fotos
  zeigen“ und ein Filter für Fotos mit Gesichtern über eine Bildanalyse, die
  vollständig auf dem Mac läuft.
- **Export.** JPEG, HEIC, TIFF (16 Bit), PNG und lineares DNG mit Größe,
  Farbprofil, Nachschärfen, Metadaten-Filter, Namensvorlagen und Wasserzeichen. Das
  DNG enthält das entwickelte Bild zum Weiterbearbeiten in einem RAW-Entwickler.
- **Ohne Laufwerk arbeiten.** Standard- und 1:1-Vorschauen für die Lupe,
  Smart-Vorschauen zum Entwickeln und Exportieren, wenn das Original nicht
  angeschlossen ist. Miniaturen lassen sich aus den Originalen neu erstellen.
- **Sichern.** XMP-Sidecars neben den Originalen (abschaltbar, anfangs aus),
  Katalog-Backups beim Beenden und vor jeder Migration, Integritätsprüfung und
  Wiederherstellung.
- **Kommandozeile.** `folio-cli` für Import, Vorschauen, Miniaturen, Export,
  Sidecars, Backups und Analyse.

## Stand

Version 0.7.0; was sich von Version zu Version ändert, steht im
[Changelog](CHANGELOG.md). Alle sechs Meilensteine des Plans sind umgesetzt:

| Meilenstein | Inhalt |
| --- | --- |
| 1 Katalog und Import | Katalog, Import, Miniaturen, Raster, CLI |
| 2 Sichten | Filter, Zeitleiste, Lupe, Bewertungen, Sammlungen, Stichwörter, Suche, Aufräumen, Vorschauen |
| 3 Externe RAW-Entwickler | Übergabe, Abholen der Ergebnisse, Stapel |
| 4 Entwickeln | Entwicklungs-Pipeline, Regler, Freistellen, Masken, Vorgaben |
| 5 Export und Offline | Export, Smart-Vorschauen, XMP-Sidecars, Backups |
| 6 Nach Bedarf | Karte, ähnliche Fotos, Personen-Filter, Motivmaske |

Was fehlt oder vom Plan abweicht:

- Die Entwicklung von RAW-Dateien ist mit vier echten Dateien geprüft: CR2 aus
  Canon EOS-1D X und 5D Mark III, ARW aus Sony ILCE-7M2, dazu die vier DNGs, die DxO
  PureRAW 4 aus ihnen gemacht hat. Noch nicht geprüft sind die EOS-1D X Mark II und
  CR3. Die Tests mit echten Dateien laufen nur, wenn in `assets/RAW` und
  `assets/PureRAW…` Dateien liegen; das Repository enthält keine.
- Smart-Vorschauen sind HEIC mit 2560 px, kein lineares DNG.
- Ein DNG-Export enthält das entwickelte Bild, nicht die Sensordaten der Kamera.
  Apples Programme zeigen kräftige Farben darin etwas gedämpft, RawTherapee eine
  halbe Blende dunkler.
- Keine KI-Rauschreduzierung, keine Pinsel-Masken.
- Gesichter werden gezählt, Personen nicht erkannt oder benannt. Geprüft ist das
  Zählen bisher nur an vier Porträts.
- Sidecars enthalten Bewertung, Stichwörter, Markierung und Entwicklung, aber
  keinen Titel.
- Sammlungen ohne Gruppen, Stichwörter ohne Hierarchie.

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

# Fehlende Vorschauen für den ganzen Katalog erstellen (standard oder full)
swift run -c release folio-cli previews --level standard

# Miniaturen aus den Originalen neu erstellen, hier für alle Fotos einer Sony
swift run -c release folio-cli thumbnails --search sony

# Export, Smart-Vorschauen, Sidecars, Backups, Bildanalyse
swift run -c release folio-cli export --to ~/Desktop/Auswahl --picked --long-edge 2048
swift run -c release folio-cli smart --min-rating 4
swift run -c release folio-cli sidecars on
swift run -c release folio-cli backup create
swift run -c release folio-cli analyze

# Eigener Katalog statt Standardpfad
swift run -c release folio-cli import --catalog ~/Desktop/Test.folio /Volumes/Fotos/2016

# App mit einem anderen Katalog starten
FOLIO_CATALOG=~/Desktop/Test.folio swift run Folio
```

## Aufbau

| Modul | Inhalt |
| --- | --- |
| `FolioCore` | Dateiformate, EXIF-Datum, Vorschau-Cache, Entwicklungseinstellungen, Sprache |
| `FolioRender` | Entwicklungs-Pipeline auf Core Image, Histogramm, Motivmaske |
| `FolioCatalog` | Datenbankschema, Migrationen, Abfragen, Backups |
| `FolioImport` | Import, Vorschauen, Export, Sidecars, externe Entwickler, Bildanalyse |
| `Folio` | SwiftUI-App mit AppKit-Raster |
| `folio-cli` | Kommandozeile: `import`, `previews`, `thumbnails`, `external`, `export`, `smart`, `sidecars`, `backup`, `analyze`, `similar`, `stats` |

App-Icon und Logo liegen in `Branding/`. `swift Branding/make-branding.swift`
zeichnet sie neu; geändert wird das Skript, nicht die Dateien.

## Dokumentation

| Für wen | Dokument |
| --- | --- |
| Anwender | [Handbuch](docs/Handbuch.md) |
| Tester | [Testhandbuch](docs/Testhandbuch.md) |
| Entwickler | [Entwicklerhandbuch](docs/Entwicklerhandbuch.md) |

Die [Übersicht](docs/README.md) sagt, was in welchem Dokument steht. Hinweise für
Coding-Agenten stehen in [AGENTS.md](AGENTS.md).
