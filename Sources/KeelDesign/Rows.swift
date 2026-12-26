import KeelDesignConfig
import SwiftUI

/// A state's tone, which sets its colours. A tone always comes with a word, so colour never
/// carries the meaning alone.
public enum StatusTone: String, CaseIterable, Sendable {
  /// No state worth a colour: the muted role on the raised fill.
  case neutral
  /// Success or a met state.
  case ok
  /// Needs attention.
  case warn
  /// Failure.
  case danger

  /// The tone's ink and its fill.
  package func colors(_ roles: ColorRoles) -> (ink: DesignColor, fill: DesignColor) {
    switch self {
    case .neutral: return (roles.muted, roles.raised)
    case .ok: return (roles.ok, roles.okBg)
    case .warn: return (roles.warn, roles.warnBg)
    case .danger: return (roles.danger, roles.dangerBg)
    }
  }
}

extension DesignTokens {
  /// The height of a role's own line at a weight, the size a glyph beside its words takes.
  package func line(_ role: TypeRole, weight: TypeWeight = .regular) -> Double {
    LineBox.faceLine(Faces.font(face(role, weight: weight)))
  }
}

/// A badge: a word in its tone's ink at medium weight in the section role, on the tone's fill at
/// the small radius, led by a glyph as tall as the word's line, or by a dot, when given.
public struct KeelBadge: View {
  /// How much room the badge takes, when its app gives a size.
  public enum Size: String, CaseIterable, Sendable {
    /// `space.8` across and `space.4` down, its glyph or dot `space.6` before the word.
    case regular
    /// `space.6` across and `space.2` down, as a state beside a value is drawn.
    case compact
  }

  /// How the badge is filled.
  public enum Style: String, CaseIterable, Sendable {
    /// On the tone's fill.
    case filled
    /// On the surface inside the edge, the hairline inside its padding, such as a default marked
    /// in a menu.
    case outlined
    /// A neutral remark: its word in the body role on the raised fill. A toned one is filled.
    case remark
  }

  let text: String
  let tone: StatusTone
  let glyph: KeelGlyph?
  let dot: Bool
  let size: Size?
  let style: Style
  @Environment(\.keelTokens) private var tokens

  /// A badge reading `text` in `tone`, led by `glyph`.
  public init(_ text: String, tone: StatusTone = .neutral, glyph: KeelGlyph? = nil) {
    self.text = text
    self.tone = tone
    self.glyph = glyph
    dot = false
    size = nil
    style = .filled
  }

  /// A badge reading `text` in `tone` at `size` in `style`, led by `glyph`, or by a dot in the
  /// tone's ink, `space.6` across, when `dot` is true and there is no glyph.
  public init(
    _ text: String, tone: StatusTone = .neutral, glyph: KeelGlyph? = nil, dot: Bool = false,
    size: Size, style: Style = .filled
  ) {
    self.text = text
    self.tone = tone
    self.glyph = glyph
    self.dot = dot
    self.size = size
    self.style = style
  }

  /// The ink, fill and border the badge draws with.
  nonisolated static func look(_ tone: StatusTone, _ style: Style, _ roles: ColorRoles) -> (
    ink: DesignColor, fill: DesignColor, edge: DesignColor?
  ) {
    let colors = tone.colors(roles)
    switch style {
    case .filled: return (colors.ink, colors.fill, nil)
    case .outlined: return (colors.ink, roles.surface, roles.edge)
    case .remark:
      return tone == .neutral ? (roles.body, roles.raised, nil) : (colors.ink, colors.fill, nil)
    }
  }

  /// Across, down, and the gap before the word, for `size`; nil keeps the first form's.
  nonisolated static func measure(_ size: Size?, _ style: Style, _ space: SpaceScale) -> (
    across: Double, down: Double, gap: Double
  ) {
    let hairline: Double = style == .outlined ? 1 : 0
    switch size {
    case nil: return (space.s8, space.s2, space.s4)
    case .regular: return (space.s8 + hairline, space.s4 + hairline, space.s6)
    case .compact: return (space.s6 + hairline, space.s2 + hairline, space.s4)
    }
  }

  /// The glyph or dot and the word on the fill.
  public var body: some View {
    let look = Self.look(tone, style, tokens.color)
    let measure = Self.measure(size, style, tokens.space)
    let shape = RoundedRectangle(cornerRadius: tokens.radius.sm)
    HStack(spacing: measure.gap) {
      if let glyph {
        GlyphView(glyph, size: tokens.line(.section, weight: .medium), color: Color(look.ink))
      } else if dot {
        Circle().fill(Color(look.ink)).frame(width: tokens.space.s6, height: tokens.space.s6)
      }
      Text(verbatim: text).keelType(.section, weight: .medium).lineLimit(1).fixedSize()
    }
    .foregroundStyle(Color(look.ink))
    .padding(.horizontal, measure.across)
    .padding(.vertical, measure.down)
    .background(shape.fill(Color(look.fill)))
    .overlay(shape.strokeBorder(look.edge.map { Color($0) } ?? .clear, lineWidth: 1))
    .accessibilityElement(children: .combine)
  }
}

/// A list row: a glyph in the muted role, a title in the ink with a detail line under it in the
/// caption role, and an accessory at its end; selected, it sits on the raised fill.
public struct KeelListRow<Accessory: View>: View {
  let title: String
  let detail: String?
  let glyph: KeelGlyph?
  let selected: Bool
  let accessory: Accessory
  @Environment(\.keelTokens) private var tokens

  /// A row titled `title`, with `detail` under it and `glyph` before it when given, marked
  /// `selected`, with `accessory` at its end.
  public init(
    _ title: String, detail: String? = nil, glyph: KeelGlyph? = nil, selected: Bool = false,
    @ViewBuilder accessory: () -> Accessory
  ) {
    self.title = title
    self.detail = detail
    self.glyph = glyph
    self.selected = selected
    self.accessory = accessory()
  }

  /// The glyph, the words and the accessory.
  public var body: some View {
    let roles = tokens.color
    HStack(spacing: tokens.space.s10) {
      if let glyph { GlyphView(glyph, size: tokens.line(.body), color: Color(roles.muted)) }
      VStack(alignment: .leading, spacing: tokens.space.s2) {
        Text(verbatim: title).keelType(.body).foregroundStyle(Color(roles.ink))
        if let detail {
          Text(verbatim: detail).keelType(.caption).foregroundStyle(Color(roles.muted))
        }
      }
      .lineLimit(1)
      Spacer(minLength: 0)
      accessory
    }
    .padding(.horizontal, tokens.space.s12)
    .padding(.vertical, tokens.space.s8)
    .background(
      RoundedRectangle(cornerRadius: tokens.radius.md)
        .fill(selected ? Color(roles.raised) : .clear)
    )
    .accessibilityAddTraits(selected ? .isSelected : [])
  }
}

extension KeelListRow where Accessory == EmptyView {
  /// A row with no accessory.
  public init(
    _ title: String, detail: String? = nil, glyph: KeelGlyph? = nil, selected: Bool = false
  ) {
    self.init(title, detail: detail, glyph: glyph, selected: selected) { EmptyView() }
  }
}

/// A fact or property row: its label in the muted role at its start and its value at its end.
public struct KeelFactRow<Value: View>: View {
  let label: String
  let value: Value
  @Environment(\.keelTokens) private var tokens

  /// A row labelled `label` showing `value`.
  public init(_ label: String, @ViewBuilder value: () -> Value) {
    self.label = label
    self.value = value()
  }

  /// The label and the value on one line.
  public var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: tokens.space.s24) {
      Text(verbatim: label).keelType(.body).foregroundStyle(Color(tokens.color.muted))
        .fixedSize()
      Spacer(minLength: 0)
      value
    }
    .accessibilityElement(children: .combine)
  }
}

extension KeelFactRow where Value == FactText {
  /// A row whose value is words in the body role, or a property's value quoted from data in the
  /// face for quoted data.
  public init(_ label: String, value: String, quoted: Bool = false) {
    self.init(label) { FactText(text: value, quoted: quoted) }
  }
}

/// A fact row's value in words.
public struct FactText: View {
  let text: String
  let quoted: Bool
  @Environment(\.keelTokens) private var tokens

  /// The words, at the row's end.
  public var body: some View {
    Text(verbatim: text).keelType(quoted ? .mono : .body)
      .foregroundStyle(Color(tokens.color.body))
      .multilineTextAlignment(.trailing)
  }
}

/// A notice: words in the caption role on a panel at the large radius, led by a glyph in the
/// tone's ink. A neutral notice is a quiet note, on the inset fill in the muted role; a toned one
/// sits on its tone's fill, a danger one inside the danger border.
public struct KeelNotice: View {
  let text: String
  let tone: StatusTone
  let glyph: KeelGlyph?
  let lineHeight: Double?
  let measured: Bool
  @Environment(\.keelTokens) private var tokens

  /// A notice reading `text` in `tone`, led by `glyph`.
  public init(_ text: String, tone: StatusTone = .neutral, glyph: KeelGlyph? = nil) {
    self.text = text
    self.tone = tone
    self.glyph = glyph
    lineHeight = nil
    measured = false
  }

  /// A notice at the top of what it speaks for, its words in lines `lineHeight` times their size
  /// apart (nil: the face's own line): led by `glyph` at 16 points, `space.12` before the words
  /// and centred on them, `space.16` across and `space.10` down; without a glyph, its words at
  /// the top, `space.16` in on every side. The hairline sits inside the padding.
  public init(_ text: String, tone: StatusTone = .neutral, glyph: KeelGlyph?, lineHeight: Double?) {
    self.text = text
    self.tone = tone
    self.glyph = glyph
    self.lineHeight = lineHeight
    measured = true
  }

  /// The glyph and the words on the panel.
  public var body: some View {
    let roles = tokens.color
    let colors = tone.colors(roles)
    let neutral = tone == .neutral
    let shape = RoundedRectangle(cornerRadius: tokens.radius.lg)
    let space = tokens.space
    let hairline: Double = measured ? 1 : 0
    let down = measured && glyph == nil ? space.s16 : space.s10
    HStack(
      alignment: measured && glyph != nil ? .center : .top,
      spacing: measured ? space.s12 : space.s10
    ) {
      if let glyph {
        GlyphView(glyph, size: measured ? 16 : tokens.line(.caption), color: Color(colors.ink))
      }
      Text(verbatim: text).keelType(.caption, lineHeight: lineHeight)
        .foregroundStyle(Color(neutral ? roles.muted : roles.body))
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    .padding(.horizontal, space.s16 + hairline)
    .padding(.vertical, down + hairline)
    .background(shape.fill(Color(neutral ? roles.inset : colors.fill)))
    .overlay(
      shape.strokeBorder(Color(tone == .danger ? roles.dangerBorder : roles.edge), lineWidth: 1)
    )
    .accessibilityElement(children: .combine)
  }
}

/// A status line: a glyph and words in the caption role, both in the tone's ink, the muted role
/// when neutral.
public struct KeelStatusLine: View {
  let text: String
  let tone: StatusTone
  let glyph: KeelGlyph?
  @Environment(\.keelTokens) private var tokens

  /// A line reading `text` in `tone`, led by `glyph`.
  public init(_ text: String, tone: StatusTone = .neutral, glyph: KeelGlyph? = nil) {
    self.text = text
    self.tone = tone
    self.glyph = glyph
  }

  /// The glyph and the words.
  public var body: some View {
    let ink = Color(tone.colors(tokens.color).ink)
    HStack(spacing: tokens.space.s6) {
      if let glyph { GlyphView(glyph, size: tokens.line(.caption), color: ink) }
      Text(verbatim: text).keelType(.caption).foregroundStyle(ink)
    }
    .accessibilityElement(children: .combine)
  }
}
