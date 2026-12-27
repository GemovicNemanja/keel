import Charts
import KeelDesign
import KeelDesignConfig
import SwiftUI

/// One category of a stacked chart: a kind of entry, drawn in a hue or a step of one.
public struct KeelChartCategory: Sendable, Hashable {
  /// Its name, for the legend and VoiceOver.
  public var name: String
  /// The hue it is drawn in.
  public var hue: DataHue
  /// The step of the hue's heat ramp it takes, 0 the lightest; nil is the full hue. Categories of
  /// one tracker share its hue at different steps; categories that stand apart take their own hues.
  public var step: Int?

  /// A category named `name` in `hue`, at `step` of its ramp when given.
  public init(name: String, hue: DataHue, step: Int? = nil) {
    self.name = name
    self.hue = hue
    self.step = step
  }
}

/// One bucket of a stacked chart.
public struct KeelStackedBucket: Sendable, Hashable {
  /// The words under the bucket; empty draws none.
  public var label: String
  /// One value a category, in the categories' order, or nil when nothing was entered: drawn as a
  /// gap, never as a zero.
  public var parts: [Double]?
  /// The app's words above the bar, such as its total; nil draws none.
  public var total: String?
  /// Whether the bucket's period is still running: drawn lighter.
  public var isOpen: Bool
  /// Whether the chart points at this bucket: outlined, its words in ink.
  public var isMarked: Bool
  /// The bucket's name for VoiceOver; nil reads `label`.
  public var spokenLabel: String?

  /// A bucket with its axis words and its values a category, nil for a gap.
  public init(
    label: String, parts: [Double]?, total: String? = nil, isOpen: Bool = false,
    isMarked: Bool = false, spokenLabel: String? = nil
  ) {
    self.label = label
    self.parts = parts
    self.total = total
    self.isOpen = isOpen
    self.isMarked = isMarked
    self.spokenLabel = spokenLabel
  }

  var spoken: String { spokenLabel ?? label }

  /// The bar's height, nil for a gap.
  var sum: Double? { parts.map { $0.reduce(0, +) } }
}

/// The heat ramp step a category's segment takes: its own step, or the full hue's, and two steps
/// lighter while its bucket is open.
func segmentStep(_ category: KeelChartCategory, open: Bool, steps: Int) -> Int {
  let base = category.step ?? max(steps - 1, 0)
  return open ? max(base - 2, 0) : base
}

/// Bars stacked by category, one per bucket, from zero on an axis never cropped: minutes a week by
/// kind, or by format. Each category is a hue or a step of one, its segments a hairline apart. A
/// missing bucket is an empty dashed slot and its words sit above it; an open bucket is lighter, and
/// the marked one outlined in ink with its words in ink. A goal is a dashed line. VoiceOver reads
/// the app's title and summary, and Audio Graphs one series a category.
public struct KeelStackedBarChart: View {
  let buckets: [KeelStackedBucket]
  let categories: [KeelChartCategory]
  let goal: KeelChartGoal?
  let words: KeelChartWords
  @Environment(\.keelTokens) private var tokens

  /// Stacked bars for `buckets`, each part in its category of `categories`, with `goal`'s lines.
  public init(
    buckets: [KeelStackedBucket], categories: [KeelChartCategory],
    goal: KeelChartGoal? = nil, words: KeelChartWords
  ) {
    self.buckets = buckets
    self.categories = categories
    self.goal = goal
    self.words = words
  }

  var top: Double { barTop(buckets.map(\.sum), goal: goal) }

  var gap: CGFloat { buckets.count > 14 ? tokens.space.s2 : tokens.space.s6 }

  var hasTotals: Bool { buckets.contains { $0.total != nil } }

  var lineHeight: CGFloat {
    (tokens.type.size.section * tokens.type.lineHeight.standard).rounded(.up)
  }

  /// The words above the bars, the bars and the labels under them.
  public var body: some View {
    VStack(spacing: tokens.space.s4) {
      GeometryReader { geometry in
        plot(size: geometry.size)
      }
      .padding(.top, hasTotals ? lineHeight + tokens.space.s4 : 0)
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
    SeriesDescriptor(
      words: words, categories: buckets.map(\.spoken),
      series: categories.enumerated().map { index, category in
        SeriesDescriptor.Series(
          name: category.name,
          values: buckets.map { bucket in
            bucket.parts.flatMap { index < $0.count ? $0[index] : nil }
          })
      },
      labels: buckets.map { $0.parts == nil ? words.noEntry : $0.isOpen ? words.soFar : nil },
      range: 0...top, gridlines: goal?.lines ?? [])
  }

  func plot(size: CGSize) -> some View {
    let slot = size.width / CGFloat(max(buckets.count, 1))
    let half = Double(max(slot - gap, 1) / slot / 2)
    let hairline = Double(ChartStroke.hairline / max(size.height, 1)) * top
    let count = Double(buckets.count)
    return Chart {
      ForEach(Array(buckets.enumerated()), id: \.offset) { index, bucket in
        stack(index: Double(index), bucket: bucket, half: half, hairline: hairline)
      }
      ForEach(goal?.lines ?? [], id: \.self) { line in
        RuleMark(y: .value("Goal", line))
          .lineStyle(StrokeStyle(lineWidth: ChartStroke.hairline, dash: ChartStroke.dash))
          .foregroundStyle(Color(tokens.data.goal))
      }
    }
    .chartXScale(domain: -0.5...(count - 0.5))
    .chartYScale(domain: 0...top)
    .chartXAxis(.hidden)
    .chartYAxis(.hidden)
    .chartLegend(.hidden)
    .chartOverlay { proxy in
      overlay(proxy: proxy, half: half)
    }
  }

  /// The segments of one bucket from the bottom, each a hairline above the one under it; the top
  /// one rounded at its upper corners. A gap fills the slot.
  func stack(index: Double, bucket: KeelStackedBucket, half: Double, hairline: Double)
    -> some ChartContent
  {
    let segments = Self.segments(bucket.parts ?? [], hairline: hairline)
    let topIndex = segments.last?.index
    let radius = tokens.space.s2
    return ForEach(segments, id: \.index) { segment in
      let category = segment.index < categories.count ? categories[segment.index] : nil
      let step = category.map {
        segmentStep($0, open: bucket.isOpen, steps: tokens.data.heat($0.hue).count)
      }
      RectangleMark(
        xStart: .value("Start", index - half), xEnd: .value("End", index + half),
        yStart: .value("Low", segment.low), yEnd: .value("High", segment.high)
      )
      .foregroundStyle(
        category.map { tokens.ramp($0.hue, step ?? 0) } ?? Color(tokens.data.missing)
      )
      .clipShape(
        UnevenRoundedRectangle(
          topLeadingRadius: segment.index == topIndex ? radius : 0,
          topTrailingRadius: segment.index == topIndex ? radius : 0))
    }
  }

  /// The stack's segments in order, skipping parts of zero or less: each from the top of the one
  /// under it plus a hairline.
  static func segments(_ parts: [Double], hairline: Double) -> [StackSegment] {
    var segments: [StackSegment] = []
    var base = 0.0
    for (index, part) in parts.enumerated() where part > 0 {
      let low = segments.isEmpty ? base : min(base + hairline, base + part)
      segments.append(StackSegment(index: index, low: low, high: base + part))
      base += part
    }
    return segments
  }

  /// Each gap's slot and outline, the marked bucket's ink outline and every bucket's words above.
  func overlay(proxy: ChartProxy, half: Double) -> some View {
    GeometryReader { geometry in
      let frame = proxy.plotFrame.map { geometry[$0] } ?? .zero
      let radius = tokens.space.s2
      ForEach(Array(buckets.enumerated()), id: \.offset) { index, bucket in
        if let left = proxy.position(forX: Double(index) - half),
          let right = proxy.position(forX: Double(index) + half)
        {
          let sum = bucket.sum
          let y = sum.flatMap { proxy.position(forY: $0) } ?? 0
          let rect = CGRect(
            x: frame.minX + left, y: frame.minY + y, width: right - left,
            height: frame.height - y)
          if sum == nil {
            RoundedRectangle(cornerRadius: radius)
              .fill(Color(tokens.data.missing))
              .overlay(
                RoundedRectangle(cornerRadius: radius).strokeBorder(
                  Color(tokens.data.missingRing),
                  style: StrokeStyle(lineWidth: ChartStroke.hairline, dash: ChartStroke.dash))
              )
              .frame(width: rect.width, height: rect.height)
              .position(x: rect.midX, y: rect.midY)
          } else if bucket.isMarked, (sum ?? 0) > 0 {
            RoundedRectangle(cornerRadius: radius)
              .strokeBorder(Color(tokens.color.ink), lineWidth: ChartStroke.mark)
              .frame(width: rect.width, height: rect.height)
              .position(x: rect.midX, y: rect.midY)
          }
          if let total = bucket.total {
            Text(verbatim: total)
              .keelType(
                .section, weight: bucket.isMarked ? .semibold : .regular,
                lineHeight: tokens.type.lineHeight.standard
              )
              .monospacedDigit()
              .foregroundStyle(Color(bucket.isMarked ? tokens.color.ink : tokens.color.muted))
              .fixedSize()
              .position(x: rect.midX, y: rect.minY - tokens.space.s4 - lineHeight / 2)
          }
        }
      }
    }
  }
}

/// One segment of a stacked bar: its category and where it starts and ends on the value axis.
struct StackSegment: Equatable {
  let index: Int
  let low: Double
  let high: Double
}
