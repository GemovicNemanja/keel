# Agent rules — KeelDesign

`KeelDesign` draws with the design configuration in SwiftUI: it puts the resolved design in force for an app, hands every view the tokens of its appearance, and provides the foundations every component is built from: colours, faces and the type scale, text and layout primitives, the tooltip, and the glyph grid with Keel's generic glyph set.
It implements `spec/design/README.md` sections 1 (registration, live reload in debug builds), 5 (supported appearances), 6 (logging) and the `KeelDesign` part of 10.1, and the `KeelDesign` row of `PLAN.md` §2.1 and §3.4 up to the components.

## Purpose

- `KeelDesign.register(configuration:)` (a URL or a `DesignConfiguration`, nil for the default) resolves over Keel's default and puts the result in force; `KeelDesign.resolved` is observable. Debug builds watch a registered file and its folder (`FolderWatcher`), so a save in place and a save by rename both reload, after a quiet period; a refused reload keeps the last good resolution.
- `keelDesign()` picks the appearance from the colour scheme and Increase Contrast, sets `EnvironmentValues.keelTokens`, and fixes the scheme for a one-appearance design. `Color(_: DesignColor)`.
- Type: the bundled default text face, `TypeRole`, `TypeWeight`, `DesignTokens.font(_:weight:)`, `keelType(_:weight:lineHeight:)` with the design's line boxes; `GreedyText`; `SharedLine`, `WholePoints`; `keelTooltip(_:)` and `keelTooltipHost()`.
- Glyphs: `GlyphPart`, `GlyphDrawing`, `KeelGlyph` (the generic set), `GlyphView`. An app draws its own mark with a `GlyphDrawing`.

## Boundaries

- **Platforms:** Darwin only, behind `#if canImport(Darwin)` in `Package.swift`. SwiftUI, AppKit (`NSFont` weights, `NSHostingView` in tests), CoreText, Observation, `os`.
- **Depends on:** `KeelDesignConfig`. **Must not depend on:** `KeelSnapshots` (test support; its tests use it) or a third-party package.
- **Sign-off gates:** Public API for every public symbol; Design for any change to how a primitive looks. A new icon, font file or other third-party file also updates `THIRD_PARTY_NOTICES.md`.
- No colour, size, radius or space value is written here: each comes from `keelTokens`. The exceptions are the format's own constants: 1 point hairlines, the icon set's 16 and 20 point grids and its stroke widths. Line heights are the app's argument, since the configuration has none.

## Public API

- `KeelDesign` (`register(configuration:)` twice, `resolved`), `EnvironmentValues.keelTokens`, `View.keelDesign()`, `Color.init(_:)`.
- `TypeRole`, `TypeWeight`, `DesignTokens.font(_:weight:)`, `View.keelType(_:weight:lineHeight:)`, `GreedyText`, `SharedLine`, `WholePoints`, `View.keelTooltip(_:)`, `View.keelTooltipHost()`.
- `GlyphPart` (`fill`, `stroke`), `GlyphDrawing`, `KeelGlyph` (`drawing`, `drawing(size:)`, `large`), `GlyphView`.

## Availability

- Nothing newer than macOS 15: `Mutex` (`Synchronization`) is the newest API used. Nothing here needs a macOS 26 path; the glass material, the first, arrives with the menu panel.

## Test expectations

- `Tests/KeelDesignTests/`. Everything that registers a design or draws under the one in force sits in the `.serialized` suite `DesignInForce` and leaves the default in force; pure tests sit outside it.
- `Registration` proves a registration changes the next render (pixels through `KeelSnapshots`), refusals, reloads that keep the last good resolution, and the one-appearance rule; `LiveReload` proves, in a debug build, that a file saved by rename, twice, and a file written in place each redraw through the watcher.
- `Typography` checks the bundled files are the default text face's four weights and each weight finds them, the nearest upright face of a family every Mac has, the platform names and the fallback; `TextAndLayout`, `Tooltip`, `Glyphs` and `PathData` cover the primitives, porting the origin's glyph cases.
- `DesignInForce/Snapshots` draws every sheet in light and dark with no window; `make snapshots` writes them to a temporary folder for review.

## Gotchas

- `Faces` caches the face a spec finds by PostScript name, never the `CTFont`: CoreText fonts are not `Sendable`, and `Layout` methods are not on the main actor.
- The default text face's four files (Inter 4.1's static TrueType faces, each under the 512 KB file cap; the OpenType and variable files are over it) are a `.copy("Fonts")` resource, registered for the process by `BundledFaces` at the first face lookup. A family the app or the Mac already registered is found as it is.
- `keelType` and `GreedyText` add the line box over the face's own line (ascent and descent rounded), so text lines up with the canvas's CSS boxes.
- The tooltip card has no shadow: the configuration has no token for one.

## When to update this file

- A public symbol is added or changed, a token gains a reader, or a macOS 26 path arrives (list it under Availability with its fallback and test).
