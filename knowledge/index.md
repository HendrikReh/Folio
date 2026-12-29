---
okf_version: "0.3"
title: "Folio knowledge base"
description: "Use this guide to understand Folio’s macOS photo workflows, trace behavior to Swift code and catalog records, or choose tests for a change."
---

# Folio knowledge base

This guide covers [version 0.13.0](reference/status.md), released on 29 December 2026, at [`2b26be9`](https://github.com/HendrikReh/Folio/commit/2b26be9e31a99a8d2574c7abcaba64fda65225c4). Each topic cites the source files at that revision. The footnote labels also give repository paths for offline use.

## Start with a task

* [Run Folio with a disposable catalog](playbooks/setup.md) - Build the app and CLI, select the same throwaway package for both and keep source photos safe.
* [Import and reimport](workflows/import.md) - Trace how photos are chosen, copied and read, why a repeated import skips unchanged files and what happens after an original changes.
* [DNG input, export and color reproduction](reference/dng.md) - Check the primary image and metadata, compare color across readers and apply Folio’s optional RawTherapee profile.
* [Round trip to an image editor](workflows/editors.md) - Follow a developed photo as a TIFF into Affinity and back, and find out why a saved change does not show in Folio.
* [Filters, collections and the timeline](catalog/filters.md) - See how filters, rules and groups choose photos and why the grid, sidebar counts, map and monthly timeline can show different totals.
* [Previews and offline work](workflows/previews.md) - Choose the right preview before disconnecting a volume and diagnose a missing or stale image.
* [Rejected photos, duplicates and damaged files](workflows/cleanup.md) - See what excluding rejected photos changes, how Folio compares surplus copies and how to find damaged originals.
* [Masks and black and white](workflows/masks.md) - Trace how Folio builds a selection, combines masks and mixes black and white, and why a mask can come out empty.
* [XMP writing and retries](workflows/sidecars.md) - Find the sidecar Folio uses and diagnose why a write remains pending after a pass.
* [Catalog package and photo identity](catalog/storage.md) - Trace photo identity from volume to asset and see which SQLite connections keep the catalog locked.
* [Several catalogs and shared settings](catalog/switching.md) - See how Folio switches between catalogs, what every catalog on the Mac shares and why a missing catalog is never replaced by an empty one.
* [Backup verification and restore](workflows/backups.md) - Choose and verify a backup, understand retention and decide how to retry a restore when the catalog is in use.
* [Command-line reference](reference/cli.md) - Find all 14 commands, their selection rules and how to handle ambiguous names, partial failures and blocked restores.
* [Working on Folio with a coding agent](playbooks/agents.md) - Check the source revision, choose documentation and tests for a change, and use Stack Overflow for Agents when useful.
* [Troubleshoot missing photos, stale images and hangs](playbooks/troubleshooting.md) - Choose a first check for common symptoms and capture enough evidence for a reproducible report.

## Browse all 29 topics

* [Workflows](workflows/index.md) - Trace a photograph from import through editing, output and recovery.
* [Catalog](catalog/index.md) - Look up photo identity, selection rules, metadata and local analysis.
* [Architecture](architecture/index.md) - Follow SwiftPM dependencies, window state and blocking image work.
* [Reference](reference/index.md) - Check commands, file formats, release boundaries and known limitations.
* [Playbooks](playbooks/index.md) - Reproduce problems safely and select checks for a change.

## Manuals in both languages

| Audience | English | Deutsch |
| --- | --- | --- |
| Photographers | [Manual](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md) | [Handbuch](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Handbuch.md) |
| Testers | [Test manual](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/TestManual.md) | [Testhandbuch](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Testhandbuch.md) |
| Developers | [Developer guide](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md) | [Entwicklerhandbuch](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Entwicklerhandbuch.md) |

## About this bundle

The [bundle history](log.md) records changes to this guide. The [German changelog](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/CHANGELOG.md) records changes to Folio. These pages were generated from the repository and have no independent review recorded. When working on a newer checkout, compare the cited revision with the current files.
