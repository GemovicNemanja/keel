# Accessibility

What every `KeelDesign` part and every app drawn with it keeps for the people who use a screen reader, the keyboard, a pointer that misses by a little, or the system's accessibility settings. Each row names the rule, what it covers, and the test that holds it; an area that adds a part adds the rows its part keeps. A rule a test cannot hold names the walk on a launched app that proves it.

## Rules

| Rule | Covers | Held by |
|---|---|---|
| A plain button whose label is more than a title takes `.wholeLabel`, so the empty space in its label answers a click as its words do. A button with a title alone (`Button("Cancel")`) keeps the platform's plain style. A menu drawn as plain text, which takes no other style, gives its label a whole hit shape with `.contentShape(_:)`. | Every source of `KeelDesign`, and every app's sources when it runs the same scan. | `AccessibilitySources.everyPlainButtonWithALabelOfItsOwnTakesTheWholeLabelStyle`; that `.wholeLabel` draws as `.plain` does, `AccessibilitySources.theWholeLabelStyleDrawsAsThePlainOne`. Where a click lands is the walk on a launched app, since no click reaches a window never ordered front. |
| A control shows its help in Keel's tooltip card (`keelTooltip(_:)`), which stays inside its window, never in the system's (`.help(_:)`), which opens at the pointer and can run past the window's edge. | Every source of `KeelDesign`; an app keeps the system's only where its window hosts no card, and says so beside it. | `AccessibilitySources.noPartShowsASystemTooltip`. |
| A part a screen reader reads as one thing is one element: its words combined, its glyphs hidden or folded into its label, its state a trait (selected, toggle, header) or a value, never a colour alone. | Every part with words. | Each part's own value tests, which read its label, hint and traits from the view's value, since SwiftUI builds no accessibility tree for a view outside an ordered window. |
| A colour that carries meaning comes with words or a glyph; ink keeps 4.5:1 against its fill and its ground in light, dark and Increase Contrast. | Every coloured part. | `ComponentColours`, and the colour suite beside each part that adds a colour. |
| Under Reduce Transparency and Increase Contrast a glass surface is drawn solid. | Glass (`keelGlass(_:)`). | `GlassRules.aSurfaceIsGlassOnlyWhenListedAndNoSettingAsksForSolid`, and the snapshots drawn with each setting. |
| Under Reduce Motion an animation that moves or scales becomes a fade or no animation. | Every animated part. | The motion tests of each part that animates, which arrive with its animation. |
