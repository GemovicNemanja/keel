import AppKit
import Foundation
import KeelDesignConfig
import KeelSnapshots
import SwiftUI
import Testing

@testable import KeelDesign

/// The tokens of `appearance` with `groups` resolved over the default.
func tokens(_ appearance: DesignAppearance, _ groups: String? = nil) throws -> DesignTokens {
  let override = try groups.map(configuration)
  return DesignResolver.resolve(override).design.tokens(appearance)
}

/// The WCAG contrast ratio of `ink` over `fill`, each composited over `ground`, which is opaque.
func contrast(_ ink: DesignColor, on fill: DesignColor?, over ground: DesignColor) -> Double {
  func channel(_ value: UInt8) -> Double { Double(value) / 255 }
  func over(_ top: DesignColor, _ bottom: [Double]) -> [Double] {
    zip([top.red, top.green, top.blue].map(channel), bottom).map {
      $0 * top.alpha + $1 * (1 - top.alpha)
    }
  }
  func luminance(_ rgb: [Double]) -> Double {
    let linear = rgb.map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
    return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
  }
  let base = [ground.red, ground.green, ground.blue].map(channel)
  let back = fill.map { over($0, base) } ?? base
  let (a, b) = (luminance(over(ink, back)), luminance(back))
  return (max(a, b) + 0.05) / (min(a, b) + 0.05)
}

@Suite struct GlassRules {
  @Test func aSurfaceIsGlassOnlyWhenListedAndReduceTransparencyIsOff() {
    let both = GlassSurface.allCases
    for surface in GlassSurface.allCases {
      for material in [GlassMaterial.host, .backdrop] {
        for reduce in [false, true] {
          for contrast in [false, true] {
            let conditions = GlassConditions(
              reduceTransparency: reduce, increaseContrast: contrast, material: material)
            // Increase Contrast draws the switch solid; the panel stays glass and takes the
            // contrast appearance's tint.
            let solid = reduce || (contrast && surface == .menuSwitch)
            let expected: GlassDrawing = solid ? .solid : .glass(material)
            #expect(GlassRule.drawing(surface, surfaces: both, conditions) == expected)
            #expect(GlassRule.drawing(surface, surfaces: [], conditions) == .solid)
            let other = both.filter { $0 != surface }
            #expect(GlassRule.drawing(surface, surfaces: other, conditions) == .solid)
          }
        }
      }
    }
  }

  @Test func glassLiesOverTheBackdropOrTheHostsMaterialAndDrawsItsShapeOnlyOverABackdrop() {
    #expect(GlassRule.material(backdrop: true) == .backdrop)
    #expect(GlassRule.material(backdrop: false) == .host)
    #expect(GlassRule.panelDrawsShape(GlassConditions(material: .backdrop)))
    #expect(!GlassRule.panelDrawsShape(GlassConditions(material: .host)))
    #expect(!GlassRule.panelDrawsShape(GlassConditions(reduceTransparency: true)))
  }

  @Test func increaseContrastThickensThePanelsTintAndGivesItsBorderTheControlEdge() throws {
    for (base, contrast) in [
      (DesignAppearance.light, DesignAppearance.lightContrast), (.dark, .darkContrast),
    ] {
      let plain = try tokens(base).glass.menuPanel
      let thick = try tokens(contrast)
      #expect(thick.glass.menuPanel.fill.alpha == 0.85)
      #expect(thick.glass.menuPanel.fill.alpha > plain.fill.alpha)
      #expect(thick.glass.menuPanel.border == thick.color.controlEdge)
      #expect(thick.glass.menuPanel.highlight == plain.highlight)
    }
  }

  @Test func theSwitchTakesTheRolesInAWindowAndTheMenusValuesInThePanel() throws {
    for appearance in DesignAppearance.allCases {
      let tokens = try tokens(appearance)
      let roles = tokens.color
      let window = SwitchLook(tokens, drawing: .glass(.backdrop), inMenuPanel: false)
      #expect(window.track == roles.inset && window.trackBorder == roles.edge)
      #expect(window.selected == roles.surface && window.selectedBorder == roles.edge)
      #expect(window.trackLight == nil && window.selectedLight == nil)
      #expect(window.selectedShadow == nil)
      let solid = SwitchLook(tokens, drawing: .solid, inMenuPanel: true)
      let values = tokens.glass.menuSwitch
      #expect(solid.track == values.solid.track && solid.selected == values.solid.selected)
      #expect(solid.trackBorder == values.solid.trackBorder)
      #expect(solid.selectedBorder == values.solid.selectedBorder)
      #expect(solid.trackLight == nil && solid.selectedShadow == nil)
      let glass = SwitchLook(tokens, drawing: .glass(.host), inMenuPanel: true)
      #expect(glass.track == values.track && glass.trackBorder == values.trackBorder)
      #expect(glass.trackLight == values.trackHighlight)
      #expect(glass.selected == values.selected && glass.selectedBorder == values.selectedBorder)
      #expect(glass.selectedLight == values.selectedHighlight)
      #expect(glass.selectedShadow == values.selectedShadow)
    }
  }
}

@Suite struct ComponentColours {
  @Test func everyButtonKeepsItsWordsLegibleOnAndOff() throws {
    for appearance in DesignAppearance.allCases {
      let roles = try tokens(appearance).color
      for role in KeelButtonStyle.Role.allCases {
        for enabled in [true, false] {
          for pressed in [false, true] {
            let look = ButtonLook(role, enabled: enabled, pressed: pressed, roles)
            for ground in [roles.surface, roles.canvas] {
              let ratio = contrast(look.ink, on: look.fill, over: ground)
              #expect(ratio >= 4.5, "\(role) enabled \(enabled) in \(appearance): \(ratio)")
            }
          }
        }
      }
    }
  }

  @Test func buttonsTakeTheirRolesColours() throws {
    let roles = try tokens(.light).color
    let primary = ButtonLook(.primary, enabled: true, pressed: false, roles)
    #expect(primary == ButtonLook(.primary, enabled: true, pressed: true, roles))
    #expect(primary.fill == roles.action && primary.ink == roles.actionText)
    let destructive = ButtonLook(.destructive, enabled: true, pressed: false, roles)
    #expect(destructive.fill == roles.dangerFill && destructive.ink == roles.onDanger)
    let off = ButtonLook(.destructive, enabled: false, pressed: false, roles)
    #expect(off.fill == roles.raised && off.ink == roles.muted)
    let secondary = ButtonLook(.secondary, enabled: true, pressed: false, roles)
    #expect(secondary.fill == roles.surface && secondary.edge == roles.controlEdge)
    #expect(ButtonLook(.secondary, enabled: true, pressed: true, roles).fill == roles.raised)
    let quiet = ButtonLook(.quiet, enabled: true, pressed: false, roles)
    #expect(quiet.fill == nil && quiet.edge == nil && quiet.ink == roles.body)
  }

  @Test func everyToneIsLegibleOnItsFillAndOnTheGround() throws {
    for appearance in DesignAppearance.allCases {
      let roles = try tokens(appearance).color
      for tone in StatusTone.allCases {
        let colors = tone.colors(roles)
        #expect(contrast(colors.ink, on: colors.fill, over: roles.surface) >= 4.5, "\(tone)")
        for ground in [roles.surface, roles.canvas] {
          #expect(contrast(colors.ink, on: nil, over: ground) >= 4.5, "\(tone) line")
        }
        // A toned notice's words, in the body role on the tone's fill.
        #expect(contrast(roles.body, on: colors.fill, over: roles.surface) >= 4.5, "\(tone)")
      }
      #expect(contrast(roles.muted, on: roles.inset, over: roles.surface) >= 4.5)
    }
  }

  @Test func everyIconButtonKeepsItsGlyphLegibleAndSitsOnTheRaisedFillWhenPressed() throws {
    for appearance in DesignAppearance.allCases {
      let roles = try tokens(appearance).color
      for destructive in [false, true] {
        for enabled in [true, false] {
          for pressed in [false, true] {
            let look = ButtonLook(
              iconDestructive: destructive, enabled: enabled, pressed: pressed, roles)
            #expect(look.fill == (pressed ? roles.raised : roles.surface))
            #expect(look.edge == roles.controlEdge)
            let ink = !enabled ? roles.muted : destructive ? roles.danger : roles.body
            #expect(look.ink == ink)
            let ratio = contrast(look.ink, on: look.fill, over: roles.surface)
            #expect(ratio >= 4.5, "destructive \(destructive) in \(appearance): \(ratio)")
          }
        }
      }
    }
  }

  @Test func eachToneTakesItsOwnRoles() throws {
    let roles = try tokens(.dark).color
    #expect(StatusTone.neutral.colors(roles) == (roles.muted, roles.raised))
    #expect(StatusTone.ok.colors(roles) == (roles.ok, roles.okBg))
    #expect(StatusTone.warn.colors(roles) == (roles.warn, roles.warnBg))
    #expect(StatusTone.danger.colors(roles) == (roles.danger, roles.dangerBg))
  }
}

/// Measures every component's size from the space steps, the radii and the type scale, under the
/// default and under a design that changes them, so no size is written in the component.
@MainActor @Suite struct ComponentMeasures {
  nonisolated static let scaled = """
    "space": {"2": 3, "6": 7, "10": 13, "12": 9, "16": 21},
    "type": {"size": {"body": 16, "caption": 14, "section": 9}}
    """

  /// The view's fitting width and height, to a hundredth of a point.
  func size(_ view: some View, _ tokens: DesignTokens) -> (width: Double, height: Double) {
    let size = NSHostingView(rootView: view.environment(\.keelTokens, tokens)).fittingSize
    return ((size.width * 100).rounded() / 100, (size.height * 100).rounded() / 100)
  }

  @Test(arguments: [nil, scaled])
  func heightsFollowTheLinesAndTheSpaceSteps(_ groups: String?) throws {
    let tokens = try tokens(.light, groups)
    let space = tokens.space
    let button = Button("Save") {}
    let regular = size(button.buttonStyle(.keel(.primary)), tokens).height
    #expect(regular == tokens.line(.body, weight: .medium) + 2 * space.s10)
    let small = size(button.buttonStyle(.keel(.secondary, size: .small)), tokens).height
    #expect(small == tokens.line(.caption, weight: .medium) + 2 * space.s6)
    let icon = size(KeelIconButton(.copy, label: "Copy") {}, tokens)
    #expect(icon.width == 16 + 2 * space.s6 && icon.height == 16 + 2 * space.s6)
    let bar = size(KeelTitleBar("Title"), tokens).height
    #expect(bar == tokens.line(.body, weight: .medium) + 2 * space.s12 + 1)
    let footer = size(
      KeelFooter(leading: { EmptyView() }, trailing: { button.buttonStyle(.keel(.primary)) }),
      tokens
    ).height
    #expect(footer == regular + 2 * space.s16 + 1)
    let badge = size(KeelBadge("Ready", tone: .ok, glyph: .check), tokens).height
    #expect(badge == tokens.line(.section, weight: .medium) + 2 * space.s2)
    let switchHeight = size(
      KeelSegmentedSwitch("Mode", selection: .constant(1), options: [1, 2]) { "\($0)" }, tokens
    ).height
    #expect(switchHeight == tokens.line(.caption, weight: .medium) + 4 * space.s2 + 2)
  }

  @Test(arguments: [nil, scaled])
  func rowsAndTheirGlyphsFollowTheLinesAndTheSpaceSteps(_ groups: String?) throws {
    let tokens = try tokens(.light, groups)
    let space = tokens.space
    let row = size(KeelListRow("Title", detail: "Detail"), tokens)
    #expect(row.height == tokens.line(.body) + space.s2 + tokens.line(.caption) + 2 * space.s8)
    let withGlyph = size(KeelListRow("Title", detail: "Detail", glyph: .file), tokens)
    #expect(withGlyph.width - row.width == tokens.line(.body) + space.s10)
    #expect(withGlyph.height == row.height)
    let link = size(KeelFooterLink("Settings") {}, tokens)
    #expect(link.height == tokens.line(.body, weight: .medium) + 2 * space.s10)
    let linkWithGlyph = size(KeelFooterLink("Settings", glyph: .settings) {}, tokens)
    #expect(linkWithGlyph.width - link.width == tokens.line(.body, weight: .medium) + space.s8)
    #expect(linkWithGlyph.height == link.height)
    let notice = size(KeelNotice("A note", glyph: .infoCircle), tokens).height
    #expect(notice == tokens.line(.caption) + 2 * space.s10)
    let status = size(KeelStatusLine("Checked", glyph: .check), tokens).height
    #expect(status == tokens.line(.caption))
  }

  @Test func theCanvasWidthOffersItsWidthAndStopsAtItsHeight() {
    let tall = Color.clear.frame(minHeight: 50, idealHeight: 900)
    let bounded = NSHostingView(rootView: KeelCanvasWidth(width: 300, maxHeight: 400) { tall })
    #expect(bounded.fittingSize == CGSize(width: 300, height: 400))
    let free = NSHostingView(rootView: KeelCanvasWidth(width: 300) { tall })
    #expect(free.fittingSize == CGSize(width: 300, height: 900))
    let wide = NSHostingView(
      rootView: KeelCanvasWidth(width: 300) { Color.clear.frame(width: 420) })
    #expect(wide.fittingSize.width == 420)
  }
}

/// The glass surfaces drawn: their colours read back from offscreen images.
@MainActor @Suite struct GlassDrawn {
  static let size = CGSize(width: 120, height: 80)

  func middle(_ view: some View, _ appearance: SnapshotAppearance) throws -> [UInt8] {
    let snapshot = try OffscreenRenderer.render(view, size: Self.size, appearance: appearance)
    return try #require(snapshot.pixel(x: snapshot.pixelsWide / 2, y: snapshot.pixelsHigh / 2))
  }

  func panel(_ tokens: DesignTokens, _ overrides: GlassOverrides = GlassOverrides())
    -> some View
  {
    Color.clear.frame(width: Self.size.width, height: Self.size.height)
      .keelGlass(.menuPanel)
      .environment(\.keelTokens, tokens)
      .environment(\.keelGlassOverrides, overrides)
  }

  @Test func theMenuPanelIsSolidWithReduceTransparencyAndWhenTheDesignListsItNot() throws {
    for appearance in SnapshotAppearance.allCases {
      let design: DesignAppearance = appearance == .dark ? .dark : .light
      let tokens = try tokens(design)
      let solid = bytes(tokens.glass.menuPanel.solid.fill)
      let reduced = try middle(panel(tokens, GlassOverrides(reduceTransparency: true)), appearance)
      #expect(near(reduced, solid))
      let off = try KeelDesignTests.tokens(design, #""glass": {"surfaces": []}"#)
      let unlisted = try middle(panel(off), appearance)
      #expect(near(unlisted, solid))
    }
  }

  @Test func withIncreaseContrastThePanelLaysTheContrastTint() throws {
    for appearance in SnapshotAppearance.allCases {
      let tokens = try tokens(appearance == .dark ? .darkContrast : .lightContrast)
      let drawn = try middle(panel(tokens, GlassOverrides(increaseContrast: true)), appearance)
      // Offscreen the host's material draws nothing, so the tint alone shows.
      #expect(near(drawn, bytes(tokens.glass.menuPanel.fill)), "\(appearance): \(drawn)")
    }
  }

  @Test func theMenuPanelLaysItsTintOverTheBackdrop() throws {
    for appearance in SnapshotAppearance.allCases {
      let tokens = try tokens(appearance == .dark ? .dark : .light)
      let backdrop = try #require(
        Backdrop(
          size: Self.size, blur: tokens.glass.backdropBlur,
          saturation: tokens.glass.backdropSaturation))
      let behind = try middle(
        Image(decorative: backdrop.blurred, scale: Backdrop.scale).resizable(), appearance)
      let drawn = try middle(
        panel(tokens).keelGlassBackdrop(backdrop.blurred, size: backdrop.size), appearance)
      let tint = tokens.glass.menuPanel.fill
      let expected = zip([tint.red, tint.green, tint.blue], behind).map {
        UInt8((Double($0) * tint.alpha + Double($1) * (1 - tint.alpha)).rounded())
      }
      #expect(near(drawn, expected + [255], tolerance: 3), "\(appearance): \(drawn)")
    }
  }

  @Test func inTheAppThePanelLaysOnlyItsTintOverTheHostsMaterial() throws {
    let tokens = try tokens(.light)
    let drawn = try OffscreenRenderer.render(panel(tokens), size: Self.size, appearance: .light)
    // Offscreen the host's material draws nothing, so the tint alone shows, to the corner: the
    // system's panel draws the corner, the edge and the shadow.
    let tint = bytes(tokens.glass.menuPanel.fill)
    #expect(near(drawn.pixel(x: drawn.pixelsWide / 2, y: drawn.pixelsHigh / 2), tint))
    #expect(near(drawn.pixel(x: 0, y: 0), tint))
  }

  @Test func aSwitchInAWindowIsSolidInTheRoles() throws {
    let tokens = try tokens(.light)
    let view = KeelSegmentedSwitch("Mode", selection: .constant("a"), options: ["a", "b"]) {
      $0 == "a" ? "First option" : "Second option"
    }
    .environment(\.keelTokens, tokens)
    let snapshot = try OffscreenRenderer.render(view, appearance: .light)
    let y = snapshot.pixelsHigh / 2
    // Inside the first segment, selected, and inside the last, on the track.
    let scale = Double(snapshot.pixelsWide) / NSHostingView(rootView: view).fittingSize.width
    let first = snapshot.pixel(x: Int((tokens.space.s2 + 5) * scale), y: y)
    let last = snapshot.pixel(x: snapshot.pixelsWide - Int(5 * scale), y: y)
    #expect(near(first, bytes(tokens.color.surface)))
    #expect(near(last, bytes(tokens.color.inset)))
  }
}

extension DesignInForce {
  @MainActor @Suite struct ContrastOverride {
    @Test func increaseContrastForcedPicksTheContrastAppearance() throws {
      defer { KeelDesign.register(configuration: nil as DesignConfiguration?) }
      KeelDesign.register(
        configuration: try configuration(##""color": {"canvas": {"light-contrast": "#ff0000"}}"##))
      let forced = CanvasProbe().keelDesign()
        .environment(\.keelGlassOverrides, GlassOverrides(increaseContrast: true))
      #expect(near(middle(forced, .light), [255, 0, 0, 255]))
      #expect(!near(middle(CanvasProbe().keelDesign(), .light), [255, 0, 0, 255]))
    }
  }
}

@MainActor @Suite struct TitleBarLine {
  @Test func theMiddleIsCentredWhateverTheEndsHold() throws {
    let line = CentredLine(spacing: 4) {
      Color(.sRGB, red: 1, green: 0, blue: 0).frame(width: 10, height: 10)
      Color(.sRGB, red: 0, green: 0, blue: 1).frame(width: 20, height: 10)
      Color(.sRGB, red: 0, green: 1, blue: 0).frame(width: 40, height: 10)
    }
    let snapshot = try OffscreenRenderer.render(
      line, size: CGSize(width: 200, height: 10), appearance: .light)
    let scale = Double(snapshot.pixelsWide) / 200
    func at(_ x: Double) -> [UInt8]? {
      snapshot.pixel(x: Int(x * scale), y: snapshot.pixelsHigh / 2)
    }
    #expect(near(at(5), [255, 0, 0, 255]))
    #expect(near(at(91), [0, 0, 255, 255]) && near(at(109), [0, 0, 255, 255]))
    #expect(!near(at(89), [0, 0, 255, 255]) && !near(at(111), [0, 0, 255, 255]))
    #expect(near(at(190), [0, 255, 0, 255]))
  }

  @Test func theMiddleIsCutShortToKeepClearOfTheWiderEnd() throws {
    let blue: [UInt8] = [0, 0, 255, 255]
    let line = CentredLine(spacing: 4) {
      Color.clear.frame(width: 10, height: 10)
      Color(.sRGB, red: 0, green: 0, blue: 1).frame(minWidth: 0, idealWidth: 300, maxWidth: 300)
        .frame(height: 10)
      Color.clear.frame(width: 40, height: 10)
    }
    let snapshot = try OffscreenRenderer.render(
      line, size: CGSize(width: 200, height: 10), appearance: .light)
    let scale = Double(snapshot.pixelsWide) / 200
    func at(_ x: Double) -> [UInt8]? {
      snapshot.pixel(x: Int(x * scale), y: snapshot.pixelsHigh / 2)
    }
    // 200 less the wider end and the spacing on both sides leaves 112, from 44 to 156.
    #expect(near(at(46), blue) && near(at(154), blue))
    #expect(!near(at(42), blue) && !near(at(158), blue))
  }

}
