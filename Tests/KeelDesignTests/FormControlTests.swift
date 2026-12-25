import AppKit
import Foundation
import KeelDesignConfig
import SwiftUI
import Testing

@testable import KeelDesign

/// The switch, the field's chrome, the select and the chip that is chosen or not.
@Suite struct FormControlColours {
  @Test func aChosenChipAndAnUnchosenOneKeepTheirWordsLegible() throws {
    for appearance in DesignAppearance.allCases {
      let roles = try tokens(appearance).color
      for isOn in [true, false] {
        let look = KeelToggleChip.look(isOn: isOn, roles)
        #expect(contrast(look.ink, on: look.fill, over: roles.surface) >= 4.5, "\(appearance)")
      }
      // A field's value on either ground, and a select's chevron.
      for ground in [roles.surface, roles.canvas, roles.inset] {
        #expect(contrast(roles.ink, on: ground, over: ground) >= 4.5)
        #expect(contrast(roles.muted, on: ground, over: ground) >= 3)
      }
      // A switch's knob, on, on the action track.
      #expect(contrast(roles.actionText, on: roles.action, over: roles.surface) >= 3)
    }
  }

  @MainActor @Test func aSwitchSaysItIsAToggleAndWhetherItIsOn() {
    let on = KeelSwitchButton(isOn: true, label: "Run on a schedule") {}
    let off = KeelSwitchButton(isOn: false, label: "Run on a schedule") {}
    #expect(on.traits == [.isToggle, .isSelected])
    #expect(off.traits == .isToggle)
  }
}

@MainActor @Suite struct FormControlMeasures {
  func size(_ view: some View, _ tokens: DesignTokens) -> (width: Double, height: Double) {
    let size = NSHostingView(rootView: view.environment(\.keelTokens, tokens)).fittingSize
    return ((size.width * 100).rounded() / 100, (size.height * 100).rounded() / 100)
  }

  @Test(arguments: [nil, ComponentMeasures.scaled])
  func controlsFollowTheirLinesAndSteps(_ groups: String?) throws {
    let tokens = try tokens(.light, groups)
    let space = tokens.space
    let knob = tokens.line(.section, weight: .medium)
    let track = KeelSwitchLook.measure(tokens)
    #expect(abs(track.size.height - (knob + 2 * space.s2)) < 0.001)
    #expect(abs(track.size.width - (2 * knob + 2 * space.s2)) < 0.001)
    let look = size(KeelSwitchLook(isOn: true), tokens)
    #expect(
      abs(look.width - track.size.width) < 0.01 && abs(look.height - track.size.height) < 0.01)
    let button = size(KeelSwitchButton(isOn: false, label: "On") {}, tokens)
    #expect(
      abs(button.width - track.size.width) < 0.01 && abs(button.height - track.size.height) < 0.01)

    let field = size(Text(verbatim: "Value").keelType(.body).keelFieldChrome(), tokens)
    let bare = size(Text(verbatim: "Value").keelType(.body), tokens)
    #expect(field.height == tokens.line(.body) + 2 * space.s8)
    #expect(field.width - bare.width == 2 * (space.s12 + 1))

    let chip = size(KeelToggleChip("M", name: "Monday", isOn: true) {}, tokens)
    #expect(chip.width == 16 + 2 * space.s6 && chip.height == chip.width)
  }

  @Test func theDefaultTokensKeepTheSwitchAt32By18() throws {
    let track = KeelSwitchLook.measure(try tokens(.light))
    #expect(track.size == CGSize(width: 32, height: 18))
    #expect(track.knob == 14)
  }
}

/// A switch on and off, fields of each ground, selects of each size and a row of day chips.
struct ControlSheet: View {
  @Environment(\.keelTokens) private var tokens

  var body: some View {
    let roles = tokens.color
    Sheet(title: "Switches, fields, selects and chips") {
      HStack(spacing: tokens.space.s16) {
        KeelSwitchButton(isOn: true, label: "On") {}
        KeelSwitchButton(isOn: false, label: "Off", help: "Turned off by its owner") {}
      }
      HStack(spacing: tokens.space.s12) {
        Text(verbatim: "A value").keelType(.body).foregroundStyle(Color(roles.ink))
          .frame(width: 200, alignment: .leading).keelFieldChrome()
        Text(verbatim: "09:30").keelType(.mono).foregroundStyle(Color(roles.ink))
          .frame(width: 48, alignment: .leading).keelFieldChrome(ground: \.canvas)
      }
      HStack(spacing: tokens.space.s12) {
        KeelSelect("Every week", name: "Repeat") { Button("Every day") {} }
        KeelSelect("Weekly", name: "Repeat", size: .small, ground: \.canvas) {
          Button("Daily") {}
        }
      }
      HStack(spacing: tokens.space.s4) {
        ForEach(Array(["M", "T", "W", "T", "F", "S", "S"].enumerated()), id: \.offset) {
          index, day in
          KeelToggleChip(day, name: "Day \(index + 1)", isOn: index < 5) {}
        }
      }
    }
  }
}
