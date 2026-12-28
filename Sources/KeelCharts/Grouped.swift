import Charts
import KeelDesign
import KeelDesignConfig
import SwiftUI

/// One bucket of a grouped chart: a value a series, side by side, such as days with each kind of
/// entry a month.
public struct KeelGroupedBucket: Sendable, Hashable {
  /// The words under the bucket; empty draws none.
  public var label: String
  /// The app's words under the label, such as how many days the bucket holds entries for; nil
  /// draws none.
  public var detail: String?
  /// One value a series, in the series' order; nil where a series has no entry, drawn as a gap,
  /// never as a zero.
  public var values: [Double?]
  /// Whether the bucket's period is still running: hatched over its series' colours.
  public var isOpen: Bool
  /// Whether the chart points at this bucket: outlined, its label in ink.
  public var isMarked: Bool
  /// The bucket's name for VoiceOver; nil reads `label`.
  public var spokenLabel: String?

  /// A bucket with its axis words, the app's `detail` under them, and its values a series.
  public init(
    label: String, detail: String? = nil, values: [Double?], isOpen: Bool = false,
    isMarked: Bool = false, spokenLabel: String? = nil
  ) {
    self.label = label
    self.detail = detail
    self.values = values
    self.isOpen = isOpen
    self.isMarked = isMarked
    self.spokenLabel = spokenLabel
  }

  var spoken: String { spokenLabel ?? label }

  /// Series `index`'s value, nil when it has none.
  func value(_ index: Int) -> Double? { index < values.count ? values[index] : nil }

  /// Whether no series has an entry in the bucket.
  var isEmpty: Bool { values.allSatisfy { $0 == nil } }
}

/// One bar of a grouped chart: its bucket, its series, where it starts and ends on the bucket axis
/// and its value, nil for a gap.
struct GroupedBar: Equatable {
  let bucket: Int
  let series: Int
  let start: Double
  let end: Double
  let value: Double?
}

/// Bars grouped by bucket, a bar a series side by side, from zero on an axis never cropped: days
/// with each kind of entry a month. Each series is a hue or a step of one, its bars `space.4` apart
/// within a bucket. A series with no entry in a bucket is the gap's empty slot; an open bucket keeps
/// every series' own colour under a hatch, so it never reads as another series, and the marked one
/// is outlined in ink. The app's words sit
/// under each bucket's label, such as the days it holds entries for. A goal is a dashed line.
/// VoiceOver reads the app's title and summary, and Audio Graphs one series a series.
public struct KeelGroupedBarChart: View {
  let buckets: [KeelGroupedBucket]
  let series: [KeelChartCategory]
  let goal: KeelChartGoal?
  let words: KeelChartWords
  @Environment(\.keelTokens) private var tokens

  /// Grouped bars for `buckets`, each value in its series of `series`, with `goal`'s lines.
  public init(
    buckets: [KeelGroupedBucket], series: [KeelChartCategory], goal: KeelChartGoal? = nil,
    words: KeelChartWords
  ) {
    self.buckets = buckets
    self.series = series
    self.goal = goal
    self.words = words
  }

  var top: Double { barTop(buckets.flatMap(\.values), goal: goal) }

  /// The bars and the labels under them.
  public var body: some View {
    VStack(spacing: tokens.space.s4) {
      GeometryReader { geometry in
        plot(size: geometry.size)
      }
      if buckets.contains(where: { !$0.label.isEmpty || $0.detail != nil }) {
        AxisLabels(
          labels: buckets.enumerated().map {
            AxisLabel(
              at: (Double($0.offset) + 0.5) / Double(max(buckets.count, 1)),
              text: $0.element.label, marked: $0.element.isMarked, detail: $0.element.detail)
          })
      }
    }
    .keelAnimates(.state, value: buckets)
    .chartAccessibility(descriptor)
  }

  var descriptor: SeriesDescriptor {
    SeriesDescriptor(
      words: words, categories: buckets.map(\.spoken),
      series: series.enumerated().map { index, one in
        SeriesDescriptor.Series(name: one.name, values: buckets.map { $0.value(index) })
      },
      labels: buckets.map { $0.isEmpty ? words.noEntry : $0.isOpen ? words.soFar : nil },
      range: 0...top, gridlines: goal?.lines ?? [])
  }

  /// Every bar in order, bucket by bucket: a bucket's group fills its slot less `between`, and
  /// its bars share the group less `inner` between each two. Both are fractions of a slot.
  static func bars(
    _ buckets: [KeelGroupedBucket], series: Int, between: Double, inner: Double
  ) -> [GroupedBar] {
    guard series > 0 else { return [] }
    let group = max(1 - between, 0)
    let width = max((group - inner * Double(series - 1)) / Double(series), 0)
    return buckets.enumerated().flatMap { index, bucket in
      (0..<series).map { one in
        let start = Double(index) - group / 2 + Double(one) * (width + inner)
        return GroupedBar(
          bucket: index, series: one, start: start, end: start + width, value: bucket.value(one))
      }
    }
  }

  func plot(size: CGSize) -> some View {
    let slot = max(size.width / CGFloat(max(buckets.count, 1)), 1)
    let bars = Self.bars(
      buckets, series: series.count, between: Double(tokens.space.s16 / slot),
      inner: Double(tokens.space.s4 / slot))
    let stub = Double(tokens.space.s2 / max(size.height, 1)) * top
    return Chart {
      ForEach(Array(bars.enumerated()), id: \.offset) { _, bar in
        mark(bar, stub: stub)
      }
      ForEach(goal?.lines ?? [], id: \.self) { line in
        RuleMark(y: .value("Goal", line))
          .lineStyle(StrokeStyle(lineWidth: ChartStroke.hairline, dash: ChartStroke.dash))
          .foregroundStyle(Color(tokens.data.goal))
      }
    }
    .chartXScale(domain: -0.5...(Double(buckets.count) - 0.5))
    .chartYScale(domain: 0...top)
    .chartXAxis(.hidden)
    .chartYAxis(.hidden)
    .chartLegend(.hidden)
    .chartOverlay { proxy in outlines(proxy: proxy, bars: bars) }
  }

  /// A bar's series colour, its own step whether or not its bucket is open: a lighter step would
  /// be another series' colour when the series are steps of one hue.
  func fill(_ bar: GroupedBar) -> DesignColor {
    guard bar.series < series.count else { return tokens.data.missing }
    let one = series[bar.series]
    let steps = tokens.data.heat(one.hue)
    let step = segmentStep(one, open: false, steps: steps.count)
    return step < steps.count ? steps[step] : tokens.data.hue(one.hue)
  }

  /// A bar to its value rounded at its upper corners, a stub for a logged zero, the gap's fill
  /// the chart's full height for no entry.
  func mark(_ bar: GroupedBar, stub: Double) -> some ChartContent {
    let radius = (bar.value ?? 1) > 0 ? tokens.space.s2 : 0
    let style: Color =
      switch bar.value {
      case .none: Color(tokens.data.missing)
      case .some(let value) where value <= 0: Color(tokens.color.muted)
      case .some: Color(fill(bar))
      }
    let high = bar.value.map { $0 > 0 ? $0 : stub } ?? top
    return RectangleMark(
      xStart: .value("Start", bar.start), xEnd: .value("End", bar.end),
      yStart: .value("Zero", 0.0), yEnd: .value("Value", high)
    )
    .foregroundStyle(style)
    .clipShape(UnevenRoundedRectangle(topLeadingRadius: radius, topTrailingRadius: radius))
  }

  /// Each gap's dashed outline, each open bar's hatch and the marked bucket's bars outlined in
  /// ink, over the hatch.
  func outlines(proxy: ChartProxy, bars: [GroupedBar]) -> some View {
    GeometryReader { geometry in
      let frame = proxy.plotFrame.map { geometry[$0] } ?? .zero
      let radius = tokens.space.s2
      ForEach(Array(bars.enumerated()), id: \.offset) { _, bar in
        let marked = bar.bucket < buckets.count && buckets[bar.bucket].isMarked
        // A value over zero in an open bucket is hatched.
        let hatched =
          bar.bucket < buckets.count && buckets[bar.bucket].isOpen && (bar.value ?? 0) > 0
        if let left = proxy.position(forX: bar.start), let right = proxy.position(forX: bar.end),
          bar.value == nil || hatched || (marked && (bar.value ?? 0) > 0)
        {
          let y = bar.value.flatMap { proxy.position(forY: $0) } ?? 0
          let rect = CGRect(
            x: frame.minX + left, y: frame.minY + y, width: right - left,
            height: frame.height - y)
          let shape = UnevenRoundedRectangle(topLeadingRadius: radius, topTrailingRadius: radius)
          if bar.value == nil {
            shape.strokeBorder(
              Color(tokens.data.missingRing),
              style: StrokeStyle(lineWidth: ChartStroke.hairline, dash: ChartStroke.dash)
            )
            .frame(width: rect.width, height: rect.height)
            .position(x: rect.midX, y: rect.midY)
          } else {
            ZStack {
              if hatched {
                Hatch(spacing: ChartStroke.hatch)
                  .stroke(Color(tokens.hatchInk(over: fill(bar))), lineWidth: ChartStroke.mark)
                  .clipShape(shape)
              }
              if marked {
                shape.strokeBorder(Color(tokens.color.ink), lineWidth: ChartStroke.mark)
              }
            }
            .frame(width: rect.width, height: rect.height)
            .position(x: rect.midX, y: rect.midY)
          }
        }
      }
    }
  }
}
