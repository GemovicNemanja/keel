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
    case (.secondary, _):
      (fill, edge, ink) = (
        pressed ? roles.raised : roles.surface, roles.controlEdge,
        enabled ? roles.body : roles.muted
      )
    case (.quiet, _):
      (fill, edge, ink) = (pressed ? roles.raised : nil, nil, enabled ? roles.body : roles.muted)
    }
  }

  /// An icon button's look: the secondary button's square, its glyph in the danger role when it
  /// deletes.
  init(iconDestructive destructive: Bool, enabled: Bool, pressed: Bool, _ roles: ColorRoles) {
    let square = ButtonLook(.secondary, enabled: enabled, pressed: pressed, roles)
    (fill, edge) = (square.fill, square.edge)
    ink = !enabled ? roles.muted : destructive ? roles.danger : roles.body
  }
}

/// A button's look in a window or the menu: its words at medium weight in the body role, or the
/// caption role when small, on a rounded rectangle padded by the space steps. Off, a button keeps
/// its words legible in the muted role.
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
  }

  /// How large the button is.
  public enum Size: String, CaseIterable, Sendable {
    /// A window's or a footer's button.
    case regular
    /// A small pill, in a row or a card.
    case small
  }

  let role: Role
  let size: Size

  /// A button of `role` at `size`.
  public init(_ role: Role, size: Size = .regular) {
    self.role = role
    self.size = size
  }

  /// The label drawn in the role's colours, in the state the button is in.
  public func makeBody(configuration: Configuration) -> some View {
    KeelButtonBody(configuration: configuration, role: role, size: size)
  }
}

extension ButtonStyle where Self == KeelButtonStyle {
  /// A Keel button of `role` at `size`.
  public static func keel(_ role: KeelButtonStyle.Role, size: KeelButtonStyle.Size = .regular)
    -> KeelButtonStyle
  {
    KeelButtonStyle(role, size: size)
  }
}

private struct KeelButtonBody: View {
  let configuration: ButtonStyleConfiguration
  let role: KeelButtonStyle.Role
  let size: KeelButtonStyle.Size
  @Environment(\.isEnabled) private var enabled
  @Environment(\.keelTokens) private var tokens

  var body: some View {
    let look = ButtonLook(
      role, enabled: enabled, pressed: configuration.isPressed, tokens.color)
    let space = tokens.space
    let small = size == .small
    let shape = RoundedRectangle(cornerRadius: tokens.radius.md)
    let fill: Color = look.fill.map { Color($0) } ?? .clear
    let edge: Color = look.edge.map { Color($0) } ?? .clear
    return configuration.label
      .keelType(small ? .caption : .body, weight: .medium)
      .foregroundStyle(Color(look.ink))
      .lineLimit(1)
      .fixedSize()
      .padding(.horizontal, small ? space.s10 : space.s12)
      .padding(.vertical, small ? space.s6 : space.s10)
      .background(shape.fill(fill))
      .overlay(shape.strokeBorder(edge, lineWidth: 1))
      .contentShape(shape)
      .keelPressed(configuration.isPressed)
  }
}

/// A button that is one glyph, square, on the surface inside the control edge: the glyph in the
/// body role, the danger role when it deletes, the muted role when off. Its label is what a
/// screen reader says and what its tooltip shows (`keelTooltip(_:)`).
public struct KeelIconButton: View {
  let glyph: KeelGlyph
  let label: String
  let destructive: Bool
  let action: () -> Void
  @Environment(\.isEnabled) private var enabled
  @Environment(\.keelTokens) private var tokens

  /// A button showing `glyph`, named `label`, that runs `action`.
  public init(
    _ glyph: KeelGlyph, label: String, destructive: Bool = false, action: @escaping () -> Void
  ) {
    self.glyph = glyph
    self.label = label
    self.destructive = destructive
    self.action = action
  }

  /// The glyph in its square.
  public var body: some View {
    let look = ButtonLook(
      iconDestructive: destructive, enabled: enabled, pressed: false, tokens.color)
    Button(action: action) {
      GlyphView(glyph, size: 16, color: Color(look.ink))
        .padding(tokens.space.s6)
    }
    .buttonStyle(IconSquareStyle(destructive: destructive))
    .keelTooltip(label)
    .accessibilityLabel(label)
  }
}

/// The icon button's square under its glyph, on the raised fill while pressed.
private struct IconSquareStyle: ButtonStyle {
  let destructive: Bool

  func makeBody(configuration: Configuration) -> some View {
    IconSquare(configuration: configuration, destructive: destructive)
  }
}

private struct IconSquare: View {
  let configuration: ButtonStyleConfiguration
  let destructive: Bool
  @Environment(\.isEnabled) private var enabled
  @Environment(\.keelTokens) private var tokens

  var body: some View {
    let look = ButtonLook(
      iconDestructive: destructive, enabled: enabled, pressed: configuration.isPressed,
      tokens.color)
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
