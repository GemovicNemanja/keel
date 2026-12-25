import KeelDesignConfig
import SwiftUI

/// A plain button whose whole label frame takes the click. The platform's plain style answers only
/// where the label draws ink, so the empty space of a row would ignore a click; this style draws as
/// the plain one and gives the label a rectangular hit shape.
public struct WholeLabelButtonStyle: PrimitiveButtonStyle {
  /// The style.
  public init() {}

  /// The label as a plain button, all of its frame answering.
  public func makeBody(configuration: Configuration) -> some View {
    Button(role: configuration.role, action: configuration.trigger) {
      configuration.label.contentShape(Rectangle())
    }
    .buttonStyle(.plain)
  }
}

extension PrimitiveButtonStyle where Self == WholeLabelButtonStyle {
  /// The plain look, with the whole label frame taking the click.
  public static var wholeLabel: WholeLabelButtonStyle { WholeLabelButtonStyle() }
}

/// The fill, border and ink of a button in one state; a nil fill or border draws none.
struct ButtonLook: Equatable {
  let fill: DesignColor?
  let edge: DesignColor?
  let ink: DesignColor

  init(_ role: KeelButtonStyle.Role, enabled: Bool, pressed: Bool, _ roles: ColorRoles) {
    switch (role, enabled) {
    case (.primary, true): (fill, edge, ink) = (roles.action, roles.action, roles.actionText)
    case (.destructive, true):
      (fill, edge, ink) = (roles.dangerFill, roles.dangerFill, roles.onDanger)
    case (.primary, false), (.destructive, false):
      (fill, edge, ink) = (roles.raised, roles.raised, roles.muted)
    case (.secondary, _), (.secondaryDestructive, _):
      let words = role == .secondaryDestructive ? roles.danger : roles.body
      (fill, edge, ink) = (
        pressed ? roles.raised : roles.surface, roles.controlEdge, enabled ? words : roles.muted
      )
    case (.quiet, _), (.link, _):
      (fill, edge, ink) = (pressed ? roles.raised : nil, nil, enabled ? roles.body : roles.muted)
    }
  }

  /// An icon button's look: the secondary button's square, its glyph in its role's colour.
  init(icon role: KeelIconButton.Role, enabled: Bool, pressed: Bool, _ roles: ColorRoles) {
    let square = ButtonLook(.secondary, enabled: enabled, pressed: pressed, roles)
    (fill, edge) = (square.fill, square.edge)
    switch (role, enabled) {
    case (_, false): ink = roles.muted
    case (.standard, true): ink = roles.body
    case (.emphasized, true): ink = roles.ink
    case (.destructive, true): ink = roles.danger
    }
  }

  /// An icon button's look: the secondary button's square, its glyph in the danger role when it
  /// deletes.
  init(iconDestructive destructive: Bool, enabled: Bool, pressed: Bool, _ roles: ColorRoles) {
    self.init(
      icon: destructive ? .destructive : .standard, enabled: enabled, pressed: pressed, roles)
  }
}

/// A button's look in a window or the menu: its words at medium weight in the body role, or the
/// caption role when small or compact, on a rounded rectangle padded by the space steps, led by a
/// glyph in the words' colour when given. Off, a button keeps its words legible in the muted role.
public struct KeelButtonStyle: ButtonStyle {
  /// What the button does, which sets its colours.
  public enum Role: String, CaseIterable, Sendable {
    /// The one decision of a surface: on the action fill.
    case primary
    /// Any other choice: on the surface inside the control edge.
    case secondary
    /// A choice with no frame, such as Cancel beside a decision.
    case quiet
    /// A choice that deletes or stops something: on the danger fill.
    case destructive
    /// A deletion offered beside other choices, not yet asked: on the surface inside the control
    /// edge, its words in the danger role.
    case secondaryDestructive
    /// A link in a line: no frame, its words underlined, at the small radius.
    case link
  }

  /// How large the button is.
  public enum Size: String, CaseIterable, Sendable {
    /// A window's or a footer's button.
    case regular
    /// A small pill, in a row or a card.
    case small
    /// A compact pill, in a dense row such as the menu's.
    case compact
  }

  let role: Role
  let size: Size
  let glyph: KeelGlyph?
  let glyphSize: Double?

  /// A button of `role` at `size`.
  public init(_ role: Role, size: Size = .regular) {
    self.role = role
    self.size = size
    glyph = nil
    glyphSize = nil
  }

  /// A button of `role` at `size` whose words follow `glyph`, drawn in their colour `glyphSize`
  /// points square, or as tall as their line when nil.
  public init(_ role: Role, size: Size = .regular, glyph: KeelGlyph, glyphSize: Double? = nil) {
    self.role = role
    self.size = size
    self.glyph = glyph
    self.glyphSize = glyphSize
  }

  /// The label drawn in the role's colours, in the state the button is in.
  public func makeBody(configuration: Configuration) -> some View {
    KeelButtonBody(
      configuration: configuration, role: role, size: size, glyph: glyph, glyphSize: glyphSize)
  }
}

extension ButtonStyle where Self == KeelButtonStyle {
  /// A Keel button of `role` at `size`.
  public static func keel(_ role: KeelButtonStyle.Role, size: KeelButtonStyle.Size = .regular)
    -> KeelButtonStyle
  {
    KeelButtonStyle(role, size: size)
  }

  /// A Keel button of `role` at `size` led by `glyph`, `glyphSize` points square or as tall as
  /// its words' line.
  public static func keel(
    _ role: KeelButtonStyle.Role, size: KeelButtonStyle.Size = .regular, glyph: KeelGlyph,
    glyphSize: Double? = nil
  ) -> KeelButtonStyle {
    KeelButtonStyle(role, size: size, glyph: glyph, glyphSize: glyphSize)
  }
}

/// The space steps of a button's size: across, down, and between its glyph and its words.
struct ButtonMeasure: Equatable {
  let role: TypeRole
  let across: Double
  let down: Double
  let gap: Double

  init(_ size: KeelButtonStyle.Size, _ role: KeelButtonStyle.Role, _ space: SpaceScale) {
    switch size {
    case .regular: (self.role, across, down, gap) = (.body, space.s12, space.s10, space.s8)
    case .small: (self.role, across, down, gap) = (.caption, space.s10, space.s6, space.s6)
    case .compact: (self.role, across, down, gap) = (.caption, space.s8, space.s4, space.s6)
    }
  }
}

private struct KeelButtonBody: View {
  let configuration: ButtonStyleConfiguration
  let role: KeelButtonStyle.Role
  let size: KeelButtonStyle.Size
  let glyph: KeelGlyph?
  let glyphSize: Double?
  @Environment(\.isEnabled) private var enabled
  @Environment(\.keelTokens) private var tokens

  var body: some View {
    let look = ButtonLook(
      role, enabled: enabled, pressed: configuration.isPressed, tokens.color)
    let measure = ButtonMeasure(size, role, tokens.space)
    let link = role == .link
    let shape = RoundedRectangle(cornerRadius: link ? tokens.radius.sm : tokens.radius.md)
    let fill: Color = look.fill.map { Color($0) } ?? .clear
    let edge: Color = look.edge.map { Color($0) } ?? .clear
    let ink = Color(look.ink)
    return HStack(spacing: measure.gap) {
      if let glyph {
        let side = glyphSize ?? tokens.line(measure.role, weight: .medium)
        GlyphView(glyph, size: side, color: ink)
      }
      configuration.label
        .keelType(measure.role, weight: .medium)
        .underline(link)
        .foregroundStyle(ink)
        .lineLimit(1)
        .fixedSize()
    }
    .padding(.horizontal, link ? tokens.space.s8 : measure.across)
    .padding(.vertical, measure.down)
    .background(shape.fill(fill))
    .overlay(shape.strokeBorder(edge, lineWidth: 1))
    .contentShape(shape)
    .keelPressed(configuration.isPressed)
  }
}

/// A button that is one glyph, square, on the surface inside the control edge: the glyph in its
/// role's colour, the muted role when off. Its label is what a screen reader says; its help, or
/// its label when it has none, is what its tooltip shows (`keelTooltip(_:)`).
public struct KeelIconButton: View {
  /// The colour of the glyph, by what the button does.
  public enum Role: String, CaseIterable, Sendable {
    /// Most actions: the body role.
    case standard
    /// An action that turns something on: the ink.
    case emphasized
    /// An action that deletes: the danger role.
    case destructive
  }

  /// How large the square is.
  public enum Size: String, CaseIterable, Sendable {
    /// A row's own action: a 16 point glyph padded by `space.6`.
    case regular
    /// A dense row's, such as the menu's: a glyph as tall as a section label's line, padded by
    /// `space.4` and the hairline.
    case compact
  }

  let glyph: KeelGlyph
  let label: String
  let role: Role
  let size: Size
  let help: String?
  let hint: String?
  let action: () -> Void
  @Environment(\.isEnabled) private var enabled
  @Environment(\.keelTokens) private var tokens

  /// A button showing `glyph`, named `label`, that runs `action`.
  public init(
    _ glyph: KeelGlyph, label: String, destructive: Bool = false, action: @escaping () -> Void
  ) {
    self.init(glyph, label: label, role: destructive ? .destructive : .standard, action: action)
  }

  /// A button showing `glyph` in `role`'s colour at `size`, named `label`, that runs `action`.
  /// Its tooltip shows `help`, such as why it is off, or `label` when nil; a screen reader says
  /// `label`, then `hint`.
  public init(
    _ glyph: KeelGlyph, label: String, role: Role, size: Size = .regular, help: String? = nil,
    hint: String? = nil, action: @escaping () -> Void
  ) {
    self.glyph = glyph
    self.label = label
    self.role = role
    self.size = size
    self.help = help
    self.hint = hint
    self.action = action
  }

  /// What the tooltip shows.
  var tooltip: String { help ?? label }

  /// The glyph's side and the padding around it.
  static func measure(_ size: Size, _ tokens: DesignTokens) -> (glyph: Double, padding: Double) {
    switch size {
    case .regular: return (16, tokens.space.s6)
    case .compact: return (tokens.line(.section, weight: .medium), tokens.space.s4 + 1)
    }
  }

  /// The glyph in its square.
  public var body: some View {
    let look = ButtonLook(icon: role, enabled: enabled, pressed: false, tokens.color)
    let measure = Self.measure(size, tokens)
    Button(action: action) {
      GlyphView(glyph, size: measure.glyph, color: Color(look.ink))
        .padding(measure.padding)
    }
    .buttonStyle(IconSquareStyle(role: role))
    .keelTooltip(tooltip)
    .accessibilityLabel(Text(verbatim: label))
    .accessibilityHint(Text(verbatim: hint ?? ""))
  }
}

/// The icon button's square under its glyph, on the raised fill while pressed.
private struct IconSquareStyle: ButtonStyle {
  let role: KeelIconButton.Role

  func makeBody(configuration: Configuration) -> some View {
    IconSquare(configuration: configuration, role: role)
  }
}

private struct IconSquare: View {
  let configuration: ButtonStyleConfiguration
  let role: KeelIconButton.Role
  @Environment(\.isEnabled) private var enabled
  @Environment(\.keelTokens) private var tokens

  var body: some View {
    let look = ButtonLook(
      icon: role, enabled: enabled, pressed: configuration.isPressed, tokens.color)
    let shape = RoundedRectangle(cornerRadius: tokens.radius.md)
    let fill: Color = look.fill.map { Color($0) } ?? .clear
    let edge: Color = look.edge.map { Color($0) } ?? .clear
    return configuration.label
      .background(shape.fill(fill))
      .overlay(shape.strokeBorder(edge, lineWidth: 1))
      .contentShape(shape)
      .keelPressed(configuration.isPressed)
  }
}

/// A footer's link: an unframed button, its glyph in the muted role before its words at medium
/// weight in the body role.
public struct KeelFooterLink: View {
  let title: String
  let glyph: KeelGlyph?
  let action: () -> Void
  @Environment(\.isEnabled) private var enabled
  @Environment(\.keelTokens) private var tokens

  /// A link reading `title`, led by `glyph` when given, that runs `action`.
  public init(_ title: String, glyph: KeelGlyph? = nil, action: @escaping () -> Void) {
    self.title = title
    self.glyph = glyph
    self.action = action
  }

  /// The glyph and the words.
  public var body: some View {
    let roles = tokens.color
    Button(action: action) {
      HStack(spacing: tokens.space.s8) {
        if let glyph {
          GlyphView(glyph, size: tokens.line(.body, weight: .medium), color: Color(roles.muted))
        }
        Text(verbatim: title).keelType(.body, weight: .medium)
          .foregroundStyle(Color(enabled ? roles.body : roles.muted))
      }
      .padding(.horizontal, tokens.space.s8)
      .padding(.vertical, tokens.space.s10)
    }
    .buttonStyle(.wholeLabel)
  }
}
