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
  /// How far apart an open bucket's hatch stripes stand, along the bucket's width; each stripe
  /// is `mark` wide.
  static let hatch: CGFloat = 5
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

  /// The colour of the hatch over `fill`: the surface or the ink, whichever stands further from
  /// `fill` laid on the surface, so the stripes read on a full hue and on a pale step alike.
  func hatchInk(over fill: DesignColor) -> DesignColor {
    let back = fill.over(color.surface.over(nil))
    let stands = { (ink: DesignColor) in contrastRatio(ink.over(back), back) }
    return stands(color.surface) >= stands(color.ink) ? color.surface : color.ink
  }
}

extension DesignColor {
  /// The colour's red, green and blue, 0 to 1, laid over `ground` by its opacity; over nothing it
  /// is taken as opaque.
  func over(_ ground: [Double]?) -> [Double] {
    let own = [red, green, blue].map { Double($0) / 255 }
    guard let ground else { return own }
    return zip(own, ground).map { $0 * alpha + $1 * (1 - alpha) }
  }
}

/// The WCAG contrast ratio between two sRGB colours, each red, green and blue from 0 to 1.
func contrastRatio(_ first: [Double], _ second: [Double]) -> Double {
  func luminance(_ rgb: [Double]) -> Double {
    let linear = rgb.map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
    return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
  }
  let (a, b) = (luminance(first), luminance(second))
  return (max(a, b) + 0.05) / (min(a, b) + 0.05)
}

/// Stripes rising to the right `spacing` points apart across the whole rectangle, for an open
/// bucket's hatch; the caller clips them to the bar.
struct Hatch: Shape {
  let spacing: CGFloat

  func path(in rect: CGRect) -> Path {
    var path = Path()
    guard spacing > 0 else { return path }
    var x = rect.minX - rect.height
    while x < rect.maxX {
      path.move(to: CGPoint(x: x, y: rect.maxY))
      path.addLine(to: CGPoint(x: x + rect.height, y: rect.minY))
      x += spacing
    }
    return path
  }
}

/// The value axis's span for bars: from zero, never cropped, to a little above the highest of
/// the values and the goal, so the tallest bar never touches the top.
func barTop(_ values: [Double?], goal: KeelChartGoal?) -> Double {
  let highest = max(values.compactMap { $0 }.max() ?? 0, goal?.top ?? 0)
  return highest > 0 ? highest * 1.15 : 1
}
