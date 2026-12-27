import KeelDesign
import KeelDesignConfig
import SwiftUI

/// A streak at a glance on the raised fill: a glyph in the tracker's hue, the app's count, what it
/// keeps in reserve, and a notice in the warning tone when the run needs an entry soon. The words
/// carry every meaning; the glyph and its hue only mark the badge as a streak.
public struct KeelStreakBadge: View {
  let count: String
  let detail: String?
  let notice: String?
  let glyph: KeelGlyph
  let hue: DataHue
  @Environment(\.keelTokens) private var tokens

  /// A badge reading `count`, then `detail` and `notice` when given, led by `glyph` in `hue`.
  public init(
    count: String, detail: String? = nil, notice: String? = nil, glyph: KeelGlyph = .flame,
    hue: DataHue
  ) {
    self.count = count
    self.detail = detail
    self.notice = notice
    self.glyph = glyph
    self.hue = hue
  }

  /// The glyph, the count, the detail and the notice.
  public var body: some View {
    HStack(spacing: tokens.space.s6) {
      GlyphView(glyph, size: tokens.line(.caption, weight: .semibold), color: tokens.hue(hue))
      Text(verbatim: count).keelType(.caption, weight: .semibold).monospacedDigit()
        .foregroundStyle(Color(tokens.color.ink))
      if let detail {
        Text(verbatim: "\u{00B7}").keelType(.caption).foregroundStyle(Color(tokens.color.muted))
        Text(verbatim: detail).keelType(.section).monospacedDigit()
          .foregroundStyle(Color(tokens.color.muted))
          .padding(.trailing, tokens.space.s4)
      }
      if let notice {
        HStack(spacing: tokens.space.s4) {
          GlyphView(
            .warning, size: tokens.line(.section, weight: .medium), color: Color(tokens.color.warn))
          Text(verbatim: notice).keelType(.section, weight: .medium).monospacedDigit()
            .foregroundStyle(Color(tokens.color.warn))
        }
        .padding(.horizontal, tokens.space.s6)
        .frame(height: tokens.space.s20)
        .background(
          RoundedRectangle(cornerRadius: tokens.radius.sm).fill(Color(tokens.color.warnBg)))
      }
    }
    .fixedSize()
    .padding(.leading, tokens.space.s8)
    .padding(.trailing, tokens.space.s4)
    .frame(height: tokens.space.s24 + tokens.space.s4)
    .background(RoundedRectangle(cornerRadius: tokens.radius.md).fill(Color(tokens.color.raised)))
    .accessibilityElement(children: .combine)
  }
}

/// A run's number in a tile: the current run or the best, its name after an optional glyph in the
/// tracker's hue, the number, and the app's words under it, such as "due days in a row" and since
/// when.
public struct KeelStreakTile: View {
  let title: String
  let value: String
  let caption: String
  let glyph: KeelGlyph?
  let hue: DataHue
  @Environment(\.keelTokens) private var tokens

  /// A tile named `title` showing `value` over `caption`, led by `glyph` in `hue` when given.
  public init(
    title: String, value: String, caption: String, glyph: KeelGlyph? = nil, hue: DataHue
  ) {
    self.title = title
    self.value = value
    self.caption = caption
    self.glyph = glyph
    self.hue = hue
  }

  /// The name, the number and the words under it on the tile.
  public var body: some View {
    VStack(alignment: .leading, spacing: tokens.space.s2) {
      HStack(spacing: tokens.space.s4) {
        if let glyph {
          GlyphView(glyph, size: tokens.line(.caption, weight: .medium), color: tokens.hue(hue))
        }
        Text(verbatim: title).keelType(.caption, weight: .medium)
          .foregroundStyle(Color(tokens.color.body))
      }
      Text(verbatim: value).keelType(
        .metric, weight: .semibold, lineHeight: tokens.type.lineHeight.tight
      )
      .monospacedDigit()
      .foregroundStyle(Color(tokens.color.ink))
      .keelNumber(value)
      Text(verbatim: caption).keelType(.section, lineHeight: tokens.type.lineHeight.standard)
        .foregroundStyle(Color(tokens.color.muted))
        .fixedSize(horizontal: false, vertical: true)
    }
    .padding(tokens.space.s12)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(RoundedRectangle(cornerRadius: tokens.radius.lg).fill(Color(tokens.color.surface)))
    .overlay(
      RoundedRectangle(cornerRadius: tokens.radius.lg)
        .strokeBorder(Color(tokens.color.edge), lineWidth: ChartStroke.hairline)
    )
    .accessibilityElement(children: .combine)
  }
}

/// One run of a streak on its track.
public struct KeelStreakRun: Sendable, Hashable {
  /// What the run is.
  public enum Kind: Sendable, Hashable {
    /// An earlier run, kept after the miss that ended it: the hue's lighter step.
    case earlier
    /// A stretch paused on purpose, which broke no run: the hue's pale step.
    case paused
    /// The best run: the full hue.
    case best
    /// The run still going: the full hue.
    case current
  }

  /// Where it starts and ends along the track's span.
  public var range: ClosedRange<Double>
  /// What it is.
  public var kind: Kind

  /// A run of `kind` over `range`.
  public init(range: ClosedRange<Double>, kind: Kind) {
    self.range = range
    self.kind = kind
  }
}

/// Every run of a streak along one track, kept after the miss that ended each: earlier runs in a
/// lighter step, paused stretches pale, the best and the current run in the full hue. The app's
/// ticks sit under the track. VoiceOver reads the app's title and summary.
public struct KeelStreakRuns: View {
  let runs: [KeelStreakRun]
  let span: ClosedRange<Double>
  let ticks: [KeelChartTick]
  let hue: DataHue
  let title: String
  let summary: String
  @Environment(\.keelTokens) private var tokens

  /// `runs` along a track spanning `span` in `hue`, with the app's `ticks`, read as `title` and
  /// `summary`.
  public init(
    runs: [KeelStreakRun], span: ClosedRange<Double>, ticks: [KeelChartTick] = [], hue: DataHue,
    title: String, summary: String
  ) {
    self.runs = runs
    self.span = span
    self.ticks = ticks
    self.hue = hue
    self.title = title
    self.summary = summary
  }

  var length: Double { max(span.upperBound - span.lowerBound, .ulpOfOne) }

  /// The track, its runs and the ticks under it.
  public var body: some View {
    VStack(alignment: .leading, spacing: tokens.space.s6) {
      Text(verbatim: title).keelType(.section).foregroundStyle(Color(tokens.color.muted))
      GeometryReader { geometry in
        let width = geometry.size.width
        ZStack(alignment: .leading) {
          RoundedRectangle(cornerRadius: tokens.space.s2).fill(Color(tokens.color.inset))
          ForEach(Array(runs.enumerated()), id: \.offset) { _, run in
            let start = (run.range.lowerBound - span.lowerBound) / length
            let end = (run.range.upperBound - span.lowerBound) / length
            RoundedRectangle(cornerRadius: tokens.space.s2)
              .fill(tokens.ramp(hue, step(run.kind)))
              .frame(width: max(width * (end - start), ChartStroke.mark))
              .offset(x: width * start)
          }
        }
      }
      .frame(height: tokens.space.s12)
      if !ticks.isEmpty {
        AxisLabels(
          labels: ticks.map {
            AxisLabel(at: ($0.value - span.lowerBound) / length, text: $0.label, marked: false)
          })
      }
    }
    .keelAnimates(.state, value: runs)
    .figureAccessibility(title: title, summary: summary)
  }

  func step(_ kind: KeelStreakRun.Kind) -> Int {
    let full = max(tokens.data.heat(hue).count - 1, 0)
    switch kind {
    case .earlier: return RampStep.under
    case .paused: return RampStep.paused
    case .best, .current: return full
    }
  }
}
