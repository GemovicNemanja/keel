import Foundation

/// An appearance a value can be given for (`spec/design/README.md` section 2). The contrast
/// appearances are their base appearance with the system's Increase Contrast setting on.
public enum DesignAppearance: String, CaseIterable, Sendable, Hashable {
  /// Light.
  case light
  /// Dark.
  case dark
  /// Light with Increase Contrast.
  case lightContrast = "light-contrast"
  /// Dark with Increase Contrast.
  case darkContrast = "dark-contrast"

  /// The appearance a contrast appearance reads when it has no value of its own.
  var base: DesignAppearance? {
    switch self {
    case .light, .dark: return nil
    case .lightContrast: return .light
    case .darkContrast: return .dark
    }
  }
}

/// A resolved sRGB colour.
public struct DesignColor: Sendable, Hashable {
  /// Red, 0 to 255.
  public let red: UInt8
  /// Green, 0 to 255.
  public let green: UInt8
  /// Blue, 0 to 255.
  public let blue: UInt8
  /// Opacity, 0 to 1, unrounded: drawing code uses it as it is.
  public let alpha: Double

  init(red: UInt8, green: UInt8, blue: UInt8, alpha: Double) {
    self.red = red
    self.green = green
    self.blue = blue
    self.alpha = alpha
  }

  /// Reads `#rrggbb` or `#rrggbbaa`, either case.
  init?(hex: String) {
    let digits = hex.dropFirst()
    guard hex.hasPrefix("#"), digits.utf8.count == 6 || digits.utf8.count == 8,
      digits.allSatisfy(\.isHexDigit), let value = UInt32(digits, radix: 16)
    else { return nil }
    let rgba = digits.utf8.count == 8 ? value : value << 8 | 0xff
    self.init(
      red: UInt8(rgba >> 24), green: UInt8(rgba >> 16 & 0xff), blue: UInt8(rgba >> 8 & 0xff),
      alpha: Double(rgba & 0xff) / 255)
  }

  /// The colour with its opacity multiplied by `opacity`.
  func tinted(_ opacity: Double) -> DesignColor {
    DesignColor(red: red, green: green, blue: blue, alpha: alpha * opacity)
  }

  /// The colour laid over `ground` with its opacity multiplied by `level`, source over, each
  /// channel rounded half up to a byte (section 5). Over an opaque ground the result is opaque.
  func blended(over ground: DesignColor, _ level: Double) -> DesignColor {
    let top = alpha * level
    let under = ground.alpha * (1 - top)
    let out = top + under
    guard out > 0 else { return DesignColor(red: 0, green: 0, blue: 0, alpha: 0) }
    func channel(_ upper: UInt8, _ lower: UInt8) -> UInt8 {
      let value = (Double(upper) * top + Double(lower) * under) / out
      return UInt8(max(0, min(255, (value + 0.5 + 1e-9).rounded(.down))))
    }
    return DesignColor(
      red: channel(red, ground.red), green: channel(green, ground.green),
      blue: channel(blue, ground.blue), alpha: out)
  }

  /// The canonical text form: lowercase `#rrggbbaa`, the alpha byte rounded half up (section 5).
  public var hex: String {
    let alphaByte = UInt8(max(0, min(255, (alpha * 255 + 0.5 + 1e-9).rounded(.down))))
    return "#" + [red, green, blue, alphaByte].map { String(format: "%02x", $0) }.joined()
  }
}

/// A resolved drop shadow, in points.
public struct DesignShadow: Sendable, Hashable {
  /// The horizontal offset.
  public let x: Double
  /// The vertical offset.
  public let y: Double
  /// The blur radius.
  public let blur: Double
  /// The spread.
  public let spread: Double
  /// The shadow's colour.
  public let color: DesignColor
}

/// A data hue (`data.hue.*`): one of the ten hue families, listed in hue order, or one of the
/// three earlier hues, which still read but are left out of the default `data.hue-order`.
public enum DataHue: String, CaseIterable, Sendable, Hashable {
  /// Sky.
  case sky
  /// Blue.
  case blue
  /// Indigo.
  case indigo
  /// Violet.
  case violet
  /// Pink.
  case pink
  /// Fuchsia.
  case fuchsia
  /// Teal.
  case teal
  /// Cyan.
  case cyan
  /// Green.
  case green
  /// Lime.
  case lime
  /// Amber, an earlier hue outside the hue families.
  @available(*, deprecated, message: "Not a hue family; pick one from data.hue-order")
  case amber
  /// Orange, an earlier hue outside the hue families, close to the fill of a part over a limit.
  @available(*, deprecated, message: "Not a hue family; pick one from data.hue-order")
  case orange
  /// Slate, an earlier hue outside the hue families, close to the interface greys.
  @available(*, deprecated, message: "Not a hue family; pick one from data.hue-order")
  case slate

  /// Every hue: the ten families in hue order, then the three earlier hues. Written out by name,
  /// since a deprecated case keeps the compiler from listing them itself.
  public static let allCases: [DataHue] = Schema.hueNames.compactMap(DataHue.init(rawValue:))
}

/// A solid step of a data hue (`data.step.<hue>`): the hue laid over `color.surface` at one of
/// `data.step-levels`, each step named by its default level in percent, or the full hue.
public enum DataStep: CaseIterable, Sendable, Hashable {
  /// The first level, 16 percent by default.
  case s16
  /// The second level, 28 percent by default.
  case s28
  /// The third level, 48 percent by default.
  case s48
  /// The fourth level, 60 percent by default.
  case s60
  /// The fifth level, 68 percent by default.
  case s68
  /// The sixth level, 84 percent by default.
  case s84
  /// The hue itself.
  case full
}

/// A surface that may be drawn as glass (section 7.4).
public enum GlassSurface: String, CaseIterable, Sendable, Hashable {
  /// The panel opened from the menu bar icon.
  case menuPanel = "menu-panel"
  /// The segmented switch inside the menu panel.
  case menuSwitch = "menu-switch"
}

/// A resolved spring: how long it takes to settle, in seconds, and how much it overshoots, from 0
/// for none.
public struct DesignSpring: Sendable, Hashable {
  /// The time to settle, in seconds.
  public let duration: Double
  /// The overshoot, 0 for none, up to 1.
  public let bounce: Double
}

/// A resolved value, with no alias left.
enum Resolved: Sendable, Hashable {
  case color(DesignColor)
  case number(Double)
  case shadow(DesignShadow)
  case names([String])
  case levels([Double])
  case colors([DesignColor])
}

/// The resolved values of one appearance by key path. Every key path has a value, since the
/// default is complete; a missing one reads as zero rather than trapping.
struct Values: Sendable, Equatable {
  let table: [String: Resolved]

  func color(_ path: String) -> DesignColor {
    if case .color(let color)? = table[path] { return color }
    return DesignColor(red: 0, green: 0, blue: 0, alpha: 0)
  }

  func number(_ path: String) -> Double {
    if case .number(let number)? = table[path] { return number }
    return 0
  }

  func shadow(_ path: String) -> DesignShadow {
    if case .shadow(let shadow)? = table[path] { return shadow }
    return DesignShadow(x: 0, y: 0, blur: 0, spread: 0, color: color(""))
  }

  func integer(_ path: String) -> Int {
    Int(exactly: number(path)) ?? 0
  }

  func names(_ path: String) -> [String] {
    if case .names(let names)? = table[path] { return names }
    return []
  }
}

/// Every token of one appearance, resolved: what a view draws with.
public struct DesignTokens: Sendable, Equatable {
  let values: Values

  /// The colour roles (`color.*`).
  public var color: ColorRoles { ColorRoles(values: values) }
  /// The data hues and roles (`data.*`).
  public var data: DataTokens { DataTokens(values: values) }
  /// The faces, the type scale and the weights (`type.*`).
  public var type: TypeTokens { TypeTokens(values: values) }
  /// The spacing scale (`space.*`).
  public var space: SpaceScale { SpaceScale(values: values) }
  /// The corner radii (`radius.*`).
  public var radius: Radii { Radii(values: values) }
  /// The shadows (`shadow.*`).
  public var shadow: Shadows { Shadows(values: values) }
  /// The glass rule and the glass surfaces' values (`glass.*`).
  public var glass: GlassTokens { GlassTokens(values: values) }
  /// The motion tokens (`motion.*`).
  public var motion: MotionTokens { MotionTokens(values: values) }
  /// The colours of an app's mark and wordmark (`brand.*`).
  public var brand: BrandColors { BrandColors(values: values) }
}

/// The colour roles (section 7.1).
public struct ColorRoles: Sendable, Equatable {
  let values: Values
  /// A window's ground, under its panels.
  public var canvas: DesignColor { values.color("color.canvas") }
  /// A panel, a secondary button, a title bar and a footer.
  public var surface: DesignColor { values.color("color.surface") }
  /// Code and output lines, a notice, a solid segmented switch's track.
  public var inset: DesignColor { values.color("color.inset") }
  /// A selected row, a tile, an off switch's track, a neutral badge.
  public var raised: DesignColor { values.color("color.raised") }
  /// Every hairline.
  public var edge: DesignColor { values.color("color.edge") }
  /// The border of a secondary or small button and of a field.
  public var controlEdge: DesignColor { values.color("color.control-edge") }
  /// Titles and strong words.
  public var ink: DesignColor { values.color("color.ink") }
  /// Values, sentences, a button's label.
  public var body: DesignColor { values.color("color.body") }
  /// Labels, captions, meta lines, glyphs that carry no state.
  public var muted: DesignColor { values.color("color.muted") }
  /// The primary button and an on switch's track.
  public var action: DesignColor { values.color("color.action") }
  /// The text and knob on `action`.
  public var actionText: DesignColor { values.color("color.action-text") }
  /// The interface's one hue, for focus and selection marks.
  public var accent: DesignColor { values.color("color.accent") }
  /// The accent's tinted background.
  public var accentBg: DesignColor { values.color("color.accent-bg") }
  /// Success or a met state.
  public var ok: DesignColor { values.color("color.ok") }
  /// The fill of an `ok` badge.
  public var okBg: DesignColor { values.color("color.ok-bg") }
  /// Needs attention.
  public var warn: DesignColor { values.color("color.warn") }
  /// The fill of a `warn` badge.
  public var warnBg: DesignColor { values.color("color.warn-bg") }
  /// Failure or a destructive word.
  public var danger: DesignColor { values.color("color.danger") }
  /// The fill of a `danger` badge.
  public var dangerBg: DesignColor { values.color("color.danger-bg") }
  /// A danger panel's border.
  public var dangerBorder: DesignColor { values.color("color.danger-border") }
  /// A destructive button's fill.
  public var dangerFill: DesignColor { values.color("color.danger-fill") }
  /// The text on `dangerFill`.
  public var onDanger: DesignColor { values.color("color.on-danger") }
  /// The border around words the app quotes from a source it does not check.
  public var paperBorder: DesignColor { values.color("color.paper-border") }
  /// Those quoted words.
  public var paperInk: DesignColor { values.color("color.paper-ink") }
}

/// The data hues, their heat ramps and solid steps, and the data roles (section 7.2).
public struct DataTokens: Sendable, Equatable {
  let values: Values
  /// The colour of a data hue. A hue never carries a judgement and is never used for text.
  public func hue(_ hue: DataHue) -> DesignColor { values.color("data.hue.\(hue.rawValue)") }
  /// The order in which a writer picks a hue for a new series.
  public var hueOrder: [DataHue] { values.names("data.hue-order").compactMap(DataHue.init) }
  /// A hue's heat ramp: five colours, from the lightest level to the full hue.
  public func heat(_ hue: DataHue) -> [DesignColor] {
    guard case .colors(let ramp)? = values.table["data.heat.\(hue.rawValue)"] else { return [] }
    return ramp
  }
  /// One solid step of a hue: the hue laid over the surface at the step's level, opaque on an
  /// opaque surface, or the hue itself for `full`.
  public func step(_ hue: DataHue, _ step: DataStep) -> DesignColor {
    guard let index = DataStep.allCases.firstIndex(of: step), step != .full else {
      return self.hue(hue)
    }
    guard case .colors(let steps)? = values.table["data.step.\(hue.rawValue)"],
      steps.indices.contains(index)
    else { return DesignColor(red: 0, green: 0, blue: 0, alpha: 0) }
    return steps[index]
  }
  /// The fill of the part of a value past its limit. It is never a hue and never used for text.
  public var over: DesignColor { values.color("data.over") }
  /// Chart grid lines and axes.
  public var grid: DesignColor { values.color("data.grid") }
  /// A goal or reference line.
  public var goal: DesignColor { values.color("data.goal") }
  /// The fill of a missing value.
  public var missing: DesignColor { values.color("data.missing") }
  /// The outline of a missing value.
  public var missingRing: DesignColor { values.color("data.missing-ring") }
  /// An empty track or cell.
  public var empty: DesignColor { values.color("data.empty") }
}

/// The faces, the type scale and the weights (section 7.3).
public struct TypeTokens: Sendable, Equatable {
  let values: Values
  /// The faces (`type.family.*`).
  public var family: FontFamilies { FontFamilies(values: values) }
  /// The type scale (`type.size.*`).
  public var size: TypeSizes { TypeSizes(values: values) }
  /// The weights (`type.weight.*`).
  public var weight: FontWeights { FontWeights(values: values) }
  /// The line heights, as multiples of the size (`type.line-height.*`).
  public var lineHeight: LineHeights { LineHeights(values: values) }
  /// The letter spacing, in points (`type.tracking.*`).
  public var tracking: LetterSpacing { LetterSpacing(values: values) }
}

/// The line heights, each a multiple of the size of the text it sets (section 7.3).
public struct LineHeights: Sendable, Equatable {
  let values: Values
  /// A display line.
  public var display: Double { values.number("type.line-height.display") }
  /// A title's line.
  public var tight: Double { values.number("type.line-height.tight") }
  /// A heading's line.
  public var heading: Double { values.number("type.line-height.heading") }
  /// Every line that names no other.
  public var standard: Double { values.number("type.line-height.standard") }
  /// A footer's note.
  public var normal: Double { values.number("type.line-height.normal") }
  /// A summary, and a sentence in a panel.
  public var relaxed: Double { values.number("type.line-height.relaxed") }
  /// A notice's words.
  public var notice: Double { values.number("type.line-height.notice") }
  /// A line of code or output.
  public var code: Double { values.number("type.line-height.code") }
}

/// The letter spacing in points, negative to tighten (section 7.3).
public struct LetterSpacing: Sendable, Equatable {
  let values: Values
  /// Display text.
  public var display: Double { values.number("type.tracking.display") }
  /// A title.
  public var title: Double { values.number("type.tracking.title") }
  /// A wordmark.
  public var wordmark: Double { values.number("type.tracking.wordmark") }
}

/// The faces, each a list of family names of which the first available wins.
public struct FontFamilies: Sendable, Equatable {
  let values: Values
  /// The text face.
  public var text: [String] { values.names("type.family.text") }
  /// The face for quoted data.
  public var mono: [String] { values.names("type.family.mono") }
}

/// The type scale in points.
public struct TypeSizes: Sendable, Equatable {
  let values: Values
  /// A display number.
  public var display: Double { values.number("type.size.display") }
  /// A window's or sheet's title.
  public var title: Double { values.number("type.size.title") }
  /// A metric's value.
  public var metric: Double { values.number("type.size.metric") }
  /// A panel heading.
  public var heading: Double { values.number("type.size.heading") }
  /// Body text.
  public var body: Double { values.number("type.size.body") }
  /// Captions and meta lines.
  public var caption: Double { values.number("type.size.caption") }
  /// Uppercase section labels.
  public var section: Double { values.number("type.size.section") }
  /// Quoted data.
  public var mono: Double { values.number("type.size.mono") }
}

/// The weights on the 1-1000 scale (400 regular, 700 bold).
public struct FontWeights: Sendable, Equatable {
  let values: Values
  /// Regular.
  public var regular: Int { values.integer("type.weight.regular") }
  /// Medium.
  public var medium: Int { values.integer("type.weight.medium") }
  /// Semibold.
  public var semibold: Int { values.integer("type.weight.semibold") }
  /// Bold.
  public var bold: Int { values.integer("type.weight.bold") }
}

/// The spacing scale in points, each step named by its default value (section 7.3).
public struct SpaceScale: Sendable, Equatable {
  let values: Values
  /// The step named 2.
  public var s2: Double { values.number("space.2") }
  /// The step named 4.
  public var s4: Double { values.number("space.4") }
  /// The step named 6.
  public var s6: Double { values.number("space.6") }
  /// The step named 8.
  public var s8: Double { values.number("space.8") }
  /// The step named 10.
  public var s10: Double { values.number("space.10") }
  /// The step named 12.
  public var s12: Double { values.number("space.12") }
  /// The step named 16.
  public var s16: Double { values.number("space.16") }
  /// The step named 20.
  public var s20: Double { values.number("space.20") }
  /// The step named 24.
  public var s24: Double { values.number("space.24") }
}

/// The corner radii in points (section 7.3).
public struct Radii: Sendable, Equatable {
  let values: Values
  /// A badge.
  public var sm: Double { values.number("radius.sm") }
  /// A button, a row or a field.
  public var md: Double { values.number("radius.md") }
  /// A panel.
  public var lg: Double { values.number("radius.lg") }
  /// A large card.
  public var xl: Double { values.number("radius.xl") }
}

/// The shadows (section 7.3).
public struct Shadows: Sendable, Equatable {
  let values: Values
  /// The shadow under a floating panel.
  public var floating: DesignShadow { values.shadow("shadow.floating") }
  /// The shadow under a selected segment of a segmented switch.
  public var selected: DesignShadow { values.shadow("shadow.selected") }
  /// The shadow under a tooltip card.
  public var tooltip: DesignShadow { values.shadow("shadow.tooltip") }
}

/// The colours of an app's mark and wordmark (section 7.6).
public struct BrandColors: Sendable, Equatable {
  let values: Values
  /// The mark's front parts.
  public var mark: DesignColor { values.color("brand.mark") }
  /// The mark's back parts, drawn under the front ones.
  public var markBack: DesignColor { values.color("brand.mark-back") }
  /// The wordmark's strong part.
  public var wordmark: DesignColor { values.color("brand.wordmark") }
  /// The rest of the wordmark.
  public var wordmarkRest: DesignColor { values.color("brand.wordmark-rest") }
}

/// The glass rule and the values of the two glass surfaces (section 7.4).
public struct GlassTokens: Sendable, Equatable {
  let values: Values
  /// The surfaces drawn as glass; every other surface is solid.
  public var surfaces: [GlassSurface] {
    values.names("glass.surfaces").compactMap(GlassSurface.init)
  }
  /// The blur radius of what shows through glass, where Keel draws the material itself.
  public var backdropBlur: Double { values.number("glass.backdrop-blur") }
  /// The saturation of what shows through glass, where Keel draws the material itself.
  public var backdropSaturation: Double { values.number("glass.backdrop-saturation") }
  /// The menu panel (`glass.menu-panel.*`).
  public var menuPanel: MenuPanelGlass { MenuPanelGlass(values: values) }
  /// The segmented switch in the menu panel (`glass.menu-switch.*`).
  public var menuSwitch: MenuSwitchGlass { MenuSwitchGlass(values: values) }
}

/// The menu panel's glass values, and its solid ones.
public struct MenuPanelGlass: Sendable, Equatable {
  let values: Values
  /// The tint over the material.
  public var fill: DesignColor { values.color("glass.menu-panel.fill") }
  /// The 1 point border.
  public var border: DesignColor { values.color("glass.menu-panel.border") }
  /// The 1 point light along the top edge, inside the border.
  public var highlight: DesignColor { values.color("glass.menu-panel.highlight") }
  /// The shadow, where Keel draws the panel's shape itself.
  public var shadow: DesignShadow { values.shadow("glass.menu-panel.shadow") }
  /// The corner radius, where Keel draws the panel's shape itself.
  public var radius: Double { values.number("glass.menu-panel.radius") }
  /// The panel where it is solid.
  public var solid: SolidMenuPanel { SolidMenuPanel(values: values) }
}

/// The menu panel where it is solid. No highlight is drawn.
public struct SolidMenuPanel: Sendable, Equatable {
  let values: Values
  /// The fill.
  public var fill: DesignColor { values.color("glass.menu-panel.solid.fill") }
  /// The border.
  public var border: DesignColor { values.color("glass.menu-panel.solid.border") }
}

/// The segmented switch's glass values, and its solid ones. The switch is a capsule.
public struct MenuSwitchGlass: Sendable, Equatable {
  let values: Values
  /// The track's tint.
  public var track: DesignColor { values.color("glass.menu-switch.track") }
  /// The track's border.
  public var trackBorder: DesignColor { values.color("glass.menu-switch.track-border") }
  /// The track's top light.
  public var trackHighlight: DesignColor { values.color("glass.menu-switch.track-highlight") }
  /// The selected segment's fill.
  public var selected: DesignColor { values.color("glass.menu-switch.selected") }
  /// The selected segment's border.
  public var selectedBorder: DesignColor { values.color("glass.menu-switch.selected-border") }
  /// The selected segment's top light.
  public var selectedHighlight: DesignColor {
    values.color("glass.menu-switch.selected-highlight")
  }
  /// The selected segment's shadow.
  public var selectedShadow: DesignShadow { values.shadow("glass.menu-switch.selected-shadow") }
  /// The switch where it is solid.
  public var solid: SolidMenuSwitch { SolidMenuSwitch(values: values) }
}

/// The segmented switch where it is solid. No highlight or shadow is drawn.
public struct SolidMenuSwitch: Sendable, Equatable {
  let values: Values
  /// The track.
  public var track: DesignColor { values.color("glass.menu-switch.solid.track") }
  /// The track's border.
  public var trackBorder: DesignColor { values.color("glass.menu-switch.solid.track-border") }
  /// The selected segment's fill.
  public var selected: DesignColor { values.color("glass.menu-switch.solid.selected") }
  /// The selected segment's border.
  public var selectedBorder: DesignColor {
    values.color("glass.menu-switch.solid.selected-border")
  }
}

/// The motion tokens (section 7.5): five springs, a pressed button's look, the Reduce Motion fades,
/// the tooltip's fades, how far an arriving view travels, and a loader's turn.
public struct MotionTokens: Sendable, Equatable {
  let values: Values

  private func spring(_ name: String) -> DesignSpring {
    DesignSpring(
      duration: values.number("motion.\(name).duration"),
      bounce: values.number("motion.\(name).bounce"))
  }

  /// The edge of a selection that leads the way: the one spring with a bounce.
  public var selectFront: DesignSpring { spring("select-front") }
  /// The edge of a selection that catches up.
  public var selectBack: DesignSpring { spring("select-back") }
  /// A control or mark changing in place: a knob, a check, a count.
  public var state: DesignSpring { spring("state") }
  /// Something appearing in place: a question, an editor, a page.
  public var revealIn: DesignSpring { spring("reveal-in") }
  /// What appeared in place leaving: quicker than its arrival.
  public var revealOut: DesignSpring { spring("reveal-out") }
  /// Rows inserted or removed, and their siblings closing the gap.
  public var list: DesignSpring { spring("list") }
  /// A pressed button's opacity.
  public var pressedOpacity: Double { values.number("motion.pressed-opacity") }
  /// How long a released button takes to come back, in seconds; pressing is instant.
  public var pressRelease: Double { values.number("motion.press-release") }
  /// Reduce Motion's crossfade, in seconds, which stands in for every spring.
  public var fade: Double { values.number("motion.fade") }
  /// Reduce Motion's exit for what appeared in place, in seconds.
  public var fadeOut: Double { values.number("motion.fade-out") }
  /// The tooltip card's fade in, in seconds.
  public var tooltipIn: Double { values.number("motion.tooltip-in") }
  /// The tooltip card's fade out, in seconds.
  public var tooltipOut: Double { values.number("motion.tooltip-out") }
  /// How far an inserted row comes from, in points.
  public var rise: Double { values.number("motion.rise") }
  /// How far something revealed in place comes from, in points.
  public var drop: Double { values.number("motion.drop") }
  /// One turn of a running loader, in seconds.
  public var spinPeriod: Double { values.number("motion.spin-period") }
}
