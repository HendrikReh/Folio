# Dokumentation zu Folio · Folio documentation

[Deutsch](#deutsch) · [English](#english)

## Deutsch

Drei Handbücher, je eines für die Frage, mit der man kommt, jedes auf Deutsch und
auf Englisch. Alle gelten für Version 0.10.1. Die Himmelsauswahl ist als
Neuerung im Entwicklungsstand gekennzeichnet.

| Wer | Dokument | Inhalt |
| --- | --- | --- |
| Wer mit Folio Fotos verwaltet | [Handbuch](Handbuch.md) | Erste Schritte, alle Funktionen, Tastenkürzel, Kommandozeile, Hilfe bei Problemen, Grenzen der Version |
| Wer Folio prüft | [Testhandbuch](Testhandbuch.md) | Sichere Testumgebung, Testfotos, automatische Tests, Prüfplan von Hand, neue Kameras, Tempo messen, Fehler melden, Freigabe |
| Wer am Code arbeitet | [Entwicklerhandbuch](Entwicklerhandbuch.md) | Aufbau, Katalog, Abläufe, Entwicklungs-Pipeline, Nebenläufigkeit, Regeln, Handgriffe, Release |

Außerhalb dieses Ordners:

- [Wissensbasis](../knowledge/index.md) auf Englisch. Sie verknüpft Arbeitsabläufe
  mit dem Quellcode, den Katalogdaten und den zugehörigen Tests.
- [README](../README.md): Überblick, Stand, Bauen und Starten, auf Englisch.
- [Changelog](../CHANGELOG.md): was sich von Version zu Version ändert, auf Deutsch.
- [AGENTS.md](../AGENTS.md): kompakte Hinweise und Regeln für Coding-Agenten, auf
  Englisch, mit Verweisen in die Handbücher.

### Was wohin gehört

- Ändert sich, was der Anwender sieht oder tut, gehört das ins Handbuch.
- Kommt eine Funktion dazu, bekommt der Prüfplan im Testhandbuch ihre Punkte.
- Ändert sich eine Regel oder der Aufbau, gehört das ins Entwicklerhandbuch;
  projektweite Regeln für Agenten gehören zusätzlich in `AGENTS.md`.
- Jede Änderung an einem Handbuch kommt im selben Commit in beide Sprachen.
  `DocumentationTests` prüft, dass beide Fassungen gleich gegliedert sind.
- Jede Änderung, die ein Release erreicht, steht im Changelog.

## English

Three manuals, one for each question you come with, each in German and English.
All describe version 0.10.1 and mark Select Sky as a development feature.

| For | Document | Content |
| --- | --- | --- |
| People who manage their photos with Folio | [Manual](Manual.md) | First steps, every feature, keyboard shortcuts, command line, help with problems, limits of the version |
| People who test Folio | [Test Manual](TestManual.md) | A safe test environment, test photos, automated tests, manual check plan, new cameras, measuring speed, reporting bugs, sign-off |
| People who work on the code | [Developer Guide](DeveloperGuide.md) | Structure, catalog, flows, develop pipeline, concurrency, rules, recipes, release |

Outside this folder:

- The [knowledge base](../knowledge/index.md) connects workflows to the source
  code, catalog data and tests that explain them.
- [README](../README.md): overview, status, building and running, in English.
- [Changelog](../CHANGELOG.md): what changes from version to version, in German.
- [AGENTS.md](../AGENTS.md): concise guidance and rules for coding agents, in
  English, with pointers into the manuals.

### What goes where

- When what the user sees or does changes, it goes into the manual.
- When a feature is added, the check plan in the test manual gets its checks.
- When a rule or the structure changes, it goes into the developer guide;
  repo-wide rules for agents also go into `AGENTS.md`.
- Every change to a manual goes into both languages in the same commit.
  `DocumentationTests` checks that both versions have the same structure.
- Every change that reaches a release is in the changelog.
