# ADR 0001 — Keep one writable event store and read older events separately

**Accepted** · [Issue #51](https://github.com/hn374/FutureJoy/issues/51)

## Context

Forward previously tried the CloudKit-backed SwiftData configuration on each launch.
If initialization failed, it silently opened a separate local database at
`Documents/FutureJoy.store`. Events saved in either database disappeared from
view when the next launch selected the other one. Both files could still contain
valid, different records.

## Decision

Use the existing private CloudKit configuration and its original local store as
the only writable store in normal mode. If opening it or reading the first event
fails, pause editing, explain the failure and offer Retry. A usable local store
continues to support offline editing while sync proceeds independently.

Expose the older database from Home and from the startup error screen. Open an
existing file with saving and CloudKit disabled. Display detached snapshots so
that ordinary Home behavior, including automatic archiving, cannot change it.
Preserve each row, even when two rows share an event UUID. A failed read must
leave the source available for retry.

## Consequences

People can inspect older events but must wait for the primary store to open
before editing. The two lists may contain different versions of an event.
Keeping a writable fallback would let those versions diverge further. Reopening
the primary with mirroring disabled would require proof that later sync safely
reconciles those writes.

## When to reconsider

An absent UUID may represent a deleted event or a remote change still in transit.
The event model has no deletion history, and CloudKit cannot enforce SwiftData
uniqueness across concurrent devices. A local completion flag cannot answer
either question. [Apple’s SwiftData synchronization guide](https://developer.apple.com/documentation/swiftdata/syncing-model-data-across-a-persons-devices)

Defer writable recovery until it can prevent duplicates, lost edits and
unintended restores across interrupted retries, delayed sync, account changes
and concurrent devices. Keep ambiguous records read-only.
