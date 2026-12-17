# 0007 Swift tests read the corpora from the checkout

- **Status:** proposed, waiting for the owner's sign-off
- **Date:** 2026-12-17
- **Gates:** Decisions, Public API

## Context

Record 0005 makes `spec/` the single home of every contract and leaves one question to the fixture-loader package: how a SwiftPM build reaches the corpora (`PLAN.md` §8.2, question 4). A Swift consumer depends on Keel at an exact tag, and its tests must run Keel's conformance corpora at that tag through `KeelFixtures`, on macOS and on Linux. SwiftPM keeps a target's resources inside the target's own folder, while the corpora live in `spec/` at the repository root. Whatever is chosen keeps `spec/` the one place a case is written.

The options were tried with the Swift 6.4 toolchain and tools version 6.0 on a disposable package:

- A target whose path is `spec/` and holds no Swift source is read as a C target and refused ("public headers directory path ... is invalid"); it builds only with a Swift file inside `spec/`.
- A target rooted at the package folder (`path: "."`) with `sources: ["Sources/<Target>"]` and `resources: [.copy("spec")]` builds, and SwiftPM copies `spec/` again whenever a file in it changes. But every other target's files then count as unhandled files of that target, so each new package has to be excluded from it by hand, and the generated resource accessor stops the process with `fatalError` when the bundle is missing.
- A package checked out by SwiftPM keeps its whole tree, `spec/` included, under the consumer's build folder (`.build/checkouts/` or Xcode's `SourcePackages/checkouts/`), and a test runs on the machine that built it.

## Options

1. **A resource target whose path points into `spec/`.** Needs a Swift source file inside `spec/`, which is meant to hold plain data any language reads.
2. **A build-time copy with a hash check** (a build plugin or a copy into the target's folder). A second copy of every case, a plugin every consumer runs, and a check that exists only to catch the copy drifting.
3. **The `KeelFixtures` target rooted at the package folder, copying `spec/` as a resource.** Works, but couples every future target to the fixture target's exclude list and puts a `fatalError` on the path where the bundle is missing.
4. **Read `spec/` from the checkout.** `KeelFixtures` finds Keel's spec folder from the location of its own source file (`#filePath`): `Sources/KeelFixtures/` sits two levels below the repository root in every checkout, Keel's own and each consumer's. Nothing is copied; a test reads the case files of the exact tag the consumer pins.

## Decision

Option 4.

- `SpecFolder.keel()` is the folder named `spec` in the nearest ancestor of `KeelFixtures`' own source file, read when a test asks; nothing is cached or copied.
- A consumer's own contracts are injected the same way: `SpecFolder.enclosing()` finds the spec folder of the repository a test file sits in, and `SpecFolder(url:)` takes any folder.
- When the build no longer sits beside its sources (a build that remaps source paths, or a test binary moved to another machine), `keel()` throws `FixtureError.specFolderNotFound` naming the path it started from, and the consumer passes the checkout's spec folder with `SpecFolder(url:)`. It never falls back to a stale copy.
- `Package.swift` declares no resources for the corpora, and no target besides `KeelFixtures` needs to know where they are.

## Why

- No copy means nothing can drift, which is record 0005's whole point; the pinned checkout is already on disk wherever SwiftPM or Xcode builds.
- The same lookup serves Keel's own tests, a consumer's tests of its own spec and a consumer's runs of Keel's suites.
- It matches how the origin loader finds its spec folder, from its own source location, so the port keeps its behaviour.
- `spec/` stays plain data, and `Package.swift` stays free of a target whose exclude list grows with every package.

## Consequences

- `KeelFixtures` reads `#filePath`, its one edge to the build's layout; its `AGENTS.md` records the failure mode and the remedy.
- A consumer's test target imports `KeelFixtures` and needs no resource or build setting to run Keel's suites.
- A consumer in another language still vendors the corpora with `tooling/sync.sh` (record 0005); nothing here changes that.
- If a consumer's build must remap source paths, it injects the folder; if that becomes common, a later record may add a resource copy beside this lookup, never in place of the single home.
