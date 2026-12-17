# Agent rules — KeelFiles

`KeelFiles` writes files atomically below a root folder, sweeps the temporary files a killed write leaves, and serializes writers across processes with an advisory lock. It asks a crash hook at each registered point, so a consumer's tests can kill a write anywhere.
It implements `spec/files/README.md` and `spec/files/crash-points.json` (in the shape of `spec/conventions/crash-points.schema.json`), and the `KeelFiles` row of `PLAN.md` §2.1: a port of a Rust implementation's generic file steps, with the lock new.

## Purpose

- `AtomicWriter.write`: containment by folder identity (no symbolic link on the way, at the target or at the root), the expectation (`absent` or `holding` exact bytes), a temporary file beside the target, flushed, then a rename for a replacement or a hard link for a creation, a check that the file in place is the one written, and a folder flush.
- `AtomicWriter.read`: the target's bytes, reached the same way. `sweepLeftovers(in:)` and `isLeftoverName(_:)`: the temporary-name rule of the spec.
- `FileLock`: `flock` on a lock file, waiting (`acquire`) or asking once (`attempt`).

## Boundaries

- **Platforms:** Linux and Darwin. Foundation, `Synchronization` and the C library (`Darwin` or `Glibc`, behind `#if canImport`); no other Darwin-only API.
- **Depends on:** nothing. **Must not depend on:** any other Keel product or a third-party package. Tests depend on `KeelFixtures` to read the registry.
- **Sign-off gates:** Public API for every public symbol, and for `spec/files/` (the registry's points and the temporary-name rule are contracts). Independent review for every change to the write, the sweep or the lock (`AGENTS.md` §7).
- What stays in each consumer: revision digests, the journal, the lock's path and how long to wait for it, recovery beyond the sweep, and which roots to sweep.

## Public API

- `AtomicWriter`: `init(temporarySuffix:)`, `temporarySuffix`, `read(_:)`, `write(_:to:expecting:crash:)`, `isLeftoverName(_:)`, `sweepLeftovers(in:)`.
- `FileTarget` (`init(root:path:)`, `root`, `path`), `FileExpectation`, `LeftoverSweep`, `CrashPoint`, `FileError`.
- `FileLock`: `acquire(at:)`, `attempt(at:)`, `release()`; deinitializing it releases the lock.

## Availability

- Nothing newer than macOS 15. `Mutex` (`Synchronization`) is the newest API used, from macOS 15.
- Darwin flushes with `fcntl(F_FULLFSYNC)` and falls back to `fsync` when the volume refuses it; Linux uses `fsync`. `Posix.sync` takes the first request as a parameter so the fallback is tested on every platform.

## Test expectations

- `Tests/KeelFilesTests/`, every file under a unique folder in the temporary directory (`Scratch`).
- `CrashPointTests` reads `spec/files/crash-points.json`, checks `CrashPoint` against it, and stops a creation and a replacement at every point: the target holds its old bytes or the new ones, whole, the sweep removes exactly the temporary files, and the next write succeeds.
- `WriteTests` holds the cases ported from the origin, except its protected-location case, which belongs to the origin's access check. `LinkTests` injects link failures through the internal `makeLink`.
- `LockTests` runs one test at a time and uses Perl's `flock` as the second process; a process killed holding the lock releases it.
- Tests about a read-only folder are skipped for the superuser, whom permission bits do not stop.
- Swift 6.0 compatibility: annotate a closure passed to `caught` with `() throws(FileError) in`; keep `try` out of `#expect` comparisons that 6.0 rejects; run the suite in the `swift:6.0` container as root and as another user.

## Gotchas

- A creation makes the missing folders on its way and leaves them if the write then fails.
- A temporary name is the target's name plus 18 bytes and the suffix; a target name near the volume's limit fails with `ENAMETOOLONG`.
- `Process.terminate()` may not stop a child under a Linux test runner, which can start children with `SIGTERM` blocked; the lock tests kill with `SIGKILL`.
- The lock file is opened with `O_CLOEXEC`: a child process that inherited it would keep the lock after its parent released it.
- `FileError` carries no sentences; a consumer words each case itself (`AGENTS.md` §5, Strings).

## When to update this file

- `spec/files/` changes a step, a point or the temporary-name rule.
- A public symbol is added or changed, or an error's cause changes.
