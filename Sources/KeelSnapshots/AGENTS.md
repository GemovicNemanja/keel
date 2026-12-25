# Agent rules — KeelSnapshots

`KeelSnapshots` draws SwiftUI views to images with no window, for tests and for review images: a view in light or dark, at a size or its own, read back pixel by pixel in sRGB and written as a PNG, a stage that puts a fixed desktop behind glass, the frames of a motion, and the index a run writes beside its images.
It implements the `KeelSnapshots` row of `PLAN.md` §2.1 and the snapshot part of §5.3.

## Purpose

- `OffscreenRenderer.render(_:size:appearance:)` hosts the view in a layer-backed `NSHostingView` that is never in a window and draws its layers into an sRGB bitmap; `windowCount()` lets a test show no window was opened.
- `Snapshot`: `png`, `pixelsWide`, `pixelsHigh`, `pixel(x:y:)` (sRGB, not premultiplied), `distinctColors`.
- `Backdrop` and `BackdropStage`: a fixed desktop and its view through glass, blurred and saturated by the values the caller passes (the configuration's `glass.backdrop-*`); `Backdrop(around:margin:blur:saturation:shadow:)` leaves room round the surface and casts its `SurfaceShadow`, nothing under the surface itself.
- `OffscreenRenderer.host`, `settle` (every table makes its rows and gets layers) and `draw`, for a harness that changes a hosted view between drawings; `turnRunLoop` lets geometry-driven state land.
- Motion: `MotionTiming` (frame times, a spring's and a curve's progress), `MotionClip` (`frame-000.png` on, or counted with no folder), `LiveFrameRecorder` (a motion as it runs, slowed, with the clock and the run loop's turn injected; `frames()`, `resizing(from:to:progress:)`, `canvas`).
- `SnapshotIndex`: `index.json`, the run's folder from the environment, and `draws(_:only:)` by prefix.

## Boundaries

- **Platforms:** Darwin only, test support; an app links it from its test targets only.
- **Depends on:** nothing. **Must not depend on:** another Keel product, so any app's tests can use it.
- **Sign-off gates:** Public API for every public symbol.
- The backdrop's colours are a stand-in for a person's desktop, never part of a design, so they are written here.

## Public API

- `OffscreenRenderer` (`render(_:size:appearance:)`, `render(_:size:appearance:turnRunLoop:)`, `host`, `settle`, `draw`, `windowCount()`), `SnapshotAppearance`, `SnapshotError`, `Snapshot` (`init(_:)`), `Backdrop` (`init(size:blur:saturation:)`, `init(around:margin:blur:saturation:shadow:)`, `scale`, `size`, `sharp`, `blurred`, `margin`, `shadow`), `SurfaceShadow`, `BackdropStage`.
- `MotionTiming`, `MotionClip`, `LiveFrameRecorder` (`Shot`), `SnapshotIndex`.

## Availability

- Nothing newer than macOS 15. SwiftUI's `Spring` and `UnitCurve` are from macOS 14.

## Test expectations

- `Tests/KeelSnapshotsTests/`: both appearances, sizes, the PNG and its colour space, blank frames, a view with no size, the stage and its blur, and that no window is opened.
- `Harness`: a hosted table's rows drawn, an image in another space read back in sRGB, the stage's room and shadow, frame times and progress, a clip's files, the live recorder on a clock the test moves (no wait), the resize step, the canvas, and the index.

## Gotchas

- `cacheDisplay(in:to:)` converts colours into a generic space that reads back shifted, and `NSBitmapImageRep.colorAt` reports colours in the rep's nominal space whatever the pixels are; so the layers are drawn with `CALayer.render(in:)` into an sRGB context and pixels are read from its bytes.
- A stroked capsule draws marks at its two ends offscreen, whatever its stroke style; filled shapes are clean, so a capsule's border that should look right in an image is a filled ring.
- The image's scale is the one `bitmapImageRepForCachingDisplay` reports for the view with no window; tests compute positions from the image's size rather than assume a scale.

- With no window, a table SwiftUI hosts makes no rows and has no layer, so `layer.render(in:)` leaves it out; `settle` makes its rows and backs it and them with layers. Backing every view would make the system's material draw offscreen, which the design's tests rely on it not doing.
- `render`'s `turnRunLoop` runs work queued on the main thread, so a test that uses it should not rely on the order of other main-actor work.
- The live recorder reads the media clock and turns the run loop by default; a harness passes them in, and Keel's tests pass a clock they move by hand.

## When to update this file

- A public symbol is added or changed, or the drawing path changes.
