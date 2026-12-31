# Changelog

Every change a consumer sees, newest first, one section per release tag (`AGENTS.md` §9). Each
section lists `### Added`, `### Changed`, `### Breaking` and `### Fixed`; every Breaking entry says what a
consumer changes, and `make check` refuses a public API break that neither Unreleased nor the section of the
release being prepared has a Breaking entry for.
While Keel is 0.x, a Breaking entry comes with a new minor version (`README.md`, Versioning).

## Unreleased

## 0.4.0 - 2026-12-31

### Added

- Hue families (`spec/design/README.md` sections 5 and 7.2): `DataHue` gains `blue`, `indigo`, `fuchsia`, `cyan`
  and `green`, so with `sky`, `violet`, `pink`, `teal` and `lime` there are ten, each the same family in light and
  dark. The default `data.hue-order` lists the ten in hue order: sky, blue, indigo, violet, pink, fuchsia, teal, cyan,
  green, lime.
- Solid steps: the new `data.step-levels` (16, 28, 48, 60, 68 and 84 percent by default) and, derived from it, each
  hue's six steps `data.step.<hue>`, the hue laid over `color.surface` of the same appearance, never a tint, so a
  step is opaque on an opaque surface and follows an overridden hue, surface or level list. `DataStep` (`s16`, `s28`,
  `s48`, `s60`, `s68`, `s84`, `full`) names them and `DataTokens.step(_:_:)` reads one; `full` is the hue itself.
- `data.over` and `DataTokens.over`: the fill of the part of a value past its limit, apart from the hues and from
  `color.warn`, which is a text tone. Light `#da760c`; dark an alias of `color.warn`.
- The fixtures `default-steps.json` (every family's steps in light and dark) and `steps.json` (how steps follow an
  override). The format version stays 1: an older Keel reads a file with the new keys and warns `unknown_key` for
  each.

### Changed

- `default.json` takes the design canvas's chart palette for the ten families. Violet moves off the accent (light
  `#7c3aed` to `#9671cf`, dark `#a78bfa` to `#936bb8`); dark sky `#38bdf8` to `#29addb`; dark pink `#f472b6` to
  `#db2777`; teal light `#0f766e` to `#0d9488` and dark `#2dd4bf` to `#14b8a6`. Sky light, pink light and lime are
  unchanged. Every family keeps 3:1 against `color.surface` and against `data.empty`, the empty track it may sit
  on, at full strength. Every chart that draws one of these hues, and every heat ramp of one, draws the new colour.
  The expected values of `default-only.json`, `merge-rules.json`, `diagnostics.json` and `accent-and-radius.json`
  change with violet.
- `DataHue.allCases` lists the ten families in hue order, then `amber`, `orange` and `slate`, in place of the earlier
  order (violet, sky, amber, pink, teal, orange, lime, slate).

### Breaking

- `DataHue` gains five cases, and `amber`, `orange` and `slate` are deprecated. They still read from a file,
  resolve and draw with the values they had, with their heat ramps and steps, but are no hue family and are left out
  of the default `data.hue-order`, so a consumer that picks hues from it no longer gets them.
  **What a consumer changes:** exhaustive switches over `DataHue` need the five new cases, or a `default`. Code that
  names `.amber`, `.orange` or `.slate` gets a deprecation warning, an error under warnings as errors: pick a family
  instead, such as mapping its own colour names onto the ten families, or reach an earlier hue through
  `DataHue(rawValue:)` where a stored name must keep reading. A consumer that compares rendered colours or heat ramps
  of violet, sky, pink or teal against the default updates its expectations to the values above, and one that relied
  on violet matching the accent uses `color.accent`. A consumer that iterates `allCases` gets the new order and five
  more hues. An override file written for 0.3 still validates and resolves the values it sets as before.

## 0.3.1 - 2026-12-28

### Fixed

- `KeelGroupedBarChart`: an open bucket keeps each series' own colour under a hatch of the surface colour or the ink,
  in place of each series two ramp steps lighter, which is another series' colour when the series are steps of one
  hue. `KeelGoalBar` and `KeelGoalRing`: past an "at most" limit the track or ring spans what is used, filling in the
  hue up to a cut at the limit's tick and in `warn` past it, so going over shows by shape in every hue, also where
  `warn` is close to the hue (orange in dark). No public symbol changed.

## 0.3.0 - 2026-12-28

### Added

- `KeelGlyph` gains glyphs for everyday subjects, each named for its shape: `droplet`, `crescent` and `smile`,
  Wonder's `drop`, `theme-dark` and `emoji` icons, filled on the 16 point grid; and `heart`, `checkSquare`, `flame`,
  `scale`, `pill`, `bandage`, `calendarDot` and `cup`, drawn by Keel on the same grid, stroked 1 point wide with round
  caps and joins (the calendar's dot filled), with no 20 point drawing. `THIRD_PARTY_NOTICES.md` names the ones Keel
  draws, which Wonder's notice doesn't cover.
- `KeelGlyph.trendUp` and `KeelGlyph.trendDown`: a line rising or falling to the right into an arrowhead, Keel's own,
  stroked like the glyphs above.
- `KeelCharts`, a new Darwin product (decision record 0011, `spec/design/README.md` section 18): a tracked value's
  charts on Swift Charts, every colour, type and measure from the resolved design and every word from the app.
  `KeelChartBucket` (a value or nil, open, marked), `KeelChartGoal` (`atLeast`, `atMost`, `band`), `KeelChartTick` and
  `KeelChartWords` (title, the one summary sentence, axis names, the words for no entry and so far) are its values.
  `KeelGoalBar` and `KeelGoalRing` (`KeelGoalKind`) fill toward a goal with an optional pace tick, an "at most" fill
  turning `warn` only past its limit; `KeelBarChart` draws bars from zero with gap slots, zero stubs, open and marked
  buckets, goal lines and bands; `KeelLineChart` (`KeelLineGaps`, `KeelLineStyle`) joins values or draws the app's trend
  over raw values, broken, marked or dotted at gaps, and spark lines; `KeelCalendarGrid` (`KeelCalendarCell`,
  `KeelCalendarColumnLabel`) tells done, skipped, paused, not done, no entry, not due and an open day apart by shape;
  `KeelMetricTile` (`KeelMetricState`, `KeelMetricDelta`, `KeelMetricSize`) and `KeelChartLegend`
  (`KeelChartLegendItem`, `KeelChartSwatch`). `KeelStackedBarChart` (`KeelChartCategory`, `KeelStackedBucket`)
  stacks a bucket's parts by category, each a hue or a step of one, with the app's totals above; `KeelRangeChart`
  (`KeelRangeBucket`) draws a span a bucket on an axis that runs down, and `KeelDotStrip` values along a strip with
  their usual window; `KeelWeekStrip` (`KeelWeekRow`) is a week of several trackers and `KeelDayRow` one tracker's
  week as circles, with `KeelCalendarCell.State.ahead` for a day still to come; `KeelStreakBadge`, `KeelStreakTile`
  and `KeelStreakRuns` (`KeelStreakRun`) show a streak, its current and best run and every run kept after a miss;
  `KeelBarRows` (`KeelBarRow`, `KeelBarRowLayout`) sets values side by side on one scale; `KeelConsistencyTile` shows
  a score with its change and spark line. `KeelGroupedBarChart` (`KeelGroupedBucket`) sets a bar a series side by
  side in each bucket with the app's words under each label; `KeelCountCircles` writes a count a bucket in a circle, a
  zero as a ring; `KeelSegmentMeter` fills a row of segments to a value on a short scale; `KeelDotRows` (`KeelDotRow`)
  sets one value a row as a dot on a shared axis, such as a time of day, with the app's words after it;
  `KeelBarLineChart` (`KeelChartOverlay`, `KeelLineDots`) draws pale bars under a line, an average on the bars' axis or
  another series on its own. A gap is never drawn or said as a zero. Each chart is one VoiceOver element
  read by the app's title and summary, with an accessibility chart descriptor for Audio Graphs, and animates through
  `keelAnimates(_:value:)`, so Reduce Motion takes its fade.

### Breaking

- `KeelGlyph` gains `droplet`, `crescent`, `smile`, `heart`, `checkSquare`, `flame`, `scale`, `pill`, `bandage`,
  `calendarDot`, `cup`, `trendUp` and `trendDown`.
  **What a consumer changes:** exhaustive switches over `KeelGlyph` need the new cases, or a `default`; a consumer
  that only names cases, reads a glyph from its raw value or iterates `allCases` changes no code. Its results change:
  `KeelGlyph(rawValue:)` now returns a glyph for each of these thirteen names where it returned nil, so a file that
  names one draws it in place of the consumer's fallback, and `allCases` holds thirteen more glyphs, so a picker
  built from it offers them. A consumer that wants its fallback for one of these names checks the name before
  `KeelGlyph(rawValue:)`.

## 0.2.0 - 2026-12-25

### Added

- Motion as design data (`spec/design/README.md` section 7.5, decision record 0009). The configuration's new
  `motion` group holds five tokens' springs (`select-front`, `select-back`, `state`, `reveal-in`, `reveal-out`,
  `list`, each a `duration` and a `bounce`), a pressed button's look (`pressed-opacity`, `press-release`), the
  Reduce Motion fades (`fade`, `fade-out`), the tooltip's fades (`tooltip-in`, `tooltip-out`), how far an arriving
  view travels (`rise`, `drop`) and a loader's turn (`spin-period`), with two new token types, fraction and
  duration. The format version stays 1: an older Keel reads a file with `motion` and warns `unknown_key`.
  `DesignTokens.motion` (`MotionTokens`) and `DesignSpring` read them.
- `KeelMotionToken` (select, state, reveal, list, press) and the view modifiers `keelAnimates(_:value:)`,
  `keelTransition(_:from:)`, `keelShown(_:_:)`, `keelCrossfade(_:)`, `keelPage(_:)`, `keelNumber(_:)`,
  `keelPressed(_:)`, `keelSpinning()` and `keelStill()`, each with its Reduce Motion fallback.
- `KeelSegmentedSwitch`'s selected segment travels to a new choice on two springs, one for each edge, carrying
  its velocity when a choice comes mid-flight, and fades instead under Reduce Motion; each segment is as wide
  selected as not, and its word's ink and weight crossfade. `KeelButtonStyle` and `KeelIconButton` dim at once
  on press and ease back on release. The tooltip card fades in and, quicker, out.
- The default's Increase Contrast values for the menu panel: `glass.menu-panel.fill` at 0.85 opacity and
  `glass.menu-panel.border` at `color.control-edge`, in `light-contrast` and `dark-contrast`.
- Design configuration keys, all additive within format version 1 (`spec/design/README.md` sections 2 and 7):
  `type.line-height.*` (display 1.2, tight 1.25, heading 1.4, standard 1.45, normal 1.5, relaxed 1.6, notice 1.67,
  code 2), `type.tracking.*` (display -0.6, title -0.5, wordmark -0.3) with the new tracking token type, the one
  number that may be negative, `color.paper-border` and `color.paper-ink` for words an app quotes and does not check,
  `shadow.tooltip` (0 1 3 at black 10 percent), and the `brand` group: `mark` and `wordmark` alias `color.ink`,
  `mark-back` is the ink at 40 percent, `wordmark-rest` aliases `color.muted`. No existing value changed. A file
  written for this version and read by an earlier Keel gets `unknown_key` warnings for these keys and keeps the rest.
- `KeelDesignConfig`: `TypeTokens.lineHeight` (`LineHeights`), `TypeTokens.tracking` (`LetterSpacing`),
  `ColorRoles.paperBorder` and `paperInk`, `Shadows.tooltip`, `DesignTokens.brand` (`BrandColors`).
- `KeelDesign`: `AppearancePreference` (system, light, dark) with the colour scheme and the AppKit appearance an
  app sets for each; `DesignTokens.nsFont(_:weight:)`, the AppKit face of a role; `KeelMark`, an app's two
  drawings in the brand's two tones; `KeelWordmark`, two parts in the bold and regular weights as one word;
  `KeelLockup`, the mark and the wordmark on one line, read as one header.
- `KeelDesign` buttons: `KeelButtonStyle.Role.secondaryDestructive` (a deletion offered beside other choices, its words
  in the danger role on the secondary frame) and `.link` (unframed and underlined at the small radius);
  `KeelButtonStyle.Size.compact` (caption words, `space.8` across and `space.4` down); a leading glyph in the words'
  colour through `KeelButtonStyle(_:size:glyph:glyphSize:)` and `.keel(_:size:glyph:glyphSize:)`.
  `KeelIconButton(_:label:role:size:help:hint:action:)` with `KeelIconButton.Role` (standard, emphasized, destructive)
  and `KeelIconButton.Size` (regular, compact): a tooltip from the app's help and a hint after the label. The existing
  initialisers and looks are unchanged.
- `KeelSplitButton`, a primary button with a menu under its chevron, and the menu's parts: `KeelMenuList`,
  `KeelMenuGroupLabel`, `KeelMenuItem`, `KeelMenuDivider` and `KeelCheckbox` (`spec/design/README.md` section 13).
- `KeelGlyph.fingerprint`, Lucide's fingerprint (ISC, its notice in `THIRD_PARTY_NOTICES.md`), stroked 2 on a 24 point
  grid.
- `KeelDesign` badges and notices: `KeelBadge(_:tone:glyph:dot:size:style:)` with `KeelBadge.Size` (regular,
  compact) and `KeelBadge.Style` (filled, outlined, remark), a dot in place of a glyph; `KeelNotice(_:tone:glyph:lineHeight:)`
  sets its words in the app's line height, its 16 point glyph centred on them. The first forms are unchanged.
- `KeelInsetPanel`, `KeelTable` and `KeelTableHeader`, `KeelCheckList`, `KeelQuestionInPlace` with `KeelQuestionPlace`
  (panel, menu, table, window), the `KeelFlowLayout` layout, `KeelPartsText` (a line of words, toned and accented words
  and quoted data) and the public `keelRule(_:color:shown:)` (`spec/design/README.md` section 13).
- `KeelDesign` form controls: `KeelSwitchLook` and `KeelSwitchButton`, a switch the app decides; `keelFieldChrome(ground:)`
  for text, secure and time fields; `KeelSelect` (regular, small); and `KeelToggleChip`, such as a day of a week
  (`spec/design/README.md` section 13.6).
- `KeelDesign`'s `KeelFormatting`: an instant in the system's words in six forms (`KeelFormatting.Form`) for the now,
  locale, time zone and calendar the app gives, RFC 3339 timestamps read with or without fractions, and byte counts
  (`spec/design/README.md` section 13.7).
- `spec/design/accessibility.md`: the accessibility rules every part keeps and the tests that hold them, with scans of
  `KeelDesign`'s sources that refuse a plain button with a label of its own that does not take `.wholeLabel`, and any
  system tooltip.
- `KeelDesign` draws the menu opened from the menu bar icon (`spec/design/README.md` section 14): `KeelMenu`
  lays out its head, its sections and its foot rows at the app's width, no taller than the bound
  `KeelMenuBound.tallest(screens:bound:margin:)` gives, the sections alone scrolling past it, and reports the
  height it needs at any height offered, so the menu bar's panel grows to rows that arrive later. The arrow keys
  move between the rows the app names, Return presses the focused one, and the keyboard's place ends each time
  the panel becomes or resigns key; `KeelMenuFocus` hands it to the rows. Its parts: `KeelMenuRow` (the whole
  row the button, filled under the keyboard and optionally the pointer, with an optional shortcut),
  `KeelMenuHead`, `KeelMenuSection`, `KeelMenuSectionLabel`, `KeelMenuFootRow`, `KeelMenuControlRow`,
  `KeelMenuTile`, `KeelMenuTileRow` and `KeelMenuRowGroup` (a row with its own button and the question it asks
  under it). `keelRule(_:color:shown:)` is public: the hairline the window chrome, the panels and the menu share.
- `make snapshots` also draws the menu with room for its rows, at its bound, with Reduce Transparency and with
  Increase Contrast.
- `KeelDesign` draws the menu bar icon from an app's own `GlyphDrawing` (`spec/design/README.md` section 15):
  `KeelStatusIcon` (its side, badge, dim, segment, loop, frame rate, still phase and densities),
  `KeelStatusMarks` (running, needs you), `KeelStatusIconImages` (one template image of one size per state, made
  once, with a bitmap at each density, and one loop of flowing frames), `KeelStatusIconFollower` (the image the
  label draws, published only when it changes, turned by the app's ticker through `flowing` and `turn(at:)`, still
  under Reduce Motion, with the app's words put on the status item's button), `KeelStatusIconHolding` and
  `KeelStatusIconLabel`. `make snapshots` draws the icon in each state.
- `KeelMacEdge.MenuBarPanel` opens, closes and toggles the panel a window-style menu bar extra presents, the way
  the menu bar does, so the icon's next click still opens or closes it: from macOS 27 through the status item's
  session, before it by closing the panel and turning the status item's button off, or pressing the button once.
  An open is retried a tenth of a second apart until the panel shows, 20 steps by default, and reports whether it
  showed. `close(afterBringingForward:)` closes the panel only after the window a menu row opened came forward. A
  `HotKeyFollower` whose press calls `MenuBarPanel.toggle()` is the menu's global shortcut.
- `KeelMacEdge` window management for a menu bar app (`spec/windows/README.md`, record 0010). `WindowFollower`
  opens one window per `WindowSurface` and draws each `WindowSnapshot`'s `WindowView` in it through one root view,
  so content arrives on its own motion; a window shows while a snapshot holds its view and closes only when one
  names it closed, and its close button sends the view's close. Every frame is as tall as its content, no taller
  than the app's `WindowBounds` or the screen less its margin, centred a quarter above the middle when new,
  cascaded from an open window it would cover, on the screen of the window the press was in
  (`ActionOrigin.window(of:now:)`), refitted at the next turn when the content's size changes, and resized on the
  system's animation only for an open window on the screen without Reduce Motion. A raised window activates the
  app ahead of the one in front and is made key again once the activation completes; the window a system dialog
  is for floats above other apps until `WindowFront.answered()`; a window that closes with the keyboard hands it
  to the next.
- `KeelMacEdge` gains a menu bar app's shell plumbing. Launch: `LaunchEvent.launchedAtLogin(_:)` reads
  `keyAELaunchedAsLogInItem` from the launch's Apple event, `isAccessory(_:)` reads `LSUIElement`,
  `runCommandInstead(_:_:)` ends the process with a command's exit code before the app starts, and
  `menuBarInsertion(_:)` gives `MenuBarExtra(isInserted:)` a binding the app's state decides;
  `AppLaunchDelegate` reports the launch and hands on each URL the app is asked to open.
  `ProcessSignals.ignoreBrokenPipe()`. `AppClock`, the interface's one `now()`, pinned by snapshots, with
  `onSystemDay(_:relativeTo:calendar:systemNow:)` for the system's relative formatters. `SettingsPane` (Full
  Disk Access, Notifications), `Pasteboard.copy(_:to:)`, and `FolderPanel` (the nearest existing folder with
  the home folder injected, a sheet only on a showing window that is no panel and holds none).
- `PresenceStep.confirm(reason:timeout:allowsPassword:evaluator:)`: biometry first, then the account
  password only when biometry falls back to it and the app allows it, within one bound;
  `SystemPresenceEvaluator` shows LocalAuthentication's dialog and invalidates it when its time passes.
- The helper panel a person drags the app from into a System Settings list: `AppBundleDrag` (the outer app
  bundle), `HelperPanelPlacement` (beside another app's window, following it until the person moves the
  panel), `HelperPanelFollower`, `FloatingHelperPanel` (borderless, non-activating, never key) and
  `FileDragSource`.
- `KeelSnapshots`: `OffscreenRenderer.host(_:size:appearance:)`, `settle(_:)` and `draw(_:)`, and
  `render(_:size:appearance:turnRunLoop:)` beside `render(_:size:appearance:)`, which can let the main run loop take one turn without waiting so
  state set from the views' geometry reaches them. `Snapshot.init(_:)` reads any `CGImage` back in sRGB.
  `Backdrop(around:margin:blur:saturation:shadow:)` leaves room round a surface and casts its `SurfaceShadow`,
  which `BackdropStage` draws under the content, laid out inside the margin. `MotionTiming` gives a motion's
  frame times at 60 a second and a spring's or a curve's progress at each; `MotionClip` writes a motion's
  frames in order. `LiveFrameRecorder` draws a view as its motion runs, slowed and on an injected clock and
  run-loop turn, lays the drawings at the clip's rate, steps a window's animated resize (`resizing(from:to:
  progress:)`) and lays each drawing on one canvas. `SnapshotIndex` writes the images' `index.json`, names the
  run's folder from the environment and picks the images a run draws by prefix.
- `KeelPresenceFooter` and `PresenceStage`: a decision page's footer while a Touch ID or password
  confirmation is part of it. Its one sentence is the refusal's or the failure's in the danger tone, the
  app's waiting line in the warning tone while the dialog is up, nothing while the decision is sent, and the
  app's ready line otherwise; the page's choices are off while the dialog is up or the decision is sent,
  with a spinner while it is sent; a screen reader is told the waiting line once each time the dialog comes
  up. `saysRefusal` lets a page leave out a notice the footer already says. `make snapshots` draws every
  stage.
- `KeelDesign` windows and long content (`spec/design/README.md` section 16): `keelCanvas(width:)` lays a surface
  out at its width and no taller than `keelTallest`, the bound an app puts in each window's environment;
  `KeelWindowPage` stacks a title bar, the body as the one scroll, a question asked in place and the footer, which
  stay in view, and gives Escape to the app's close. Title bar parts: `KeelWindowControls` (drawn as three dots
  with `keelDrawsWindowControls`, for snapshots) and `KeelPager`. `KeelFooterNote`, the footer's greedy sentence.
  `KeelWindowFrame` for offscreen images. `KeelQuestion`, the small window that asks one thing. `KeelPageHeading`.
  Steps: `KeelStepBar`, `KeelProgressBar`, `KeelNumberedStep` and the `KeelCardGrid` layout.
- `KeelDesign` code, diffs and output (`spec/design/README.md` section 17), every line made inert with `InertText`:
  `KeelCodeLines` numbers each `KeelCodeLine` and wraps a long one under its own start; `KeelDiffLines` draws a
  `LineDiff`'s hunks, each changed line on its fill after its mark and said in the app's `KeelDiffWords`;
  `KeelOutputLines` draws captured output (`KeelOutputEntry`), an error line on the danger fill and said after the
  app's label, scrolling across inside its box (`KeelWideLines`). `KeelDesign` now depends on `KeelText`.

### Changed

- The tooltip card draws over `shadow.tooltip`.

### Breaking

- `keelGlass(.menuPanel)` no longer draws a material of its own. In an app it lays `glass.menu-panel.fill` over the
  material of the system's menu bar panel that holds it, which draws the panel's corner, edge and shadow; over a
  backdrop set with `keelGlassBackdrop(_:size:)` it draws its corner, border, light and shadow as before. **What a
  consumer changes:** leave the material of the window a menu bar extra opens in place, and remove any code that
  clears that window or hides or masks its visual effect views; with it gone the panel shows its tint over nothing,
  flat and opaque.
- Increase Contrast no longer draws the menu panel solid: it stays glass with its contrast appearance's tint and
  border. The segmented switch in it is still solid. Reduce Transparency still draws both solid. **What a consumer
  changes:** nothing, unless its tests expected the solid panel under Increase Contrast; an app whose design file
  sets `glass.menu-panel.fill` per appearance and wants its own contrast tint sets `light-contrast` and
  `dark-contrast` members too.
- Nothing in `KeelDesign` uses an API newer than macOS 15: the macOS 26 glass effect and its behind-window
  fallback are gone with the material. No public symbol changes. **What a consumer changes:** nothing in its
  code. A glass surface drawn anywhere but inside the window a menu bar extra opens now has no material under
  its tint on any macOS: give that window a material of its own, or leave the surface out of the design file's
  `glass.surfaces` so it draws solid.
- `KeelButtonStyle.Role` gains `secondaryDestructive` and `link`, `KeelButtonStyle.Size` gains `compact`, and
  `KeelGlyph` gains `fingerprint`. A consumer that switches over one of these enums without a `default` adds the new
  cases, or a `default`; one that only names cases or iterates `allCases` changes nothing.

### Fixed

- `OffscreenRenderer.render(_:size:appearance:)` draws the rows of a table or list SwiftUI hosts: with no window
  a table makes no rows and has no layer, so the image showed it empty. Every table now makes its rows and gets
  layers before the image is drawn; no other view draws differently.

## 0.1.2 - 2026-12-22

### Added

- `KeelDesign` components, each drawn only from the design configuration's values. Window chrome, always
  solid: `KeelTitleBar` (the title centred between two slots), `KeelSidebar`, `KeelFooter`, `KeelPanel`,
  `KeelSheet`, `KeelScrollingBody` and the `KeelCanvasWidth` layout. Rows: `KeelListRow`, `KeelFactRow` (with
  `FactText` for words or a quoted value), `KeelNotice` (a neutral notice is the quiet note) and `KeelStatusLine`.
  Buttons: `KeelButtonStyle` with its `Role` (primary, secondary, quiet, destructive) and `Size` (regular, the
  small pill), `KeelIconButton`, `KeelFooterLink` and `WholeLabelButtonStyle` (`.wholeLabel`); every state keeps
  its words at 4.5 to 1. `KeelBadge` and `StatusTone`. `keelGlass(_:)` draws the menu panel or its switch by the
  glass rule (`spec/design/README.md` section 7.4): the macOS 26 material with the configured tint, border and top
  light, the behind-window material under the same on macOS 15, and the solid values when the design does not
  list the surface or Reduce Transparency or Increase Contrast is on. `KeelSegmentedSwitch` is the menu's switch
  inside the panel and solid in the colour roles in a window. `keelGlassBackdrop(_:size:)` puts a blurred desktop
  behind glass for offscreen images.
- `make snapshots` also draws every component in light and dark, and the menu panel as glass, with the macOS 15
  path forced, with Reduce Transparency, with Increase Contrast and with glass off.

### Fixed

- `tooling/repo/merge-pr.sh` authors the merge commit with the repository's `git config --local user.email`
  (`gh pr merge --author-email`), so it carries the same identity as every commit made in the repository
  instead of the address GitHub picks for the account. It refuses, before asking GitHub anything, when
  the repository's own config names no `user.email`; a global address is never used.
- `tooling/repo/hooks/pre-commit` runs `make check` without git's variables for the commit in progress
  (`GIT_DIR`, `GIT_INDEX_FILE` and the rest of `git rev-parse --local-env-vars`), which every tool
  `make check` started inherited. SwiftPM, which keeps git clones of its own under `.build`, then acted on
  the repository being committed: in a fresh worktree a resolve failed with `unable to read tree`, and under
  `git commit -a` or `git commit <path>` its checkout wrote the dependency's tree into the index being
  committed. git finds the repository again from the work tree, and the checks see what they see by hand.
  A commit whose repository git finds only through `GIT_DIR`, such as one made with `--git-dir`, is refused
  with a message, since `make check` would check another repository. The hook sources the new
  `tooling/lib/hook-env.sh`, which `sync.sh` vendors with it; nothing changes for a consumer.
- `tooling/public/export.sh` writes a symbolic link as a regular file holding what the exported tree holds at
  its target, with the target's mode, instead of leaving it out, so a tree whose sources link to a file
  elsewhere in the repository (an embedded spec file) builds once exported. A link that is absolute, leaves the
  repository, or reaches an excluded path, a folder, a missing file or a loop stops the export with a message
  naming the link; a link the manifest excludes is still left out, and a derived document or the
  overlay's file at a link's path replaces it. `tooling/README.md` describes it, and its adoption steps
  add building the exported tree, which `check.sh` does not do.

## 0.1.1 - 2026-12-18

### Added

- `KeelYAML` (macOS 15, Linux): `YAMLReader(profile:maxDepth:)` reads one document of the strict subset
  in `spec/yaml/README.md`, or a slice of a larger file with spans still counted in the whole file
  (`read(_:in:)`), into a `YAMLNode` tree: `YAMLValue` (null, boolean, integer, number, string, sequence,
  mapping of `YAMLEntry`) with the byte span of every node and key. It throws one `YAMLError`, the first
  problem met, as a `YAMLErrorKind` of the closed set and the bytes it spans; the kind's raw value is
  its name in the corpus. `YAMLProfile` sets the ten switches of a profile file. Passes the whole
  `spec/yaml/` corpus under both profiles.
- `KeelMacEdge` (macOS 15, Darwin only): `HotKey` names a global shortcut by key and modifiers and gives its
  `chord` for the hot key API; `HotKeyFollower` keeps one registration in step with an app's setting through
  `CarbonHotKey` (`RegisterEventHotKey`, exclusive) and reports a refused shortcut once per value.
  `LoginItemKeeper` keeps the app's login item (`MainAppLoginItem`, `SMAppService.mainApp`) in step with a
  setting: only an installed copy touches it, a refused registration is not repeated until the setting changes,
  and an item the person switched off in Login Items is never switched back on. `Placement` judges a copy
  installed in either Applications folder (`InstalledLocations`), in one of the app's `BuildFolder`s, or
  elsewhere, which offers the move; `BundleOrigin.main()` finds where a translocated copy was opened from.
  `moveToApplications(_:system:)` moves such a copy into Applications, never over a newer copy, and answers a
  `MoveOutcome` with `MoveNote`s; `ApplicationsMoveSystem` is the platform's side, and `MoveSystem`,
  `LoginItemService` and `HotKeyRegistering` let tests use stand-ins.
- `KeelWatch` (macOS 15, Darwin only): `Watcher` watches folders over an FSEvents stream it creates
  directly (`FSEventSource`), reads each event through the flag table (`WatchChange(_:)`, `WatchEventFlags`),
  gathers each burst (`Debounce.standard`: 300 ms of quiet, at most 2 s) and calls the app's reconcile with a
  `WatchScope`: below the folders that changed, spelled as the watched paths were given, or everything after
  lost events, a moved watched path or a wake (`woke()`), which also watch the paths again. A check the app
  supplies runs every `checkInterval` (30 s) and what it finds is reconciled as an event's change is; a stream
  that could not start (`streamFailure`, `WatchError`) is started again at each check, and everything is
  reconciled once it runs. `FileStamp` reads a file's identity, size and change times with `lstat` for such
  a check. `WatchEventSource`, `WatchStream`, `WatchScheduler` and `WatchTimer` let a test drive the watcher
  with stand-ins; `DispatchWatchScheduler` is the default.
- `make test-macos` runs the opt-in `MacOS…` suites with `KEEL_MACOS_TESTS=1`.
- `KeelDesign` (macOS 15): `KeelDesign.register(configuration:)` puts an app's design configuration, a file or a
  `DesignConfiguration`, in force over Keel's default and returns its diagnostics, logged in the `design`
  category; in a debug build a registered file and its folder are watched and each saved change redraws, a
  refused one keeping the last good design. `KeelDesign.resolved` is observable. `keelDesign()` hands every view the
  `keelTokens` of its appearance, from the colour scheme and Increase Contrast, and fixes the scheme for a
  design with one appearance. `Color(_:)` draws a `DesignColor`. Type: the default text face, Inter (SIL OFL
  1.1, in `THIRD_PARTY_NOTICES.md`), bundled and registered for the process at the first face lookup;
  `TypeRole`, `TypeWeight`, `DesignTokens.font(_:weight:)` (the first installed family of the role's face at the
  nearest weight, or the system face) and `keelType(_:weight:lineHeight:)` with the design's line boxes. Text
  and layout: `GreedyText`, `SharedLine`, `WholePoints`, and `keelTooltip(_:)` with `keelTooltipHost()`, a
  tooltip card kept inside its window. Glyphs: `GlyphPart`, `GlyphDrawing`, `GlyphView` and `KeelGlyph`, a
  generic set of 37 icons on 16 and 20 point grids (Wonder Icons, MIT, in `THIRD_PARTY_NOTICES.md`).
- `KeelSnapshots` (macOS 15, test support): `OffscreenRenderer.render(_:size:appearance:)` draws a SwiftUI
  view in light or dark with no window into an sRGB `Snapshot` (`png`, `pixel(x:y:)`, `distinctColors`),
  and `windowCount()` shows none was opened; `Backdrop` and `BackdropStage` put a fixed desktop, blurred and
  saturated as given, behind glass.
- `make snapshots` draws every design primitive and the glyph set in light and dark into a new temporary
  folder, with an `index.json`, for review.
- `KeelSettings` (macOS 15, Linux): `SettingsCatalogue` reads a settings catalogue (`init(json:)`) or the keys
  of several together (`init(description:keys:)`) and refuses one that breaks a rule of the schema or of
  `spec/conventions/README.md` with a `SettingsCatalogueError` naming the key; `SettingsKey` holds each
  member, with `SettingType` (`admits(_:)`, `value(of:)` reading a `YAMLValue` by the key's type) and
  `SettingValue`. `SettingsKey.value(in:set:)` combines a key over scope groups the consumer chooses for
  each rule. `SettingsWriter` changes, adds and removes lines of a settings file read with `KeelYAML` and
  keeps every other byte (`apply(_:to:)` with `SettingsEdit`, refusing with `SettingsEditError`), wraps a
  comment block (`comment(_:indent:)`), and keeps what a failed write's lines held so the next write makes
  only the lines unchanged since (`hold(_:in:)`, `due(_:in:)`). It passes every settings case.
- `spec/conventions/README.md`: how a settings line's value is read by its type, scope groups for the
  combine rules (a group's most specific value stands for it, the default for the broadest group), the
  settings write-back, and the settings cases `fixtures/settings-combine.json`, `fixtures/settings-edits.json`
  and `fixtures/settings-held.json`.
- `KeelMCP` (macOS 15, Linux): `MCPServerConfiguration` holds a server's identity, instructions, handshake and
  stateless protocol revisions and the cache hints of `server/discover`; `MCPServer.handle(line:)` answers one
  JSON-RPC line in both eras (`initialize` with negotiation, `ping`, `server/discover`, calls before
  `initialize`, `resultType` and the identity in a stateless result's `_meta`) and refuses every malformed
  message with a registry fault; `MCPStdio.run` serves newline-delimited JSON-RPC one message at a time, holds
  each line to a limit (`defaultMaximumLineBytes`, 16 MiB) and returns how it ended (`MCPStdio.Outcome`).
- `spec/jsonrpc/`: the transport, message and era rules of an MCP server on standard input and output, the fault
  registry `faults.json` with its schema, and the transcripts every server passes: framing, messages, the
  handshake era and the stateless era.
- `KeelMCP` tools and guidance: `MCPServer.init(_:tools:pageSize:)` serves a registry of `MCPTool`s, each with
  its title, description, input and output schemas, all four `MCPToolAnnotations` and a handler taking an
  `MCPToolCall` and answering an `MCPToolResult`; `tools/list` returns the registry in pages with
  decimal-position cursors, and the stateless era's cache hints; `tools/call` refuses a missing name, an unknown
  tool, arguments that are not an object and arguments failing the input schema (with the pointer) before the
  handler runs, refuses an answer, an error included, that fails the output schema, and mirrors the answer as one
  text block. `MCPToolError` refuses an invalid name or schema, a repeated name, a page size below 1 and an
  answer holding a number that is not finite. `MCPGuidance` checks an orientation and its `MCPGuidanceSection`s
  against their caps when it is made (`MCPGuidanceError`), and `document(sections:)` assembles the orientation,
  the contents with each section's bytes and the sections asked for.
- `spec/jsonrpc/`: the rules of `tools/list`, `tools/call` and the guidance document; the faults
  `answer_invalid`, `arguments_invalid`, `params_member_invalid` and `tool_unknown`; `conformance.json`, the
  tools and guidance of the server under test, with its schema; and the transcripts `tools.json` and
  `guidance.json`.
- Decision record 0008: `KeelMCP` is hand-rolled with no third-party dependency, and the official MCP Swift SDK
  is only a test client, from a separate package.
- `KeelDesignConfig` (macOS 15, Linux): `DesignConfiguration` reads a design configuration file
  (`init(data:)`, `init(contentsOf:)`) and refuses one only for the four refusal codes (`DesignFileError` and its
  `diagnostic`); `keelDefault` is `spec/design/default.json`, compiled in. `DesignResolver.resolve(_:over:)` merges
  an app's file over the default key by key, validates every value, resolves aliases in the four appearances
  (`DesignAppearance`) and returns a `ResolvedDesign` with every `DesignDiagnostic`; an invalid value keeps the
  default's. `ResolvedDesign.tokens(_:)` gives one appearance's `DesignTokens`, typed and named after their key
  paths (`color`, `data`, `type`, `space`, `radius`, `shadow`, `glass`), with `DesignColor` (its canonical `hex`),
  `DesignShadow`, `DataHue` and `GlassSurface`. It passes every case in `spec/design/fixtures/`.
- `tooling/repo/rules/file-over-app.md`: the shared file-over-app rule, a block a repository's `AGENTS.md`
  carries byte for byte, and two verbs of the conventions runner: `rule-text <file> <name>` refuses a file
  whose block differs from the shared text, and `state-register <register> <decisions folder> <patterns
  file> <code pattern>...` checks a state register, its decision records and writers, and the
  `state: <name>` tags on every call the patterns file names. The register is optional:
  `state-register none` declares that a product keeps none, and passes with a note. `tooling/README.md`
  describes both verbs and the invariant test each product writes over the state it keeps.
- `spec/state-register/state-register.schema.json`: the state register, format version 1, with its
  entries (rebuildable, disposable or authoritative, with reasons, alteration, loss, record and writers),
  edits of other programs' files and system registrations, and schema samples.

### Fixed

- `tooling/product.sh check` refuses a number where the product file's schema requires a string, as
  the schema does; it read the number as a string before.

## 0.1.0 - 2026-12-17

### Added

- `KeelJSONSchema` (macOS 15, Linux): `JSON` reads a JSON document (`init(parsing:)`, nesting at most 128
  deep) and is `Codable`; `JSONSchema` checks a schema of the subset in `spec/jsonschema/README.md` once,
  refusing an unknown keyword, a value of the wrong shape, a pattern that does not compile, a `$ref` that
  names nothing or no schema and a reference cycle that never descends (`JSONSchemaError`, with a pointer into the
  schema), and `validate(_:)` throws the first `JSONSchemaFailure`, its JSON pointer and keyword;
  `JSONSchemaBundler` bundles a schema and the definitions it reaches across documents keyed by path into
  one self-contained schema whose `$defs` names never collide.
- `spec/jsonschema/`: the subset, where a failure is reported and in which order, the bundling rules, and
  their corpus: validator cases, refused schemas and bundling cases.
- `KeelText` (macOS 15, Linux): `InertText.escape(_:keeping:)` writes control characters as `\xHH` per byte
  and format, default-ignorable and separator characters as `\u{hhhh}`, keeping the scalars a caller
  names; `InertText.allowsLink(_:schemes:)` follows a link only when its scheme is one given;
  `LineDiff` diffs two versions line by line over `Array.difference(from:)` within a limit
  (`defaultLimit`, 2,000 compared lines), with `hunks(context:)` and their gap rows.
- `KeelFiles` (macOS 15, Linux): `AtomicWriter` writes a file below a root folder so a process
  killed at any moment leaves the old bytes or the new ones, whole: containment by folder identity
  with no symbolic link followed, an expectation (`FileExpectation.absent` or `.holding` exact
  bytes), a flushed temporary file, a rename or, for a creation, a hard link that never replaces, a
  check of the file in place and a folder flush. `read(_:)` reads a target the same way;
  `sweepLeftovers(in:)` removes the temporary files killed writes leave, named with the
  consumer's `temporarySuffix`. `write(_:to:expecting:crash:)` asks a crash hook at each
  `CrashPoint`. `FileLock` takes an exclusive `flock` across processes, waiting or asking once.
  Errors are `FileError`.
- `spec/files/`: the atomic write, the temporary-name rule, the leftover sweep and the lock
  (`README.md`), and the write's crash points (`crash-points.json`).
- `KeelFixtures`, the first package (macOS 15, Linux): `SpecFolder` finds Keel's own spec folder in
  the pinned checkout (`keel()`), the one enclosing a test file (`enclosing()`) or any folder given;
  `Manifest` loads `<area>/fixtures/<group>.json` and refuses a missing manifest, one without cases
  or one with a case lacking a unique `name` and a `covers`; `Case` builds its input bytes from the
  `text`, `json`, `file`, `base` and `generate` forms and is named by its `name` in parameterised
  tests; `Manifest.checkCases` reports every failing case at once; `JSONValue` reads JSON and its RFC
  6901 pointers; `enumMatches` compares a code's string list with a schema's or registry's.
- `spec/conventions/fixtures/inputs.json`: the input cases a fixture loader in any language passes,
  with their stored files.
- Decision record 0007: Swift tests read the corpora from the checkout, and nothing is copied.
- `tooling/`: the scripts a repository vendors with `tooling/sync.sh <version>` into `scripts/keel/`, with a
  `SHA256SUMS` its checks verify: the conventions runner over a per-repository rule file, the git hooks,
  `gh.sh`, `merge-pr.sh`, `size.sh` and the pull request and workflow templates (`tooling/repo/`), and the
  public mirror's export, check and publish (`tooling/public/`). Every value that differs per repository,
  the branch flow included, comes from the repository's product file.
- `spec/update/product.schema.json`: the product file, `<name>.keel.json`, format version 1, with its
  repository and public keys and schema samples.
- `spec/conventions/`: the JSON Schemas a consumer's contracts share, for fixture manifests, diagnostics
  and their code registry, settings catalogue entries, MCP tool surfaces, error registries and crash
  points, each with valid and invalid samples that `make conventions` validates.
- `spec/yaml/`: the strict YAML subset as a contract any reader implements: the rules every profile
  shares, a closed set of error kinds with their spans, ten switches a profile sets, the profiles
  `one-line-with-dates` and `multi-line-with-null`, and a corpus of valid and invalid cases with
  each outcome per profile, with JSON Schemas for profiles and corpus manifests.
