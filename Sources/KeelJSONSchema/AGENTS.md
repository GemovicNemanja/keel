# Agent rules — KeelJSONSchema

`KeelJSONSchema` validates JSON instances against a subset of JSON Schema 2020-12 and reports where an instance fails as a JSON pointer, and bundles a schema that references other schema documents into one self-contained schema with collision-free `$defs` names.
It implements `spec/jsonschema/README.md` and its corpus, and the `KeelJSONSchema` row of `PLAN.md` §2.1. An MCP server uses it to refuse arguments before dispatch and to serve each tool's input and output schema.

## Purpose

- Read JSON into `JSON`, refusing what is not one JSON value and nesting deeper than 128.
- Check a schema once (`JSONSchema.init`): every keyword in the subset, every value of its shape, every `$ref` local and naming a schema, every pattern compiling, no reference cycle that never descends. Refusals are `JSONSchemaError` cases naming a JSON pointer into the schema.
- Validate an instance (`JSONSchema.validate`), throwing the first `JSONSchemaFailure` in the contract's order, with its pointer and the keyword that failed.
- Bundle (`JSONSchemaBundler.bundle`) from documents keyed by path, resolving references relative to the document holding them.

## Boundaries

- **Platforms:** Linux and Darwin. Foundation only (`JSONDecoder`, `NSRegularExpression`); no Darwin-only import, no `#if`.
- **Depends on:** nothing. **Must not depend on:** any other Keel product (its tests use `KeelFixtures`) or a third-party package. `KeelMCP` depends on it.
- **Sign-off gates:** Public API for every public symbol; the corpus in `spec/jsonschema/fixtures/` is a contract (a changed outcome is Breaking).
- Messages: none. A failure carries a pointer and a keyword, and an error a case and a pointer; the consumer words them.

## Public API

- `JSON`: the seven cases, `init(parsing:)`, `Codable`, `Hashable`.
- `JSONSchema`: `init(_:)`, `validate(_:)`.
- `JSONSchemaBundler`: `init(documents:)`, `bundle(_:)`.
- `JSONSchemaError` with its cases; `JSONSchemaFailure` with `pointer` and `keyword`.

## Availability

- Nothing newer than macOS 15. `NSRegularExpression` is Sendable on Darwin and in swift-corelibs-foundation, so `JSONSchema` is Sendable without unsafe code.

## Test expectations

- `Tests/KeelJSONSchemaTests/`. `CorpusTests` runs `validate.json`, `refusals.json` and `bundle.json` from `spec/jsonschema/fixtures/` as one parameterised case each, checks each `expected` has one shape, and checks that every bundled schema compiles alone and no reference leaves it.
- The other suites cover what the corpus does not state: the keyword each failure names, the kind of each refusal, ECMA-262's `$`, the nesting limit, encoding, pointers, and where each bundling refusal is reported.
- Run `swift test` with a Swift 6.0 toolchain too (the `swift:6.0` Linux container): keep `try` out of `#expect`.

## Gotchas

- Every walk visits object members in the order of their names' UTF-8 bytes, never dictionary order: the contract makes the first failure, the refused member and the cycle's `$ref` depend on it.
- A pattern runs on ICU through `NSRegularExpression`, with each unescaped `$` outside a class rewritten to `\z` so it means ECMA-262's end of string. ICU's `\d` and `\w` are Unicode-aware where ECMA-262's are ASCII; the contract asks schemas to keep to the shared syntax.
- `JSONDecoder` reads `2.0` as `.integer(2)`, accepts a trailing comma in an array or object, and keeps one value of a repeated member name (the first, on macOS); keys that are canonically equivalent Unicode strings are one `String` key in Swift.
- `JSON`'s synthesized equality is structural; JSON Schema equality (`Evaluation.same`) compares numbers by value. Bundling compares definitions structurally.
- The validator recurses once per schema and instance level. Nesting is bounded by the parser's limit and by the refusal of reference cycles that never descend; a `JSON` built in code past that depth is the caller's to avoid.

## When to update this file

- `spec/jsonschema/` changes the subset, the failure order, the bundling rules or a case's shape.
- A public symbol is added or changed, or a refusal's cause changes.
