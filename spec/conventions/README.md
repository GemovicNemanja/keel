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
| `fixtures/` | Schema samples, valid and invalid, for every schema here (Schema samples, below), the input cases (Input cases, below) with the stored files under `fixtures/files/` they read, and the settings cases (Settings cases, below). |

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
- **Scope groups.** A consumer combines a key over its scopes in groups, which it chooses for each rule: each group lists scopes most specific first, and the groups run from the most specific to the broadest. In a group, the first scope that the key takes and that sets it stands for the group; when no scope of the last group sets it, the default stands for that group. The rule then chooses among the groups that have a value: `most_specific` the first, `smallest` the smallest, `strictest` the strictest. With a group of its own for each scope, the rules read as above, the default standing for the broadest scope when it sets nothing; two scopes share a group when one's line replaces the other's instead of being combined with it.
- **Reading a value.** A line's value is the key's when its type admits it: a boolean for `boolean`; an integer, or a number with no fraction, for `integer`; an integer or a number for `number`; a string for `text` and `enum`; a sequence of strings for `list`. An admitted value is within `minimum` and `maximum`, at most `maxLength` Unicode scalar values long, holds a match of `pattern` found anywhere in it, is one of `values`, and has at most `maxItems` items, each admitted by the item type.
- **Classes.** A `protected` key is combined by `strictest`, and only a protected key is: a value that makes the consumer stricter applies when the file is saved, and a looser one waits for the person.
- **`test`** names a test in the consumer's suite that fails when code ignores the key. **`former`** spellings are never read as the key; a file that holds one gets a diagnostic whose fix writes the current name.

## Settings write-back

How a consumer changes lines of a settings file, a document of the strict YAML subset read under the consumer's profile (`spec/yaml/`), and keeps every other byte. An edit names a path of mapping keys from the top level, and either a value or the line's removal. A value is of a kind a catalogue type reads: a boolean, an integer, a number, a text, or a list of texts. With an edit go its comment block, a list of paragraphs, and optionally the block it replaces.

- **The path.** Each key is looked up in the mapping the key before it holds, the first in the top level; a key with an empty value holds an empty mapping. An edit whose path reaches, before its last key, a flow mapping, a sequence, a scalar or an explicit null, or whose last key stands in a flow mapping, is refused as `blocked`. A document that does not read under the profile is refused as `unreadable`. A refused edit leaves the file as it was.
- **Already so.** A value the line already holds, compared by kind (an integer and a number are equal when their values are), and the removal of a line the file lacks, change nothing.
- **A changed value.** A value on its key's line has only its bytes replaced, and the comment after it stays. An empty value becomes a space and the value. A value on the lines below its key is replaced, from just after the key's colon through its last byte, by a space and the value, followed by the key line's comment, when it has one, two spaces after the value.
- **How a value is written.** A boolean as `true` or `false`; an integer in digits; a number in digits with a point and no exponent, the fewest that read back as the same double; a list as a flow sequence, its items separated by a comma and a space. A text is written plain when it is not empty, holds no character below U+0020 and no U+007F, matches the writer's plain pattern when the writer has one (a pattern in the syntax ECMA-262 and Perl share, found anywhere in the text, as a schema's `pattern` is), and reads back as itself where it stands, in a flow sequence for a list's item; otherwise in double quotes, with `"`, `\`, a line feed and a tab escaped as `\"`, `\\`, `\n` and `\t`, and every other character below U+0020, and U+007F, as `\u` and four lowercase hexadecimal digits. A key is written plain when it reads back as that key, and quoted the same way otherwise.
- **An added line.** A path the file lacks is added under the deepest mapping on it that the file holds: after the line on which that mapping's last member ends, at its members' indentation, or two spaces deeper than its key when it has none. Each missing key of the path takes its own line, two spaces deeper than the one before, and the comment block stands directly above the last. A missing top-level key goes after the last top-level key the writer's order puts before it, after one blank line; failing that, before the comment lines above the first top-level key the order puts after it, followed by one blank line; failing that, at the end, after one blank line when the document holds a mapping.
- **The comment block.** Each paragraph is wrapped greedily at 80 columns, counted in Unicode scalar values with the indentation and `# ` included, so that no line is longer unless one word is. Each line has the indentation of the line it stands above, then `# `.
- **Restating.** When an edit changes a value on a line the file has and names the block it replaces, and that block, wrapped at the key's indentation, stands as whole lines directly above the key's line, the edit's block replaces it. An empty replaced block always stands, so the edit's block is added above the line. Otherwise the comments above the line stay as they are.
- **A removed line.** The lines from the key's line through the line its value ends on are removed, with the comment lines directly above it from the first that equals the first line of the edit's block, wrapped at the key's indentation, when one does.
- **Line ends.** Added lines end as the file's first line does, CRLF when it ends so and LF otherwise; a last line without a terminator gets one before a line is added after it.
- **The check.** Edits apply in order, each to the bytes the one before left. The result must read under the profile and hold every edit, the value at its path compared by kind or no line for a removal; otherwise it is refused as `misread`, and nothing is written.
- **A failed write.** A consumer whose write fails keeps, for each path it could not write, the value the line held then, or none. At its next write it writes only the paths whose line still holds that value: a line changed meanwhile is the person's.

## Settings cases

Each case names its own members beside `name`, `covers` and `expected`. A value in a case is JSON: `true` or `false`, an integer, a number with a fraction, a string, or an array of strings; an integer given for a `number` key is that number.

| Manifest | Each case | Its `expected` |
|---|---|---|
| `fixtures/settings-combine.json` | `entry`, a catalogue entry; `groups`, arrays of scope names; `set`, each scope that sets the key with its value | `{ "value": <value> }`, the value in force |
| `fixtures/settings-edits.json` | `input`, the file as `text`; `profile`, the name of a profile in `spec/yaml/profiles/`; `order`, the writer's top-level order, and `plain`, its plain pattern, both optional; `edits`, each with `path` and either `value` or `"remove": true`, and `block` and `replaces`, lists of paragraphs, both optional | `{ "text": <string> }`, the file after the edits, or `{ "refused": "unreadable" \| "blocked" \| "misread" }` |
| `fixtures/settings-held.json` | `input`, the file as `text` when the write failed; `profile`; `paths`, the paths it could not write; `later`, the file as `text` at the next write | `{ "due": [<path>...] }`, the paths still to write, in the order given |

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
