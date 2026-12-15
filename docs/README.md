# Dokumentation zu Folio

Drei Handbücher, je eines für die Frage, mit der man kommt. Alle gelten für
Version 0.7.0.

| Wer | Dokument | Inhalt |
| --- | --- | --- |
| Wer mit Folio Fotos verwaltet | [Handbuch](Handbuch.md) | Erste Schritte, alle Funktionen, Tastenkürzel, Kommandozeile, Hilfe bei Problemen, Grenzen der Version |
| Wer Folio prüft | [Testhandbuch](Testhandbuch.md) | Sichere Testumgebung, Testfotos, automatische Tests, Prüfplan von Hand, neue Kameras, Tempo messen, Fehler melden, Freigabe |
| Wer am Code arbeitet | [Entwicklerhandbuch](Entwicklerhandbuch.md) | Aufbau, Katalog, Abläufe, Entwicklungs-Pipeline, Nebenläufigkeit, Regeln, Handgriffe, Release |

Außerhalb dieses Ordners:

- [README](../README.md): Überblick, Stand, Bauen und Starten, auf Englisch.
- [Changelog](../CHANGELOG.md): was sich von Version zu Version ändert.
- [AGENTS.md](../AGENTS.md): Hinweise für Coding-Agenten, auf Englisch. Die
  dichteste Beschreibung des Codes.

## Was wohin gehört

- Ändert sich, was der Anwender sieht oder tut, gehört das ins Handbuch.
- Kommt eine Funktion dazu, bekommt der Prüfplan im Testhandbuch ihre Punkte.
- Ändert sich eine Regel oder der Aufbau, gehört das ins Entwicklerhandbuch und in
  `AGENTS.md`.
- Jede Änderung, die ein Release erreicht, steht im Changelog.
