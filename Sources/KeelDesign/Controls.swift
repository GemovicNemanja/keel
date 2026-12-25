import KeelDesignConfig
import SwiftUI

/// A switch's look, on or off, a capsule as tall as its knob and `space.2` on either side and as
/// wide as two knobs and `space.2` on either side, its knob as tall as a section label's line at
/// medium weight: on, the action track with the knob in the action text at its end; off, the
/// raised track inside the edge with a knob the hairline smaller on each side, on the surface
/// inside a control-edge ring, at its start inside the track's edge.
public struct KeelSwitchLook: View {
  let isOn: Bool
  @Environment(\.keelTokens) private var tokens

  /// The look of a switch that `isOn`.
  public init(isOn: Bool) {
    self.isOn = isOn
  }

  /// The track's size and the knob's side, on, from the tokens.
  nonisolated static func measure(_ tokens: DesignTokens) -> (
    size: CGSize, knob: Double, inset: Double
  ) {
    let knob = tokens.line(.section, weight: .medium)
    let inset = tokens.space.s2
    return (CGSize(width: 2 * knob + 2 * inset, height: knob + 2 * inset), knob, inset)
  }

  /// The track and its knob.
  public var body: some View {
    let roles = tokens.color
    let measure = Self.measure(tokens)
    let side = isOn ? measure.knob : measure.knob - 2
    let centre =
      isOn
      ? measure.size.width - measure.inset - side / 2 : measure.inset + 1 + side / 2
    ZStack(alignment: .topLeading) {
      if isOn {
        Capsule().fill(Color(roles.action))
      } else {
        Capsule().fill(Color(roles.raised))
          .overlay(Capsule().strokeBorder(Color(roles.edge), lineWidth: 1))
      }
      Circle().fill(Color(isOn ? roles.actionText : roles.surface))
        .overlay(Circle().strokeBorder(isOn ? .clear : Color(roles.controlEdge), lineWidth: 1))
        .frame(width: side, height: side)
        .position(x: centre, y: measure.size.height / 2)
    }
    .frame(width: measure.size.width, height: measure.size.height)
    .accessibilityHidden(true)
  }
}

/// A switch the app decides: a button showing `KeelSwitchLook`, so the app's state, not the
/// control's, says whether it is on. Pressed, it runs the app's action; off, it shows its help,
/// such as why it can't be turned, in its tooltip. A screen reader hears its label, the toggle
/// trait with whether it is on, and its hint.
public struct KeelSwitchButton: View {
  let isOn: Bool
  let label: String
  let help: String?
  let hint: String?
  let action: () -> Void

  /// A switch named `label`, on when `isOn`, that runs `action`, with `help` in its tooltip and
  /// `hint` after its name.
  public init(
    isOn: Bool, label: String, help: String? = nil, hint: String? = nil,
    action: @escaping () -> Void
  ) {
    self.isOn = isOn
    self.label = label
    self.help = help
    self.hint = hint
    self.action = action
  }

  /// The traits a screen reader hears.
  var traits: AccessibilityTraits { isOn ? [.isToggle, .isSelected] : .isToggle }

  /// The look in a button.
  public var body: some View {
    Button(action: action) {
      KeelSwitchLook(isOn: isOn).contentShape(Capsule())
    }
    .buttonStyle(.wholeLabel)
    .keelTooltip(help)
    .accessibilityLabel(Text(verbatim: label))
    .accessibilityAddTraits(traits)
    .accessibilityHint(Text(verbatim: hint ?? ""))
  }
}

extension View {
  /// Draws a field's chrome round this view, a text field or a menu's label: `space.12` and the
  /// hairline across and `space.8` down, on the colour role `ground` names inside the control edge
  /// at the medium radius.
  public func keelFieldChrome(ground: KeyPath<ColorRoles, DesignColor> = \.surface) -> some View {
    modifier(FieldChrome(ground: ground, across: nil))
  }
}

/// A field's chrome, `across` points in, or `space.12` with none.
struct FieldChrome: ViewModifier {
  let ground: KeyPath<ColorRoles, DesignColor>
  let across: Double?
  @Environment(\.keelTokens) private var tokens

  func body(content: Content) -> some View {
    let shape = RoundedRectangle(cornerRadius: tokens.radius.md)
    content
      .padding(.horizontal, (across ?? tokens.space.s12) + 1)
      .padding(.vertical, tokens.space.s8)
      .background(shape.fill(Color(tokens.color[keyPath: ground])))
      .overlay(shape.strokeBorder(Color(tokens.color.controlEdge), lineWidth: 1))
      .contentShape(shape)
  }
}

/// A select: a menu drawn as a field, its value in the ink and a 16 point chevron in the muted role
/// after it, inside the field's chrome. `regular` sets the value in the body role `space.8` before
/// the chevron, `space.12` across; `small` at medium weight in the caption role `space.6` before
/// it, `space.10` across. The menu holds the app's options; a screen reader hears its name and its
/// value.
public struct KeelSelect<Options: View>: View {
  /// How large the select is.
  public enum Size: String, CaseIterable, Sendable {
    /// A form's select.
    case regular
    /// A dense row's select, such as an editor's.
    case small
  }

  let value: String
  let name: String
  let size: Size
  let ground: KeyPath<ColorRoles, DesignColor>
  let options: Options
  @Environment(\.keelTokens) private var tokens

  /// A select named `name` showing `value` at `size` on the colour role `ground` names, its menu
  /// holding `options`.
  public init(
    _ value: String, name: String, size: Size = .regular,
    ground: KeyPath<ColorRoles, DesignColor> = \.surface, @ViewBuilder options: () -> Options
  ) {
    self.value = value
    self.name = name
    self.size = size
    self.ground = ground
    self.options = options()
  }

  /// The menu in its chrome.
  public var body: some View {
    let roles = tokens.color
    let small = size == .small
    Menu {
      options
    } label: {
      HStack(spacing: small ? tokens.space.s6 : tokens.space.s8) {
        Text(verbatim: value).keelType(small ? .caption : .body, weight: small ? .medium : .regular)
          .foregroundStyle(Color(roles.ink)).fixedSize()
        GlyphView(.chevronDown, size: 16, color: Color(roles.muted))
      }
      .contentShape(Rectangle())
    }
    .menuStyle(.button)
    .buttonStyle(.plain)
    .menuIndicator(.hidden)
    .fixedSize()
    // A menu's own label is inset and clipped, so the chrome is drawn round the menu.
    .modifier(FieldChrome(ground: ground, across: small ? tokens.space.s10 : nil))
    .accessibilityLabel(Text(verbatim: name))
    .accessibilityValue(Text(verbatim: value))
  }
}

/// A chip that is chosen or not, such as a day of the week: its word at medium weight in the
/// caption role, centred in a square of the icon set's 16 points and `space.6` on each side, at
/// the medium radius. Chosen, it sits on the action fill in the action text; otherwise on the
/// surface inside the control edge in the body role. A screen reader hears its name and whether
/// it is chosen.
public struct KeelToggleChip: View {
  let text: String
  let name: String
  let isOn: Bool
  let action: () -> Void
  @Environment(\.keelTokens) private var tokens

  /// A chip reading `text`, named `name`, chosen when `isOn`, that runs `action`.
  public init(_ text: String, name: String, isOn: Bool, action: @escaping () -> Void) {
    self.text = text
    self.name = name
    self.isOn = isOn
    self.action = action
  }

  /// The fill, the ink and the border of a chip that `isOn`.
  nonisolated static func look(isOn: Bool, _ roles: ColorRoles) -> ButtonLook {
    isOn
      ? ButtonLook(.primary, enabled: true, pressed: false, roles)
      : ButtonLook(.secondary, enabled: true, pressed: false, roles)
  }

  /// The word on its square.
  public var body: some View {
    let look = Self.look(isOn: isOn, tokens.color)
    let shape = RoundedRectangle(cornerRadius: tokens.radius.md)
    let side = 16 + 2 * tokens.space.s6
    Button(action: action) {
      Text(verbatim: text).keelType(.caption, weight: .medium)
        .foregroundStyle(Color(look.ink))
        .frame(width: side, height: side)
        .background(shape.fill(look.fill.map { Color($0) } ?? .clear))
        .overlay(shape.strokeBorder(look.edge.map { Color($0) } ?? .clear, lineWidth: 1))
        .contentShape(shape)
    }
    .buttonStyle(.wholeLabel)
    .accessibilityLabel(Text(verbatim: name))
    .accessibilityAddTraits(isOn ? .isSelected : [])
  }
}
