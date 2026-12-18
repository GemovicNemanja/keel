# Agent rules — KeelSettings

`KeelSettings` reads a settings catalogue, reads a settings file's values by their keys' types, combines a key's values over a consumer's scopes, and changes lines of a settings file read with `KeelYAML` while keeping every other byte, comments included.
It implements `spec/conventions/README.md` (Settings catalogue entries, Settings write-back, Settings cases) and `spec/conventions/settings-catalogue.schema.json`, and the `KeelSettings` row of `PLAN.md` §2.1. It is a port of an existing settings model and its line edits, with every product's scopes, sections and wording taken out.

## Purpose

- Read a catalogue file (`SettingsCatalogue(json:)`) or several files' keys together (`init(description:keys:)`), refusing one that breaks a rule of the schema or the README with a `SettingsCatalogueError` naming the key.
- Read a line's value by its key's type (`SettingType.value(of:)`) and check a value against a type (`admits`).
- Combine a key over scope groups the consumer chooses for each rule (`SettingsKey.value(in:set:)`). Keel knows no scope names: the consumer's scope order, and which scope's line replaces which, are its groups.
- Change, add and remove lines (`SettingsWriter.apply(_:to:)`), wrap a comment block (`SettingsWriter.comment(_:indent:)`), and keep what a failed write's lines held so the next write makes only the unchanged ones (`hold(_:in:)`, `due(_:in:)`).

## Boundaries

- **Platforms:** Linux and Darwin. Foundation only (`JSONDecoder`, `NSRegularExpression`); no Darwin-only import, no `#if`.
- **Depends on:** `KeelYAML`. **Must not depend on:** any other Keel product or a third-party package. Its tests use `KeelFixtures`.
- **Sign-off gates:** Public API for every public symbol; the settings cases in `spec/conventions/fixtures/` are contracts (a changed outcome is Breaking).
- **No file system, no clock.** It takes and returns bytes; the consumer reads, locks and replaces the file (with `KeelFiles` or its own managed write) and checks the file's size limit.
- **No wording.** Every comment paragraph, including a dated note a consumer writes when it puts a value back, comes from the consumer.

## Public API

- `SettingsCatalogue` (`description`, `keys`, `init(json:)`, `init(description:keys:)`, `subscript(_:)`), `SettingsCatalogueError` with `Reason`.
- `SettingsKey` (`name`, `keyClass`, `combine`, `type`, `defaultValue`, `stricter`, `scopes`, `comment`, `test`, `former`, `path`, `takes(_:)`, `value(in:set:)`), `SettingClass`, `CombineRule`, `Stricter`, `SettingComment`.
- `SettingType` (`admits(_:)`, `value(of:)`) and `SettingValue`.
- `SettingsWriter` (`reader`, `order`, `plain`, `init(reader:order:plain:)`, `comment(_:indent:)`, `apply(_:to:)`, `hold(_:in:)`, `due(_:in:)`), `SettingsEdit` with `Change`, `SettingsEditError`, `SettingsHeld`.

## Availability

- Nothing newer than macOS 15.

## Test expectations

- `Tests/KeelSettingsTests/`. `CorpusTests` runs `settings-combine.json`, `settings-edits.json` and `settings-held.json` from `spec/conventions/fixtures/`, one parameterised case each, under the profiles in `spec/yaml/profiles/`.
- `CatalogueTests` reads every valid schema sample in `settings-catalogue.json` and refuses every invalid one, and covers each `SettingsCatalogueError.Reason`, the schema's rules the samples miss, and each kind's reading.
- `WriterTests` covers what the cases cannot state: numbers whose shortest form has an exponent, the comment block's 80-column edge, escapes, refusals before any edit, and a failed write made later.
- Run the tests with a Swift 6.0 toolchain too (the `swift:6.0` Linux container): keep `try` out of `#expect`.

## Gotchas

- A JSON case cannot write a number with no fraction as a number, since the fixture reader reads it as an integer; numbers whose shortest form has an exponent are tested in `WriterTests`.
- `y`, `n`, `on`, `off` and their kin are refused as ambiguous by `KeelYAML`, so the writer quotes such a key or text; never use them as plain keys in a case.
- Patterns are compiled with `NSRegularExpression` (ICU); keep catalogue patterns to the syntax ECMA-262 and Perl share, as the schema says.
- `JSONDecoder` ignores members a type does not name, so every decoder calls `onlyMembers` to refuse what the schema's `additionalProperties: false` refuses; the schema's patterns, counts and lengths are checked in `SettingsKey.check()` and `SettingType.isShaped`.
- Compare keys and texts by Unicode scalars, never with `==`, as in `KeelYAML`. `YAMLNode` equality also compares spans, so held lines compare through `same(_:_:)`, which ignores them.
- A path through a flow mapping is refused even for a change in place: removing a line in one would take its parent's line with it.

## When to update this file

- `spec/conventions/` changes a settings rule, the catalogue schema or the settings cases' shape.
- A public symbol is added or changed.
