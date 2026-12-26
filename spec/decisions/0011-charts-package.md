# 0011 Charts in their own package

- **Status:** proposed, waiting for the owner's sign-off
- **Date:** 2026-12-26
- **Gates:** Decisions, Plan, Public API, Design

## Context

The first consumer app shows a tracked value's charts in its menu, its window and its widgets: progress toward a goal, bars over days and weeks, a line with its trend, calendar grids of days, tiles with a value at a glance. The owner approved their designs on the canvas, in light and dark, with rules from research on what people need from such charts: a missing value is a gap and never a zero, a period still running says "so far", goals are lines and limits count down, no chart judges with red and green, colour is never the only code, and every chart has one summary sentence for VoiceOver.

Plan section 3.4 names no chart, though the plan lists the first consumer's charts among what the design system's foundations serve. Every piece is generic: a chart takes buckets of numbers, a goal, a hue and words, and decides nothing from what they measure. Under the consumer's rule that generic interface comes from Keel, the charts belong here.

## Options

1. **In `KeelDesign`.** It already holds every component, at 4,900 lines of a 4,950 budget. Charts would add about 2,000 more and Apple's Charts framework to every app that takes the design system, charts or not.
2. **In the consumer.** Each app would draw its own gaps, goals and calendar states, and a second app would meet the same rules again.
3. **A new product, `KeelCharts`,** Darwin only, depending on `KeelDesign` for its tokens, type, glyphs and motion. An app that draws no chart never links Charts.

## Decision

Option 3. `KeelCharts` holds the charts `spec/design/README.md` section 18 specifies, built with Swift Charts (macOS 13 and later, so within the macOS 15 floor) and SwiftUI, every colour, type and measure from the resolved design and every word from the app. It reads two of `KeelDesign`'s helpers at `package` access, a role's line height and a tone's colours, so neither becomes public API.

It lands in two tickets of the plan: first the package with goal tracks and rings, bars, lines, calendar grids, metric tiles and legends; then stacked bars, a week strip, a streak badge, a consistency tile, a distribution bar and a range bar per bucket.
