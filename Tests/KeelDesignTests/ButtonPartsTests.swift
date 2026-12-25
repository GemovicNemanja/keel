import AppKit
import Foundation
import KeelDesignConfig
import SwiftUI
import Testing

@testable import KeelDesign

/// The buttons' roles, sizes and glyphs, the icon button's roles and sizes, the split button and
/// the menu list's parts: their colours in every appearance and their measures under the default
/// and under a design that changes the steps and the type.
@Suite struct ButtonPartColours {
  @Test func theNewRolesTakeTheirColours() throws {
    let roles = try tokens(.light).color
    let deletion = ButtonLook(.secondaryDestructive, enabled: true, pressed: false, roles)
    #expect(deletion.fill == roles.surface && deletion.edge == roles.controlEdge)
    #expect(deletion.ink == roles.danger)
    #expect(
      ButtonLook(.secondaryDestructive, enabled: false, pressed: false, roles).ink == roles.muted)
    #expect(
      ButtonLook(.secondaryDestructive, enabled: true, pressed: true, roles).fill == roles.raised)
    let link = ButtonLook(.link, enabled: true, pressed: false, roles)
    #expect(link.fill == nil && link.edge == nil && link.ink == roles.body)
    #expect(ButtonLook(.link, enabled: false, pressed: false, roles).ink == roles.muted)
  }

  @Test func everyIconRoleKeepsItsGlyphLegibleOnAndOff() throws {
    for appearance in DesignAppearance.allCases {
      let roles = try tokens(appearance).color
      for role in KeelIconButton.Role.allCases {
        for enabled in [true, false] {
          for pressed in [false, true] {
            let look = ButtonLook(icon: role, enabled: enabled, pressed: pressed, roles)
            #expect(look.fill == (pressed ? roles.raised : roles.surface))
            #expect(look.edge == roles.controlEdge)
            let ratio = contrast(look.ink, on: look.fill, over: roles.surface)
            #expect(ratio >= 4.5, "\(role) enabled \(enabled) in \(appearance): \(ratio)")
          }
        }
      }
      let inks = KeelIconButton.Role.allCases.map {
        ButtonLook(icon: $0, enabled: true, pressed: false, roles).ink
      }
      #expect(inks == [roles.body, roles.ink, roles.danger])
    }
  }

  @Test func theOlderIconInitialiserKeepsItsColours() throws {
    let roles = try tokens(.dark).color
    for destructive in [false, true] {
      let old = ButtonLook(iconDestructive: destructive, enabled: true, pressed: false, roles)
      let new = ButtonLook(
        icon: destructive ? .destructive : .standard, enabled: true, pressed: false, roles)
      #expect(old == new)
    }
  }

  @Test func theSplitButtonsWordsReadOnItsFillOnAndOff() throws {
    for appearance in DesignAppearance.allCases {
      let roles = try tokens(appearance).color
      #expect(contrast(roles.actionText, on: roles.action, over: roles.surface) >= 4.5)
      #expect(contrast(roles.muted, on: roles.raised, over: roles.surface) >= 4.5)
      // A menu's selected item: its words in the ink and the body role on the raised fill.
      #expect(contrast(roles.ink, on: roles.raised, over: roles.surface) >= 4.5)
      #expect(contrast(roles.body, on: roles.raised, over: roles.surface) >= 4.5)
    }
  }
}

@MainActor @Suite struct ButtonPartMeasures {
  /// The view's fitting width and height, to a hundredth of a point.
  func size(_ view: some View, _ tokens: DesignTokens) -> (width: Double, height: Double) {
    let size = NSHostingView(rootView: view.environment(\.keelTokens, tokens)).fittingSize
    return ((size.width * 100).rounded() / 100, (size.height * 100).rounded() / 100)
  }

  @Test(arguments: [nil, ComponentMeasures.scaled])
  func buttonsFollowTheirLinesAndSteps(_ groups: String?) throws {
    let tokens = try tokens(.light, groups)
    let space = tokens.space
    let button = Button("Save") {}
    let compact = size(button.buttonStyle(.keel(.secondary, size: .compact)), tokens)
    #expect(compact.height == tokens.line(.caption, weight: .medium) + 2 * space.s4)
    let small = size(button.buttonStyle(.keel(.secondary, size: .small)), tokens)
    #expect(small.width - compact.width == 2 * (space.s10 - space.s8))
    // A link is `space.8` across at every size.
    let link = size(button.buttonStyle(.keel(.link, size: .small)), tokens)
    #expect(compact.width - link.width == 0)
    for (role, buttonSize) in [
      (KeelButtonStyle.Role.primary, KeelButtonStyle.Size.regular), (.secondary, .small),
      (.destructive, .compact),
    ] {
      let plain = size(button.buttonStyle(.keel(role, size: buttonSize)), tokens)
      let led = size(
        button.buttonStyle(.keel(role, size: buttonSize, glyph: .fingerprint)), tokens)
      let measure = ButtonMeasure(buttonSize, role, space)
      #expect(led.height == plain.height, "a glyph as tall as the line keeps the height")
      #expect(led.width - plain.width == tokens.line(measure.role, weight: .medium) + measure.gap)
      let sized = size(
        button.buttonStyle(.keel(role, size: buttonSize, glyph: .fingerprint, glyphSize: 10)),
        tokens)
      #expect(sized.width - plain.width == 10 + measure.gap)
    }
  }

  @Test(arguments: [nil, ComponentMeasures.scaled])
  func iconButtonsAndTheSplitButtonFollowTheirLinesAndSteps(_ groups: String?) throws {
    let tokens = try tokens(.light, groups)
    let space = tokens.space
    let regular = size(KeelIconButton(.play, label: "Run", role: .standard) {}, tokens)
    #expect(regular.width == 16 + 2 * space.s6 && regular.height == regular.width)
    let compact = size(
      KeelIconButton(.square, label: "Stop", role: .destructive, size: .compact) {}, tokens)
    let side = tokens.line(.section, weight: .medium) + 2 * (space.s4 + 1)
    #expect(compact.width == side && compact.height == side)
    let split = size(
      KeelSplitButton("Hand off", glyph: .terminal, menuShown: .constant(false), action: {}) {
        EmptyView()
      }, tokens)
    let regularButton = size(Button("Hand off") {}.buttonStyle(.keel(.primary)), tokens)
    #expect(split.height == regularButton.height)
    let bare = size(
      KeelSplitButton("Hand off", menuShown: .constant(false), action: {}) { EmptyView() },
      tokens)
    #expect(split.width - bare.width == tokens.line(.body, weight: .medium) + space.s8)
    #expect(bare.width == regularButton.width + 1 + 16 + 2 * space.s8)
  }

  @Test(arguments: [nil, ComponentMeasures.scaled])
  func theMenusPartsFollowTheirLinesAndSteps(_ groups: String?) throws {
    let tokens = try tokens(.light, groups)
    let space = tokens.space
    let item = size(KeelMenuItem(action: {}) { Text(verbatim: "Copy") }, tokens)
    #expect(item.height == tokens.line(.body) + 2 * space.s8)
    let label = size(KeelMenuGroupLabel("Group"), tokens)
    #expect(label.height == tokens.line(.section, weight: .medium) + space.s8 + space.s4)
    let divider = size(KeelMenuDivider(), tokens)
    #expect(divider.height == 1 + 2 * space.s6)
    let list = size(KeelMenuList { KeelMenuDivider() }.frame(width: 300), tokens)
    #expect(list.width == 300 && list.height == divider.height + 2 * space.s6)
    for isOn in [false, true] {
      let box = size(KeelCheckbox(isOn: isOn), tokens)
      let side = tokens.line(.section, weight: .medium)
      #expect(box.width == side && box.height == side)
    }
  }

  @Test func aListGrowsWithItsItems() throws {
    let tokens = try tokens(.light)
    func height(_ count: Int) -> Double {
      size(
        KeelMenuList {
          KeelMenuGroupLabel("Group")
          ForEach(0..<count, id: \.self) { index in
            KeelMenuItem(selected: index == 0, action: {}) { Text(verbatim: "Item \(index)") }
          }
        }
        .frame(width: 300), tokens
      ).height
    }
    let item = tokens.line(.body) + 2 * tokens.space.s8
    #expect(height(3) - height(1) == 2 * item)
  }
}

/// What an icon button shows and says: SwiftUI builds no accessibility tree for a view outside an
/// ordered window, so the words are read from the button's own values.
@MainActor @Suite struct IconButtonWords {
  @Test func theTooltipIsTheHelpOrElseTheLabel() {
    let helped = KeelIconButton(
      .minusCircle, label: "Disable", role: .standard, help: "Turn it off for now",
      hint: "Projects, then Alpha", action: {})
    #expect(helped.tooltip == "Turn it off for now")
    #expect(helped.label == "Disable" && helped.hint == "Projects, then Alpha")
    let plain = KeelIconButton(.play, label: "Run") {}
    #expect(plain.tooltip == "Run" && plain.hint == nil && plain.role == .standard)
    #expect(KeelIconButton(.delete, label: "Delete", destructive: true) {}.role == .destructive)
  }
}
