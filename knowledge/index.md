---
okf_version: "0.3"
title: "Folio knowledge base"
description: "Use this guide to understand Folio’s macOS photo workflows, trace behavior to Swift code and catalog records, or choose tests for a change."
---

# Folio knowledge base

This guide covers [version 0.9.3 and subsequent development](reference/status.md) at [`1e4c62d`](https://github.com/HendrikReh/Folio/commit/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53). Each topic cites the source files at that revision. The footnote labels also give repository paths for offline use.

## Start with a task

* [Run Folio with a disposable catalog](playbooks/setup.md) - Build the app and CLI, select the same throwaway package for both and keep source photos safe.
* [Import and reimport](workflows/import.md) - Trace folder scanning, unchanged-file skips, metadata precedence and invalidation after an original changes.
* [DNG input, export and color reproduction](reference/dng.md) - Check a DNG’s primary image, trace capture time and filename metadata, and compare colors across viewers.
* [Previews and offline work](workflows/previews.md) - Choose the right preview before disconnecting a volume and diagnose a missing or stale image.
* [Duplicate review and Trash](workflows/cleanup.md) - Distinguish catalog-wide duplicate rejection from moving only the visible rejected originals to the macOS Trash.
* [XMP writing and retries](workflows/sidecars.md) - Find the sidecar Folio uses and diagnose why a write remains pending after a pass.
* [Backup verification and restore](workflows/backups.md) - Choose a database backup, understand retention and follow a restore through the package lock and recovery copy.
* [Command-line reference](reference/cli.md) - Find all 13 top-level commands, their selection rules and how scripts detect ambiguity and partial failure.
* [Working on Folio with a coding agent](playbooks/agents.md) - Check the source revision, choose documentation and tests for a change, and use Stack Overflow for Agents when useful.
* [Troubleshoot missing photos, stale images and hangs](playbooks/troubleshooting.md) - Choose a first check for common symptoms and capture enough evidence for a reproducible report.

## Browse all 26 topics

* [Workflows](workflows/index.md) - Trace a photograph from import through editing, output and recovery.
* [Catalog](catalog/index.md) - Look up photo identity, selection rules, metadata and local analysis.
* [Architecture](architecture/index.md) - Follow SwiftPM dependencies, window state and blocking image work.
* [Reference](reference/index.md) - Check commands, file formats, release boundaries and known limitations.
* [Playbooks](playbooks/index.md) - Reproduce problems safely and select checks for a change.

## Manuals in both languages

| Audience | English | Deutsch |
| --- | --- | --- |
| Photographers | [Manual](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/Manual.md) | [Handbuch](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/Handbuch.md) |
| Testers | [Test manual](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/TestManual.md) | [Testhandbuch](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/Testhandbuch.md) |
| Developers | [Developer guide](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/DeveloperGuide.md) | [Entwicklerhandbuch](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/docs/Entwicklerhandbuch.md) |

## About this bundle

The [bundle history](log.md) records changes to this guide. The [German changelog](https://github.com/HendrikReh/Folio/blob/1e4c62d72cc0ffbd0c4c7ffe8a92474b91455f53/CHANGELOG.md) records changes to Folio. These pages were generated from the repository and have no independent review recorded. When working on a newer checkout, compare the cited revision with the current files.
