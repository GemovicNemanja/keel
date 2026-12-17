# Changelog

Every change a consumer sees, newest first, one section per release tag (`AGENTS.md` §9). Each
section lists `### Added`, `### Changed`, `### Breaking` and `### Fixed`; every Breaking entry says what a
consumer changes, and `make check` refuses a public API break that Unreleased has no Breaking entry for.
While Keel is 0.x, a Breaking entry comes with a new minor version (`README.md`, Versioning).

## Unreleased

### Added

- `tooling/repo/rules/file-over-app.md`: the shared file-over-app rule, a block a repository's `AGENTS.md`
  carries byte for byte, and two verbs of the conventions runner: `rule-text <file> <name>` refuses a file
  whose block differs from the shared text, and `state-register <register> <decisions folder> <patterns
  file> <code pattern>...` checks a state register, its decision records and writers, and the
  `state: <name>` tags on every call the patterns file names. The register is optional:
  `state-register none` declares that a product keeps none, and passes with a note. `tooling/README.md`
  describes both verbs and the invariant test each product writes over the state it keeps.
- `spec/state-register/state-register.schema.json`: the state register, format version 1, with its
  entries (rebuildable, disposable or authoritative, with reasons, alteration, loss, record and writers),
  edits of other programs' files and system registrations, and schema samples.

### Fixed

- `tooling/product.sh check` refuses a number where the product file's schema requires a string, as
  the schema does; it read the number as a string before.

## 0.1.0 - 2026-12-17

### Added

- `KeelJSONSchema` (macOS 15, Linux): `JSON` reads a JSON document (`init(parsing:)`, nesting at most 128
  deep) and is `Codable`; `JSONSchema` checks a schema of the subset in `spec/jsonschema/README.md` once,
  refusing an unknown keyword, a value of the wrong shape, a pattern that does not compile, a `$ref` that
  names nothing or no schema and a reference cycle that never descends (`JSONSchemaError`, with a pointer into the
  schema), and `validate(_:)` throws the first `JSONSchemaFailure`, its JSON pointer and keyword;
  `JSONSchemaBundler` bundles a schema and the definitions it reaches across documents keyed by path into
  one self-contained schema whose `$defs` names never collide.
- `spec/jsonschema/`: the subset, where a failure is reported and in which order, the bundling rules, and
  their corpus: validator cases, refused schemas and bundling cases.
- `KeelText` (macOS 15, Linux): `InertText.escape(_:keeping:)` writes control characters as `\xHH` per byte
  and format, default-ignorable and separator characters as `\u{hhhh}`, keeping the scalars a caller
  names; `InertText.allowsLink(_:schemes:)` follows a link only when its scheme is one given;
  `LineDiff` diffs two versions line by line over `Array.difference(from:)` within a limit
  (`defaultLimit`, 2,000 compared lines), with `hunks(context:)` and their gap rows.
- `KeelFiles` (macOS 15, Linux): `AtomicWriter` writes a file below a root folder so a process
  killed at any moment leaves the old bytes or the new ones, whole: containment by folder identity
  with no symbolic link followed, an expectation (`FileExpectation.absent` or `.holding` exact
  bytes), a flushed temporary file, a rename or, for a creation, a hard link that never replaces, a
  check of the file in place and a folder flush. `read(_:)` reads a target the same way;
  `sweepLeftovers(in:)` removes the temporary files killed writes leave, named with the
  consumer's `temporarySuffix`. `write(_:to:expecting:crash:)` asks a crash hook at each
  `CrashPoint`. `FileLock` takes an exclusive `flock` across processes, waiting or asking once.
  Errors are `FileError`.
- `spec/files/`: the atomic write, the temporary-name rule, the leftover sweep and the lock
  (`README.md`), and the write's crash points (`crash-points.json`).
- `KeelFixtures`, the first package (macOS 15, Linux): `SpecFolder` finds Keel's own spec folder in
  the pinned checkout (`keel()`), the one enclosing a test file (`enclosing()`) or any folder given;
  `Manifest` loads `<area>/fixtures/<group>.json` and refuses a missing manifest, one without cases
  or one with a case lacking a unique `name` and a `covers`; `Case` builds its input bytes from the
  `text`, `json`, `file`, `base` and `generate` forms and is named by its `name` in parameterised
  tests; `Manifest.checkCases` reports every failing case at once; `JSONValue` reads JSON and its RFC
  6901 pointers; `enumMatches` compares a code's string list with a schema's or registry's.
- `spec/conventions/fixtures/inputs.json`: the input cases a fixture loader in any language passes,
  with their stored files.
- Decision record 0007: Swift tests read the corpora from the checkout, and nothing is copied.
- `tooling/`: the scripts a repository vendors with `tooling/sync.sh <version>` into `scripts/keel/`, with a
  `SHA256SUMS` its checks verify: the conventions runner over a per-repository rule file, the git hooks,
  `gh.sh`, `merge-pr.sh`, `size.sh` and the pull request and workflow templates (`tooling/repo/`), and the
  public mirror's export, check and publish (`tooling/public/`). Every value that differs per repository,
  the branch flow included, comes from the repository's product file.
- `spec/update/product.schema.json`: the product file, `<name>.keel.json`, format version 1, with its
  repository and public keys and schema samples.
- `spec/conventions/`: the JSON Schemas a consumer's contracts share, for fixture manifests, diagnostics
  and their code registry, settings catalogue entries, MCP tool surfaces, error registries and crash
  points, each with valid and invalid samples that `make conventions` validates.
- `spec/yaml/`: the strict YAML subset as a contract any reader implements: the rules every profile
  shares, a closed set of error kinds with their spans, ten switches a profile sets, the profiles
  `one-line-with-dates` and `multi-line-with-null`, and a corpus of valid and invalid cases with
  each outcome per profile, with JSON Schemas for profiles and corpus manifests.
