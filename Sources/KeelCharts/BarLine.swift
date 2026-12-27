import Charts
import KeelDesign
import KeelDesignConfig
import SwiftUI

/// Which values of a line over bars carry a dot.
public enum KeelLineDots: Sendable, Hashable {
  /// Every value: the line joins readings of their own.
  case every
  /// The last value alone: the line is an average or a trend the app computed.
  case last
}

/// A line drawn over a bar chart: an average the app computed over the bars' own values, or
/// another series beside them on an axis of its own.
public struct KeelChartOverlay: Sendable {
  /// The line's name, for VoiceOver and the legend.
  public var name: String
  /// One value a bucket, in the bars' order; nil breaks the line, never drops it to zero.
  public var values: [Double?]
  /// The hue the line is drawn in.
  public var hue: DataHue
  /// The line's own axis, bottom to top of the plot; nil draws it on the bars' axis.
  public var domain: ClosedRange<Double>?
  /// Which values carry a dot.
  public var dots: KeelLineDots
  /// How VoiceOver says one of the line's values.
  public var value: @Sendable (Double) -> String

  /// A line named `name` through `values` in `hue`, on `domain` or the bars' axis, with `dots`.
  public init(
    name: String, values: [Double?], hue: DataHue, domain: ClosedRange<Double>? = nil,
    dots: KeelLineDots = .every, value: @escaping @Sendable (Double) -> String
  ) {
    self.name = name
    self.values = values
    self.hue = hue
    self.domain = domain
    self.dots = dots
    self.value = value
  }
}

/// Bars in the pale step with a line over them, from zero on an axis never cropped: each night's
/// hours under the app's running average, or one tracker's days with another's line beside them.
/// The bars take the hue's pale step (heat ramp step 1) so the line reads first, an open bucket the
/// lightest; a missing bucket is the gap's empty slot, a logged zero a stub. The line breaks
/// wherever it has no value, on the bars' axis or its own. A goal is a dashed line on the bars'
/// axis. VoiceOver reads the app's title and summary, and Audio Graphs the bars and the line, each
/// value of a line on its own axis said in its own words.
public struct KeelBarLineChart: View {
  let buckets: [KeelChartBucket]
  let barName: String
  let hue: DataHue
  let line: KeelChartOverlay
  let goal: KeelChartGoal?
  let words: KeelChartWords
  @Environment(\.keelTokens) private var tokens

  /// Bars named `barName` for `buckets` in `hue`, `line` over them and `goal`'s dashed line.
  public init(
    buckets: [KeelChartBucket], barName: String, hue: DataHue, line: KeelChartOverlay,
    goal: KeelChartGoal? = nil, words: KeelChartWords
  ) {
    self.buckets = buckets
    self.barName = barName
    self.hue = hue
    self.line = line
    self.goal = goal
    self.words = words
  }

  var top: Double {
    barTop(buckets.map(\.value) + (line.domain == nil ? line.values : []), goal: goal)
  }

  /// Where `value` of the line sits on the bars' axis: itself, or its share of the line's own
  /// axis across the bars' span.
  func place(_ value: Double) -> Double {
    guard let domain = line.domain else { return value }
    let span = domain.upperBound - domain.lowerBound
    guard span > 0 else { return top / 2 }
    return (value - domain.lowerBound) / span * top
  }

  var gap: CGFloat { buckets.count > 14 ? tokens.space.s2 : tokens.space.s6 }

  /// The bars, the line and the labels under them.
  public var body: some View {
    VStack(spacing: tokens.space.s4) {
      GeometryReader { geometry in
        plot(size: geometry.size)
      }
      if buckets.contains(where: { !$0.label.isEmpty }) {
        AxisLabels(
          labels: buckets.enumerated().map {
            AxisLabel(
              at: (Double($0.offset) + 0.5) / Double(max(buckets.count, 1)),
              text: $0.element.label, marked: $0.element.isMarked)
          })
      }
    }
    .keelAnimates(.state, value: buckets)
    .chartAccessibility(descriptor)
  }

  var descriptor: SeriesDescriptor {
    let own = line.domain != nil
    return SeriesDescriptor(
      words: words, categories: buckets.map(\.spoken),
      series: [
        .init(name: barName, values: buckets.map(\.value)),
        .init(
          name: line.name,
          values: buckets.indices.map { index in
            index < line.values.count ? line.values[index] : nil
          },
          labels: own
            ? buckets.indices.map { index in
              (index < line.values.count ? line.values[index] : nil).map(line.value)
                ?? words.noEntry
            } : nil),
      ],
      labels: buckets.map { $0.value == nil ? words.noEntry : $0.isOpen ? words.soFar : nil },
      range: 0...top, gridlines: goal?.lines ?? [])
  }

  func plot(size: CGSize) -> some View {
    let slot = size.width / CGFloat(max(buckets.count, 1))
    let half = Double(max(slot - gap, 1) / slot / 2)
    let stub = Double(tokens.space.s2 / max(size.height, 1)) * top
    return Chart {
      ForEach(Array(buckets.enumerated()), id: \.offset) { index, bucket in
        bar(index: Double(index), bucket: bucket, half: half, stub: stub)
      }
      ForEach(goal?.lines ?? [], id: \.self) { value in
        RuleMark(y: .value("Goal", value))
          .lineStyle(StrokeStyle(lineWidth: ChartStroke.hairline, dash: ChartStroke.dash))
          .foregroundStyle(Color(tokens.data.goal))
      }
      lineRuns
      lineDots
    }
    .chartXScale(domain: -0.5...(Double(buckets.count) - 0.5))
    .chartYScale(domain: 0...top)
    .chartXAxis(.hidden)
    .chartYAxis(.hidden)
    .chartLegend(.hidden)
    .chartOverlay { proxy in outlines(proxy: proxy, half: half) }
  }

  /// A bar in the pale step, the lightest while open, a stub for a logged zero, and the gap's
  /// fill the chart's full height for no entry.
  func bar(index: Double, bucket: KeelChartBucket, half: Double, stub: Double) -> some ChartContent
  {
    let style: Color =
      switch bucket.value {
      case .none: Color(tokens.data.missing)
      case .some(let value) where value <= 0: Color(tokens.color.muted)
      case .some:
        tokens.ramp(hue, bucket.isOpen ? RampStep.band : RampStep.paused)
      }
    let radius = (bucket.value ?? 1) > 0 ? tokens.space.s2 : 0
    return RectangleMark(
      xStart: .value("Start", index - half), xEnd: .value("End", index + half),
      yStart: .value("Zero", 0.0),
      yEnd: .value("Value", bucket.value.map { $0 > 0 ? $0 : stub } ?? top)
    )
    .foregroundStyle(style)
    .clipShape(UnevenRoundedRectangle(topLeadingRadius: radius, topTrailingRadius: radius))
  }

  var lineRuns: some ChartContent {
    ForEach(Array(runs(line.values).enumerated()), id: \.offset) { run, values in
      ForEach(values, id: \.index) { point in
        LineMark(
          x: .value("Bucket", Double(point.index)), y: .value("Value", place(point.value)),
          series: .value("Run", "run-\(run)")
        )
        .lineStyle(StrokeStyle(lineWidth: ChartStroke.line, lineCap: .round, lineJoin: .round))
        .foregroundStyle(tokens.hue(line.hue))
      }
    }
  }

  /// The line's dots: on every value, or on its last.
  var lineDots: some ChartContent {
    let points = runs(line.values).flatMap { $0 }
    let shown = line.dots == .every ? points : points.suffix(1)
    return ForEach(Array(shown), id: \.index) { point in
      PointMark(x: .value("Bucket", Double(point.index)), y: .value("Value", place(point.value)))
        .symbolSize(tokens.space.s6 * tokens.space.s6)
        .foregroundStyle(tokens.hue(line.hue))
    }
  }

  /// Each gap's dashed outline and the marked bucket's bar outlined in ink.
  func outlines(proxy: ChartProxy, half: Double) -> some View {
    GeometryReader { geometry in
      let frame = proxy.plotFrame.map { geometry[$0] } ?? .zero
      let radius = tokens.space.s2
      ForEach(Array(buckets.enumerated()), id: \.offset) { index, bucket in
        if let left = proxy.position(forX: Double(index) - half),
          let right = proxy.position(forX: Double(index) + half),
          bucket.value == nil || (bucket.isMarked && (bucket.value ?? 0) > 0)
        {
          let y = bucket.value.flatMap { proxy.position(forY: $0) } ?? 0
          let rect = CGRect(
            x: frame.minX + left, y: frame.minY + y, width: right - left,
            height: frame.height - y)
          let shape = UnevenRoundedRectangle(topLeadingRadius: radius, topTrailingRadius: radius)
          if bucket.value == nil {
            shape.strokeBorder(
              Color(tokens.data.missingRing),
              style: StrokeStyle(lineWidth: ChartStroke.hairline, dash: ChartStroke.dash)
            )
            .frame(width: rect.width, height: rect.height)
            .position(x: rect.midX, y: rect.midY)
          } else {
            shape.strokeBorder(Color(tokens.color.ink), lineWidth: ChartStroke.mark)
              .frame(width: rect.width, height: rect.height)
              .position(x: rect.midX, y: rect.midY)
          }
        }
      }
    }
  }
}
