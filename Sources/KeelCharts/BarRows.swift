import KeelDesign
import KeelDesignConfig
import SwiftUI

/// One row of horizontal bars: a name, the app's words for its value, and a bar along a shared
/// scale.
public struct KeelBarRow: Sendable, Hashable {
  /// The row's name: "Last 30 days", "Mon".
  public var name: String
  /// Its value along the rows' scale, or nil when nothing was entered: a dashed empty track, never
  /// zero.
  public var value: Double?
  /// The app's words for the value: "88%", "avg 3.9 · 46 days".
  public var detail: String
  /// The app's words under the bar, when it gives them: "53 of 60 due days".
  public var caption: String?
  /// The bar's hue.
  public var hue: DataHue
  /// The step of the hue's ramp the bar takes, 0 the lightest, to set a row beside another; nil is
  /// the full hue.
  public var step: Int?

  /// A row named `name` with `value` read as `detail`, in `hue` at `step`.
  public init(
    name: String, value: Double?, detail: String, caption: String? = nil, hue: DataHue,
    step: Int? = nil
  ) {
    self.name = name
    self.value = value
    self.detail = detail
    self.caption = caption
    self.hue = hue
    self.step = step
  }
}

/// How bar rows are laid out.
public enum KeelBarRowLayout: Sendable, Hashable {
  /// The name and the words above each bar, the caption under it: a few rows compared.
  case stacked
  /// The name before each bar and the words after it, one line a row: a row a weekday.
  case inline
}

/// Horizontal bars along one scale, a row each, to set values side by side: rates over two periods,
/// days with and without a tag, this year against last. Each bar fills its track from the scale's
/// start; a row with no value keeps an empty track. The app's ticks sit under the rows. VoiceOver
/// reads the app's title and summary, and Audio Graphs each row.
public struct KeelBarRows: View {
  let rows: [KeelBarRow]
  let scale: ClosedRange<Double>
  let ticks: [KeelChartTick]
  let layout: KeelBarRowLayout
  let words: KeelChartWords
  @Environment(\.keelTokens) private var tokens

  /// `rows` along `scale`, laid out as `layout`, with the app's `ticks` under them.
  public init(
    rows: [KeelBarRow], scale: ClosedRange<Double>, ticks: [KeelChartTick] = [],
    layout: KeelBarRowLayout = .stacked, words: KeelChartWords
  ) {
    self.rows = rows
    self.scale = scale
    self.ticks = ticks
    self.layout = layout
    self.words = words
  }

  var length: Double { max(scale.upperBound - scale.lowerBound, .ulpOfOne) }

  /// The share of the track a value fills, within it.
  func fill(_ value: Double?) -> Double {
    guard let value else { return 0 }
    return min(max((value - scale.lowerBound) / length, 0), 1)
  }

  /// The rows and the ticks under them.
  public var body: some View {
    VStack(alignment: .leading, spacing: layout == .stacked ? tokens.space.s12 : tokens.space.s8) {
      switch layout {
      case .stacked:
        ForEach(Array(rows.enumerated()), id: \.offset) { _, row in stacked(row) }
      case .inline:
        Grid(
          alignment: .leading, horizontalSpacing: tokens.space.s8, verticalSpacing: tokens.space.s8
        ) {
          ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
            GridRow {
              Text(verbatim: row.name).keelType(.section)
                .foregroundStyle(Color(tokens.color.body))
              track(row, height: tokens.space.s8)
              Text(verbatim: row.detail).keelType(.section).monospacedDigit()
                .foregroundStyle(Color(tokens.color.body))
                .gridColumnAlignment(.trailing)
            }
          }
        }
      }
      if !ticks.isEmpty {
        AxisLabels(
          labels: ticks.map {
            AxisLabel(at: ($0.value - scale.lowerBound) / length, text: $0.label, marked: false)
          })
      }
    }
    .keelAnimates(.state, value: rows)
    .chartAccessibility(descriptor)
  }

  func stacked(_ row: KeelBarRow) -> some View {
    VStack(alignment: .leading, spacing: tokens.space.s4) {
      HStack(alignment: .firstTextBaseline) {
        Text(verbatim: row.name).keelType(.caption, weight: .medium)
          .foregroundStyle(Color(tokens.color.ink))
        Spacer(minLength: tokens.space.s8)
        Text(verbatim: row.detail).keelType(.section).monospacedDigit()
          .foregroundStyle(Color(tokens.color.muted))
      }
      track(row, height: tokens.space.s6)
      if let caption = row.caption {
        Text(verbatim: caption).keelType(.section).monospacedDigit()
          .foregroundStyle(Color(tokens.color.muted))
      }
    }
  }

  func track(_ row: KeelBarRow, height: CGFloat) -> some View {
    GeometryReader { geometry in
      ZStack(alignment: .leading) {
        if row.value == nil {
          // No entry: the gap's dashed outline, so it never reads as zero.
          Capsule().fill(Color(tokens.data.missing))
            .overlay(
              Capsule().strokeBorder(
                Color(tokens.data.missingRing),
                style: StrokeStyle(lineWidth: ChartStroke.hairline, dash: ChartStroke.dash)))
        } else {
          Capsule().fill(Color(tokens.color.inset))
        }
        if row.value != nil {
          Capsule()
            .fill(row.step.map { tokens.ramp(row.hue, $0) } ?? tokens.hue(row.hue))
            .frame(width: geometry.size.width * fill(row.value))
        }
      }
    }
    .frame(height: height)
  }

  var descriptor: ChartDescriptor {
    ChartDescriptor(
      words: words,
      buckets: rows.map { KeelChartBucket(label: $0.name, value: $0.value) },
      goal: nil, range: scale, continuous: false, pointLabels: rows.map(\.detail))
  }
}

/// How regularly something is done, as a tile: its name after a glyph in its hue, the app's score
/// with how it moved, a spark line of the score over time, and the app's sentence on what the score
/// counts. Every word and number is the app's.
public struct KeelConsistencyTile: View {
  let label: String
  let glyph: KeelGlyph?
  let hue: DataHue
  let value: String
  let delta: KeelMetricDelta?
  let trend: [KeelChartBucket]
  let sentence: String
  let words: KeelChartWords
  @Environment(\.keelTokens) private var tokens

  /// A tile named `label` showing `value` and `delta`, the score's `trend` as a spark line, and
  /// `sentence` under it; `words` read the spark line.
  public init(
    label: String, glyph: KeelGlyph? = nil, hue: DataHue, value: String,
    delta: KeelMetricDelta? = nil, trend: [KeelChartBucket], sentence: String,
    words: KeelChartWords
  ) {
    self.label = label
    self.glyph = glyph
    self.hue = hue
    self.value = value
    self.delta = delta
    self.trend = trend
    self.sentence = sentence
    self.words = words
  }

  /// The name, the score and its change, the spark line and the sentence on the tile.
  public var body: some View {
    VStack(alignment: .leading, spacing: tokens.space.s6) {
      HStack(spacing: tokens.space.s6) {
        if let glyph {
          GlyphView(glyph, size: tokens.line(.section, weight: .medium), color: tokens.hue(hue))
        }
        Text(verbatim: label).keelType(.section, weight: .medium)
          .foregroundStyle(Color(tokens.color.muted))
          .lineLimit(1)
      }
      HStack(alignment: .firstTextBaseline, spacing: tokens.space.s6) {
        Text(verbatim: value).keelType(.metric, weight: .semibold)
          .tracking(tokens.type.tracking.title)
          .monospacedDigit()
          .foregroundStyle(Color(tokens.color.ink))
          .keelNumber(value)
        if let delta {
          HStack(spacing: tokens.space.s2) {
            if let glyph = delta.glyph {
              GlyphView(
                glyph, size: tokens.line(.section, weight: .medium),
                color: Color(tokens.color.body))
            }
            Text(verbatim: "\(delta.words) \(delta.period)").keelType(.section, weight: .medium)
              .monospacedDigit()
              .foregroundStyle(Color(tokens.color.body))
          }
        }
      }
      KeelLineChart(points: trend, style: .spark, hue: hue, words: words)
        .frame(height: tokens.space.s24 + tokens.space.s4)
      Text(verbatim: sentence).keelType(.caption, lineHeight: tokens.type.lineHeight.standard)
        .foregroundStyle(Color(tokens.color.body))
        .fixedSize(horizontal: false, vertical: true)
    }
    .padding(tokens.space.s12)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(RoundedRectangle(cornerRadius: tokens.radius.lg).fill(Color(tokens.color.surface)))
    .overlay(
      RoundedRectangle(cornerRadius: tokens.radius.lg)
        .strokeBorder(Color(tokens.color.edge), lineWidth: ChartStroke.hairline)
    )
    .accessibilityElement(children: .contain)
  }
}
