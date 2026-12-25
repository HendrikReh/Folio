---
type: Data model
title: "Filters, collections and the timeline"
description: "See how filters, rules and groups choose photos and why the grid, sidebar counts, map and monthly timeline can show different totals."
tags: [filters, timeline, collections, groups, rules, scope]
generated: { by: "claude-code/claude-opus-5-6", at: "2026-12-25T13:30:26Z" }
sources:
  - id: filter
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioCatalog/PhotoFilter.swift"
    title: "Sources/FolioCatalog/PhotoFilter.swift"
  - id: collection
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioCatalog/Collections.swift#L96-L166"
    title: "Sources/FolioCatalog/Collections.swift lines 96–166"
  - id: tests
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Tests/FolioCatalogTests/CollectionTests.swift"
    title: "Tests/FolioCatalogTests/CollectionTests.swift"
  - id: app
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/Folio/AppModel.swift#L607-L638"
    title: "Sources/Folio/AppModel.swift lines 607–638"
  - id: manual
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/Manual.md?plain=1#L179-L199"
    title: "docs/Manual.md lines 179–199"
  - id: guide
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/DeveloperGuide.md?plain=1#L295-L296"
    title: "docs/DeveloperGuide.md lines 295–296"
  - id: map
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioCatalog/Analysis.swift#L30-L51"
    title: "Sources/FolioCatalog/Analysis.swift lines 30–51"
  - id: plan
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/TestManual.md?plain=1#L285-L286"
    title: "docs/TestManual.md lines 285–286"
  - id: window
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/Manual.md?plain=1#L118-L155"
    title: "docs/Manual.md lines 118–155"
  - id: ids
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/DeveloperGuide.md?plain=1#L206-L224"
    title: "docs/DeveloperGuide.md lines 206–224"
  - id: organizing
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/Manual.md?plain=1#L249-L277"
    title: "docs/Manual.md lines 249–277"
  - id: rules
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/Folio/AppModel+Rules.swift"
    title: "Sources/Folio/AppModel+Rules.swift"
  - id: draft
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/Folio/RuleDraft.swift"
    title: "Sources/Folio/RuleDraft.swift"
  - id: groups
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioCatalog/CollectionGroups.swift"
    title: "Sources/FolioCatalog/CollectionGroups.swift"
  - id: recipe
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/DeveloperGuide.md?plain=1#L972-L985"
    title: "docs/DeveloperGuide.md lines 972–985"
  - id: gaps
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/DeveloperGuide.md?plain=1#L1235-L1276"
    title: "docs/DeveloperGuide.md lines 1235–1276"
  - id: ordering
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/TestManual.md?plain=1#L302-L322"
    title: "docs/TestManual.md lines 302–322"
  - id: ruletests
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Tests/FolioTests/RuleTests.swift"
    title: "Tests/FolioTests/RuleTests.swift"
  - id: grouptests
    resource: "https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Tests/FolioCatalogTests/CollectionGroupTests.swift"
    title: "Tests/FolioCatalogTests/CollectionGroupTests.swift"
---

`PhotoFilter` combines conditions with AND. Only among the filters nested in `within` does `match` decide whether all, any or none of them must fit. The sidebar sets the scope using `folderId`, `collectionId` or `within`. [Search text](search.md), camera, lens, minimum rating, flag, [color label](metadata.md) and the time range can narrow it further. Reset clears the additional constraints while preserving scope.[^filter][^app][^manual]

# Manual and smart membership

A manual collection selects explicit `collectionAsset` memberships. A smart collection stores a serialized filter in `ruleJSON`. Displaying it wraps that filter in `within`, so changing a menu does not rewrite the saved rule. When a rule is unreadable, Folio falls back to the collection’s empty membership. New filter fields must decode with defaults so old rules remain readable.[^collection][^filter][^tests]

# The rule of a smart collection

Since [0.12.0](../reference/status.md) you can build a rule and change it later. Choose **File › New Smart Collection …** or **Edit Smart Collection …**. If the filter bar is set, the current view becomes the first conditions. Photos meet all conditions, at least one or none, and the dialog counts them as you edit.[^organizing][^rules]

* `PhotoFilter.takenApart` gives one filter per condition. `RuleDraft` holds them as rows and `RuleCriterion` picks the control for each. A part without a control, such as a place from the map, stays as a row you can only remove.[^filter][^draft][^ids]
* “None” becomes `IS NOT TRUE` in SQL. A plain `NOT` would lose photos whose camera or date is `NULL`.[^filter][^ids]
* A condition without a value would let every photo through, so **Save** stays dimmed until each one has a value.[^draft]
* A rule with parts that 0.11.0 does not know is stored in an envelope. That version then calls the rule unreadable and shows an empty collection instead of the wrong photos. When you add a filter part, extend `needsNewerFolio` and `takenApart` too.[^collection][^filter][^recipe]

# Groups of collections

A group holds collections and other groups. It lives in its own table `collectionGroup`, and `collection.groupId` names the group a collection is in. Clicking a group shows the photos of every collection inside it, at any depth. A photo in several of them counts once.[^groups][^organizing]

| Case | What Folio does |
| --- | --- |
| Move a group into itself or one inside it | `setParent` refuses, because that would close a circle. [^groups] |
| Delete a group | Its collections and groups move up one level. Nothing else is deleted. [^groups] |
| Group without collections | It shows nothing. Its scope asks for collection 0, which never exists, because an empty `within` would show the whole catalog. [^groups] |
| Catalog opened in 0.11.0 | All collections appear in one list. [^organizing][^ids] |

`CollectionList.fetch` reads collections and groups together. **Move To** in the context menu moves them. Dragging is not possible.[^groups][^gaps]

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

A group “Travel” with the collections “Iceland” and “Best” counts a photo that is in both only once. ORD-11 through ORD-17 check rules and groups by hand. For the automated part, run the suites below.[^groups][^ordering][^ruletests][^grouptests]

```bash
swift test --disable-automatic-resolution --filter 'CollectionTests|CollectionGroupTests|RuleTests'
```

[^filter]: [Sources/FolioCatalog/PhotoFilter.swift](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioCatalog/PhotoFilter.swift)
[^collection]: [Sources/FolioCatalog/Collections.swift lines 96–166](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioCatalog/Collections.swift#L96-L166)
[^tests]: [Tests/FolioCatalogTests/CollectionTests.swift](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Tests/FolioCatalogTests/CollectionTests.swift)
[^app]: [Sources/Folio/AppModel.swift lines 607–638](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/Folio/AppModel.swift#L607-L638)
[^manual]: [docs/Manual.md lines 179–199](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/Manual.md?plain=1#L179-L199)
[^guide]: [docs/DeveloperGuide.md lines 295–296](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/DeveloperGuide.md?plain=1#L295-L296)
[^map]: [Sources/FolioCatalog/Analysis.swift lines 30–51](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioCatalog/Analysis.swift#L30-L51)
[^plan]: [docs/TestManual.md lines 285–286](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/TestManual.md?plain=1#L285-L286)
[^window]: [docs/Manual.md lines 118–155](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/Manual.md?plain=1#L118-L155)
[^ids]: [docs/DeveloperGuide.md lines 206–224](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/DeveloperGuide.md?plain=1#L206-L224)
[^organizing]: [docs/Manual.md lines 249–277](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/Manual.md?plain=1#L249-L277)
[^rules]: [Sources/Folio/AppModel+Rules.swift](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/Folio/AppModel+Rules.swift)
[^draft]: [Sources/Folio/RuleDraft.swift](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/Folio/RuleDraft.swift)
[^groups]: [Sources/FolioCatalog/CollectionGroups.swift](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Sources/FolioCatalog/CollectionGroups.swift)
[^recipe]: [docs/DeveloperGuide.md lines 972–985](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/DeveloperGuide.md?plain=1#L972-L985)
[^gaps]: [docs/DeveloperGuide.md lines 1235–1276](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/DeveloperGuide.md?plain=1#L1235-L1276)
[^ordering]: [docs/TestManual.md lines 302–322](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/docs/TestManual.md?plain=1#L302-L322)
[^ruletests]: [Tests/FolioTests/RuleTests.swift](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Tests/FolioTests/RuleTests.swift)
[^grouptests]: [Tests/FolioCatalogTests/CollectionGroupTests.swift](https://github.com/HendrikReh/Folio/blob/18e515242ada559c455763669350b4d9a03258c7/Tests/FolioCatalogTests/CollectionGroupTests.swift)
