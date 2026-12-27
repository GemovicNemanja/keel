import KeelDesign
import KeelDesignConfig
import SwiftUI

/// How one bucket of count circles is drawn.
enum CountShape: Equatable {
  /// A count over zero: a circle filled in the hue, or in the lighter step while open.
  case filled(light: Bool)
  /// A logged zero: a ring in the hue, so it never looks like a gap or a count.
  case zero
  /// No entry: an empty circle with a dashed outline and no number.
  case gap

  /// How `bucket` is drawn: a gap stays a gap, a zero is a ring, a count fills the circle.
  init(_ bucket: KeelChartBucket) {
    guard let value = bucket.value else {
      self = .gap
      return
    }
    self = value > 0 ? .filled(light: bucket.isOpen) : .zero
  }
}

/// A count a bucket as a number in a circle, `space.16` twice across, the app's label under each:
/// how many on each of the last days. A count over zero fills the circle in the hue with the number
/// in the surface colour; a logged zero is a ring in the hue with its number; no entry is the gap's
/// empty circle with a dashed outline and no number. An open bucket's count takes the lighter step
/// and its number the ink; the marked one is ringed in ink a step outside, its label in ink. Nothing
/// is judged by colour: a count is the hue whether it is high or low. VoiceOver reads the app's
/// title and summary, and Audio Graphs the counts.
public struct KeelCountCircles: View {
  let buckets: [KeelChartBucket]
  let hue: DataHue
  let count: @Sendable (Double) -> String
  let words: KeelChartWords
  @Environment(\.keelTokens) private var tokens

  /// A circle for each of `buckets` in `hue`, its number written by the app's `count`.
  public init(
    buckets: [KeelChartBucket], hue: DataHue, count: @escaping @Sendable (Double) -> String,
    words: KeelChartWords
  ) {
    self.buckets = buckets
    self.hue = hue
    self.count = count
    self.words = words
  }

  var diameter: CGFloat { tokens.space.s16 * 2 }

  /// The circles side by side across the width, each over its label.
  public var body: some View {
    HStack(alignment: .top, spacing: tokens.space.s6) {
      ForEach(Array(buckets.enumerated()), id: \.offset) { _, bucket in
        VStack(spacing: tokens.space.s6) {
          circle(bucket)
          Text(verbatim: bucket.label)
            .keelType(
              .section, weight: bucket.isMarked ? .medium : .regular,
              lineHeight: tokens.type.lineHeight.standard
            )
            .foregroundStyle(Color(bucket.isMarked ? tokens.color.ink : tokens.color.muted))
            .fixedSize()
        }
        .frame(maxWidth: .infinity)
      }
    }
    .keelAnimates(.state, value: buckets)
    .chartAccessibility(descriptor)
  }

  var descriptor: ChartDescriptor {
    let highest = buckets.compactMap(\.value).max() ?? 0
    return ChartDescriptor(
      words: words, buckets: buckets, goal: nil, range: 0...max(highest, 1), continuous: false)
  }

  func circle(_ bucket: KeelChartBucket) -> some View {
    let shape = CountShape(bucket)
    return ZStack {
      switch shape {
      case .filled(let light):
        Circle().fill(light ? tokens.ramp(hue, RampStep.under) : tokens.hue(hue))
      case .zero:
        Circle().strokeBorder(tokens.hue(hue), lineWidth: ChartStroke.mark)
      case .gap:
        Circle().fill(Color(tokens.data.missing))
          .overlay(
            Circle().strokeBorder(
              Color(tokens.data.missingRing),
              style: StrokeStyle(lineWidth: ChartStroke.hairline, dash: ChartStroke.dash)))
      }
      if let value = bucket.value {
        Text(verbatim: count(value))
          .keelType(.caption, weight: .medium, lineHeight: tokens.type.lineHeight.standard)
          .monospacedDigit()
          .foregroundStyle(numberColor(shape))
          .fixedSize()
      }
    }
    .frame(width: diameter, height: diameter)
    .overlay {
      if bucket.isMarked {
        let ring = diameter + 2 * (tokens.space.s2 + ChartStroke.hairline)
        Circle().strokeBorder(Color(tokens.color.ink), lineWidth: ChartStroke.hairline)
          .frame(width: ring, height: ring)
      }
    }
  }

  func numberColor(_ shape: CountShape) -> Color {
    switch shape {
    case .filled(let light): Color(light ? tokens.color.ink : tokens.color.surface)
    case .zero, .gap: Color(tokens.color.body)
    }
  }
}

/// A value on a short scale as a row of segments, such as 4 of 10: the segments up to the value in
/// the hue, the rest in the empty fill, `space.6` tall and `space.2` apart. With no value every
/// segment is empty, and the app's words beside it say there is no entry; while open the filled
/// segments take the lighter step. It sits in a tile's footer under the app's value and words.
/// VoiceOver reads the app's title and summary.
public struct KeelSegmentMeter: View {
  let value: Double?
  let scale: ClosedRange<Double>
  let segments: Int
  let isOpen: Bool
  let hue: DataHue
  let title: String
  let summary: String
  @Environment(\.keelTokens) private var tokens

  /// `segments` segments across `scale`, filled up to `value` in `hue`; nil fills none.
  public init(
    value: Double?, scale: ClosedRange<Double>, segments: Int, isOpen: Bool = false,
    hue: DataHue, title: String, summary: String
  ) {
    self.value = value
    self.scale = scale
    self.segments = max(segments, 1)
    self.isOpen = isOpen
    self.hue = hue
    self.title = title
    self.summary = summary
  }

  /// How many of `segments` segments `value` fills on `scale`: its share of the scale, to the
  /// nearest segment, none for no value.
  static func filled(_ value: Double?, scale: ClosedRange<Double>, segments: Int) -> Int {
    guard let value else { return 0 }
    let span = scale.upperBound - scale.lowerBound
    guard span > 0 else { return 0 }
    let share = min(max((value - scale.lowerBound) / span, 0), 1)
    return Int((share * Double(segments)).rounded())
  }

  /// The segments across the width.
  public var body: some View {
    let filled = Self.filled(value, scale: scale, segments: segments)
    HStack(spacing: tokens.space.s2) {
      ForEach(0..<segments, id: \.self) { index in
        RoundedRectangle(cornerRadius: ChartStroke.hairline)
          .fill(
            index < filled
              ? (isOpen ? tokens.ramp(hue, RampStep.under) : tokens.hue(hue))
              : Color(tokens.data.empty)
          )
          .frame(height: tokens.space.s6)
      }
    }
    .keelAnimates(.state, value: filled)
    .figureAccessibility(title: title, summary: summary)
  }
}
