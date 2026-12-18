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
  func colors(_ roles: ColorRoles) -> (ink: DesignColor, fill: DesignColor) {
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
  func line(_ role: TypeRole, weight: TypeWeight = .regular) -> Double {
    LineBox.faceLine(Faces.font(face(role, weight: weight)))
  }
}

/// A badge: a word in its tone's ink at medium weight in the section role, on the tone's fill at
/// the small radius, led by a glyph as tall as the word's line when given.
public struct KeelBadge: View {
  let text: String
  let tone: StatusTone
  let glyph: KeelGlyph?
  @Environment(\.keelTokens) private var tokens

  /// A badge reading `text` in `tone`, led by `glyph`.
  public init(_ text: String, tone: StatusTone = .neutral, glyph: KeelGlyph? = nil) {
    self.text = text
    self.tone = tone
    self.glyph = glyph
  }

  /// The glyph and the word on the fill.
  public var body: some View {
    let colors = tone.colors(tokens.color)
    HStack(spacing: tokens.space.s4) {
      if let glyph {
        GlyphView(glyph, size: tokens.line(.section, weight: .medium), color: Color(colors.ink))
      }
      Text(verbatim: text).keelType(.section, weight: .medium).lineLimit(1).fixedSize()
    }
    .foregroundStyle(Color(colors.ink))
    .padding(.horizontal, tokens.space.s8)
    .padding(.vertical, tokens.space.s2)
    .background(RoundedRectangle(cornerRadius: tokens.radius.sm).fill(Color(colors.fill)))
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
  @Environment(\.keelTokens) private var tokens

  /// A notice reading `text` in `tone`, led by `glyph`.
  public init(_ text: String, tone: StatusTone = .neutral, glyph: KeelGlyph? = nil) {
    self.text = text
    self.tone = tone
    self.glyph = glyph
  }

  /// The glyph and the words on the panel.
  public var body: some View {
    let roles = tokens.color
    let colors = tone.colors(roles)
    let neutral = tone == .neutral
    let shape = RoundedRectangle(cornerRadius: tokens.radius.lg)
    HStack(alignment: .top, spacing: tokens.space.s10) {
      if let glyph {
        GlyphView(glyph, size: tokens.line(.caption), color: Color(colors.ink))
      }
      Text(verbatim: text).keelType(.caption)
        .foregroundStyle(Color(neutral ? roles.muted : roles.body))
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    .padding(.horizontal, tokens.space.s16)
    .padding(.vertical, tokens.space.s10)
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
