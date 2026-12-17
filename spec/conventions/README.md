# Conventions

The shapes every consumer's contracts share: fixture manifests, diagnostics and their registry, settings catalogue entries, tool surfaces, error registries and crash points. Each is a JSON Schema (2020-12) in this folder; a consumer's own specs point at these schemas and state only what is theirs.

| File | What it is |
|---|---|
| `README.md` | This contract: what each schema leaves to prose, and how the samples are checked. |
| [`fixtures.schema.json`](fixtures.schema.json) | A fixture manifest: a group of cases, each with its input and its expected outcome. |
| [`diagnostic.schema.json`](diagnostic.schema.json) | A diagnostic, and in `$defs/registry` a registry of diagnostic codes. |
| [`settings-catalogue.schema.json`](settings-catalogue.schema.json) | A settings catalogue: each key's type, default, scopes, combine rule, class, comment and test. |
| [`surface.schema.json`](surface.schema.json) | An MCP tool surface: each tool and the operation behind it, and the operations kept off it. |
| [`error-registry.schema.json`](error-registry.schema.json) | A registry of the error codes a surface returns. |
| [`crash-points.schema.json`](crash-points.schema.json) | The points at which a process may be killed, and what recovery guarantees at each. |
| `fixtures/` | Schema samples, valid and invalid, for every schema here (Schema samples, below), and the input cases (Input cases, below) with the stored files under `fixtures/files/` they read. |

Every file these schemas describe carries `formatVersion`, which this document defines as `1`; a diagnostic is not a file and travels inside one. The `spec/README.md` rules on versioning apply.

## Fixture manifests

An area's fixtures are manifests that validate against `fixtures.schema.json`, one per group of cases, listed in the area's `README.md` with what each case's `expected` holds. A test reads a case in one place and only compares.

- **Names** are unique within a manifest. A runner that meets a missing manifest, or one without cases, fails: a renamed manifest never passes by testing nothing.
- **Building inputs.** `text` is the string's UTF-8 bytes. `json` is the value, for cases about content rather than layout. `file` is the stored file's bytes as they are; nothing normalizes line endings, a byte-order mark or a missing final newline. `base` applies its edits in order, and each `replace` must occur exactly once in the text it applies to.
  `generate` is its `prefix`, then copies of `repeat` cut so the whole input is exactly `length` bytes, then its `suffix`; its SHA-256 must equal `sha256`. A case whose edit or digest doesn't hold fails, naming the case: the manifest is wrong, not the code under test.
- **Store small, generate large.** A stored file is at most 64 KiB; a larger input is generated.
- **Versions.** A case records its format version the way real data does, so cases for every version a consumer accepts sit side by side.
- **Harmless and fake.** No real names, paths, secrets or personal data, in inputs or outcomes.

## Input cases

`fixtures/inputs.json` is the conformance corpus for a loader: how it builds a case's input bytes from the `text`, `file`, `base` and `generate` forms, and which inputs it refuses. Keel's `KeelFixtures` passes it; a loader in another language runs it too. Each case's `expected` is exactly one of:

- `{ "text": <string> }`: the bytes are that string's UTF-8 bytes.
- `{ "length": <integer>, "sha256": <hex> }`: the bytes number `length` and hash to that lowercase SHA-256, for bytes that are long or not UTF-8.
- `{ "refused": true }`: the loader refuses the input and names the case, since the manifest is wrong.

The `json` form has no cases here: its bytes are the loader's own serialization of the value, which a test about content compares as a value.

## Schema samples

A manifest with a top-level `schema` is a schema-sample manifest: each case is a JSON document and whether it validates against that schema. `make conventions` runs every schema-sample manifest in `spec/` with [`scripts/schema-check.pl`](../../scripts/schema-check.pl). This folder's samples are:

| Manifest | Schema |
|---|---|
| `fixtures/fixtures.json` | `fixtures.schema.json` |
| `fixtures/diagnostic.json` | `diagnostic.schema.json` |
| `fixtures/diagnostic-registry.json` | `diagnostic.schema.json#/$defs/registry` |
| `fixtures/settings-catalogue.json` | `settings-catalogue.schema.json` |
| `fixtures/surface.json` | `surface.schema.json` |
| `fixtures/error-registry.json` | `error-registry.schema.json` |
| `fixtures/crash-points.json` | `crash-points.schema.json` |

- **Both outcomes.** Every schema a manifest names has at least one valid and one invalid case, and every schema in this folder is named by one; the check refuses otherwise.
- **One defect each.** An invalid sample breaks one rule, and its `pointer` says where the failure is reported: at the object for a missing required member or a `dependentRequired` member, at the member for one `additionalProperties` refuses, and at the value for every other keyword, `anyOf`, `oneOf` and `not` included. The check passes when a failure is reported there.
- **What the checker reads.** It implements the keywords it lists and refuses a schema that uses any other, resolves `$ref` as a path relative to the schema that holds it, and fetches nothing. Patterns use the syntax ECMA-262 and Perl share.

## Diagnostics

- **Location.** A `span` is half-open byte offsets into the file's original bytes, `start` at most `end`, both within the file. `line` counts from 1, and a line ends at each LF; `column` counts Unicode scalar values from 1 at the line's first byte. `pointer` is an RFC 6901 JSON pointer into the file's structured data. A consumer's spec says which location members it always sets.
- **Registry.** A consumer's registry (`$defs/registry`) lists each code it reports once, sorted by code. A diagnostic carries its code's severity, and its `message` is the registry's message for the code.
- **Severity.** `error` leaves the affected unit out, `warning` keeps it and flags it, `info` keeps it and shows it only when asked. The unit is the consumer's: a key, a line, a file.
- **Fixes.** A fix's edits are spans of the original bytes that don't overlap, applied together. A `safe` fix changes nothing but the problem and may be applied without asking; an `offered` one is applied only when the person or agent asks.

## Settings catalogue entries

- **Keys** are unique in a catalogue. Each entry's `default` satisfies its type: within `minimum` and `maximum`, within `maxLength` and matching `pattern`, one of `values`, and a list within `maxItems` whose items satisfy the item type.
- **Combine rules.** When several scopes set a key, `most_specific` takes the value of the most specific scope that sets it, in the order the consumer defines its scopes; `smallest` takes the smallest value any scope sets; `strictest` takes the strictest, as `stricter` ranks them. For an enum, `stricter` lists every value once, strictest first.
- **Classes.** A `protected` key is combined by `strictest`, and only a protected key is: a value that makes the consumer stricter applies when the file is saved, and a looser one waits for the person.
- **`test`** names a test in the consumer's suite that fails when code ignores the key. **`former`** spellings are never read as the key; a file that holds one gets a diagnostic whose fix writes the current name.

## Tool surface

- **Names.** Tool names are unique and are a subset of the names MCP allows. Each operation appears once, either as a tool's `operation` or in `withheld`.
- **Schemas.** `input` and `output` resolve, relative to the surface file, to the schemas of the tool's arguments and of its result.
- **Annotations** carry MCP's meanings, and every one is set. A read-only tool is not destructive. `access` names the least of the consumer's access levels that may call the tool.

## Error registry

- **Codes** are unique and sorted by code. An error's `message` is its code's message, the same for every occurrence; data about the occurrence goes in its details, which validate against the code's `details` schema.
- **`retryable`** says whether repeating the same call unchanged can succeed. A changed intent is a new call, never a retry.

## Crash points

- **Names.** Each `point` is unique and is its `operation`, a dot and the step it follows.
- **The test.** For each point, a consumer's test stops its process at that point, starts it again on the same persistent state, and checks that the state matches `finds`, that recovery leaves what `settles` says, and that `holds` is true afterwards. A point every write passes through is listed once, under the operation that owns it.
