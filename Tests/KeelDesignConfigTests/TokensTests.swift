import Foundation
import Testing

@testable import KeelDesignConfig

// The typed tokens read the key path each is named for, the colour type reads and writes the
// canonical form, and a missing value reads as zero instead of trapping.
@Suite struct TokensTests {
  static var colors: [(String, KeyPath<DesignTokens, DesignColor>)] {
    [
      ("color.canvas", \.color.canvas), ("color.surface", \.color.surface),
      ("color.inset", \.color.inset), ("color.raised", \.color.raised),
      ("color.edge", \.color.edge),
      ("color.control-edge", \.color.controlEdge), ("color.ink", \.color.ink),
      ("color.body", \.color.body), ("color.muted", \.color.muted),
      ("color.action", \.color.action),
      ("color.action-text", \.color.actionText), ("color.accent", \.color.accent),
      ("color.accent-bg", \.color.accentBg), ("color.ok", \.color.ok),
      ("color.ok-bg", \.color.okBg),
      ("color.warn", \.color.warn), ("color.warn-bg", \.color.warnBg),
      ("color.danger", \.color.danger), ("color.danger-bg", \.color.dangerBg),
      ("color.danger-border", \.color.dangerBorder), ("color.danger-fill", \.color.dangerFill),
      ("color.on-danger", \.color.onDanger), ("color.paper-border", \.color.paperBorder),
      ("color.paper-ink", \.color.paperInk), ("brand.mark", \.brand.mark),
      ("brand.mark-back", \.brand.markBack), ("brand.wordmark", \.brand.wordmark),
      ("brand.wordmark-rest", \.brand.wordmarkRest),
      ("data.grid", \.data.grid), ("data.goal", \.data.goal),
      ("data.missing", \.data.missing), ("data.missing-ring", \.data.missingRing),
      ("data.empty", \.data.empty), ("data.over", \.data.over),
      ("glass.menu-panel.fill", \.glass.menuPanel.fill),
      ("glass.menu-panel.border", \.glass.menuPanel.border),
      ("glass.menu-panel.highlight", \.glass.menuPanel.highlight),
      ("glass.menu-panel.solid.fill", \.glass.menuPanel.solid.fill),
      ("glass.menu-panel.solid.border", \.glass.menuPanel.solid.border),
      ("glass.menu-switch.track", \.glass.menuSwitch.track),
      ("glass.menu-switch.track-border", \.glass.menuSwitch.trackBorder),
      ("glass.menu-switch.track-highlight", \.glass.menuSwitch.trackHighlight),
      ("glass.menu-switch.selected", \.glass.menuSwitch.selected),
      ("glass.menu-switch.selected-border", \.glass.menuSwitch.selectedBorder),
      ("glass.menu-switch.selected-highlight", \.glass.menuSwitch.selectedHighlight),
      ("glass.menu-switch.solid.track", \.glass.menuSwitch.solid.track),
      ("glass.menu-switch.solid.track-border", \.glass.menuSwitch.solid.trackBorder),
      ("glass.menu-switch.solid.selected", \.glass.menuSwitch.solid.selected),
      ("glass.menu-switch.solid.selected-border", \.glass.menuSwitch.solid.selectedBorder),
    ]
  }
  static var numbers: [(String, KeyPath<DesignTokens, Double>)] {
    [
      ("type.size.display", \.type.size.display), ("type.size.title", \.type.size.title),
      ("type.size.metric", \.type.size.metric), ("type.size.heading", \.type.size.heading),
      ("type.size.body", \.type.size.body), ("type.size.caption", \.type.size.caption),
      ("type.size.section", \.type.size.section), ("type.size.mono", \.type.size.mono),
      ("space.2", \.space.s2), ("space.4", \.space.s4), ("space.6", \.space.s6),
      ("space.8", \.space.s8), ("space.10", \.space.s10), ("space.12", \.space.s12),
      ("space.16", \.space.s16), ("space.20", \.space.s20), ("space.24", \.space.s24),
      ("radius.sm", \.radius.sm), ("radius.md", \.radius.md), ("radius.lg", \.radius.lg),
      ("radius.xl", \.radius.xl), ("glass.backdrop-blur", \.glass.backdropBlur),
      ("glass.backdrop-saturation", \.glass.backdropSaturation),
      ("glass.menu-panel.radius", \.glass.menuPanel.radius),
      ("motion.select-front.duration", \.motion.selectFront.duration),
      ("motion.select-front.bounce", \.motion.selectFront.bounce),
      ("motion.select-back.duration", \.motion.selectBack.duration),
      ("motion.select-back.bounce", \.motion.selectBack.bounce),
      ("motion.state.duration", \.motion.state.duration),
      ("motion.state.bounce", \.motion.state.bounce),
      ("motion.reveal-in.duration", \.motion.revealIn.duration),
      ("motion.reveal-in.bounce", \.motion.revealIn.bounce),
      ("motion.reveal-out.duration", \.motion.revealOut.duration),
      ("motion.reveal-out.bounce", \.motion.revealOut.bounce),
      ("motion.list.duration", \.motion.list.duration),
      ("motion.list.bounce", \.motion.list.bounce),
      ("motion.pressed-opacity", \.motion.pressedOpacity),
      ("motion.press-release", \.motion.pressRelease), ("motion.fade", \.motion.fade),
      ("motion.fade-out", \.motion.fadeOut), ("motion.tooltip-in", \.motion.tooltipIn),
      ("motion.tooltip-out", \.motion.tooltipOut), ("motion.rise", \.motion.rise),
      ("motion.drop", \.motion.drop), ("motion.spin-period", \.motion.spinPeriod),
      ("type.line-height.display", \.type.lineHeight.display),
      ("type.line-height.tight", \.type.lineHeight.tight),
      ("type.line-height.heading", \.type.lineHeight.heading),
      ("type.line-height.standard", \.type.lineHeight.standard),
      ("type.line-height.normal", \.type.lineHeight.normal),
      ("type.line-height.relaxed", \.type.lineHeight.relaxed),
      ("type.line-height.notice", \.type.lineHeight.notice),
      ("type.line-height.code", \.type.lineHeight.code),
      ("type.tracking.display", \.type.tracking.display),
      ("type.tracking.title", \.type.tracking.title),
      ("type.tracking.wordmark", \.type.tracking.wordmark),
    ]
  }
  static var integers: [(String, KeyPath<DesignTokens, Int>)] {
    [
      ("type.weight.regular", \.type.weight.regular), ("type.weight.medium", \.type.weight.medium),
      ("type.weight.semibold", \.type.weight.semibold), ("type.weight.bold", \.type.weight.bold),
    ]
  }
  static var shadows: [(String, KeyPath<DesignTokens, DesignShadow>)] {
    [
      ("shadow.floating", \.shadow.floating), ("shadow.selected", \.shadow.selected),
      ("shadow.tooltip", \.shadow.tooltip),
      ("glass.menu-panel.shadow", \.glass.menuPanel.shadow),
      ("glass.menu-switch.selected-shadow", \.glass.menuSwitch.selectedShadow),
    ]
  }
  static var names: [(String, KeyPath<DesignTokens, [String]>)] {
    [
      ("type.family.text", \.type.family.text), ("type.family.mono", \.type.family.mono),
    ]
  }

  @Test func eachTokenReadsItsOwnKeyPath() {
    // Every key path gets a value no other key path has, so a token wired to the wrong key fails.
    var table: [String: Resolved] = [:]
    for (index, path) in Schema.leaves.keys.sorted().enumerated() {
      let color = DesignColor(red: UInt8(index), green: 1, blue: 2, alpha: 1)
      switch Schema.leaves[path] {
      case .color?: table[path] = .color(color)
      case .shadow?:
        table[path] = .shadow(
          DesignShadow(x: Double(index), y: 0, blur: 0, spread: 0, color: color))
      default: table[path] = .number(Double(index))
      }
    }
    for (path, _) in Self.names { table[path] = .names([path]) }
    let tokens = DesignTokens(values: Values(table: table))
    let values = Values(table: table)
    for (path, keyPath) in Self.colors {
      #expect(tokens[keyPath: keyPath] == values.color(path), "\(path)")
    }
    for (path, keyPath) in Self.numbers {
      #expect(tokens[keyPath: keyPath] == values.number(path), "\(path)")
    }
    for (path, keyPath) in Self.integers {
      #expect(tokens[keyPath: keyPath] == values.integer(path), "\(path)")
    }
    for (path, keyPath) in Self.shadows {
      #expect(tokens[keyPath: keyPath] == values.shadow(path), "\(path)")
    }
    for (path, keyPath) in Self.names { #expect(tokens[keyPath: keyPath] == [path], "\(path)") }
    for hue in DataHue.allCases {
      #expect(tokens.data.hue(hue) == values.color("data.hue.\(hue.rawValue)"))
    }

    // The list tokens and the heat and step levels behind the derived ramps and steps are read
    // below; every other key path has a typed token above.
    let listed = Set(
      (Self.colors.map(\.0) + Self.numbers.map(\.0) + Self.integers.map(\.0)
        + Self.shadows.map(\.0) + Self.names.map(\.0)
        + DataHue.allCases.map { "data.hue.\($0.rawValue)" }))
    let lists: Set = [
      "appearances", "data.hue-order", "data.heat-levels", "data.step-levels", "glass.surfaces",
    ]
    #expect(listed.union(lists) == Set(Schema.leaves.keys))
    #expect(listed.intersection(lists).isEmpty)
  }

  @Test func listTokensAndHeatRamps() throws {
    let (design, _) = try resolve(
      #""data": {"hue-order": ["teal", "sky"]}, "glass": {"surfaces": ["menu-switch"]}"#)
    let tokens = design.tokens(.light)
    #expect(tokens.data.hueOrder == [.teal, .sky])
    #expect(tokens.glass.surfaces == [.menuSwitch])
    #expect(
      tokens.data.heat(.violet).map(\.hex) == [
        "#9671cf29", "#9671cf5c", "#9671cf99", "#9671cfd6", "#9671cfff",
      ])
    #expect(
      DataStep.allCases.map { tokens.data.step(.violet, $0).hex } == [
        "#eee8f7ff", "#e2d7f2ff", "#cdbbe8ff", "#c0aae2ff", "#b89edeff", "#a788d7ff", "#9671cfff",
      ])
    #expect(tokens.type.family.text == ["Inter"])
  }

  @Test func readsAndWritesTheCanonicalColourForm() throws {
    let color = try #require(DesignColor(hex: "#ABCDEF"))
    #expect((color.red, color.green, color.blue, color.alpha) == (0xab, 0xcd, 0xef, 1))
    #expect(color.hex == "#abcdefff")
    #expect(DesignColor(hex: "#12345678")?.hex == "#12345678")
    #expect(DesignColor(hex: "#000000")?.tinted(0.5).hex == "#00000080")
    #expect(DesignColor(hex: "#000000")?.tinted(0).hex == "#00000000")
    for bad in ["abcdef", "#abcde", "#abcdeg", "#+bcdef", "#abcdef0", "#\u{FF21}BCDEF", "#"] {
      #expect(DesignColor(hex: bad) == nil, "\(bad)")
    }
  }

  @Test func aMissingValueReadsAsZero() {
    let design = ResolvedDesign(appearances: [], tokensByAppearance: [:])
    let tokens = design.tokens(.dark)
    #expect(tokens.color.edge.hex == "#00000000")
    #expect(tokens.radius.md == 0)
    #expect(tokens.type.weight.bold == 0)
    #expect(tokens.shadow.floating.blur == 0)
    #expect(tokens.type.family.mono.isEmpty)
    #expect(tokens.data.hueOrder.isEmpty)
    #expect(tokens.data.heat(.sky).isEmpty)
    #expect(tokens.data.step(.sky, .s60).hex == "#00000000")
    #expect(tokens.data.step(.sky, .full).hex == "#00000000")
    #expect(tokens.data.over.hex == "#00000000")
  }
}
