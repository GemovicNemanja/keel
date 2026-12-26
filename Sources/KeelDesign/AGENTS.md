# Agent rules — KeelDesign

`KeelDesign` draws with the design configuration in SwiftUI: it puts the resolved design in force for an app, hands every view the tokens of its appearance, provides the foundations (colours, faces and the type scale, text and layout primitives, the tooltip, the glyph grid with Keel's generic glyph set)
and the components built from them: window chrome, rows, buttons, badges, the segmented switch and the menu panel with the glass rule.
It implements `spec/design/README.md` sections 1 (registration, live reload in debug builds), 5 (supported appearances), 6 (logging), 7.4 (the glass rule and its fallbacks), 7.5 (motion), 7.6 (the brand), 14 (the menu), 15 (the menu bar icon), the `KeelDesign` part of 10.1 and 10.2, and the `KeelDesign` row of `PLAN.md` §2.1 and §3.4.

## Purpose

- `KeelDesign.register(configuration:)` (a URL or a `DesignConfiguration`, nil for the default) resolves over Keel's default and puts the result in force; `KeelDesign.resolved` is observable. Debug builds watch a registered file and its folder (`FolderWatcher`), so a save in place and a save by rename both reload, after a quiet period; a refused reload keeps the last good resolution.
- `keelDesign()` picks the appearance from the colour scheme and Increase Contrast, sets `EnvironmentValues.keelTokens`, and fixes the scheme for a one-appearance design. `Color(_: DesignColor)`.
- Type: the bundled default text face, `TypeRole`, `TypeWeight`, `DesignTokens.font(_:weight:)` and its AppKit face `nsFont(_:weight:)`, `keelType(_:weight:lineHeight:)` with the design's line boxes, which an app gives a `type.line-height` token; `GreedyText`; `SharedLine`, `WholePoints`; `keelTooltip(_:)` and `keelTooltipHost()`, the card over `shadow.tooltip`.
- Appearance: `AppearancePreference` (system, light, dark) names the colour scheme and the AppKit appearance an app sets; `keelDesign()` follows whatever appearance it is drawn in. Keel never stores the preference.
- Brand (section 7.6): `KeelMark` (an app's back and front drawings in `brand.mark-back` and `brand.mark`), `KeelWordmark` (two parts, bold then regular, one run of text), `KeelLockup` (mark, gap, wordmark, one header).
- Glyphs: `GlyphPart`, `GlyphDrawing`, `KeelGlyph` (the generic set: Wonder's icons, Keel's own where Wonder's set has none, and Lucide's fingerprint), `GlyphView`. An app draws its own mark with a `GlyphDrawing`.
  A glyph Wonder's set lacks is drawn on its 16 point grid in 1 point strokes with round caps and joins, its notice line in `THIRD_PARTY_NOTICES.md` names it, and `Glyphs.keelDrawn` lists it.
- Components take words, glyphs and actions from the app and decide nothing from them.
  Window chrome (always solid): `KeelTitleBar`, `KeelSidebar`, `KeelFooter`, `KeelPanel`, `KeelSheet`, `KeelScrollingBody`, `KeelCanvasWidth`; `KeelPresenceFooter` says where a decision confirmed with Touch ID stands (`PresenceStage`) and holds its choices still while the dialog is up or the decision is sent.
  Windows and long content (section 16): `keelCanvas(width:)` bound by `keelTallest`, `KeelWindowPage` (bar, the one scroll, a question in place, footer, Escape), `KeelWindowControls` (`keelDrawsWindowControls` for snapshots),
  `KeelPager`, `KeelFooterNote`, `KeelWindowFrame`, `KeelQuestion`, `KeelPageHeading`; steps: `KeelStepBar`, `KeelProgressBar`, `KeelNumberedStep`, `KeelCardGrid`. Widths and bounds are the app's arguments.
  Code, diffs and output (section 17): `KeelCodeLines` (`KeelCodeLine`), `KeelDiffLines` over `KeelText`'s `LineDiff` (`KeelDiffWords`), `KeelOutputLines` (`KeelOutputEntry`), `KeelWideLines`.
  Rows: `KeelListRow`, `KeelFactRow` (`FactText`), `KeelNotice` (neutral is the quiet note), `KeelStatusLine`. Buttons: `KeelButtonStyle` (`.keel(_:size:)`, `.keel(_:size:glyph:glyphSize:)`), `KeelIconButton` (with its `Role` and `Size`), `KeelFooterLink`, `WholeLabelButtonStyle` (`.wholeLabel`). `KeelBadge` (`Size`, `Style`) and `StatusTone`.
  Menus (`Menus.swift`): `KeelSplitButton`, `KeelMenuList`, `KeelMenuGroupLabel`, `KeelMenuItem`, `KeelMenuDivider`, `KeelCheckbox`.
  Panels (`Panels.swift`): `KeelInsetPanel`, `KeelTable`, `KeelTableHeader`, `KeelCheckList`, `KeelQuestionInPlace` (`KeelQuestionPlace`), `KeelFlowLayout`, `KeelPartsText`, `keelRule(_:color:shown:)`.
  Controls (`Controls.swift`): `KeelSwitchLook`, `KeelSwitchButton`, `keelFieldChrome(ground:)`, `KeelSelect`, `KeelToggleChip`.
  Formatting (`Formatting.swift`): `KeelFormatting`, which reads no clock, locale or time zone of its own.
- The menu (`Menu.swift`): `KeelMenu` lays out the head, the sections and the foot rows at the app's width under its bound (`KeelMenuBound`), as the menu panel's glass.
  It owns the keyboard's place (`KeelMenuFocus`), steps it with the arrow keys, presses with Return and ends it whenever the panel becomes or resigns key.
  Rows: `KeelMenuRow`, `KeelMenuHead`, `KeelMenuSection`, `KeelMenuSectionLabel`, `KeelMenuFootRow`, `KeelMenuControlRow`, `KeelMenuTile`, `KeelMenuTileRow`, `KeelMenuRowGroup`. `keelRule(_:color:shown:)` is the hairline the window chrome, the panels and the menu share.
- The menu bar icon (`StatusItem.swift`): `KeelStatusIcon` (measures and flow), `KeelStatusMarks`, `KeelStatusIconImages` (template images made once per state, frames at each density), `KeelStatusIconFollower` (the image the label draws; the app's ticker turns it through `flowing` and `turn(at:)`), `KeelStatusIconHolding` (`NSButton`), `KeelStatusIconLabel`.
- Glass (`Glass.swift`): `keelGlass(_:)` draws a `GlassSurface` by the glass rule (`GlassRule`): in an app its tint alone over the host's material (the system's menu bar panel draws the material, corner, edge and shadow); over a backdrop its own corner, border, light and shadow too.
  The menu panel marks its content, so a `KeelSegmentedSwitch` in it is the menu's switch while one in a window stays solid in the colour roles. `keelGlassBackdrop(_:size:)` puts a blurred desktop behind glass for offscreen drawing.
- Motion (`Motion.swift`): `KeelMotionToken` and the view modifiers `keelAnimates`, `keelTransition`, `keelShown`, `keelCrossfade`, `keelPage`, `keelNumber`, `keelPressed`, `keelSpinning` and `keelStill`, each resolved from `tokens.motion` with its Reduce Motion fallback (`KeelMotion`).
  `EdgeSprings` steps a selection's two edges on a ticker (`DisplayTicker`, the display link of the key window's screen, or a timer). Buttons dim on press; the tooltip card fades; the switch's thumb travels on two edges.

## Boundaries

- **Platforms:** Darwin only, behind `#if canImport(Darwin)` in `Package.swift`. SwiftUI, AppKit (`NSFont` weights, `NSHostingView` in tests), CoreText, Observation, `os`.
- **Depends on:** `KeelDesignConfig`, and `KeelText` for the diff model and inert text. **Must not depend on:** `KeelSnapshots` (test support; its tests use it), `KeelCharts` (which depends on this package) or a third-party package.
- **Package access:** `DesignTokens.line(_:weight:)` and `StatusTone.colors(_:)` are `package`, for `KeelCharts`; neither is public API.
- **Sign-off gates:** Public API for every public symbol; Design for any change to how a primitive looks. A new icon, font file or other third-party file also updates `THIRD_PARTY_NOTICES.md`.
- No colour, size, radius or space value is written here: each comes from `keelTokens`. The exceptions are the format's own constants: 1 point hairlines, the icon set's 16 and 20 point grids (and the fingerprint's 24) and its stroke widths. Line heights are the app's argument, a `type.line-height` token.
  A component's height is its line plus its space steps, never a written height; a glyph beside words is as tall as their line.

## Public API

- `KeelDesign` (`register(configuration:)` twice, `resolved`), `EnvironmentValues.keelTokens`, `View.keelDesign()`, `Color.init(_:)`.
- `AppearancePreference` (`colorScheme`, `appearanceName`, `appearance`); `KeelMark`, `KeelWordmark`, `KeelLockup`.
- `TypeRole`, `TypeWeight`, `DesignTokens.font(_:weight:)`, `DesignTokens.nsFont(_:weight:)`, `View.keelType(_:weight:lineHeight:)`, `GreedyText`, `SharedLine`, `WholePoints`, `View.keelTooltip(_:)`, `View.keelTooltipHost()`.
- `KeelMotionToken`, `View.keelAnimates(_:value:)`, `View.keelTransition(_:from:)`, `View.keelShown(_:_:)`, `View.keelCrossfade(_:)`, `View.keelPage(_:)`, `View.keelNumber(_:)`, `View.keelPressed(_:)`, `View.keelSpinning()`, `View.keelStill()`.
- `View.keelGlass(_:)`, `View.keelGlassBackdrop(_:size:)`, `KeelSegmentedSwitch`.
- `KeelTitleBar`, `KeelSidebar`, `KeelFooter`, `KeelPanel`, `KeelSheet`, `KeelScrollingBody`, `KeelCanvasWidth`, `KeelListRow`, `KeelFactRow`, `FactText`, `KeelNotice`, `KeelStatusLine`, `KeelBadge`, `StatusTone`, `KeelButtonStyle` (`Role`, `Size`), `KeelIconButton` (`Role`, `Size`), `KeelFooterLink`, `WholeLabelButtonStyle`.
- `KeelSplitButton`, `KeelMenuList`, `KeelMenuGroupLabel`, `KeelMenuItem`, `KeelMenuDivider`, `KeelCheckbox`.
- `KeelBadge.Size`, `KeelBadge.Style`, `KeelInsetPanel`, `KeelTable`, `KeelTableHeader`, `KeelCheckList` (`Item`), `KeelQuestionInPlace`, `KeelQuestionPlace`, `KeelFlowLayout`, `KeelPartsText` (`Part`), `View.keelRule(_:color:shown:)`.
- `KeelSwitchLook`, `KeelSwitchButton`, `View.keelFieldChrome(ground:)`, `KeelSelect` (`Size`), `KeelToggleChip`.
- `KeelFormatting` (`Form`).
- `KeelMenu`, `KeelMenuBound`, `KeelMenuFocus`, `KeelMenuRow`, `KeelMenuHead`, `KeelMenuSection`, `KeelMenuSectionLabel`, `KeelMenuFootRow`, `KeelMenuControlRow`, `KeelMenuTile`, `KeelMenuTileRow`, `KeelMenuRowGroup`.
- `KeelStatusIcon`, `KeelStatusMarks`, `KeelStatusIconImages`, `KeelStatusIconFollower`, `KeelStatusIconHolding`, `KeelStatusIconLabel`.
- `KeelPresenceFooter` (`sentence`, `announcement`), `PresenceStage` (`choicesEnabled`, `saysRefusal`).
- `View.keelCanvas(width:)`, `EnvironmentValues.keelTallest`, `EnvironmentValues.keelDrawsWindowControls`, `KeelWindowPage`, `KeelWindowControls`, `KeelPager`, `KeelFooterNote`, `KeelWindowFrame`, `KeelQuestion`, `KeelPageHeading`, `KeelStepBar`, `KeelProgressBar`, `KeelNumberedStep`, `KeelCardGrid`.
- `KeelCodeLines`, `KeelCodeLine`, `KeelDiffLines`, `KeelDiffWords`, `KeelOutputLines`, `KeelOutputEntry`, `KeelWideLines`.
- `GlyphPart` (`fill`, `stroke`), `GlyphDrawing`, `KeelGlyph` (`drawing`, `drawing(size:)`, `large`; `fingerprint`, Lucide's, the one drawing on a 24 point grid; `heart`, `checkSquare`, `flame`, `scale`, `pill`, `bandage`, `calendarDot`, `cup`, `trendUp` and `trendDown`, Keel's own, stroked 1 point wide on the 16 point grid (the calendar's dot filled) with no 20 point drawing), `GlyphView`.

## Availability

- Nothing newer than macOS 15: glass draws no system material of its own (record 0009). `Mutex` (`Synchronization`), `onGeometryChange`, `Spring` and `NSScreen.displayLink(target:selector:)` are the newest APIs used.

## Test expectations

- `Tests/KeelDesignTests/`. Everything that registers a design or draws under the one in force sits in the `.serialized` suite `DesignInForce` and leaves the default in force; pure tests sit outside it.
- `Registration` proves a registration changes the next render (pixels through `KeelSnapshots`), refusals, reloads that keep the last good resolution, and the one-appearance rule; `LiveReload` proves, in a debug build, that a file saved by rename, twice, and a file written in place each redraw through the watcher.
- `Typography` checks the bundled files are the default text face's four weights and each weight finds them, the nearest upright face of a family every Mac has, the platform names and the fallback; `TextAndLayout`, `Tooltip`, `Glyphs` and `PathData` cover the primitives, porting the origin's glyph cases.
- `Brand` draws the mark's two tones with no tile, under the default and an override, and measures the wordmark's two faces and the lockup's line; `Theme` covers the appearance preference, the AppKit face, each line height's box, every text role's 4.5 to 1 on its surfaces in all four appearances, the tooltip's shadow, and that no source but `Typography.swift` names a face.
- `GlassRules` covers every surface, setting and material, Increase Contrast's thicker tint, and the switch's colours; `ComponentColours` keeps every button state and tone at 4.5 to 1 in all four appearances;
  `ButtonPartColours` and `ButtonPartMeasures` cover the added roles, sizes, glyphs, icon roles, the split button and the menu's parts; `IconButtonWords` the icon button's tooltip, label and hint (SwiftUI builds no accessibility tree outside an ordered window, so the words are read from the view's values).
  `PanelPartColours` and `PanelPartMeasures` cover the badge's sizes and styles, the measured notice, the table, its header, the check list, each place a question is asked, the flow layout's rows and the line of parts' colours and faces.
  `FormControlColours` and `FormControlMeasures` cover the switch's track and knob (32 by 18 at the default tokens), its toggle trait, the field's chrome, and the chip's colours and square.
  `FormattingForms` pins a now, a locale, a time zone and a calendar and checks every form, the time of day written alike in five regions, which days are named, and byte counts.
  `AccessibilitySources` scans these sources for the rules of `spec/design/accessibility.md` a scan can hold: every plain button with a label of its own takes `.wholeLabel`, and no part shows the system's tooltip.
  `ComponentMeasures` proves heights are lines plus space steps, and a glyph beside words as tall as their line, under the default and a changed design; `GlassDrawn` reads back the panel's tint over the backdrop, its tint alone to the corner as an app lays it, the contrast tint, and each solid fallback.
- `MotionTests` ports the approved motion's cases: the tokens and their fallbacks, an arrival's offset, the loader's angle, the switch's two edges on `ManualTicker` (stretch, overshoot, settling by 0.45 s, a new choice mid-flight, placement without motion),
  segments as wide selected as not, the thumb following the chosen frame, and `MotionSources`, which refuses a spring, a curve or an animation that names no token in any source but `Motion.swift`.
- `MenuKeyboard` covers the arrow keys' steps, the bound on every screen and the focus ending on the panel's key changes (a stand-in object, no window).
  `MenuLayout` proves the menu stops at its bound with its head and foot whole and one scrolling region, grows to rows that arrive after it was laid out, and that every menu part is its lines plus space steps under the default and a changed design.
  `RowButtons` proves the whole-label style draws as the plain one and that every plain button with a label of its own in the sources takes it.
- `StatusIconImages` covers one template size in every state, 1x and 2x bitmaps made once, the drawing centred with the badge leaving it be, the flow's segment over the dimmed drawing, and the frame clock.
  `StatusIconFollowing` drives the follower through a stand-in ticker: flow only while running, phase kept across new marks, one publication per frame, Reduce Motion's still frame, the label's frame.
- `PresenceFooterRules` covers each stage's sentence, tone, announcement and choices; `DesignInForce/PresenceFooterDrawn` draws every stage in both appearances with no window.
- `LongContent` proves a page stops at its bound (800 and 480) with its footer in the image's last points, is as tall as its content below it, is drawn whole with no bound, and that the canvas reports content wider than it;
  a question stops at its bound and a short one stays small. `WindowPartMeasures` proves the window parts' heights are lines plus space steps under the default and a changed design, the card grid's one height, and the bars' fills.
- `CodeAndOutput` proves a line's indent, the numbers' column, that code wraps inside its room while output keeps its box's width, how each diff row is drawn and said, that output is drawn inert and an error line said in the app's words, and the changed and error lines' fills.
- `DesignInForce/Snapshots` draws every sheet in light and dark with no window, and the menu panel as glass, as an app lays it (its tint alone), with Reduce Transparency, with Increase Contrast and with glass off; `make snapshots` writes them to a temporary folder for review.

## Gotchas

- `Faces` caches the face a spec finds by PostScript name, never the `CTFont`: CoreText fonts are not `Sendable`, and `Layout` methods are not on the main actor.
- The default text face's four files (Inter 4.1's static TrueType faces, each under the 512 KB file cap; the OpenType and variable files are over it) are a `.copy("Fonts")` resource, registered for the process by `BundledFaces` at the first face lookup. A family the app or the Mac already registered is found as it is.
- `keelType` and `GreedyText` add the line box over the face's own line (ascent and descent rounded), so text lines up with the canvas's CSS boxes.
- The tooltip card's `shadow.tooltip` is an `OuterShadow`, whose mask a layer's offscreen render leaves out; its test reads it through `ImageRenderer`, and `make snapshots` images show the card without it.
- A hosting view outside a window builds no accessibility tree, so the lockup's one header is not read back by a test.
- The system's settings cannot be set from SwiftUI, so tests force them through the internal `keelGlassOverrides` and `keelMotionOverrides` (Reduce Motion, and `still` for a loader); `keelDesign()` reads the glass overrides' Increase Contrast too.
- The host's material is the system's menu bar panel, which offscreen drawing has not; the backdrop stands in for it (section 7.4). A consumer that strips that material sees the tint over nothing, flat and opaque.
- Every animation names a token through `KeelMotion`; a line with `.animation(`, `.transition(` or `.contentTransition(` outside `Motion.swift` must say `KeelMotion`, or use a `keel…` modifier instead (`MotionSources`).
- Opacity-only modifiers (`keelShown`, `keelPressed`) animate through `animation(_:body:)`, so colours that flip at the same moment (the appearance) change at once.
- The status icon's measures are `KeelStatusIcon`'s arguments, defaulting to the first consumer's, since the configuration has no menu bar keys; its ticker is the app's, so the package starts no display link.
- A `View`'s static members are main-actor isolated; a rule a test calls off the main actor, such as `KeelPresenceFooter.sentence`, is `nonisolated`, or the test traps at run time.
- Modifiers on an `EmptyView` vanish, so a slot an app may leave empty is wrapped before a layout counts it (`KeelTitleBar`).

## When to update this file

- A public symbol is added or changed, a token gains a reader, a motion token gains a use, or a macOS 26 path arrives (list it under Availability with its fallback and test).
