import KeelDesign
import KeelDesignConfig
import SwiftUI

/// A legend's mark: the same shape the chart draws for what it names, so a chart's states are told
/// apart by shape as well as colour.
public enum KeelChartSwatch: Sendable, Hashable {
  /// A square in the full hue: a bar, a done day.
  case full(DataHue)
  /// A square in the hue's lighter step: a bar under its goal, an open bucket.
  case light(DataHue)
  /// A square in step `step` of the hue's heat ramp, 0 the lightest.
  case step(DataHue, Int)
  /// A square in the hue's pale step: a paused day.
  case paused(DataHue)
  /// A ring in the hue: a skipped day.
  case ring(DataHue)
  /// A square in the empty fill: a day due and not done.
  case empty
  /// An empty slot with a dashed outline: a bar or a point with no entry.
  case gap
  /// An empty square with an outline: a calendar day with no entry.
  case noEntry
  /// The five steps of the hue's heat ramp in a row, lightest first.
  case ramp(DataHue)
  /// A small dot: a day not due.
  case notDue
  /// A square ringed in ink: the open day.
  case open
  /// A dashed line: the goal.
  case goal
  /// A line in the hue: a series or its trend.
  case line(DataHue)
  /// A dot in the hue's lighter step: a value behind a trend.
  case dot(DataHue)
  /// A dotted line: a trend carried across a stretch with no entries.
  case dotted(DataHue)
}

/// One entry of a legend: its mark and the app's words.
public struct KeelChartLegendItem: Sendable, Hashable {
  /// The mark.
  public var swatch: KeelChartSwatch
  /// The words: "Goal met".
  public var words: String

  /// An entry read as `words` beside `swatch`.
  public init(_ swatch: KeelChartSwatch, _ words: String) {
    self.swatch = swatch
    self.words = words
  }
}

/// A chart's legend: its entries in a row, wrapping onto more rows when the width runs out.
public struct KeelChartLegend: View {
  let items: [KeelChartLegendItem]
  @Environment(\.keelTokens) private var tokens

  /// A legend of `items`, in the order given.
  public init(_ items: [KeelChartLegendItem]) {
    self.items = items
  }

  /// The entries, each mark before its words.
  public var body: some View {
    KeelFlowLayout(spacing: tokens.space.s12) {
      ForEach(items, id: \.self) { item in
        HStack(spacing: tokens.space.s4) {
          SwatchView(swatch: item.swatch)
          Text(verbatim: item.words).keelType(.section)
            .monospacedDigit()
            .foregroundStyle(Color(tokens.color.muted))
            .fixedSize()
        }
      }
    }
  }
}

/// A legend's mark, `space.10` square.
struct SwatchView: View {
  let swatch: KeelChartSwatch
  @Environment(\.keelTokens) private var tokens

  var body: some View {
    let side = tokens.space.s10
    let square = RoundedRectangle(cornerRadius: tokens.space.s2)
    ZStack {
      switch swatch {
      case .full(let hue): square.fill(tokens.hue(hue))
      case .light(let hue): square.fill(tokens.ramp(hue, RampStep.under))
      case .step(let hue, let step): square.fill(tokens.ramp(hue, step))
      case .paused(let hue): square.fill(tokens.ramp(hue, RampStep.paused))
      case .ring(let hue): square.strokeBorder(tokens.hue(hue), lineWidth: ChartStroke.mark)
      case .empty: square.fill(Color(tokens.data.empty))
      case .gap:
        square.fill(Color(tokens.data.missing))
          .overlay(
            square.strokeBorder(
              Color(tokens.data.missingRing),
              style: StrokeStyle(lineWidth: ChartStroke.hairline, dash: ChartStroke.dash)))
      case .noEntry:
        square.fill(Color(tokens.data.missing))
          .overlay(
            square.strokeBorder(Color(tokens.data.missingRing), lineWidth: ChartStroke.hairline))
      case .ramp(let hue):
        HStack(spacing: tokens.space.s2) {
          ForEach(0..<tokens.data.heat(hue).count, id: \.self) { step in
            square.fill(tokens.ramp(hue, step)).frame(width: side, height: side)
          }
        }
      case .notDue:
        Circle().fill(Color(tokens.data.grid)).frame(width: side / 3, height: side / 3)
      case .open: square.strokeBorder(Color(tokens.color.ink), lineWidth: ChartStroke.mark)
      case .goal:
        LegendLine()
          .stroke(
            Color(tokens.data.goal),
            style: StrokeStyle(lineWidth: ChartStroke.hairline, dash: ChartStroke.dash))
      case .line(let hue):
        LegendLine().stroke(
          tokens.hue(hue), style: StrokeStyle(lineWidth: ChartStroke.line, lineCap: .round))
      case .dot(let hue):
        Circle().fill(tokens.ramp(hue, RampStep.under)).frame(
          width: tokens.space.s4, height: tokens.space.s4)
      case .dotted(let hue):
        LegendLine()
          .stroke(
            tokens.ramp(hue, RampStep.under),
            style: StrokeStyle(lineWidth: ChartStroke.mark, lineCap: .round, dash: ChartStroke.dots)
          )
      }
    }
    .frame(minWidth: side, minHeight: side, maxHeight: side)
    .fixedSize()
  }
}

/// A short level line across a legend's mark.
struct LegendLine: Shape {
  func path(in rect: CGRect) -> Path {
    var path = Path()
    path.move(to: CGPoint(x: rect.minX, y: rect.midY))
    path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
    return path
  }
}
