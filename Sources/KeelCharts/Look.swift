import KeelDesign
import KeelDesignConfig
import SwiftUI

// How every chart takes its colours and measures. Colours come from the design's `data` and
// `color` roles and measures from its space steps; the chart format's own constants, like the
// icon set's stroke widths, are the strokes below (`spec/design/README.md` section 18).

/// The chart format's stroke widths and dash patterns, in points.
enum ChartStroke {
  /// A series' line and a trend.
  static let line: CGFloat = 2
  /// A spark line inside a tile.
  static let spark: CGFloat = 1.5
  /// A goal line, a grid line and a gap's outline: a hairline.
  static let hairline: CGFloat = 1
  /// The outline of a marked bucket and of a skipped cell, and a pace tick.
  static let mark: CGFloat = 1.5
  /// A goal line's and a gap's dashes.
  static let dash: [CGFloat] = [3, 3]
  /// The dots of a trend carried across a stretch with no entries.
  static let dots: [CGFloat] = [1.5, 3]
}

/// The heat ramp step a part takes (`data.heat-levels`, lightest first).
enum RampStep {
  /// A band's fill.
  static let band = 0
  /// A paused cell, and bars behind a line.
  static let paused = 1
  /// A bucket under its goal, an open bucket, a raw value behind a trend.
  static let under = 2
}

extension DesignTokens {
  /// Step `index` of `hue`'s heat ramp, clamped to the ramp.
  func ramp(_ hue: DataHue, _ index: Int) -> Color {
    let steps = data.heat(hue)
    guard let last = steps.indices.last else { return Color(data.hue(hue)) }
    return Color(steps[min(max(index, 0), last)])
  }

  /// The full hue.
  func hue(_ hue: DataHue) -> Color { Color(data.hue(hue)) }
}

/// The value axis's span for bars: from zero, never cropped, to a little above the highest of
/// the values and the goal, so the tallest bar never touches the top.
func barTop(_ values: [Double?], goal: KeelChartGoal?) -> Double {
  let highest = max(values.compactMap { $0 }.max() ?? 0, goal?.top ?? 0)
  return highest > 0 ? highest * 1.15 : 1
}
