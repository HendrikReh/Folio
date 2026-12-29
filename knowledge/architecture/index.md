# Architecture

* [Where a change belongs](modules.md) - Find the SwiftPM target that owns a feature and see how import and rendering share DNG checks.
* [Selections, current results and undo](library-window.md) - Trace which photos a command affects, how results stay current, how large the tiles get and where the window keeps its panels.
* [Why RAW rendering can stall](picture-work.md) - Explain how Folio keeps synchronous image decoding off Swift’s cooperative thread pool, limits concurrency and sets priorities.
