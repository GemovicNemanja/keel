# Strict YAML

A strict subset of YAML 1.2.2 for files people and agents edit by hand: every value has one reading, and everything else is refused with an error a consumer can name. This folder is the contract: the rules every reader shares, the switches a profile sets, the profiles, and the corpus every reader passes under its profile, in any language.

| File | What it is |
|---|---|
| `README.md` | This contract: the reader, its error kinds, the rules and switches, plain scalars, spans, which problem is reported, profiles and the corpus. |
| [`profile.schema.json`](profile.schema.json) | The JSON Schema (2020-12) of a profile, and the single home of the switch names and their options. |
| [`corpus.schema.json`](corpus.schema.json) | The JSON Schema of a corpus manifest: a fixture manifest whose cases carry the members of section 8. |
| `profiles/` | The profiles: [`one-line-with-dates.json`](profiles/one-line-with-dates.json) and [`multi-line-with-null.json`](profiles/multi-line-with-null.json) (section 7). |
| `fixtures/` | The corpus, `bytes.json`, `structure.json`, `scalars.json` and `multi-line.json`, with its stored inputs in `fixtures/files/`; and the schema samples `profile-samples.json` and `corpus-samples.json` (section 8). |

## 1. The reader

- **In.** The bytes of one document, a nesting limit, and a profile. A consumer that reads a slice of a larger file, such as a Markdown file's frontmatter, passes the slice's bounds, and spans stay offsets into the whole file.
- **Out.** The document's value with the span of every node and of every mapping key, or one error: an error kind (section 2) and a span. Never a value and an error together, and never a partial value.
- **Values.** Null, boolean, integer, number, string, sequence and mapping. Every value has a JSON form: an integer is a JSON integer, a number an IEEE 754 double, a mapping an object whose keys are strings, unique, in document order.
- **Strings** are the exact Unicode scalar values the bytes encode. Nothing is normalized: `é` written as U+00E9 and as U+0065 U+0301 are different strings, and different keys.
- **The subset.** Text that isn't valid YAML 1.2.2 is a `syntax` error. Valid YAML that the subset leaves out is refused with the kind its rule names (section 3). A profile changes outcomes only through the switches; every other rule holds for every profile.
- **The limit** is the caller's, not the profile's: a consumer may read two kinds of document with two limits. Each mapping and sequence is one level, and the top-level collection is level 1.

## 2. Error kinds

The kinds are a closed set. A consumer maps each to its own diagnostic codes; two kinds may map to one code.

| Kind | Raised for | Span |
|---|---|---|
| `encoding` | Bytes that aren't UTF-8 (RFC 3629), a NUL byte, a CR not followed by LF, or a byte-order mark the profile refuses | The byte-order mark, or the first offending byte: the first byte of an ill-formed sequence, the NUL or the CR |
| `syntax` | Text that isn't valid YAML 1.2.2, or not in the grammar section 3 allows; under `error-kinds: merged`, a tab in indentation | The whole document, after a skipped byte-order mark |
| `forbidden_feature` | A directive, a document marker, an anchor, an alias, a tag, a merge key, an explicit key, a key that is a collection, a block scalar indentation indicator, an escape that produces U+0000 or a surrogate, keep chomping the profile refuses | Section 3, `forbidden-features` |
| `duplicate_key` | A key equal to an earlier key of the same mapping | The later key |
| `depth_exceeded` | A collection nested deeper than the limit | The collection's first byte: the bracket or brace of a flow collection; the first byte of a block mapping's first key, or the `:` after an empty one; the `-` of a block sequence's first entry |
| `ambiguous_scalar` | A plain scalar the plain scalar table (section 4) calls ambiguous; a plain key that doesn't resolve to a string; an empty key; a plain scalar holding a colon in a flow collection the profile refuses; under `error-kinds: merged`, every number form and digit-led scalar | The scalar, or the empty key (section 5) |
| `number_out_of_range` | An integer outside -9,007,199,254,740,991 to 9,007,199,254,740,991, or a number that isn't finite as a double | The scalar |
| `null` | A null the profile refuses: `null`, `~` or an empty value | The scalar, or the empty node (section 5) |
| `multiline` | A flow collection, plain scalar or quoted scalar across lines, or a folded scalar, that the profile refuses | The collection or scalar; a folded scalar's header |
| `tab_indent` | Under `error-kinds: split`, a tab in indentation | The first tab on the line |
| `number_form` | Under `error-kinds: split`, a plain scalar that is a number in another form than the subset's | The scalar |
| `must_quote` | Under `error-kinds: split`, a plain scalar that starts like a number and is no number | The scalar |

## 3. Rules

Each rule names what the corpus proves (section 8). The rules below hold for every profile; the switches that follow are what a profile chooses.

| Rule | Accepted | Refused |
|---|---|---|
| `encoding` | UTF-8 with no NUL, and a CR only before an LF. U+FEFF anywhere but the first bytes is an ordinary character. | `encoding`. Only the problem at the lowest offset is reported, before any other problem. |
| `line-endings` | LF and CRLF, mixed in one document. A line's content excludes its terminator; folding and block scalars join lines with LF. Spans count the original bytes. | A bare CR, as `encoding`. |
| `tab-indentation` | A tab between tokens on a line, on a blank line, before the `#` of a comment line, and inside block scalar content past its indentation. | A tab among the whitespace before a block node, mapping key or sequence entry that starts its line: `syntax` or `tab_indent`, by `error-kinds`. |
| `documents` | One document: a mapping, a sequence, a flow collection or a scalar. Empty, or only comments and blank lines, it is null under every profile, spanning zero bytes at its start. | A second top-level node, or content after a flow collection or quoted scalar on its line other than a comment: `syntax`. |
| `block-collections` | Block mappings and sequences; a sequence at its parent key's indentation; compact nesting (`- - a`, `- k: v`). | A line indented like no open node, a key without a colon, a sequence on its key's line, a second `: ` in a plain mapping value: `syntax`. |
| `flow-collections` | `[...]` and `{...}`, nested; a trailing comma; `k: v` in a flow sequence, a mapping of one entry; after a quoted key, `:` followed directly by the value. | An empty entry, a missing comma or bracket, or content after the collection on its line: `syntax`. |
| `keys` | Quoted keys; plain keys that resolve to strings. Style doesn't matter for equality: `a`, `'a'` and `"a"` are one key. | A plain key that resolves to anything but a string, or that section 4 refuses: `ambiguous_scalar`, whatever the table would report for it as a value. An empty key, in a block or flow mapping or a flow pair (`: x`, `{: x}`, `[: x]`), is one, under every profile. |
| `duplicate-keys` | The same key in different mappings. | A key equal to an earlier key of its mapping: `duplicate_key`. |
| `forbidden-features` | `&`, `*`, `!`, `<<`, `%` and `---` inside scalars. | `forbidden_feature`, spanning: a directive's line content; a document marker's three bytes (`---` or `...` at a line's start, then a space, tab or line end); an anchor, alias or tag up to the next space or flow indicator; a merge key `<<`, in any style; an explicit key's `?`; a collection key; a block scalar header with an indentation indicator; a quoted scalar with an escape to U+0000 or a surrogate. |
| `depth` | Nesting up to the limit. | `depth_exceeded`. |
| `booleans` | `true` and `false`, in lowercase. | `y`, `yes`, `n`, `no`, `on`, `off` in any ASCII case, and `true`, `false` and `null` in any other case: `ambiguous_scalar`. |
| `integers` | Section 4, row 4. | Out of range: `number_out_of_range`. |
| `numbers` | Section 4, row 5. | Not finite as a double: `number_out_of_range`. |
| `number-forms` | Quoted, any form is a string. | A plain scalar that matches section 4's number-like expression and no row before it: `ambiguous_scalar` or `number_form`, by `error-kinds`. |
| `digit-led-scalars` | Quoted, or starting with a letter. | A plain scalar that starts like a number (section 4, row 9) and is no number: `ambiguous_scalar` or `must_quote`, by `error-kinds`. |
| `strings` | Plain scalars; single-quoted, with `''` for a quote; double-quoted with YAML 1.2.2's escapes. A `#` after a space or tab starts a comment. | An unknown escape, an unclosed quote, a plain scalar starting with `@`, `` ` ``, `,`, `]`, `}` or `%`, or a lone `-` as a value: `syntax`. |
| `literal-scalars` | `\|` (clip) and `\|-` (strip), with an optional comment on the header line. An empty literal scalar is the empty string. | Content on the header line, or a content line less indented than the first: `syntax`. |

### Switches

A profile sets every switch to one of its options; [`profile.schema.json`](profile.schema.json) lists them.

| Switch | Governs | Options |
|---|---|---|
| `byte-order-mark` | The bytes EF BB BF at offset 0 | `refuse`: `encoding`, spanning them. `skip`: ignored; spans still count them, and the document starts after them. |
| `null` | The plain scalar `null`; `~`; empty values: a mapping value with nothing after its `:` and no node below, an empty sequence entry, a flow key without a value, a flow value left empty | `accept`: null, except `~`, which is `ambiguous_scalar`. `refuse`: `null`. |
| `exponents` | A number with an exponent: `1e3`, `1.5E-2` | `accept`: a number (section 4, row 5), even when its value is whole. `refuse`: a number form. |
| `plain-dates` | A plain date, `[0-9]{4}-[0-9]{2}-[0-9]{2}`, or that date then an RFC 3339 time: `[Tt][0-9]{2}:[0-9]{2}:[0-9]{2}(\.[0-9]+)?([Zz]\|[-+][0-9]{2}:[0-9]{2})` | `accept`: a string, by its shape alone; whether it is a real date is the consumer's to check. `refuse`: a digit-led scalar. |
| `flow-plain-colon` | A plain scalar in a flow collection holding a `:` that isn't a mapping indicator: `[a:b]`, `{at: 13:05}` | `accept`: section 4 decides. `refuse`: `ambiguous_scalar`, before section 4 is applied. |
| `multi-line-flow` | A flow collection whose brackets are on different lines | `accept`: YAML's flow folding; continuation lines are indented more than the block mapping or sequence that holds the collection, or it's `syntax`. `refuse`: `multiline`, spanning the collection, reported when it closes, so a nested one first. |
| `multi-line-scalars` | A plain or quoted scalar that continues on a later line | `accept`: YAML's line folding: a single line break becomes a space and each blank line a line feed; in a double-quoted scalar a `\` at a line's end joins without a space. `refuse`: `multiline`, spanning the scalar. |
| `folded-scalars` | `>` block scalars, with any chomping indicator | `accept`: YAML's folding. `refuse`: `multiline`, spanning the header. |
| `keep-chomping` | The `+` chomping indicator: `\|+`, `>+` | `accept`: every trailing line break is kept. `refuse`: `forbidden_feature`, spanning the header. A header is judged in this order: an indentation indicator, then `folded-scalars`, then `keep-chomping`. |
| `error-kinds` | How tab indentation, number forms and digit-led scalars are reported | `merged`: `syntax` for a tab, `ambiguous_scalar` for the scalars. `split`: `tab_indent`, `number_form` and `must_quote`. |

## 4. Plain scalars

Quoted and block scalars are strings. A plain scalar resolves by the first matching row, applied to its value after line folding; each expression matches the whole value. A plain key resolves by the same table (section 3, `keys`). An empty key, as in `: x` or `{: x}`, is row 1 and so not a string: `keys` refuses it as `ambiguous_scalar` under every profile, whatever `null` chooses.

| # | Value | Resolves to |
|---|---|---|
| 1 | Empty: a mapping value, sequence entry or flow value with nothing in it | null, or refused, by `null` |
| 2 | `true` or `false` | boolean |
| 3 | `null` | null, or refused, by `null` |
| 4 | `-?(0\|[1-9][0-9]*)` | integer, from -9,007,199,254,740,991 to 9,007,199,254,740,991 |
| 5 | `-?(0\|[1-9][0-9]*)\.[0-9]+`, and with `exponents: accept` also `-?(0\|[1-9][0-9]*)(\.[0-9]+)?[eE][-+]?[0-9]+` | number, the nearest double, which must be finite |
| 6 | `y`, `yes`, `n`, `no`, `on`, `off`, `true`, `false` or `null`, in any ASCII case | `ambiguous_scalar` |
| 7 | `~` | `ambiguous_scalar`, or `null` when `null` refuses |
| 8 | With `plain-dates: accept`, a plain date or date-time | string |
| 9 | Starts with an optional `-` or `+`, then an ASCII digit, or `.` and an ASCII digit; or is `[-+]?\.(inf\|nan)` in any ASCII case | refused: under `split`, `number_form` when it matches the number-like expression below, else `must_quote`; under `merged`, `ambiguous_scalar` |
| 10 | Anything else | string |

The number-like expression: `[-+]?(0x[0-9A-Fa-f]+|0o[0-7]+|([0-9]+(\.[0-9]*)?|\.[0-9]+)([eE][-+]?[0-9]+)?)`, or `[-+]?\.(inf|nan)` in any ASCII case. So `0755`, `0x1F`, `+1`, `.5`, `5.` and `.inf` are number forms, and `12:30`, `20m`, `1.0.0`, `1_000` and an identifier that starts with a digit must be quoted.

## 5. Spans

Spans are half-open byte offsets into the input, as in [`../conventions/README.md`](../conventions/README.md), Diagnostics.

- **Plain scalar:** its first byte through its last non-space byte, on its last line.
- **Quoted scalar:** its opening quote through its closing quote.
- **Block scalar:** its `|` or `>` through the end of its last content line, without the terminator; with no content line, the header alone.
- **Empty node:** zero bytes, right after the `:` or `-` that introduces it, or after a flow key that has no `:`.
- **Flow collection:** its opening bracket or brace through its closing one.
- **Block collection:** the first byte of its first entry through the last byte of its last entry's value. A sequence entry starts at its `-`, a mapping entry at its key.
- **Mapping key:** the key's scalar, quotes included.
- **Empty key:** zero bytes, right before the `:` that follows it.
- **Empty document:** zero bytes at its start.

## 6. Which problem is reported

One, the first the reader meets reading forward from the first byte. Encoding problems are met before all others. A syntax error, a forbidden feature, a duplicate key, a nesting past the limit and a tab are met where they stand; a scalar's refusal when the scalar ends; an empty node's refusal at the node; a multi-line flow collection's when it closes. A grammar error met inside a node is therefore reported before the node's own refusal: an unclosed multi-line collection is `syntax`, never `multiline`. A collection's nesting is judged before its first key, so a block mapping past the limit that opens with an empty key is `depth_exceeded`, not `ambiguous_scalar`.

## 7. Profiles

A profile is a data file in [`profile.schema.json`](profile.schema.json)'s format, named by what it allows, never by who uses it. A consumer picks one, or adds one in a pull request that names its options. Each file's `description` says what it accepts.

| Profile | Allows |
|---|---|
| [`one-line-with-dates`](profiles/one-line-with-dates.json) | Every construct on one line and every value explicit; plain dates and date-times as strings; each refusal under its own kind |
| [`multi-line-with-null`](profiles/multi-line-with-null.json) | Null and empty values, constructs across lines, folded scalars, keep chomping and exponents; digit-led scalars, dates included, refused; refusals reported under the merged kinds |

## 8. The corpus

The corpus manifests are fixture manifests ([`../conventions/README.md`](../conventions/README.md), Fixture manifests) in the format of [`corpus.schema.json`](corpus.schema.json):

| Manifest | Rules |
|---|---|
| `fixtures/bytes.json` | `encoding`, `byte-order-mark`, `line-endings`, `tab-indentation` |
| `fixtures/structure.json` | `documents`, `block-collections`, `flow-collections`, `keys`, `duplicate-keys`, `forbidden-features`, `depth` |
| `fixtures/scalars.json` | `null`, `booleans`, `integers`, `numbers`, `exponents`, `number-forms`, `digit-led-scalars`, `plain-dates`, `flow-plain-colon`, `strings`, `literal-scalars` |
| `fixtures/multi-line.json` | `multi-line-flow`, `multi-line-scalars`, `folded-scalars`, `keep-chomping` |

`fixtures/files/invalid-byte.yaml` and `fixtures/files/encoded-surrogate.yaml` are stored inputs that aren't UTF-8.

**A case** has the fixture members `name`, `covers` (the rule it proves), `input` (`text` or a stored `file`) and `expected`, and two of its own:

- `maxDepth`: the nesting limit to read with. A case without one is read with a limit of 8, and nests no deeper.
- `by`: the switches its outcome depends on, in order. Without `by`, `expected` holds for every profile.

**`expected`** is an outcome or an option map. An option map is keyed by every option of the next switch in `by`, and each member is again an outcome or an option map for the switch after it. An outcome is one of:

- `{"value": <JSON>, "nodes": [...]}`: the document's value. `nodes` is optional; each entry names a node by a JSON pointer into the value and gives its `kind` (`null`, `boolean`, `integer`, `number`, `string`, `sequence` or `mapping`), its `span`, and for a mapping entry's value, optionally, its key's `keySpan`.
- `{"error": {"kind": <kind>, "span": {...}}}`: the one error.

**Running a case** under a profile: build the input bytes, read them with the case's limit, then walk `expected` through `by`, taking the profile's option at each option map until an outcome is reached. The reader passes when it returns that error, or a value equal to `value` as JSON, numbers compared by value, with every listed node at its pointer of that kind and span. A case that can't be walked, such as an option map without one of its switch's options, fails, naming the case: the corpus is wrong, not the reader.

**Coverage.** Under every profile in `profiles/`, every rule of section 3 has at least one case that is accepted and one that is refused. A rule counts the cases that cover it, and a switch also counts the cases that name it in `by`.

**Schema samples.** `fixtures/profile-samples.json` and `fixtures/corpus-samples.json` are schema-sample manifests of the two schemas, which `make conventions` validates ([`../conventions/README.md`](../conventions/README.md), Schema samples).

## 9. Versioning

Profiles and corpus manifests carry `formatVersion`, which this document defines as `1`; the `spec/README.md` rules on versioning apply. A case's expected outcome is a contract: changing one is a breaking change. A new switch takes a new format version of the profile, and a version 1 profile reads as setting it to the option that keeps every outcome this version gives. A new case for an existing rule changes no outcome.
