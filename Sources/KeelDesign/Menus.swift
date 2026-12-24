import KeelDesignConfig
import SwiftUI

/// A split button: one primary button in two parts, its words and their glyph on the action fill,
/// a hairline in the control edge the full height between them, and a chevron that shows a menu
/// under the button. The main part runs `action`; the chevron sets `menuShown`, which the app also
/// reads to learn the menu opened and sets to open it from `action`. Off, both parts sit on the
/// raised fill in the muted role.
public struct KeelSplitButton<Menu: View>: View {
  let title: String
  let glyph: KeelGlyph?
  let menuShown: Binding<Bool>
  let action: () -> Void
  let menu: Menu
  @Environment(\.isEnabled) private var enabled
  @Environment(\.keelTokens) private var tokens

  /// A split button reading `title` after `glyph` when given, that runs `action`, with `menu`
  /// shown under it while `menuShown` is true. A screen reader hears two buttons, both named
  /// `title`.
  public init(
    _ title: String, glyph: KeelGlyph? = nil, menuShown: Binding<Bool>,
    action: @escaping () -> Void, @ViewBuilder menu: () -> Menu
  ) {
    self.title = title
    self.glyph = glyph
    self.menuShown = menuShown
    self.action = action
    self.menu = menu()
  }

  /// The two parts on one fill, and the menu.
  public var body: some View {
    let roles = tokens.color
    let space = tokens.space
    let ink = Color(enabled ? roles.actionText : roles.muted)
    let line = tokens.line(.body, weight: .medium)
    HStack(spacing: 0) {
      Button(action: action) {
        HStack(spacing: space.s8) {
          if let glyph { GlyphView(glyph, size: line, color: ink) }
          Text(verbatim: title).keelType(.body, weight: .medium).foregroundStyle(ink)
            .lineLimit(1).fixedSize()
        }
        .padding(.horizontal, space.s12)
        .padding(.vertical, space.s10)
      }
      .buttonStyle(.wholeLabel)
      Rectangle().fill(Color(roles.controlEdge)).frame(width: 1)
      Button {
        menuShown.wrappedValue = true
      } label: {
        GlyphView(.chevronDown, size: 16, color: ink)
          .padding(.horizontal, space.s8)
          .frame(maxHeight: .infinity)
      }
      .buttonStyle(.wholeLabel)
      .accessibilityLabel(Text(verbatim: title))
    }
    .fixedSize()
    .background(Color(enabled ? roles.action : roles.raised))
    .clipShape(RoundedRectangle(cornerRadius: tokens.radius.md))
    .popover(isPresented: menuShown, arrowEdge: .bottom) { menu }
  }
}

/// A menu's list, such as a split button's: its rows on the surface, padded by `space.6`. The app
/// sets its width.
public struct KeelMenuList<Content: View>: View {
  let content: Content
  @Environment(\.keelTokens) private var tokens

  /// A list of `content`: group labels, items and dividers, from the top.
  public init(@ViewBuilder content: () -> Content) {
    self.content = content()
  }

  /// The rows in a column.
  public var body: some View {
    VStack(alignment: .leading, spacing: 0) { content }
      .padding(tokens.space.s6)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(Color(tokens.color.surface))
  }
}

/// A menu group's label over its items: the words at medium weight in the section role in the
/// muted role, `space.10` across, `space.8` above and `space.4` below. A screen reader hears a
/// heading.
public struct KeelMenuGroupLabel: View {
  let text: String
  @Environment(\.keelTokens) private var tokens

  /// A label reading `text`.
  public init(_ text: String) {
    self.text = text
  }

  /// The words.
  public var body: some View {
    Text(verbatim: text).keelType(.section, weight: .medium)
      .foregroundStyle(Color(tokens.color.muted))
      .padding(.horizontal, tokens.space.s10)
      .padding(.top, tokens.space.s8)
      .padding(.bottom, tokens.space.s4)
      .accessibilityAddTraits(.isHeader)
  }
}

/// A menu's item: a button the width of the list, its content `space.10` across and `space.8`
/// down at the least, on the raised fill at the medium radius while it is the selected one or
/// under the pointer.
public struct KeelMenuItem<Content: View>: View {
  let selected: Bool
  let action: () -> Void
  let content: Content
  @State private var hovered = false
  @Environment(\.keelTokens) private var tokens

  /// An item showing `content`, marked `selected`, that runs `action`.
  public init(
    selected: Bool = false, action: @escaping () -> Void, @ViewBuilder content: () -> Content
  ) {
    self.selected = selected
    self.action = action
    self.content = content()
  }

  /// The content on its row.
  public var body: some View {
    let shape = RoundedRectangle(cornerRadius: tokens.radius.md)
    let least = tokens.line(.body) + 2 * tokens.space.s8
    Button(action: action) {
      content
        .padding(.horizontal, tokens.space.s10)
        .frame(maxWidth: .infinity, minHeight: least, alignment: .leading)
        .background(shape.fill(selected || hovered ? Color(tokens.color.raised) : .clear))
        .contentShape(shape)
    }
    .buttonStyle(.wholeLabel)
    .onHover { hovered = $0 }
  }
}

/// A rule between a menu's groups: a hairline in the edge role, `space.4` in from the list's sides
/// and `space.6` from the rows.
public struct KeelMenuDivider: View {
  @Environment(\.keelTokens) private var tokens

  /// The rule.
  public init() {}

  /// The hairline.
  public var body: some View {
    Rectangle().fill(Color(tokens.color.edge)).frame(height: 1)
      .padding(.horizontal, tokens.space.s4)
      .padding(.vertical, tokens.space.s6)
      .accessibilityHidden(true)
  }
}

/// A checkbox's box, as tall as a section label's line at medium weight, at the small radius: off,
/// on the surface inside the control edge; on, on the action fill with a check in the action text
/// inset by the hairline. It draws the state only: the row or button it sits in takes the click and
/// says the state to a screen reader, which skips the box.
public struct KeelCheckbox: View {
  let isOn: Bool
  @Environment(\.keelTokens) private var tokens

  /// The box, checked when `isOn`.
  public init(isOn: Bool) {
    self.isOn = isOn
  }

  /// The box and its check.
  public var body: some View {
    let side = tokens.line(.section, weight: .medium)
    let shape = RoundedRectangle(cornerRadius: tokens.radius.sm)
    let roles = tokens.color
    ZStack {
      if isOn {
        shape.fill(Color(roles.action))
        GlyphView(.check, size: side - 2, color: Color(roles.actionText))
      } else {
        shape.fill(Color(roles.surface))
        shape.strokeBorder(Color(roles.controlEdge), lineWidth: 1)
      }
    }
    .frame(width: side, height: side)
    .accessibilityHidden(true)
  }
}
