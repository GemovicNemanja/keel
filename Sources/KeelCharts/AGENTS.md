# Agent rules — KeelCharts

`KeelCharts` draws a tracked value's charts with Swift Charts and SwiftUI from plain values the app computes, every colour, type and measure from the resolved design and every word from the app.
It draws goal tracks and rings, bars and stacked bars, lines with a trend, grouped bars, bars under a line, range bars, dot strips and dot rows, calendar grids and week strips, count circles and segment meters, streaks, bar rows, metric and consistency tiles, and legends.
It implements `spec/design/README.md` section 18, the `KeelCharts` row of `PLAN.md` §2.1 and §3.4, and decision record 0011.

## Purpose

- Values (`Values.swift`): `KeelChartBucket` (a value or nil for a gap, open, marked, its spoken name), `KeelChartGoal` (`atLeast`, `atMost`, `band`), `KeelChartTick`, `KeelChartWords` (title, the one summary sentence, axis names, the words for no entry and so far, how a value is said).
- `KeelGoalBar` and `KeelGoalRing` (`KeelGoalKind`): the fill toward a goal, its tick, an optional pace tick; past an "at most" limit the track spans what is used, the hue up to a cut at the limit's tick and `warn` past it.
- `KeelBarChart`: bars from zero, gap slots, zero stubs, open and marked buckets, goal lines, a band, the goal's words.
- `KeelLineChart` (`KeelLineGaps`, `KeelLineStyle`): joined values, or light raw values under the app's trend; breaks, marked gaps or a dotted bridge; ticks with the app's words; a spark line.
- `KeelCalendarGrid` (`KeelCalendarCell`, `KeelCalendarColumnLabel`): day states told apart by shape, a heat ramp, an open day.
- `KeelMetricTile` (`KeelMetricState`, `KeelMetricDelta`, `KeelMetricSize`) and `KeelChartLegend` (`KeelChartLegendItem`, `KeelChartSwatch`).
- `KeelStackedBarChart` (`KeelChartCategory`, `KeelStackedBucket`): parts stacked by category, totals above, gaps and an open bucket lighter.
- `KeelRangeChart` (`KeelRangeBucket`): a span a bucket on an axis that runs down; `KeelDotStrip`: values along a strip with their usual window.
- `KeelWeekStrip` (`KeelWeekRow`) and `KeelDayRow`: a week of several trackers in squares, one tracker's week in circles.
- `KeelStreakBadge`, `KeelStreakTile`, `KeelStreakRuns` (`KeelStreakRun`): a streak, its current and best run, every run kept after a miss.
- `KeelBarRows` (`KeelBarRow`, `KeelBarRowLayout`) and `KeelConsistencyTile`.
- `KeelGroupedBarChart` (`KeelGroupedBucket`): a bar a series side by side, the app's words under each label, an open bucket hatched over each series' own colour.
- `KeelCountCircles`: a count a bucket in a circle, a zero a ring; `KeelSegmentMeter`: segments filled to a value on a short scale.
- `KeelDotRows` (`KeelDotRow`): a value a row as a dot on a shared axis, the app's words after it.
- `KeelBarLineChart` (`KeelChartOverlay`, `KeelLineDots`): pale bars under a line on the bars' axis or its own.
- Every chart is one accessibility element read by the app's title and summary, with `ChartDescriptor`, an `AXChartDescriptorRepresentable`, for Audio Graphs.

## Boundaries

- **Platforms:** Darwin only, behind `#if canImport(Darwin)` in `Package.swift`. SwiftUI, Charts, Accessibility.
- **Depends on:** `KeelDesign` (tokens, type, glyphs, motion, `KeelFlowLayout`, and at `package` access `DesignTokens.line(_:weight:)` and `StatusTone.colors(_:)`), `KeelDesignConfig`. **Must not depend on:** `KeelSnapshots` (its tests use it) or a third-party package.
- **Sign-off gates:** Public API for every public symbol; Design for any change to how a chart looks.
- No colour, size, radius or space value is written here: each comes from `keelTokens`. The exceptions are the chart format's constants in `ChartStroke` (`Look.swift`), the bar axis's headroom and the line axis's margin, each named in section 18.
- Nothing is computed that a person reads: averages, trends and every word are the app's. A chart draws nil as a gap and never as zero.

## Public API

- `KeelChartBucket`, `KeelChartGoal`, `KeelChartTick`, `KeelChartWords`.
- `KeelGoalKind`, `KeelGoalBar`, `KeelGoalRing`, `KeelBarChart`, `KeelLineChart`, `KeelLineGaps`, `KeelLineStyle`.
- `KeelCalendarGrid`, `KeelCalendarCell` (`State`), `KeelCalendarColumnLabel`.
- `KeelMetricTile` (with no accessory, with an accessory, with both), `KeelMetricState`, `KeelMetricDelta` (`Direction`), `KeelMetricSize`.
- `KeelChartLegend`, `KeelChartLegendItem`, `KeelChartSwatch`.
- `KeelStackedBarChart`, `KeelChartCategory`, `KeelStackedBucket`, `KeelRangeChart`, `KeelRangeBucket`, `KeelDotStrip`.
- `KeelWeekStrip`, `KeelWeekRow`, `KeelDayRow`, `KeelStreakBadge`, `KeelStreakTile`, `KeelStreakRuns`, `KeelStreakRun` (`Kind`).
- `KeelBarRows`, `KeelBarRow`, `KeelBarRowLayout`, `KeelConsistencyTile`.
- `KeelGroupedBarChart`, `KeelGroupedBucket`, `KeelCountCircles`, `KeelSegmentMeter`, `KeelDotRows`, `KeelDotRow`.
- `KeelBarLineChart`, `KeelChartOverlay`, `KeelLineDots`.

## Availability

- Nothing newer than macOS 15. Swift Charts is from macOS 13, `ChartProxy.plotFrame` and `UnevenRoundedRectangle` from macOS 14, the accessibility chart descriptor from macOS 12.

## Test expectations

- `Tests/KeelChartsTests/`. `GapsAndOpenPeriods` proves a gap is a gap and a zero a stub, an open bucket is lighter, an "at most" goal judges nothing, the bar axis starts at zero and holds the goal, a line breaks at every gap, and a goal's fill and pace fractions.
- `SummarySentence` proves each chart's descriptor carries the app's title and summary, a gap as no value with the word for no entry, an open bucket with the word for so far, the goal's grid lines, and a calendar's state words with days outside left out.
- `MoreGapsAndOpenPeriods`, `MoreSummarySentences` and `MoreChartsDrawn` hold the same for stacked bars, ranges, dot strips, week strips, day rows and bar rows: a gap is drawn and said as no value, an open bucket is lighter and said as so far, and the app's summary reaches the descriptor.
- `LastGapsAndOpenPeriods`, `LastSummarySentences` and `LastChartsDrawn` hold them for grouped bars, count circles, the segment meter, dot rows and bars under a line, and prove a line on its own axis spans the bars' height and is said in its own words.
- `ChartColours` proves, in every hue and in light, dark and both with Increase Contrast, that an open grouped bar keeps its series' colour under a hatch and never takes the next series' step, that the hatch keeps 3:1 against every step of every hue, and that a limit passed breaks the track and the ring at the limit even in a design whose `warn` is the hue itself.
- `ChartSources` refuses a spring, curve or animation that names no token, and a written colour, in any source.
- `ChartSnapshots` draws every chart in every state in light and dark with no window; `make snapshots` writes them beside the design's sheets.

## Gotchas

- Swift Charts' type checker gives up on long mark expressions: build each mark in its own function or property. A mark with both axes as ranges is a `RectangleMark`; `BarMark` has no such initialiser. An `if`-`else` in a chart builder needs macOS 27, so choose with a `switch` or a filtered `ForEach`.
- Every `LineMark` series name is a `String`: mixing series value types joins runs that should break.
- A state never rides on a colour that another part of the same chart may hold: a ramp step can be another series' colour and `warn` can match a hue, so such a state takes a shape (a hatch, a cut, a tick) and `ChartColours` checks it in every hue.
- A chart of several series (stacked bars, grouped bars, bars under a line, week strips, ranges) reads through `SeriesDescriptor`; a range's end is the point's additional value, and a series on an axis of its own gives each point its own words.
- Swift Charts has one value axis a chart: a line on its own axis is placed by its share of that axis across the bars' span (`KeelBarLineChart.place`).
- A range chart plots each value negated, so its axis runs down; its ticks are negated with it.
- Outlines and the goal's words are drawn in `chartOverlay`, placed by the chart's own `ChartProxy`, since a mark draws no stroke.
- A `View`'s members are main-actor isolated: a test that reads a chart's `descriptor` runs on the main actor.

## When to update this file

- A public symbol is added or changed, a token gains a reader, a chart constant changes, or a macOS 26 path arrives.
