# Specifications

`spec/` is the single home of Keel's contracts: schemas, data files, conformance corpora and decision records. Packages implement them; apps run the corpora in their own tests, in any language.

| Area | What it holds |
|---|---|
| [`conventions/`](conventions/README.md) | The shapes every consumer's contracts share: fixture manifests, diagnostics, settings catalogue entries, tool surfaces, error registries and crash points, with their schema samples. |
| [`files/`](files/README.md) | The atomic write, its temporary names, leftover sweep and crash points, and the cross-process lock. |
| [`yaml/`](yaml/README.md) | The strict YAML subset: its rules and error kinds, the switches a profile sets, the profiles, and the corpus every reader passes under its profile. |
| [`design/`](design/README.md) | The design configuration: its format, schema, default file, examples and layering corpus. |
| [`jsonschema/`](jsonschema/README.md) | The JSON Schema subset a validator evaluates, where it reports a failure, and how schemas are bundled, with their cases. |
| [`jsonrpc/`](jsonrpc/README.md) | How an MCP server on standard input and output frames, answers and refuses messages in both protocol eras, offers its tools and assembles its guidance: its fault registry, the conformance registry and the transcripts every server passes. |
| [`update/`](update/README.md) | The product file: the per-repository values the vendored tooling reads, its schema and its samples. |
| [`state-register/`](state-register/README.md) | The state register: what a product keeps outside the person's files, edits elsewhere and registers with the system, its schema and its samples. |
| [`windows/`](windows/README.md) | How a menu bar app's windows open, where they go, how tall they are, and how they take and hand on the keyboard. |
| [`decisions/`](decisions/README.md) | Decision records, immutable once merged. |

`PLAN.md` section 2.2 lists the areas the plan adds; each arrives with its ticket and its own `README.md`.

## Rules for every area

- **Contracts before code.** An area's contract and its cases merge before the code that passes them.
- **Schemas first.** Every data file has a published JSON Schema (2020-12) and carries its own format version. A data file outside `fixtures/` whose first member is a relative `$schema` is validated against it by `make conventions`.
- **Cases are the contract.** A corpus or fixture case's expected outcome is what every consumer's tests check. A consumer that fails a case has a bug; it never edits the case. Changing an expected outcome is a breaking change (`AGENTS.md` non-negotiable 1).
- **Every fixture file is named** in its area's `README.md`, so a contract change shows what it moves; `make conventions` checks it.
- **Fixture manifests** follow [`conventions/fixtures.schema.json`](conventions/fixtures.schema.json) and the rules in [`conventions/README.md`](conventions/README.md), and `make conventions` runs every schema-sample manifest. The design area's layering corpus is the exception: one case per file, in the shape [`design/README.md`](design/README.md) defines.
- **Versioning.** A change that makes a valid data file invalid, or changes what it means, raises that file's format version and comes with a case proving a file of the old version still reads.
- **Neutral names.** No product's name appears in a schema, a data file, a case or a table here (`AGENTS.md` non-negotiable 2).
