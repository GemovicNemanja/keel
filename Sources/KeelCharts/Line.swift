import Charts
import KeelDesign
import KeelDesignConfig
import SwiftUI

/// How a line chart shows a stretch with no entries.
public enum KeelLineGaps: Sendable, Hashable {
  /// The line stops at the last value before the stretch and starts again after it.
  case broken
  /// The line stops, and a dashed rule stands where each missing bucket is.
  case marked
  /// The line is carried across the stretch thin and dotted, with no dots of its own.
  case dotted
}

/// The way a line chart is drawn.
public enum KeelLineStyle: Sendable, Hashable {
  /// A panel's chart: grid lines and the app's ticks, labels under it, dots on the values.
  case standard
  /// A spark line in a tile: the line alone, with a dot on its last value.
  case spark
}

/// The runs of consecutive values in `values`, each with its positions, split wherever a value is
/// missing: a line drawn from them breaks at every gap and never passes through a zero.
func runs(_ values: [Double?]) -> [[(index: Int, value: Double)]] {
  var runs: [[(index: Int, value: Double)]] = []
  var run: [(index: Int, value: Double)] = []
  for (index, value) in values.enumerated() {
    if let value {
      run.append((index, value))
    } else if !run.isEmpty {
      runs.append(run)
      run = []
    }
  }
  if !run.isEmpty { runs.append(run) }
  return runs
}

/// The value axis's span for a line: the app's, or the values', the trend's and the goal's, with
/// a little room above and below.
func lineDomain(
  _ values: [Double?], trend: [Double?]?, goal: KeelChartGoal?, ticks: [KeelChartTick]
) -> ClosedRange<Double> {
  let all =
    values.compactMap { $0 } + (trend ?? []).compactMap { $0 } + (goal?.lines ?? [])
    + ticks.map(\.value)
  guard let low = all.min(), let high = all.max() else { return 0...1 }
  let room = high > low ? (high - low) * 0.1 : max(abs(high) * 0.1, 1)
  return (low - room)...(high + room)
}

/// A line over buckets. Without a trend, the values are joined and each has a dot; with one, the
/// values are light dots and the app's trend, which it computes, is the line. Wherever a value is
/// missing the line breaks, as `gaps` says, and never drops to zero. A goal is a dashed line or a
/// band. The app's ticks are grid lines with its words beside them; the bucket labels sit under the
/// chart. VoiceOver reads the app's title and summary, and Audio Graphs the values.
public struct KeelLineChart: View {
  let points: [KeelChartBucket]
  let trend: [Double?]?
  let goal: KeelChartGoal?
  let ticks: [KeelChartTick]
  let domain: ClosedRange<Double>
  let gaps: KeelLineGaps
  let style: KeelLineStyle
  let hue: DataHue
  let words: KeelChartWords
  @Environment(\.keelTokens) private var tokens

  /// A line over `points` in `hue`, with the app's `trend` (one value or nil per point) when
  /// given, `goal`, grid lines at `ticks`, and the value axis spanning `domain` (nil: the values').
  public init(
    points: [KeelChartBucket], trend: [Double?]? = nil, goal: KeelChartGoal? = nil,
    ticks: [KeelChartTick] = [], domain: ClosedRange<Double>? = nil,
    gaps: KeelLineGaps = .broken, style: KeelLineStyle = .standard, hue: DataHue,
    words: KeelChartWords
  ) {
    self.points = points
    self.trend = trend
    self.goal = goal
    self.ticks = ticks
    self.domain =
      domain ?? lineDomain(points.map(\.value), trend: trend, goal: goal, ticks: ticks)
    self.gaps = gaps
    self.style = style
    self.hue = hue
    self.words = words
  }

  var lastIndex: Double { Double(max(points.count - 1, 1)) }

  /// The ticks, the line and the labels under it.
  public var body: some View {
    VStack(spacing: tokens.space.s4) {
      HStack(spacing: tokens.space.s6) {
        if style == .standard, !ticks.isEmpty { TickLabels(ticks: ticks, domain: domain) }
        plot
      }
      if style == .standard, points.contains(where: { !$0.label.isEmpty }) {
        AxisLabels(
          labels: points.enumerated().map {
            AxisLabel(
              at: Double($0.offset) / lastIndex, text: $0.element.label,
              marked: $0.element.isMarked)
          })
      }
    }
    .keelAnimates(.state, value: points)
    .chartAccessibility(descriptor)
  }

  var descriptor: ChartDescriptor {
    ChartDescriptor(words: words, buckets: points, goal: goal, range: domain, continuous: true)
  }

  var line: [Double?] { trend ?? points.map(\.value) }

  var plot: some View {
    Chart {
      if style == .standard { grid }
      if case .band(let range) = goal { band(range) }
      if style == .standard, gaps == .marked { gapRules }
      if trend != nil, style == .standard { rawDots }
      if gaps == .dotted { bridges }
      lineRuns
      if style == .standard, trend == nil { valueDots }
      ForEach(goalLines, id: \.self) { goalLine($0) }
      lastDot
    }
    .chartXScale(domain: 0...lastIndex)
    .chartYScale(domain: domain)
    .chartXAxis(.hidden)
    .chartYAxis(.hidden)
    .chartLegend(.hidden)
    .chartOverlay { proxy in marks(proxy: proxy) }
  }

  /// The values of the goal's dashed lines; a band draws none.
  var goalLines: [Double] {
    if case .band = goal { return [] }
    return goal?.lines ?? []
  }

  var grid: some ChartContent {
    ForEach(ticks, id: \.self) { tick in
      RuleMark(y: .value("Tick", tick.value))
        .lineStyle(StrokeStyle(lineWidth: ChartStroke.hairline))
        .foregroundStyle(Color(tokens.data.grid))
    }
  }

  func band(_ range: ClosedRange<Double>) -> some ChartContent {
    RectangleMark(
      xStart: .value("Start", 0.0), xEnd: .value("End", lastIndex),
      yStart: .value("Low", range.lowerBound), yEnd: .value("High", range.upperBound)
    )
    .foregroundStyle(tokens.ramp(hue, RampStep.band))
  }

  func goalLine(_ value: Double) -> some ChartContent {
    RuleMark(y: .value("Goal", value))
      .lineStyle(StrokeStyle(lineWidth: ChartStroke.hairline, dash: ChartStroke.dash))
      .foregroundStyle(Color(tokens.data.goal))
  }

  var gapRules: some ChartContent {
    ForEach(Array(points.enumerated()).filter { $0.element.value == nil }, id: \.offset) { item in
      RuleMark(x: .value("Gap", Double(item.offset)))
        .lineStyle(StrokeStyle(lineWidth: ChartStroke.hairline, dash: ChartStroke.dash))
        .foregroundStyle(Color(tokens.data.missingRing))
    }
  }

  var rawDots: some ChartContent {
    ForEach(Array(points.enumerated()).filter { $0.element.value != nil }, id: \.offset) { item in
      PointMark(
        x: .value("Bucket", Double(item.offset)), y: .value("Value", item.element.value ?? 0)
      )
      .symbolSize(tokens.space.s4 * tokens.space.s4)
      .foregroundStyle(tokens.ramp(hue, RampStep.under))
    }
  }

  var valueDots: some ChartContent {
    ForEach(Array(points.enumerated()).filter { $0.element.value != nil }, id: \.offset) { item in
      PointMark(
        x: .value("Bucket", Double(item.offset)), y: .value("Value", item.element.value ?? 0)
      )
      .symbolSize(tokens.space.s6 * tokens.space.s6)
      .foregroundStyle(item.element.isOpen ? tokens.ramp(hue, RampStep.under) : tokens.hue(hue))
    }
  }

  var lineRuns: some ChartContent {
    let width = style == .spark ? ChartStroke.spark : ChartStroke.line
    let interpolation: InterpolationMethod = trend == nil ? .linear : .catmullRom
    return ForEach(Array(runs(line).enumerated()), id: \.offset) { run, values in
      ForEach(values, id: \.index) { point in
        LineMark(
          x: .value("Bucket", Double(point.index)), y: .value("Value", point.value),
          series: .value("Run", "run-\(run)")
        )
        .interpolationMethod(interpolation)
        .lineStyle(StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
        .foregroundStyle(tokens.hue(hue))
      }
    }
  }

  /// A thin dotted line from the last value before each stretch with no entries to the first
  /// after it.
  var bridges: some ChartContent {
    let found = runs(line)
    let pairs = zip(found, found.dropFirst()).compactMap { pair -> [(index: Int, value: Double)]? in
      guard let from = pair.0.last, let to = pair.1.first else { return nil }
      return [from, to]
    }
    return ForEach(Array(pairs.enumerated()), id: \.offset) { bridge, ends in
      ForEach(ends, id: \.index) { point in
        LineMark(
          x: .value("Bucket", Double(point.index)), y: .value("Value", point.value),
          series: .value("Bridge", "bridge-\(bridge)")
        )
        .lineStyle(
          StrokeStyle(lineWidth: ChartStroke.mark, lineCap: .round, dash: ChartStroke.dots)
        )
        .foregroundStyle(tokens.ramp(hue, RampStep.under))
      }
    }
  }

  /// The spark line's dot on its last value.
  @ChartContentBuilder
  var lastDot: some ChartContent {
    if style == .spark, let last = runs(line).last?.last {
      PointMark(x: .value("Bucket", Double(last.index)), y: .value("Value", last.value))
        .symbolSize(tokens.space.s4 * tokens.space.s4)
        .foregroundStyle(tokens.hue(hue))
    }
  }

  /// The ink ring round the marked bucket's value.
  func marks(proxy: ChartProxy) -> some View {
    GeometryReader { geometry in
      let frame = proxy.plotFrame.map { geometry[$0] } ?? .zero
      ForEach(Array(points.enumerated()), id: \.offset) { index, point in
        if style == .standard, point.isMarked, let value = line[index] ?? point.value,
          let x = proxy.position(forX: Double(index)), let y = proxy.position(forY: value)
        {
          Circle()
            .fill(tokens.hue(hue))
            .overlay(Circle().strokeBorder(Color(tokens.color.ink), lineWidth: ChartStroke.mark))
            .frame(width: tokens.space.s8, height: tokens.space.s8)
            .position(x: frame.minX + x, y: frame.minY + y)
        }
      }
    }
  }
}

/// The app's tick words beside a chart's value axis, each level with its grid line.
struct TickLabels: View {
  let ticks: [KeelChartTick]
  let domain: ClosedRange<Double>
  @Environment(\.keelTokens) private var tokens

  var body: some View {
    let span = max(domain.upperBound - domain.lowerBound, .ulpOfOne)
    ZStack(alignment: .topTrailing) {
      ForEach(ticks, id: \.self) { tick in
        Text(verbatim: tick.label)
          .keelType(.section, lineHeight: tokens.type.lineHeight.standard)
          .monospacedDigit()
          .foregroundStyle(Color(tokens.color.muted))
          .fixedSize()
          .hidden()
      }
    }
    .frame(maxHeight: .infinity)
    .overlay {
      GeometryReader { geometry in
        ForEach(ticks, id: \.self) { tick in
          Text(verbatim: tick.label)
            .keelType(.section, lineHeight: tokens.type.lineHeight.standard)
            .monospacedDigit()
            .foregroundStyle(Color(tokens.color.muted))
            .fixedSize()
            .frame(width: geometry.size.width, alignment: .trailing)
            .position(
              x: geometry.size.width / 2,
              y: geometry.size.height * (domain.upperBound - tick.value) / span)
        }
      }
    }
  }
}
