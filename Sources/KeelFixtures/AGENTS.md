# Agent rules — KeelFixtures

`KeelFixtures` loads the fixture manifests of a `spec/` folder for tests and runs Keel's conformance corpora: it finds a spec folder (Keel's own, or the consumer's, injected), loads a manifest, builds each case's input bytes from the five input forms, and runs a check over every case.
It implements `spec/conventions/README.md` (Fixture manifests, Input cases) and `spec/conventions/fixtures.schema.json`, the `KeelFixtures` row of `PLAN.md` §2.1 and the suite runner of §5.3. Record 0007 says how it reaches Keel's corpora.

## Purpose

- Find a spec folder: `SpecFolder.keel()` for Keel's corpora at the pinned version, `SpecFolder.enclosing()` for the repository a test file sits in, `SpecFolder(url:)` for any other.
- Load `<area>/fixtures/<group>.json` and refuse a manifest that is missing, is not JSON, is not format version 1, has no cases, or has a case without a unique `name` and a `covers`.
- Build input bytes from `text`, `json`, `file`, `base` with `edits`, and `generate`, refusing anything that is not exactly one form, and name the case a refusal belongs to.
- Run a check over every case and report every failing case at once (`Manifest.checkCases`); give cases to a parameterised Swift Testing test (`@Test(arguments: manifest.cases)`), where each case is named by its `name`.
- Read JSON documents as `JSONValue`, with RFC 6901 pointers to read and replace a value, and compare a code's string list with a schema's or registry's (`enumMatches`).

## Boundaries

- **Platforms:** Linux and Darwin. Foundation only; no Darwin-only import, no `#if`.
- **Depends on:** nothing. **Must not depend on:** any other Keel product or a third-party package; every Keel product's tests depend on this one.
- **Sign-off gates:** Public API for every public symbol; the input corpus `spec/conventions/fixtures/inputs.json` is a contract (a changed outcome is Breaking).

## Public API

- `SpecFolder`: `url`, `init(url:)`, `keel()`, `enclosing(_:)`, `path(_:)`, `bytes(_:)`, `text(_:)`, `json(_:)`, `manifest(area:group:)`.
- `Manifest`: `url`, `document`, `cases`, `bytes(of:)`, `checkCases(_:)`.
- `Case`: `name`, `covers`, `expected`, `subscript(member:)`, `inputBytes()`, `bytes(of:)`; its `description` is its name.
- `JSONValue`: the seven cases, `init(parsing:path:)`, the accessors `string`, `integer`, `bool`, `array`, `object`, `subscript(key:)`, `value(at:)`, `set(_:at:)`; it is `Decodable`.
- `FixtureError`, `Failures` with `Failures.Failure`, `ListMismatch`, `enumMatches(_:_:)`.

## Availability

- Nothing newer than macOS 15. `String(validating:as:)` is the newest API used, from the macOS 15 SDK.

## Test expectations

- `Tests/KeelFixturesTests/`. `CorpusTests` runs `spec/conventions/fixtures/inputs.json` as one parameterised case each; the other suites cover the refusals a corpus cannot state, the pointer rules, the compact serialization, the collect-all check and the digest against FIPS 180-4 examples and padding boundaries.
- Malformed manifests and stored files are written under a unique folder in the temporary directory (`Scratch`), never into `spec/`. A test that reads stored files keeps its `Scratch` alive until it is done (`withExtendedLifetime`).
- Use only what Swift 6.0's Swift Testing has, since the tools version is 6.0: `#expect(throws:)` that returns the error is newer, so the tests' `thrown` and `caught` helpers return it instead.

## Gotchas

- A `json` input's bytes are this package's compact serialization (members sorted by the UTF-8 bytes of their names); the spec makes them content, not layout, so no corpus pins them.
- An edit's occurrences are counted overlapping: `aa` in `aaa` occurs twice and is refused.
- JSON numbers: an integral value that fits `Int` reads as `.integer`, so `1.0` equals `1`; anything else is `.number`.
- `SHA256` is internal and exists because CryptoKit is absent on Linux and Keel takes no dependency.
- `keel()` uses this package's `#filePath`; a build whose source paths are remapped cannot find it and throws `specFolderNotFound`, and the consumer passes the folder with `SpecFolder(url:)` (record 0007).

## When to update this file

- `spec/conventions/` changes the manifest shape, an input form or a loading rule.
- A public symbol is added or changed, or a refusal's cause changes.
