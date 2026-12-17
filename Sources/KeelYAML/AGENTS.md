# Agent rules — KeelYAML

`KeelYAML` reads one document of a strict YAML subset into values with the byte span of every node and key, or refuses it with one error of a closed set of kinds and the bytes it spans, under a profile of rule switches each consumer picks.
It implements `spec/yaml/README.md`, its profiles and its corpus, and the `KeelYAML` row of `PLAN.md` §2.1. It is a port of an existing hand-written parser, extended with the profile switches, the encoding check and the split error kinds.

## Purpose

- Check the encoding first (`YAMLReader.encodingProblem`): UTF-8 by RFC 3629, no NUL, no CR without LF, and a leading byte-order mark as the profile says.
- Parse by recursive descent over the document's lines (`Parser`): block nodes in `Parser.swift`, flow collections in `Flow.swift`, scalars and the plain scalar table in `Scalars.swift`.
- Report the first problem met reading forward, in the order of the contract's section 6.

## Boundaries

- **Platforms:** Linux and Darwin. Swift standard library only; no Foundation, no `#if`.
- **Depends on:** nothing. **Must not depend on:** any other Keel product (its tests use `KeelFixtures`) or a third-party package. `KeelSettings` depends on it.
- **Sign-off gates:** Public API for every public symbol; the corpus and profiles in `spec/yaml/` are contracts (a changed outcome is Breaking). Every change gets an independent review (`AGENTS.md` §7).
- Messages: none. An error is a kind and a span; the consumer words it and maps the kind to its own code.

## Public API

- `YAMLReader`: `init(profile:maxDepth:)`, `profile`, `maxDepth`, `read(_:in:)`.
- `YAMLProfile` with `Option`, `ByteOrderMark` and `ErrorKinds`, one property per switch, and an `init` that sets every switch.
- `YAMLNode` (`value`, `span`), `YAMLValue` with its seven cases, `YAMLEntry` (`key`, `keySpan`, `value`).
- `YAMLError` (`kind`, `span`) and `YAMLErrorKind`, whose raw values are the corpus's kind names.

## Availability

- Nothing newer than macOS 15.

## Test expectations

- `Tests/KeelYAMLTests/`. `CorpusTests` reads every case of `spec/yaml/fixtures/` under every profile file in `spec/yaml/profiles/`, walking `by` through the option maps.
  It also checks that each option map lists its switch's options, that every profile sets every switch, that the error kinds are the corpus schema's, and that each rule and switch has an accepted and a refused case under each profile.
- Expected values are compared through `ExactJSON`, a reader in the tests that keeps member names Foundation's decoders merge (two keys that differ only in normalization).
- `ReaderTests` covers what the corpus can't state: slices of a larger file, the encoding check's edges, escapes, folding, comments, block scalar edges and the limits.
- Run the tests with a Swift 6.0 toolchain too (the `swift:6.0` Linux container): keep `try` out of `#expect`.

## Gotchas

- Compare keys and strings by Unicode scalars, never with `==`: Swift's `String` equality is canonical equivalence, and the contract keeps `é` and `e` with a combining accent apart. Duplicate keys are found by their UTF-8 bytes.
- `YAMLNode` and `YAMLValue` equality uses Swift's `==`, so it treats canonically equivalent strings as equal; the reader itself never does.
- The parser recurses once per nesting level and judges depth before it descends, so recursion is bounded by `maxDepth`; a consumer passes the limit its documents need, never an unbounded one.
- A block scalar header is judged whole where it stands: an indentation indicator, then `folded-scalars`, then `keep-chomping`, before anything later on its line.
- A `#` starts a comment only after a space or a tab, or at a line's start in a flow collection; `"a"#b` is a syntax error.
- A whitespace-only line in a block scalar is empty only when it is spaces that stop at the content's indentation, as YAML 1.2.2 reads it. A space or tab past the indentation is content: `|` over `x`, four spaces and `y` at an indentation of two is `x\n  \ny\n`. A tab short of the indentation ends the scalar, so a content line after it is a syntax error.
- `Double(_:)` and `Int(_:)` only parse text the plain scalar table has already matched; a value out of range reads as nil or infinite and is refused as `number_out_of_range`, never trapped.

## When to update this file

- `spec/yaml/` changes a rule, a switch, an error kind or the corpus's shape.
- A public symbol is added or changed, or the order in which problems are reported changes.
