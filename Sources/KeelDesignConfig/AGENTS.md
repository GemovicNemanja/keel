# Agent rules — KeelDesignConfig

`KeelDesignConfig` reads design configuration files, merges an app's file over Keel's default key by key, validates every value, resolves aliases in each of the four appearances and hands out the resolved tokens. It draws nothing.
It implements `spec/design/README.md` sections 1 to 6 and its section 10.1 sketch, the `KeelDesignConfig` row of `PLAN.md` §2.1 and §3.2.

## Purpose

- Read a file (`DesignConfiguration`), refusing it whole only for the four refusal codes (`DesignFileError`, with its `diagnostic`).
- Merge, validate and resolve (`DesignResolver.resolve(_:over:)`), returning a `ResolvedDesign` and every per-value diagnostic. An invalid value is left out and its key keeps the base's value.
- Give the tokens of one appearance as typed values (`DesignTokens` and its groups), named after their key paths in lower camel case.

## Boundaries

- **Platforms:** Linux and Darwin. Foundation only; no Darwin-only import, no `#if`.
- **Depends on:** nothing. **Must not depend on:** any other Keel product or a third-party package. Its tests use `KeelFixtures`.
- **Sign-off gates:** Public API for every public symbol; Design for any change to how a value resolves or to `spec/design/`.

## Public API

- `DesignConfiguration`: `keelDefault`, `init(data:)`, `init(contentsOf:)`. `DesignFileError` and its `diagnostic`; `DesignDiagnostic` with `Severity`.
- `DesignResolver.resolve(_:over:)`, `ResolvedDesign` (`appearances`, `tokens(_:)`), `DesignAppearance`.
- `DesignTokens` with `ColorRoles`, `DataTokens`, `TypeTokens` (`FontFamilies`, `TypeSizes`, `FontWeights`, `LineHeights`, `LetterSpacing`), `SpaceScale`, `Radii`, `Shadows`, `BrandColors`, `GlassTokens` (`MenuPanelGlass`, `SolidMenuPanel`, `MenuSwitchGlass`, `SolidMenuSwitch`), `MotionTokens`; the values `DesignColor`, `DesignShadow`, `DesignSpring`, `DataHue`, `DataStep`, `GlassSurface`.

## Availability

- Nothing newer than macOS 15. `String(validating:as:)` is the newest API used, from the macOS 15 SDK.

## Test expectations

- `Tests/KeelDesignConfigTests/`. `FixtureTests` runs every file in `spec/design/fixtures/` and fails on an empty folder. `DefaultTests` checks that the compiled-in default is `spec/design/default.json`, names every key path, resolves in every appearance with no diagnostics, and that `Schema.leaves` and the named lists match `design.schema.json`.
- `HueTests` checks that the default's hue families keep 3 to 1 against the surface at full strength and 2 to 1 at the 60 step in every appearance, that no hue is the accent or the over-limit fill, and that each step is the hue blended over the surface.
- `ValidationTests` covers each token type's checks and the alias rules the fixtures leave out; `TokensTests` checks every typed token against the key path it reads, the canonical colour form and the zero fallbacks.

## Gotchas

- `Sources/KeelDesignConfig/default.json` is a symlink to `spec/design/default.json`, compiled in with SwiftPM's `embedInCode` (`PackageResources.default_json`), so the default has one home and no resource bundle. Change the spec file, never the link.
- The key table (`Schema.leaves`) is written in Swift and tested against the schema; a key added to the schema fails `DefaultTests` until the table, a typed token and `TokensTests` name it.
- `DataHue.allCases` is written out from `Schema.hueNames`, because the compiler does not synthesize `CaseIterable` for an enum with a deprecated case. Code in this package and its tests reaches a deprecated hue through `DataHue(rawValue:)`, never by its case name, which warnings as errors refuse.
- Heat ramps and solid steps are derived after every key resolves (`data.heat.<hue>`, `data.step.<hue>`), so they are not in `Schema.leaves`, and a file that writes either is an unknown key.
- The tracking type is the one number type that may be negative; every other number type refuses a negative value with `value_out_of_range`.
- Where the README names no code, these choices hold: a string that is neither a colour nor an alias at a colour key is `value_out_of_range`, a string that is not an alias at a number key is `type_mismatch`; a tint or shadow object with a member missing or extra is `type_mismatch`; an empty appearance object is `type_mismatch`; a bad appearance member drops that member only, with its `appearance`.
- A failed alias drops the override's value in one appearance, so a plain value that fails everywhere gives one diagnostic, not four: diagnostics are unique.
- That drop takes the whole override at that key in that appearance: a failed `dark-contrast` alias reads the default, even when the override sets a valid `dark`. A `dark-contrast` member that fails validation is absent instead, so it reads the override's `dark`. `ValidationTests` pins both.

## When to update this file

- `spec/design/` changes the format, the merge, alias or resolution rules, or a code.
- A public symbol is added or changed.
