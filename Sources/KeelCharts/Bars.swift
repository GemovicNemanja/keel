import Charts
import KeelDesign
import KeelDesignConfig
import SwiftUI

/// How one bucket of a bar chart is drawn.
enum BarShape: Equatable {
  /// A bar to the value, in the full hue or the lighter step.
  case bar(Double, light: Bool)
  /// A logged zero: a stub, so it never looks like a gap.
  case zero
  /// No entry: an empty slot with a dashed outline, the chart's full height.
  case gap

  /// How `bucket` is drawn under `goal`: a gap stays a gap; an open bucket and a bucket under an
  /// "at least" goal take the lighter step; under an "at most" goal every bar keeps the full hue.
  init(_ bucket: KeelChartBucket, goal: KeelChartGoal?) {
    guard let value = bucket.value else {
      self = .gap
      return
    }
    guard value > 0 else {
      self = .zero
      return
    }
    var under = false
    if case .atLeast(let target) = goal { under = value < target }
    self = .bar(value, light: bucket.isOpen || under)
  }
}

/// Bars, one per bucket, from zero on an axis never cropped: 7 days in a tile or 30 in a panel,
/// the same view at the width the app gives it. A missing bucket is an empty dashed slot, a logged
/// zero a stub; an open bucket is lighter and the marked one outlined in ink with its label in ink.
/// An "at least" goal is a dashed line, with the buckets under it lighter; an "at most" goal is a
/// dashed line with every bar in the full hue; a band sits behind the bars. The app's words for
/// the goal, when given, sit at the line's end. VoiceOver reads the app's title and summary, and
/// Audio Graphs the buckets.
public struct KeelBarChart: View {
  let buckets: [KeelChartBucket]
  let goal: KeelChartGoal?
  let goalLabel: String?
  let hue: DataHue
  let words: KeelChartWords
  @Environment(\.keelTokens) private var tokens

  /// Bars for `buckets` in `hue`, with `goal` drawn and labelled `goalLabel` when given.
  public init(
    buckets: [KeelChartBucket], goal: KeelChartGoal? = nil, goalLabel: String? = nil,
    hue: DataHue, words: KeelChartWords
  ) {
    self.buckets = buckets
    self.goal = goal
    self.goalLabel = goalLabel
    self.hue = hue
    self.words = words
  }

  var top: Double { barTop(buckets.map(\.value), goal: goal) }

  /// The space between two bars: wide for a week or two, narrow for a month.
  var gap: CGFloat { buckets.count > 14 ? tokens.space.s2 : tokens.space.s6 }

  /// The bars and the labels under them.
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

  var descriptor: ChartDescriptor {
    ChartDescriptor(words: words, buckets: buckets, goal: goal, range: 0...top, continuous: false)
  }

  func plot(size: CGSize) -> some View {
    let slot = size.width / CGFloat(max(buckets.count, 1))
    let half = Double(max(slot - gap, 1) / slot / 2)
    let stub = Double(tokens.space.s2 / max(size.height, 1)) * top
    let count = Double(buckets.count)
    return Chart {
      if case .band(let range) = goal { band(range, count: count) }
      ForEach(Array(buckets.enumerated()), id: \.offset) { index, bucket in
        bar(index: Double(index), shape: BarShape(bucket, goal: goal), half: half, stub: stub)
      }
      if let goal, !isBand(goal) {
        ForEach(goal.lines, id: \.self) { line in goalLine(line) }
      }
    }
    .chartXScale(domain: -0.5...(count - 0.5))
    .chartYScale(domain: 0...top)
    .chartXAxis(.hidden)
    .chartYAxis(.hidden)
    .chartLegend(.hidden)
    .chartOverlay { proxy in
      outlines(proxy: proxy, half: half)
    }
  }

  func isBand(_ goal: KeelChartGoal) -> Bool {
    if case .band = goal { return true }
    return false
  }

  func band(_ range: ClosedRange<Double>, count: Double) -> some ChartContent {
    RectangleMark(
      xStart: .value("Start", -0.5), xEnd: .value("End", count - 0.5),
      yStart: .value("Low", range.lowerBound), yEnd: .value("High", range.upperBound)
    )
    .foregroundStyle(tokens.ramp(hue, RampStep.band))
  }

  @ChartContentBuilder
  func bar(index: Double, shape: BarShape, half: Double, stub: Double) -> some ChartContent {
    let start = index - half
    let end = index + half
    switch shape {
    case .bar(let value, let light):
      RectangleMark(
        xStart: .value("Start", start), xEnd: .value("End", end),
        yStart: .value("Zero", 0.0), yEnd: .value("Value", value)
      )
      .cornerRadius(tokens.space.s2)
      .foregroundStyle(light ? tokens.ramp(hue, RampStep.under) : tokens.hue(hue))
    case .zero:
      RectangleMark(
        xStart: .value("Start", start), xEnd: .value("End", end),
        yStart: .value("Zero", 0.0), yEnd: .value("Stub", stub)
      )
      .foregroundStyle(Color(tokens.color.muted))
    case .gap:
      RectangleMark(
        xStart: .value("Start", start), xEnd: .value("End", end),
        yStart: .value("Zero", 0.0), yEnd: .value("Top", top)
      )
      .cornerRadius(tokens.space.s2)
      .foregroundStyle(Color(tokens.data.missing))
    }
  }

  func goalLine(_ value: Double) -> some ChartContent {
    RuleMark(y: .value("Goal", value))
      .lineStyle(StrokeStyle(lineWidth: ChartStroke.hairline, dash: ChartStroke.dash))
      .foregroundStyle(Color(tokens.data.goal))
  }

  /// The dashed outline of each gap, the ink outline of the marked bucket and the goal's words,
  /// placed by the chart's own scales.
  func outlines(proxy: ChartProxy, half: Double) -> some View {
    GeometryReader { geometry in
      let frame = proxy.plotFrame.map { geometry[$0] } ?? .zero
      let radius = tokens.space.s2
      ForEach(Array(buckets.enumerated()), id: \.offset) { index, bucket in
        let shape = BarShape(bucket, goal: goal)
        if let left = proxy.position(forX: Double(index) - half),
          let right = proxy.position(forX: Double(index) + half),
          shape == .gap || bucket.isMarked
        {
          let height = shape == .gap ? frame.height : barHeight(shape, proxy: proxy, frame: frame)
          let rect = CGRect(
            x: frame.minX + left, y: frame.maxY - height, width: right - left, height: height)
          if shape == .gap {
            RoundedRectangle(cornerRadius: radius)
              .strokeBorder(
                Color(tokens.data.missingRing),
                style: StrokeStyle(lineWidth: ChartStroke.hairline, dash: ChartStroke.dash)
              )
              .frame(width: rect.width, height: rect.height)
              .position(x: rect.midX, y: rect.midY)
          } else {
            RoundedRectangle(cornerRadius: radius)
              .strokeBorder(Color(tokens.color.ink), lineWidth: ChartStroke.mark)
              .frame(width: rect.width, height: rect.height)
              .position(x: rect.midX, y: rect.midY)
          }
        }
      }
      if let goalLabel, let line = goal?.top, let y = proxy.position(forY: line) {
        Text(verbatim: goalLabel).keelType(.section, lineHeight: tokens.type.lineHeight.standard)
          .monospacedDigit()
          .foregroundStyle(Color(tokens.color.muted))
          .fixedSize()
          .frame(width: frame.width, alignment: .trailing)
          .alignmentGuide(.bottom) { $0[.bottom] }
          .position(x: frame.midX, y: frame.minY + y - tokens.space.s8)
      }
    }
  }

  func barHeight(_ shape: BarShape, proxy: ChartProxy, frame: CGRect) -> CGFloat {
    let value: Double
    switch shape {
    case .bar(let amount, _): value = amount
    case .zero: return tokens.space.s2
    case .gap: return frame.height
    }
    guard let y = proxy.position(forY: value) else { return 0 }
    return frame.height - y
  }
}

/// A label under a chart's axis at a fraction of its width, with the app's words under it when
/// given.
struct AxisLabel: Equatable {
  let at: Double
  let text: String
  let marked: Bool
  var detail: String? = nil
}

/// Labels under a chart, each centred under its place and kept inside the chart's width: the
/// first may start at the leading edge and the last end at the trailing one.
struct AxisLabels: View {
  let labels: [AxisLabel]
  @Environment(\.keelTokens) private var tokens

  var body: some View {
    GeometryReader { geometry in
      let width = geometry.size.width
      ZStack(alignment: .topLeading) {
        // Holds the stack's leading edge at the chart's, so each label's place is its own.
        Color.clear.frame(width: width, height: 1)
        ForEach(Array(labels.enumerated()), id: \.offset) { _, label in
          if !label.text.isEmpty || label.detail != nil {
            VStack(spacing: tokens.space.s2) {
              Text(verbatim: label.text)
                .keelType(
                  .section, weight: label.marked ? .semibold : .regular,
                  lineHeight: tokens.type.lineHeight.standard
                )
                .foregroundStyle(
                  Color(
                    label.marked
                      ? tokens.color.ink
                      : label.detail == nil ? tokens.color.muted : tokens.color.body))
              if let detail = label.detail {
                Text(verbatim: detail)
                  .keelType(.section, lineHeight: tokens.type.lineHeight.standard)
                  .monospacedDigit()
                  .foregroundStyle(Color(tokens.color.muted))
              }
            }
            .fixedSize()
            .alignmentGuide(.leading) { size in
              -min(max(width * label.at - size.width / 2, 0), max(width - size.width, 0))
            }
          }
        }
      }
      .frame(width: width, alignment: .topLeading)
    }
    .frame(height: height)
  }

  /// One line, or two with the gap between them when any label has the app's words under it.
  var height: CGFloat {
    labels.contains { $0.detail != nil } ? lineHeight * 2 + tokens.space.s2 : lineHeight
  }

  var lineHeight: CGFloat {
    (tokens.type.size.section * tokens.type.lineHeight.standard).rounded(.up)
  }
}
