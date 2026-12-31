import Foundation
import Testing

@testable import KeelDesignConfig

// Validation of each token type and the alias rules beyond the fixtures (spec/design/README.md
// sections 2, 4 and 6): each case is the members of an override and the diagnostics it gives.
@Suite struct ValidationTests {
  struct Example: Sendable, CustomTestStringConvertible {
    let members: String
    let diagnostics: [String]
    var testDescription: String { members }
  }

  static let examples: [Example] = [
    .init(
      members: ##""color": {"edge": "red"}"##, diagnostics: ["value_out_of_range color.edge -"]),
    .init(
      members: ##""color": {"edge": "#abcd"}"##, diagnostics: ["value_out_of_range color.edge -"]),
    .init(members: ##""color": {"edge": true}"##, diagnostics: ["type_mismatch color.edge -"]),
    .init(members: ##""color": {"edge": {}}"##, diagnostics: ["type_mismatch color.edge -"]),
    .init(
      members: ##""color": {"edge": {"dark": 12, "light": "#000000"}}"##,
      diagnostics: ["type_mismatch color.edge dark"]),
    .init(
      members: ##""color": {"edge": {"dark": {"light": "#000000"}}}"##,
      diagnostics: ["type_mismatch color.edge dark"]),
    .init(
      members: ##""color": {"edge": {"color": "#000000"}}"##,
      diagnostics: ["type_mismatch color.edge -"]),
    .init(
      members: ##""color": {"edge": {"color": "#000000", "opacity": 0.5, "blend": 1}}"##,
      diagnostics: ["type_mismatch color.edge -"]),
    .init(
      members: ##""color": {"edge": {"color": "#000000", "opacity": "half"}}"##,
      diagnostics: ["type_mismatch color.edge -"]),
    .init(
      members: ##""color": {"edge": {"color": {"color": "#000000", "opacity": 1}, "opacity": 1}}"##,
      diagnostics: ["type_mismatch color.edge -"]),
    .init(
      members: ##""color": {"edge": {"color": "black", "opacity": 1}}"##,
      diagnostics: ["value_out_of_range color.edge -"]),
    .init(
      members: ##""color": {"edge": {"color": "#000000", "opacity": -0.1}}"##,
      diagnostics: ["value_out_of_range color.edge -"]),
    .init(
      members: ##""radius": {"md": "{Radius.sm}"}"##, diagnostics: ["type_mismatch radius.md -"]),
    .init(members: ##""radius": {"md": "wide"}"##, diagnostics: ["type_mismatch radius.md -"]),
    .init(
      members: ##""radius": {"md": {"dark": -1}}"##,
      diagnostics: ["value_out_of_range radius.md dark"]),
    .init(
      members: ##""motion": {"fade": -0.1}"##, diagnostics: ["value_out_of_range motion.fade -"]),
    .init(
      members: ##""motion": {"state": {"bounce": 1.5}}"##,
      diagnostics: ["value_out_of_range motion.state.bounce -"]),
    .init(
      members: ##""motion": {"pressed-opacity": {"dark": -0.5}}"##,
      diagnostics: ["value_out_of_range motion.pressed-opacity dark"]),
    .init(
      members: ##""motion": {"list": 0.35}"##, diagnostics: ["type_mismatch motion.list -"]),
    .init(
      members: ##""motion": {"fade": "{radius.sm}"}"##,
      diagnostics: ["alias_type_mismatch motion.fade -"]),
    .init(
      members: ##""type": {"weight": {"bold": 1001}}"##,
      diagnostics: ["value_out_of_range type.weight.bold -"]),
    .init(
      members: ##""type": {"weight": {"bold": 0}}"##,
      diagnostics: ["value_out_of_range type.weight.bold -"]),
    .init(
      members: ##""type": {"weight": {"bold": 650.5}}"##,
      diagnostics: ["value_out_of_range type.weight.bold -"]),
    .init(
      members: ##""type": {"weight": {"bold": "700"}}"##,
      diagnostics: ["type_mismatch type.weight.bold -"]),
    .init(
      members: ##""shadow": {"floating": {"x": 0, "y": 1, "blur": 2, "color": "#000000"}}"##,
      diagnostics: ["type_mismatch shadow.floating -"]),
    .init(
      members:
        ##""shadow": {"floating": {"x": 0, "y": 1, "blur": -2, "spread": 0, "color": "#000000"}}"##,
      diagnostics: ["value_out_of_range shadow.floating -"]),
    .init(
      members:
        ##""shadow": {"floating": {"x": "0", "y": 1, "blur": 2, "spread": 0, "color": "#000000"}}"##,
      diagnostics: ["type_mismatch shadow.floating -"]),
    .init(
      members:
        ##""shadow": {"floating": {"x": 0, "y": 1, "blur": 2, "spread": 0, "color": {"dark": "#000000"}}}"##,
      diagnostics: ["type_mismatch shadow.floating -"]),
    .init(
      members: ##""data": {"heat-levels": [0.2, 0.4, 0.6, 1]}"##,
      diagnostics: ["value_out_of_range data.heat-levels -"]),
    .init(
      members: ##""data": {"heat-levels": [0, 0.4, 0.6, 0.8, 1]}"##,
      diagnostics: ["value_out_of_range data.heat-levels -"]),
    .init(
      members: ##""data": {"heat-levels": [0.2, 0.4, 0.6, 0.8, 1.2]}"##,
      diagnostics: ["value_out_of_range data.heat-levels -"]),
    .init(
      members: ##""data": {"heat-levels": [0.2, 0.4, "0.6", 0.8, 1]}"##,
      diagnostics: ["type_mismatch data.heat-levels -"]),
    .init(
      members: ##""data": {"heat-levels": "{data.grid}"}"##,
      diagnostics: ["type_mismatch data.heat-levels -"]),
    .init(
      members: ##""data": {"heat-levels": {"dark": [0.2, 0.4, 0.6, 0.8, 1]}}"##, diagnostics: []),
    .init(
      members: ##""data": {"step-levels": [0.2, 0.4, 0.6, 0.8, 0.9]}"##,
      diagnostics: ["value_out_of_range data.step-levels -"]),
    .init(
      members: ##""data": {"step-levels": [0.2, 0.4, 0.6, 0.8, 0.9, 1]}"##,
      diagnostics: ["value_out_of_range data.step-levels -"]),
    .init(
      members: ##""data": {"step-levels": [0, 0.4, 0.6, 0.7, 0.8, 0.9]}"##,
      diagnostics: ["value_out_of_range data.step-levels -"]),
    .init(
      members: ##""data": {"step-levels": [0.2, 0.4, 0.4, 0.7, 0.8, 0.9]}"##,
      diagnostics: ["value_out_of_range data.step-levels -"]),
    .init(
      members: ##""data": {"step-levels": [0.2, 0.4, "0.6", 0.7, 0.8, 0.9]}"##,
      diagnostics: ["type_mismatch data.step-levels -"]),
    .init(
      members: ##""data": {"step-levels": {"dark": [0.1, 0.2, 0.3, 0.4, 0.5, 0.6]}}"##,
      diagnostics: []),
    .init(
      members: ##""data": {"hue-order": ["amber", "slate", "orange", "sky"]}"##, diagnostics: []),
    .init(
      members: ##""data": {"step": {"sky": ["#000000"]}}"##,
      diagnostics: ["unknown_key data.step -"]),
    .init(
      members: ##""data": {"hue-order": []}"##, diagnostics: ["value_out_of_range data.hue-order -"]
    ),
    .init(
      members: ##""data": {"hue-order": ["violet", "violet"]}"##,
      diagnostics: ["value_out_of_range data.hue-order -"]),
    .init(
      members: ##""data": {"hue-order": ["purple"]}"##,
      diagnostics: ["value_out_of_range data.hue-order -"]),
    .init(
      members: ##""data": {"hue-order": "violet"}"##,
      diagnostics: ["type_mismatch data.hue-order -"]),
    .init(
      members: ##""data": {"heat": {"violet": "#000000"}}"##,
      diagnostics: ["unknown_key data.heat -"]),
    .init(members: ##""appearances": []"##, diagnostics: ["value_out_of_range appearances -"]),
    .init(
      members: ##""appearances": ["light", "light"]"##,
      diagnostics: ["value_out_of_range appearances -"]),
    .init(
      members: ##""appearances": ["dark-contrast"]"##,
      diagnostics: ["value_out_of_range appearances -"]),
    .init(members: ##""glass": {"surfaces": []}"##, diagnostics: []),
    .init(
      members: ##""glass": {"surfaces": ["window"]}"##,
      diagnostics: ["value_out_of_range glass.surfaces -"]),
    .init(
      members: ##""glass": {"menu-panel": 3}"##, diagnostics: ["type_mismatch glass.menu-panel -"]),
    .init(
      members: ##""type": {"family": {"text": []}}"##,
      diagnostics: ["value_out_of_range type.family.text -"]),
    .init(
      members: ##""type": {"family": {"text": [""]}}"##,
      diagnostics: ["value_out_of_range type.family.text -"]),
    .init(
      members: ##""type": {"family": {"text": [7]}}"##,
      diagnostics: ["type_mismatch type.family.text -"]),
    .init(members: ##""type": {"family": {"text": ["Inter", "Inter"]}}"##, diagnostics: []),
    .init(members: ##""colour": {}"##, diagnostics: ["unknown_key colour -"]),
    .init(
      members: ##""$schema": 1, "description": "A file.""##,
      diagnostics: ["type_mismatch $schema -"]),
    .init(members: ##""description": ["A file."]"##, diagnostics: ["type_mismatch description -"]),
    .init(
      members: ##""color": {"edge": "{color.edge}"}"##, diagnostics: ["alias_cycle color.edge -"]),
    .init(
      members: ##""color": {"edge": {"dark": "{color.nothing}"}}"##,
      diagnostics: ["alias_unknown_target color.edge dark"]),
    .init(
      members: ##""data": {"grid": "{data.heat.violet}"}"##,
      diagnostics: ["alias_unknown_target data.grid -"]),
    .init(
      members: ##""data": {"grid": "{glass.menu-panel}"}"##,
      diagnostics: ["alias_unknown_target data.grid -"]),
    .init(
      members: ##""glass": {"backdrop-saturation": "{glass.backdrop-blur}"}"##,
      diagnostics: ["alias_type_mismatch glass.backdrop-saturation -"]),
    .init(
      members: ##""shadow": {"floating": "{color.edge}"}"##,
      diagnostics: ["alias_type_mismatch shadow.floating -"]),
    .init(
      members: ##""color": {"accent-bg": {"color": "{radius.md}", "opacity": 0.5}}"##,
      diagnostics: ["alias_type_mismatch color.accent-bg -"]),
    .init(
      members:
        ##""shadow": {"floating": {"x": 0, "y": 1, "blur": 2, "spread": 0, "color": "{color.no}"}}"##,
      diagnostics: ["alias_unknown_target shadow.floating -"]),
    .init(
      members: ##""color": {"ink": "{color.body}", "body": "{color.nothing}"}"##,
      diagnostics: ["alias_unknown_target color.body -"]),
    .init(members: ##""type": {"tracking": {"title": -2.5, "wordmark": 0}}"##, diagnostics: []),
    .init(
      members: ##""type": {"tracking": {"title": "-0.5"}}"##,
      diagnostics: ["type_mismatch type.tracking.title -"]),
    .init(
      members: ##""type": {"tracking": {"title": {"dark": true}}}"##,
      diagnostics: ["type_mismatch type.tracking.title dark"]),
    .init(
      members: ##""type": {"tracking": {"display": "{type.tracking.title}"}}"##, diagnostics: []),
    .init(
      members: ##""type": {"tracking": {"title": "{radius.md}"}}"##,
      diagnostics: ["alias_type_mismatch type.tracking.title -"]),
    .init(
      members: ##""type": {"line-height": {"tight": -1.25}}"##,
      diagnostics: ["value_out_of_range type.line-height.tight -"]),
    .init(
      members: ##""type": {"line-height": {"code": "{type.tracking.wordmark}"}}"##,
      diagnostics: ["alias_type_mismatch type.line-height.code -"]),
    .init(
      members: ##""brand": {"mark-back": {"color": "{color.muted}", "opacity": 0.5}}"##,
      diagnostics: []),
    .init(members: ##""brand": {"mark": 1}"##, diagnostics: ["type_mismatch brand.mark -"]),
    .init(members: ##""brand": {"glyph": "#000000"}"##, diagnostics: ["unknown_key brand.glyph -"]),
  ]

  @Test(arguments: examples)
  func reportsEachProblem(_ example: Example) throws {
    let (_, diagnostics) = try resolve(example.members)
    let lines = diagnostics.map {
      line($0).split(separator: " ").dropFirst().joined(separator: " ")
    }
    #expect(lines.sorted() == example.diagnostics.sorted())
    let severities = Set(diagnostics.map { ($0.code, $0.severity) }.map { "\($0.0) \($0.1)" })
    for entry in severities {
      let warning = entry.hasPrefix("unknown_")
      #expect(entry.hasSuffix(warning ? "warning" : "error"), "\(entry)")
    }
  }

  @Test func droppedValuesKeepTheDefault() throws {
    let (design, _) = try resolve(
      ##""color": {"edge": {"dark": "{color.nothing}", "light": "#000000"}, "surface": 12}"##)
    #expect(design.value("color.edge", .light) == .string("#000000ff"))
    #expect(design.value("color.edge", .dark) == .string("#313745ff"))
    #expect(design.value("color.edge", .darkContrast) == .string("#313745ff"))
    #expect(design.value("color.surface", .light) == .string("#ffffffff"))
  }

  @Test func aFailedContrastAliasKeepsTheDefaultsValueInThatAppearance() throws {
    // A failed alias drops the override in that appearance (section 4), so the contrast appearance
    // reads the default; a member that fails validation is absent, so it reads the override's base.
    let (design, diagnostics) = try resolve(
      ##""color": {"edge": {"dark-contrast": "{color.nothing}", "dark": "#111111"}}"##)
    #expect(diagnostics.map(line) == ["error alias_unknown_target color.edge dark-contrast"])
    #expect(design.value("color.edge", .dark) == .string("#111111ff"))
    #expect(design.value("color.edge", .darkContrast) == .string("#313745ff"))
    let (invalid, _) = try resolve(
      ##""color": {"edge": {"dark-contrast": 12, "dark": "#111111"}}"##)
    #expect(invalid.value("color.edge", .darkContrast) == .string("#111111ff"))
  }

  @Test func anAliasFollowsADroppedTargetToTheDefault() throws {
    let (design, _) = try resolve(##""color": {"ink": "{color.body}", "body": "{color.nothing}"}"##)
    #expect(design.value("color.ink", .light) == .string("#334155ff"))
    #expect(design.value("color.body", .light) == .string("#334155ff"))
  }

  @Test func aliasesBetweenNumbersResolve() throws {
    let (design, diagnostics) = try resolve(
      ##""space": {"8": "{space.4}"}, "type": {"weight": {"bold": "{type.weight.medium}"}}"##)
    #expect(diagnostics.isEmpty)
    #expect(design.tokens(.dark).space.s8 == 4)
    #expect(design.tokens(.dark).type.weight.bold == 500)
  }

  @Test func tintsMultiplyAlongAChain() throws {
    // The light menu-panel fill is the surface at 0.58; tinted again at 0.5 it is 0.29.
    let (design, diagnostics) = try resolve(
      ##""color": {"accent-bg": {"color": "{glass.menu-panel.fill}", "opacity": 0.5}}"##)
    #expect(diagnostics.isEmpty)
    let color = design.tokens(.light).color.accentBg
    #expect(abs(color.alpha - 0.29) < 1e-12)
    #expect(color.hex == "#ffffff4a")
  }

  @Test func aBaseThatCannotResolveLeavesTheKeyEmpty() throws {
    // The base is trusted; when it is broken anyway, resolution still ends.
    let base = try configuration(##"{"formatVersion": 1, "color": {"edge": "{color.edge}"}}"##)
    let (design, diagnostics) = DesignResolver.resolve(nil, over: base)
    #expect(diagnostics.isEmpty)
    #expect(design.tokens(.light).values.table["color.edge"] == nil)
    #expect(design.appearances.isEmpty)
  }
}
