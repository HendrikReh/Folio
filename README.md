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
```

## Aufbau

| Modul | Inhalt |
| --- | --- |
| `FolioCore` | Dateiformate, EXIF-Datum, Pfade der Vorschauen |
| `FolioCatalog` | Datenbankschema, Migrationen, Abfragen |
| `FolioImport` | Ordner-Scan, Metadaten, Teil-Hash, Miniaturen, Importer |
| `Folio` | SwiftUI-App mit AppKit-Raster |
| `folio-cli` | Kommandozeile: `import`, `stats` |
