# Agent rules — KeelSnapshots

`KeelSnapshots` draws SwiftUI views to images with no window, for tests and for review images: a view in light or dark, at a size or its own, read back pixel by pixel in sRGB and written as a PNG, and a stage that puts a fixed desktop behind glass.
It implements the `KeelSnapshots` row of `PLAN.md` §2.1 and the snapshot part of §5.3.

## Purpose

- `OffscreenRenderer.render(_:size:appearance:)` hosts the view in a layer-backed `NSHostingView` that is never in a window and draws its layers into an sRGB bitmap; `windowCount()` lets a test show no window was opened.
- `Snapshot`: `png`, `pixelsWide`, `pixelsHigh`, `pixel(x:y:)` (sRGB, not premultiplied), `distinctColors`.
- `Backdrop` and `BackdropStage`: a fixed desktop and its view through glass, blurred and saturated by the values the caller passes (the configuration's `glass.backdrop-*`).

## Boundaries

- **Platforms:** Darwin only, test support; an app links it from its test targets only.
- **Depends on:** nothing. **Must not depend on:** another Keel product, so any app's tests can use it.
- **Sign-off gates:** Public API for every public symbol.
- The backdrop's colours are a stand-in for a person's desktop, never part of a design, so they are written here.

## Public API

- `OffscreenRenderer` (`render(_:size:appearance:)`, `windowCount()`), `SnapshotAppearance`, `SnapshotError`, `Snapshot`, `Backdrop` (`init(size:blur:saturation:)`, `scale`, `size`, `sharp`, `blurred`), `BackdropStage`.

## Availability

- Nothing newer than macOS 15.

## Test expectations

- `Tests/KeelSnapshotsTests/`: both appearances, sizes, the PNG and its colour space, blank frames, a view with no size, the stage and its blur, and that no window is opened.

## Gotchas

- `cacheDisplay(in:to:)` converts colours into a generic space that reads back shifted, and `NSBitmapImageRep.colorAt` reports colours in the rep's nominal space whatever the pixels are; so the layers are drawn with `CALayer.render(in:)` into an sRGB context and pixels are read from its bytes.
- A stroked capsule draws marks at its two ends offscreen, whatever its stroke style; filled shapes are clean, so a capsule's border that should look right in an image is a filled ring.
- The image's scale is the one `bitmapImageRepForCachingDisplay` reports for the view with no window; tests compute positions from the image's size rather than assume a scale.

## When to update this file

- A public symbol is added or changed, or the drawing path changes.
