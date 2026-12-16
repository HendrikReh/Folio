# Architecture

* [Where a change belongs](modules.md) - Find the SwiftPM target that owns a feature and the boundary where database and image work meet.
* [Selections, current results and undo](library-window.md) - Trace which photos a command affects when the selection, search or displayed grid changes.
* [Why RAW rendering can stall](picture-work.md) - Explain how Folio keeps synchronous image decoding off Swift’s cooperative thread pool and limits concurrency.
