# 0005 Corpora are the single home of contracts

- **Status:** proposed, waiting for the owner's sign-off
- **Date:** 2026-12-17
- **Gates:** Decisions

## Context

Keel's contracts (the strict YAML profiles, JSON-RPC behaviour, JSON Schema validation, agent-host configuration edits, the design configuration, the update scripts' flags and outcome codes) are implemented by Keel's Swift packages and, in a consumer with a Rust core, by that consumer's own code. The founding consumers each test their own versions of these behaviours, with their own cases. Copies of a contract kept in several places drift, and a consumer whose tests fail is tempted to edit its copy of the case instead of its code.

## Options

1. **Cases inside each package's Swift tests.** Simple for Keel, but a consumer in another language cannot run them, and a Swift consumer that implements a contract itself has nothing to run.
2. **Each consumer keeps its own copy of the cases.** Every copy drifts, and a failing case is easily edited to pass.
3. **A separate corpus repository.** Language-neutral, but versioned apart from the code that passes it: two pins that must agree.
4. **Plain-data corpora in Keel's `spec/`,** versioned with the packages, loaded at run time by Keel's tests and by every consumer's.

## Decision

Option 4. `spec/` is the single home of every Keel contract: schemas, data files, conformance corpora and decision records. `spec/README.md` holds the rules every area follows; in short:

- **Code implements the contract.** An area's contract and its cases merge before the code that passes them. A package's tests load the cases from `spec/` at run time and never copy them; an empty or missing manifest fails.
- **Consumers run the same cases.** A Swift consumer runs a suite through `KeelFixtures` at its pinned version; a consumer in another language vendors the corpus at the same tag with `tooling/sync.sh`. The suites consumers run are listed in `PLAN.md` §5.3.
- **The case is the contract.** A consumer that fails a case has a bug in itself and never edits the case. Changing an expected outcome is a breaking change under the Public API gate, with a `CHANGELOG.md` entry that says what a consumer changes.
- **Plain data with schemas.** Every data file carries its format version and has a published JSON Schema (2020-12), so any language reads it; a change that makes a valid file invalid or changes its meaning raises that version, with a case proving the old version still reads.
- **Named and neutral.** Every fixture file is named in its area's `README.md`, and no case names a product; where a consumer's name belongs in a case, the corpus holds a placeholder the consumer fills.
- **Seeded from the origins.** Cases come from the founding consumers' own tests where they exist; a port is done when the origin's cases pass or the pull request lists each dropped case and why.

How SwiftPM reaches the corpora, given that a target's resources live inside the target's folder, is decided by a later record, written with the fixture-loader package (`PLAN.md` §8.2). Whatever it chooses keeps `spec/` the one place a case is written.

## Why

- One copy cannot drift, and every implementation, Swift or not, is held to the same cases.
- Versioning the corpora with the packages means a consumer's pin decides both the code and the cases that code passes (record 0003).
- Making a changed outcome a breaking change turns a silent behaviour change into a reviewed one in every consumer.

## Consequences

- Every area under `spec/` has a `README.md`, and `make conventions` checks that each fixture manifest is named there and that every JSON file parses.
- `KeelFixtures` carries the conformance-suite runner consumers call.
- A consumer with a Rust core can adopt the corpora before any Swift package, since they are plain files.
