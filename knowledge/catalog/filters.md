---
type: Data model
title: "Filters, collections and the timeline"
description: "See how filters, rules and groups choose photos and why the grid, sidebar counts, map and monthly timeline can show different totals."
tags: [filters, timeline, collections, groups, rules, scope]
generated: { by: "claude-code/claude-opus-5-6", at: "2026-12-29T17:30:00Z" }
sources:
  - id: filter
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/PhotoFilter.swift"
    title: "Sources/FolioCatalog/PhotoFilter.swift"
  - id: collection
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/Collections.swift#L96-L173"
    title: "Sources/FolioCatalog/Collections.swift lines 96–173"
  - id: tests
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioCatalogTests/CollectionTests.swift"
    title: "Tests/FolioCatalogTests/CollectionTests.swift"
  - id: app
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/AppModel.swift#L622-L654"
    title: "Sources/Folio/AppModel.swift lines 622–654"
  - id: manual
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L289-L309"
    title: "docs/Manual.md lines 289–309"
  - id: guide
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L304-L305"
    title: "docs/DeveloperGuide.md lines 304–305"
  - id: map
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/Analysis.swift#L30-L51"
    title: "Sources/FolioCatalog/Analysis.swift lines 30–51"
  - id: plan
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/TestManual.md?plain=1#L293-L294"
    title: "docs/TestManual.md lines 293–294"
  - id: window
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L222-L265"
    title: "docs/Manual.md lines 222–265"
  - id: ids
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L210-L229"
    title: "docs/DeveloperGuide.md lines 210–229"
  - id: organizing
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L361-L400"
    title: "docs/Manual.md lines 361–400"
  - id: rules
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/AppModel+Rules.swift"
    title: "Sources/Folio/AppModel+Rules.swift"
  - id: draft
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/RuleDraft.swift"
    title: "Sources/Folio/RuleDraft.swift"
  - id: groups
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/CollectionGroups.swift"
    title: "Sources/FolioCatalog/CollectionGroups.swift"
  - id: recipe
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L1141-L1154"
    title: "docs/DeveloperGuide.md lines 1141–1154"
  - id: gaps
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L1432-L1510"
    title: "docs/DeveloperGuide.md lines 1432–1510"
  - id: ordering
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/TestManual.md?plain=1#L312-L332"
    title: "docs/TestManual.md lines 312–332"
  - id: ruletests
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioTests/RuleTests.swift"
    title: "Tests/FolioTests/RuleTests.swift"
  - id: grouptests
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioCatalogTests/CollectionGroupTests.swift"
    title: "Tests/FolioCatalogTests/CollectionGroupTests.swift"
  - id: drag
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/CollectionsSection.swift#L55-L148"
    title: "Sources/Folio/CollectionsSection.swift lines 55–148"
  - id: dragging
    resource: "https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L1012-L1017"
    title: "docs/DeveloperGuide.md lines 1012–1017"
---

`PhotoFilter` combines conditions with AND. Only among the filters nested in `within` does `match` decide whether all, any or none of them must fit. The sidebar sets the scope using `folderId`, `collectionId` or `within`. [Search text](search.md), camera, lens, minimum rating, flag, [color label](metadata.md) and the time range can narrow it further. Reset clears the additional constraints while preserving scope.[^filter][^app][^manual]

# Manual and smart membership

A manual collection selects explicit `collectionAsset` memberships. A smart collection stores a serialized filter in `ruleJSON`. Displaying it wraps that filter in `within`, so changing a menu does not rewrite the saved rule. When a rule is unreadable, Folio falls back to the collection’s empty membership. New filter fields must decode with defaults so old rules remain readable.[^collection][^filter][^tests]

# The rule of a smart collection

Since [0.12.0](../reference/status.md) you can build a rule and change it later. Choose **File › New Smart Collection …** or **Edit Smart Collection …**. If the filter bar is set, the current view becomes the first conditions. Photos meet all conditions, at least one or none, and the dialog counts them as you edit.[^organizing][^rules]

* `PhotoFilter.takenApart` gives one filter per condition. `RuleDraft` holds them as rows and `RuleCriterion` picks the control for each. A part without a control, such as a place from the map, stays as a row you can only remove.[^filter][^draft][^ids]
* “None” becomes `IS NOT TRUE` in SQL. A plain `NOT` would lose photos whose camera or date is `NULL`.[^filter][^ids]
* A condition without a value would let every photo through, so **Save** stays dimmed until each one has a value.[^draft]
* Since [0.13.0](../reference/status.md) a condition can look for [damaged files](../workflows/cleanup.md).[^organizing][^filter]
* `envelopeCount` wraps a rule so that an older version calls it unreadable and shows an empty collection instead of the wrong photos. Parts that came with 0.12.0 get one envelope, damaged files get two, because 0.12.0 looks into one. When you add a filter part, extend `envelopeCount` and `takenApart` too.[^collection][^filter][^recipe]

# Groups of collections

A group holds collections and other groups. It lives in its own table `collectionGroup`, and `collection.groupId` names the group a collection is in. Clicking a group shows the photos of every collection inside it, at any depth. A photo in several of them counts once.[^groups][^organizing]

| Case | What Folio does |
| --- | --- |
| Move a group into itself or one inside it | `setParent` refuses, because that would close a circle. [^groups] |
| Delete a group | Its collections and groups move up one level. Nothing else is deleted. [^groups] |
| Group without collections | It shows nothing. Its scope asks for collection 0, which never exists, because an empty `within` would show the whole catalog. [^groups] |
| Catalog opened in 0.11.0 | All collections appear in one list. [^organizing][^ids] |

`CollectionList.fetch` reads collections and groups together.[^groups]

Since [0.13.0](../reference/status.md) you can also drag them in the sidebar. A frame shows the place. Dropped on a group, an item goes inside. Dropped on a collection, it goes next to it. The heading “Collections” is the top level. **Move To** in the context menu does the same, and ⌘Z undoes either.[^organizing][^drag]

macOS drops a drag whose type no app declares. `CollectionDrag.type` stands in the `Info.plist` that `release.py` writes, so dragging does nothing under `swift run`. [Keywords](metadata.md) move only with **Move To**, and photos cannot be dragged onto a collection.[^drag][^dragging][^gaps]

# Which constraints apply?

| View | What it asks for |
| --- | --- |
| Grid | The full intersection, including [keyword descendants](metadata.md) and any matching asset IDs. [^filter] |
| [CLI](../reference/cli.md) selection | `GridPhoto.fetchIds` reads only the matching IDs, in grid order with open stacks. [^ids] |
| Filter menus | Facets for the scope, allowing another choice. [^filter][^tests] |
| Timeline | The filter without the active capture range. Months use SQLite local time and `TimelineBucket.calendar`. A date interval includes its lower bound and excludes its upper bound. [^filter][^guide] |
| [Map](analysis.md) | Photos with coordinates, leaving out the current area selection. The filter bar and timeline stand above the map too. [^map][^window] |

# Examples

Selecting a folder, a camera and March narrows the grid to all three. Other months for that camera in the folder remain visible on the timeline. Check `facetsAndTimelineFollowTheCollection` and manual checks FIN-4 and FIN-5 when changing this behavior.[^filter][^tests][^manual][^plan]

A group “Travel” with the collections “Iceland” and “Best” counts a photo that is in both only once. ORD-11 through ORD-18 check rules, groups and dragging by hand. For the automated part, run the suites below.[^groups][^ordering][^ruletests][^grouptests]

```bash
swift test --disable-automatic-resolution --filter 'CollectionTests|CollectionGroupTests|RuleTests'
```

[^filter]: [Sources/FolioCatalog/PhotoFilter.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/PhotoFilter.swift)
[^collection]: [Sources/FolioCatalog/Collections.swift lines 96–173](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/Collections.swift#L96-L173)
[^tests]: [Tests/FolioCatalogTests/CollectionTests.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioCatalogTests/CollectionTests.swift)
[^app]: [Sources/Folio/AppModel.swift lines 622–654](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/AppModel.swift#L622-L654)
[^manual]: [docs/Manual.md lines 289–309](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L289-L309)
[^guide]: [docs/DeveloperGuide.md lines 304–305](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L304-L305)
[^map]: [Sources/FolioCatalog/Analysis.swift lines 30–51](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/Analysis.swift#L30-L51)
[^plan]: [docs/TestManual.md lines 293–294](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/TestManual.md?plain=1#L293-L294)
[^window]: [docs/Manual.md lines 222–265](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L222-L265)
[^ids]: [docs/DeveloperGuide.md lines 210–229](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L210-L229)
[^organizing]: [docs/Manual.md lines 361–400](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/Manual.md?plain=1#L361-L400)
[^rules]: [Sources/Folio/AppModel+Rules.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/AppModel+Rules.swift)
[^draft]: [Sources/Folio/RuleDraft.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/RuleDraft.swift)
[^groups]: [Sources/FolioCatalog/CollectionGroups.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/FolioCatalog/CollectionGroups.swift)
[^recipe]: [docs/DeveloperGuide.md lines 1141–1154](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L1141-L1154)
[^gaps]: [docs/DeveloperGuide.md lines 1432–1510](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L1432-L1510)
[^ordering]: [docs/TestManual.md lines 312–332](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/TestManual.md?plain=1#L312-L332)
[^ruletests]: [Tests/FolioTests/RuleTests.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioTests/RuleTests.swift)
[^grouptests]: [Tests/FolioCatalogTests/CollectionGroupTests.swift](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Tests/FolioCatalogTests/CollectionGroupTests.swift)
[^drag]: [Sources/Folio/CollectionsSection.swift lines 55–148](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/Sources/Folio/CollectionsSection.swift#L55-L148)
[^dragging]: [docs/DeveloperGuide.md lines 1012–1017](https://github.com/HendrikReh/Folio/blob/2b26be9e31a99a8d2574c7abcaba64fda65225c4/docs/DeveloperGuide.md?plain=1#L1012-L1017)
