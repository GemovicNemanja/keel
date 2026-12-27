import Charts
import KeelDesign
import KeelDesignConfig
import SwiftUI

/// One bucket of a range chart: a span from a start to an end, such as from going to bed to waking.
public struct KeelRangeBucket: Sendable, Hashable {
  /// The words under the bucket; empty draws none.
  public var label: String
  /// Where the span starts and ends on the value axis, or nil when nothing was entered: a gap.
  public var range: ClosedRange<Double>?
  /// Whether the bucket's period is still running: drawn lighter.
  public var isOpen: Bool
  /// Whether the chart points at this bucket: in the full hue, outlined in ink.
  public var isMarked: Bool
  /// The bucket's name for VoiceOver; nil reads `label`.
  public var spokenLabel: String?

  /// A bucket spanning `range`, nil for a gap.
  public init(
    label: String, range: ClosedRange<Double>?, isOpen: Bool = false, isMarked: Bool = false,
    spokenLabel: String? = nil
  ) {
    self.label = label
    self.range = range
    self.isOpen = isOpen
    self.isMarked = isMarked
    self.spokenLabel = spokenLabel
  }

  var spoken: String { spokenLabel ?? label }
}

/// The heat ramp step a range bar takes: the marked bucket the full hue, an open one the lighter
/// step, the rest a step under the full hue.
func rangeStep(_ bucket: KeelRangeBucket, steps: Int) -> Int {
  let full = max(steps - 1, 0)
  if bucket.isOpen { return RampStep.under }
  return bucket.isMarked ? full : max(full - 1, 0)
}

/// A bar a bucket from where its span starts to where it ends, on a value axis that runs down the
/// way a day is read, the earlier value at the top: from going to bed to waking, a night a bar. A
/// missing bucket is an empty dashed slot the chart's full height. The app's ticks are grid lines
/// with its words beside them; the bucket labels sit under the bars. VoiceOver reads the app's title
/// and summary, and Audio Graphs each span's start and end.
public struct KeelRangeChart: View {
  let buckets: [KeelRangeBucket]
  let domain: ClosedRange<Double>
  let ticks: [KeelChartTick]
  let hue: DataHue
  let words: KeelChartWords
  @Environment(\.keelTokens) private var tokens

  /// Range bars for `buckets` in `hue` on a value axis spanning `domain`, earlier at the top, with
  /// the app's `ticks`.
  public init(
    buckets: [KeelRangeBucket], domain: ClosedRange<Double>, ticks: [KeelChartTick] = [],
    hue: DataHue, words: KeelChartWords
  ) {
    self.buckets = buckets
    self.domain = domain
    self.ticks = ticks
    self.hue = hue
    self.words = words
  }

  var gap: CGFloat { buckets.count > 14 ? tokens.space.s2 : tokens.space.s8 }

  /// The axis runs down, so the chart plots each value negated.
  var flipped: ClosedRange<Double> { -domain.upperBound...(-domain.lowerBound) }

  var flippedTicks: [KeelChartTick] {
    ticks.map { KeelChartTick(value: -$0.value, label: $0.label) }
  }

  /// The ticks, the bars and the labels under them.
  public var body: some View {
    VStack(spacing: tokens.space.s4) {
      HStack(spacing: tokens.space.s8) {
        if !ticks.isEmpty { TickLabels(ticks: flippedTicks, domain: flipped) }
        GeometryReader { geometry in plot(size: geometry.size) }
      }
      if buckets.contains(where: { !$0.label.isEmpty }) {
        HStack(spacing: tokens.space.s8) {
          // As wide as the ticks' column, so each label sits under its bar.
          if !ticks.isEmpty {
            TickLabels(ticks: flippedTicks, domain: flipped).frame(height: 0).hidden()
          }
          AxisLabels(
            labels: buckets.enumerated().map {
              AxisLabel(
                at: (Double($0.offset) + 0.5) / Double(max(buckets.count, 1)),
                text: $0.element.label, marked: $0.element.isMarked)
            })
        }
      }
    }
    .keelAnimates(.state, value: buckets)
    .chartAccessibility(descriptor)
  }

  var descriptor: SeriesDescriptor {
    SeriesDescriptor(
      words: words, categories: buckets.map(\.spoken),
      series: [
        .init(
          name: words.title, values: buckets.map { $0.range?.lowerBound },
          ends: buckets.map { $0.range?.upperBound })
      ],
      labels: buckets.map { $0.range == nil ? words.noEntry : $0.isOpen ? words.soFar : nil },
      range: domain, gridlines: inside.map(\.value))
  }

  /// The ticks strictly inside the axis: grid lines are drawn there and not at its ends.
  var inside: [KeelChartTick] {
    ticks.filter { $0.value > domain.lowerBound && $0.value < domain.upperBound }
  }

  func plot(size: CGSize) -> some View {
    let slot = size.width / CGFloat(max(buckets.count, 1))
    let half = Double(max(slot - gap, 1) / slot / 2)
    let count = Double(buckets.count)
    let steps = tokens.data.heat(hue).count
    return Chart {
      ForEach(inside, id: \.self) { tick in
        RuleMark(y: .value("Tick", -tick.value))
          .lineStyle(StrokeStyle(lineWidth: ChartStroke.hairline))
          .foregroundStyle(Color(tokens.data.grid))
      }
      ForEach(Array(buckets.enumerated()), id: \.offset) { index, bucket in
        RectangleMark(
          xStart: .value("Start", Double(index) - half),
          xEnd: .value("End", Double(index) + half),
          yStart: .value("From", -(bucket.range?.lowerBound ?? domain.lowerBound)),
          yEnd: .value("To", -(bucket.range?.upperBound ?? domain.upperBound))
        )
        .cornerRadius(tokens.space.s2)
        .foregroundStyle(
          bucket.range == nil
            ? Color(tokens.data.missing) : tokens.ramp(hue, rangeStep(bucket, steps: steps)))
      }
    }
    .chartXScale(domain: -0.5...(count - 0.5))
    .chartYScale(domain: flipped)
    .chartXAxis(.hidden)
    .chartYAxis(.hidden)
    .chartLegend(.hidden)
    .chartOverlay { proxy in outlines(proxy: proxy, half: half) }
  }

  /// The dashed outline of each gap and the ink outline of the marked bucket.
  func outlines(proxy: ChartProxy, half: Double) -> some View {
    GeometryReader { geometry in
      let frame = proxy.plotFrame.map { geometry[$0] } ?? .zero
      let radius = tokens.space.s2
      ForEach(Array(buckets.enumerated()), id: \.offset) { index, bucket in
        if bucket.range == nil || bucket.isMarked,
          let left = proxy.position(forX: Double(index) - half),
          let right = proxy.position(forX: Double(index) + half),
          let top = proxy.position(forY: -(bucket.range?.lowerBound ?? domain.lowerBound)),
          let bottom = proxy.position(forY: -(bucket.range?.upperBound ?? domain.upperBound))
        {
          let rect = CGRect(
            x: frame.minX + left, y: frame.minY + top, width: right - left, height: bottom - top)
          RoundedRectangle(cornerRadius: radius)
            .strokeBorder(
              Color(bucket.range == nil ? tokens.data.missingRing : tokens.color.ink),
              style: bucket.range == nil
                ? StrokeStyle(lineWidth: ChartStroke.hairline, dash: ChartStroke.dash)
                : StrokeStyle(lineWidth: ChartStroke.mark)
            )
            .frame(width: rect.width, height: rect.height)
            .position(x: rect.midX, y: rect.midY)
        }
      }
    }
  }
}

/// Values as dots along one strip, such as a week of bedtimes: how much they spread and how many
/// fall in the usual window, a band in the hue's lightest step. Dots alternate between two lanes so
/// close values stay apart; the marked one is ringed in ink. A bucket with no value has no dot. The
/// app's ticks sit under the strip.
public struct KeelDotStrip: View {
  let points: [KeelChartBucket]
  let band: ClosedRange<Double>?
  let domain: ClosedRange<Double>
  let ticks: [KeelChartTick]
  let hue: DataHue
  let words: KeelChartWords
  @Environment(\.keelTokens) private var tokens

  /// Dots for `points` in `hue` along a strip spanning `domain`, with `band` behind them and the
  /// app's `ticks` under it.
  public init(
    points: [KeelChartBucket], band: ClosedRange<Double>? = nil, domain: ClosedRange<Double>,
    ticks: [KeelChartTick] = [], hue: DataHue, words: KeelChartWords
  ) {
    self.points = points
    self.band = band
    self.domain = domain
    self.ticks = ticks
    self.hue = hue
    self.words = words
  }

  var span: Double { max(domain.upperBound - domain.lowerBound, .ulpOfOne) }

  /// The strip and the ticks under it.
  public var body: some View {
    VStack(spacing: tokens.space.s4) {
      strip.frame(height: tokens.space.s20)
      if !ticks.isEmpty {
        AxisLabels(
          labels: ticks.map {
            AxisLabel(at: ($0.value - domain.lowerBound) / span, text: $0.label, marked: false)
          })
      }
    }
    .keelAnimates(.state, value: points)
    .chartAccessibility(descriptor)
  }

  var descriptor: ChartDescriptor {
    ChartDescriptor(
      words: words, buckets: points, goal: band.map { .band($0) }, range: domain,
      continuous: false)
  }

  var strip: some View {
    let lane = Double(tokens.space.s4)
    return Chart {
      if let band {
        RectangleMark(
          xStart: .value("Low", band.lowerBound), xEnd: .value("High", band.upperBound),
          yStart: .value("Bottom", -2 * lane), yEnd: .value("Top", 2 * lane)
        )
        .cornerRadius(tokens.radius.sm)
        .foregroundStyle(tokens.ramp(hue, RampStep.band))
      }
      ForEach(Array(points.enumerated()), id: \.offset) { index, point in
        if let value = point.value {
          PointMark(
            x: .value("Value", value), y: .value("Lane", index % 2 == 0 ? lane : -lane)
          )
          .symbolSize(tokens.space.s8 * tokens.space.s8)
          .foregroundStyle(tokens.hue(hue))
        }
      }
    }
    .chartXScale(domain: domain)
    .chartYScale(domain: -2 * lane...2 * lane)
    .chartXAxis(.hidden)
    .chartYAxis(.hidden)
    .chartLegend(.hidden)
    .chartPlotStyle { plot in
      plot.background(
        RoundedRectangle(cornerRadius: tokens.radius.sm).fill(Color(tokens.color.inset)))
    }
    .chartOverlay { proxy in rings(proxy: proxy, lane: lane) }
  }

  /// The ink ring round the marked dot.
  func rings(proxy: ChartProxy, lane: Double) -> some View {
    GeometryReader { geometry in
      let frame = proxy.plotFrame.map { geometry[$0] } ?? .zero
      ForEach(Array(points.enumerated()), id: \.offset) { index, point in
        if point.isMarked, let value = point.value,
          let x = proxy.position(forX: value),
          let y = proxy.position(forY: index % 2 == 0 ? lane : -lane)
        {
          Circle()
            .strokeBorder(Color(tokens.color.ink), lineWidth: ChartStroke.hairline)
            .frame(
              width: tokens.space.s8 + 2 * ChartStroke.hairline,
              height: tokens.space.s8 + 2 * ChartStroke.hairline
            )
            .position(x: frame.minX + x, y: frame.minY + y)
        }
      }
    }
  }
}
