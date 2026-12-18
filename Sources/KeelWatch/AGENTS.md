# Agent rules — KeelWatch

`KeelWatch` watches folders with an FSEvents stream it creates directly, turns each event into what must be read again through the flag table, debounces bursts, and calls the app's reconcile with a scope: below the folders that changed, or everything after lost events, a moved watched path or a wake. A check the app supplies runs at a fixed interval to find what no event reported.
It implements the `KeelWatch` row of `PLAN.md` §2.1: a port of the generic parts of a Rust implementation's watcher loop and FSEvents stream. It has no spec area: its contract is its public API.

## Purpose

- `Watcher`: the loop. `start()`, `woke()` (the wake hook the app calls), `stop()`, `streamFailure`. Reconcile and check run on the scheduler, one at a time; scopes are spelled as the paths were given. A stream that could not start is started again at each check, and everything is reconciled once it runs, since nothing watched in between.
- `WatchChange(_:)`: the flag table. A moved path outranks lost events, which outrank a change at the event's path.
- `FSEventSource`: the stream, with `kFSEventStreamCreateFlagNoDefer | kFSEventStreamCreateFlagWatchRoot`, from now on, on a serial queue of its own.
- `FileStamp`: what a stat-only check compares, read with `lstat`.

## Boundaries

- **Platforms:** Darwin only: `CoreServices` (FSEvents), `Dispatch`, `Synchronization` and `Darwin`. `Package.swift` adds the target only behind `#if canImport(Darwin)`, so Linux CI never builds it.
- **Depends on:** nothing. **Must not depend on:** any other Keel product or a third-party package.
- **Sign-off gates:** Public API for every public symbol. Independent review for every change to the unsafe code in `FSEventSource.swift` (`AGENTS.md` §7).
- What stays in each consumer: which folders to watch, what is relevant, the check's walk and what it compares stamps with, the reconcile itself, and observing the wake.

## Public API

- `Watcher`: `init(paths:latency:debounce:checkInterval:source:scheduler:isRelevant:check:reconcile:)`, `start()`, `woke()`, `stop()`, `streamFailure`.
- `WatchEvent`, `WatchEventFlags` (with `lost` and `watchedPathChanged`), `WatchChange`, `WatchScope`, `Debounce` (`standard`: 300 ms quiet, 2 s longest), `WatchError`.
- `WatchEventSource`, `WatchStream`, `FSEventSource`; `WatchScheduler`, `WatchTimer`, `DispatchWatchScheduler`.
- `FileStamp`: `init?(path:)`, `init(device:inode:size:modified:changed:)` and its fields.

## Availability

- Nothing newer than macOS 15. `Mutex` and `Atomic` (`Synchronization`) are the newest APIs used, from macOS 15.

## Test expectations

- `Tests/KeelWatchTests/`. `StandIns.swift` holds a scheduler the test advances by hand and a stand-in source whose streams deliver only what a test sends, so the flag-table, debounce, placement and loop cases run on values, with no clock read and no wait.
- The origin's cases come over: the debounce and coalescing cases, the flag table, a sink that reaches nothing after its watcher goes, a watch dropped on stop. Its cases about which roots may be read, the walk's skipped folders and boot-clock wake detection stay with the origin: those are a consumer's.
- `MacOSWatchTests` runs real FSEvents streams over a temporary folder only with `KEEL_MACOS_TESTS=1` (`make test-macos`): a write, a rename, a moved root, dropped events (a relay adds the flag to a real batch, since no test can make the kernel drop events), a stream stopped from its own delivery, and the dispatch scheduler.

## Gotchas

- FSEvents reports resolved paths (`/private/var` for `/var`) with a trailing slash on folders. `Roots` resolves each watched path through its nearest existing folder at every (re)start and hands paths on in the given spelling.
- A stream must never be torn down synchronously on its own queue: `FSEventStream.stop()` tears down asynchronously there, and the delivery's stopped flag keeps any later batch out.
- Nothing may stop a stream while holding the watcher's lock: a delivery waiting for that lock would block the teardown.
- FSEvents can lose a change under heavy load without flagging the loss; the check is the only bound on how long a change can go unseen, so a consumer should always supply one.
- A path that is not valid UTF-8 arrives with replacement characters and is placed by that spelling.

## When to update this file

- A public symbol is added or changed, a flag joins the table, or a default (latency, debounce, check interval) changes.
