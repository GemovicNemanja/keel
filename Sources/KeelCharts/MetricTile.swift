import KeelDesign
import KeelDesignConfig
import SwiftUI

/// Where a tracked value stands against its goal, in the app's words and a status tone.
public struct KeelMetricState: Sendable, Hashable {
  /// The words: "On track".
  public var words: String
  /// The glyph before them, when there is one.
  public var glyph: KeelGlyph?
  /// The tone they are drawn in; neutral draws them muted with no glyph's colour of its own.
  public var tone: StatusTone

  /// A state read as `words`, led by `glyph`, in `tone`.
  public init(words: String, glyph: KeelGlyph? = nil, tone: StatusTone = .neutral) {
    self.words = words
    self.glyph = glyph
    self.tone = tone
  }
}

/// How a tracked value moved against an earlier period, in the app's words.
public struct KeelMetricDelta: Sendable, Hashable {
  /// Which way the value moved. The direction picks a glyph, never a colour: a rise is not good
  /// and a fall is not bad.
  public enum Direction: Sendable, Hashable {
    /// It went up.
    case up
    /// It went down.
    case down
    /// It held.
    case level
  }

  /// Which way it moved.
  public var direction: Direction
  /// The change: "+12%".
  public var words: String
  /// The period it is against: "vs last week".
  public var period: String

  /// A change read as `words` against `period`.
  public init(direction: Direction, words: String, period: String) {
    self.direction = direction
    self.words = words
    self.period = period
  }

  var glyph: KeelGlyph? {
    switch direction {
    case .up: .trendUp
    case .down: .trendDown
    case .level: nil
    }
  }
}

/// How large a tile's value is drawn.
public enum KeelMetricSize: Sendable, Hashable {
  /// The metric role, for a tile among others.
  case standard
  /// The display role, for the one value a tile is about.
  case large
}

/// A tile for one tracked value: its name with a glyph in its hue and, at the end, where it stands;
/// the value with its unit and the app's caption, such as "of 2,000 mL so far"; an accessory at the
/// value's end, such as a spark line or a week of bars; how it moved against an earlier period; and
/// a footer, such as a goal's track. Every word is the app's. The tile is as wide as the app lays
/// it.
public struct KeelMetricTile<Accessory: View, Footer: View>: View {
  let label: String
  let glyph: KeelGlyph?
  let hue: DataHue
  let value: String
  let unit: String?
  let caption: String?
  let size: KeelMetricSize
  let state: KeelMetricState?
  let delta: KeelMetricDelta?
  let accessory: Accessory
  let footer: Footer
  @Environment(\.keelTokens) private var tokens

  /// A tile named `label` showing `value`, with the parts the app gives.
  public init(
    label: String, glyph: KeelGlyph? = nil, hue: DataHue, value: String, unit: String? = nil,
    caption: String? = nil, size: KeelMetricSize = .standard, state: KeelMetricState? = nil,
    delta: KeelMetricDelta? = nil, @ViewBuilder accessory: () -> Accessory,
    @ViewBuilder footer: () -> Footer
  ) {
    self.label = label
    self.glyph = glyph
    self.hue = hue
    self.value = value
    self.unit = unit
    self.caption = caption
    self.size = size
    self.state = state
    self.delta = delta
    self.accessory = accessory()
    self.footer = footer()
  }

  /// The name, the value, the accessory, the change and the footer on the tile.
  public var body: some View {
    VStack(alignment: .leading, spacing: tokens.space.s8) {
      VStack(alignment: .leading, spacing: tokens.space.s4) {
        header
        HStack(alignment: .bottom, spacing: tokens.space.s8) {
          reading
          Spacer(minLength: 0)
          accessory
        }
        if let delta { change(delta) }
      }
      footer
    }
    .padding(tokens.space.s12)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(
      RoundedRectangle(cornerRadius: tokens.radius.lg).fill(Color(tokens.color.surface))
    )
    .overlay(
      RoundedRectangle(cornerRadius: tokens.radius.lg)
        .strokeBorder(Color(tokens.color.edge), lineWidth: ChartStroke.hairline)
    )
    .accessibilityElement(children: .contain)
  }

  var header: some View {
    HStack(spacing: tokens.space.s6) {
      if let glyph {
        GlyphView(glyph, size: tokens.line(.section, weight: .medium), color: tokens.hue(hue))
      }
      Text(verbatim: label).keelType(.section, weight: .medium)
        .foregroundStyle(Color(tokens.color.muted))
        .lineLimit(1)
        .frame(maxWidth: .infinity, alignment: .leading)
      if let state {
        let ink = Color(
          state.tone == .neutral ? tokens.color.muted : state.tone.colors(tokens.color).ink)
        HStack(spacing: tokens.space.s2) {
          if let glyph = state.glyph {
            GlyphView(glyph, size: tokens.line(.section, weight: .medium), color: ink)
          }
          Text(verbatim: state.words).keelType(.section, weight: .medium)
            .monospacedDigit()
            .foregroundStyle(ink)
        }
        .fixedSize()
      }
    }
  }

  var reading: some View {
    HStack(alignment: .firstTextBaseline, spacing: tokens.space.s4) {
      Text(verbatim: value)
        .keelType(size == .large ? .display : .metric, weight: .semibold)
        .tracking(size == .large ? tokens.type.tracking.display : tokens.type.tracking.title)
        .monospacedDigit()
        .foregroundStyle(Color(tokens.color.ink))
        .keelNumber(value)
      if let unit {
        Text(verbatim: unit).keelType(.caption).foregroundStyle(Color(tokens.color.muted))
      }
      if let caption {
        Text(verbatim: caption).keelType(.body).monospacedDigit()
          .foregroundStyle(Color(tokens.color.body))
      }
    }
    .fixedSize()
  }

  func change(_ delta: KeelMetricDelta) -> some View {
    HStack(spacing: tokens.space.s4) {
      if let glyph = delta.glyph {
        GlyphView(
          glyph, size: tokens.line(.section, weight: .medium), color: Color(tokens.color.body))
      }
      Text(verbatim: delta.words).keelType(.section, weight: .medium).monospacedDigit()
        .foregroundStyle(Color(tokens.color.body))
      Text(verbatim: delta.period).keelType(.section)
        .foregroundStyle(Color(tokens.color.muted))
    }
  }
}

extension KeelMetricTile where Accessory == EmptyView, Footer == EmptyView {
  /// A tile with no accessory and no footer.
  public init(
    label: String, glyph: KeelGlyph? = nil, hue: DataHue, value: String, unit: String? = nil,
    caption: String? = nil, size: KeelMetricSize = .standard, state: KeelMetricState? = nil,
    delta: KeelMetricDelta? = nil
  ) {
    self.init(
      label: label, glyph: glyph, hue: hue, value: value, unit: unit, caption: caption,
      size: size, state: state, delta: delta, accessory: { EmptyView() }, footer: { EmptyView() })
  }
}

extension KeelMetricTile where Footer == EmptyView {
  /// A tile with an accessory at its value's end and no footer.
  public init(
    label: String, glyph: KeelGlyph? = nil, hue: DataHue, value: String, unit: String? = nil,
    caption: String? = nil, size: KeelMetricSize = .standard, state: KeelMetricState? = nil,
    delta: KeelMetricDelta? = nil, @ViewBuilder accessory: () -> Accessory
  ) {
    self.init(
      label: label, glyph: glyph, hue: hue, value: value, unit: unit, caption: caption,
      size: size, state: state, delta: delta, accessory: accessory, footer: { EmptyView() })
  }
}
