import Foundation
import Testing

@testable import KeelDesignConfig

// The default's hue families keep their contrast against the surface and the empty track they are
// drawn on, stay apart from the accent and the over-limit fill, and their solid steps are blends
// over the surface (spec/design/README.md sections 5 and 7.2).
@Suite struct HueTests {
  static let families: [DataHue] = [
    .sky, .blue, .indigo, .violet, .pink, .fuchsia, .teal, .cyan, .green, .lime,
  ]

  /// The WCAG 2 relative luminance of an opaque colour.
  static func luminance(_ color: DesignColor) -> Double {
    func linear(_ byte: UInt8) -> Double {
      let value = Double(byte) / 255
      return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
    }
    return 0.2126 * linear(color.red) + 0.7152 * linear(color.green) + 0.0722 * linear(color.blue)
  }

  /// The WCAG 2 contrast ratio of two opaque colours.
  static func contrast(_ one: DesignColor, _ other: DesignColor) -> Double {
    let (a, b) = (luminance(one), luminance(other))
    return (max(a, b) + 0.05) / (min(a, b) + 0.05)
  }

  @Test func theDefaultOrderIsTheTenFamiliesInHueOrder() {
    let tokens = DesignResolver.resolve(nil).design.tokens(.light)
    #expect(tokens.data.hueOrder == Self.families)
    #expect(Array(DataHue.allCases.prefix(10)) == Self.families)
    #expect(DataHue.allCases.dropFirst(10).map(\.rawValue) == ["amber", "orange", "slate"])
  }

  @Test(arguments: DesignAppearance.allCases)
  func everyFamilyKeepsItsContrastOnTheSurface(_ appearance: DesignAppearance) {
    let tokens = DesignResolver.resolve(nil).design.tokens(appearance)
    let surface = tokens.color.surface
    for hue in tokens.data.hueOrder {
      let full = tokens.data.step(hue, .full)
      let past = tokens.data.step(hue, .s60)
      #expect(Self.contrast(full, surface) >= 3, "\(appearance) \(hue) full")
      #expect(Self.contrast(full, tokens.data.empty) >= 3, "\(appearance) \(hue) on a track")
      #expect(Self.contrast(past, surface) >= 2, "\(appearance) \(hue) 60")
      #expect(past.alpha == 1, "\(appearance) \(hue) 60 is solid")
    }
  }

  @Test(arguments: DesignAppearance.allCases)
  func noHueIsTheAccentOrTheOverLimitFill(_ appearance: DesignAppearance) {
    let tokens = DesignResolver.resolve(nil).design.tokens(appearance)
    for hue in DataHue.allCases {
      #expect(tokens.data.hue(hue) != tokens.color.accent, "\(appearance) \(hue)")
      #expect(tokens.data.hue(hue) != tokens.data.over, "\(appearance) \(hue)")
    }
    #expect(Set(Self.families.map(tokens.data.hue)).count == Self.families.count)
  }

  @Test func theOverLimitFillIsApartFromTheWarnTextToneInLight() {
    let design = DesignResolver.resolve(nil).design
    #expect(design.tokens(.light).data.over.hex == "#da760cff")
    #expect(design.tokens(.light).data.over != design.tokens(.light).color.warn)
    #expect(design.tokens(.dark).data.over == design.tokens(.dark).color.warn)
  }

  @Test(arguments: DesignAppearance.allCases)
  func eachStepIsTheHueBlendedOverTheSurface(_ appearance: DesignAppearance) {
    let tokens = DesignResolver.resolve(nil).design.tokens(appearance)
    let surface = tokens.color.surface
    let levels = [0.16, 0.28, 0.48, 0.6, 0.68, 0.84]
    for hue in DataHue.allCases {
      let color = tokens.data.hue(hue)
      for (step, level) in zip(DataStep.allCases, levels) {
        let made = tokens.data.step(hue, step)
        func channel(_ upper: UInt8, _ lower: UInt8) -> Int {
          Int((Double(upper) * level + Double(lower) * (1 - level)).rounded())
        }
        #expect(Int(made.red) == channel(color.red, surface.red), "\(hue) \(step)")
        #expect(Int(made.green) == channel(color.green, surface.green), "\(hue) \(step)")
        #expect(Int(made.blue) == channel(color.blue, surface.blue), "\(hue) \(step)")
        #expect(made.alpha == 1, "\(hue) \(step)")
      }
      #expect(tokens.data.step(hue, .full) == color)
    }
  }

  @Test func aBlendRoundsHalfUpAndKeepsTranslucencyOverATranslucentGround() throws {
    let black = try #require(DesignColor(hex: "#000000"))
    let white = try #require(DesignColor(hex: "#ffffff"))
    #expect(white.blended(over: black, 0.5).hex == "#808080ff")
    #expect(black.blended(over: white, 0.5).hex == "#808080ff")
    let clear = try #require(DesignColor(hex: "#00000000"))
    #expect(white.blended(over: clear, 0.5).hex == "#ffffff80")
    #expect(clear.blended(over: clear, 0.5).hex == "#00000000")
    let half = try #require(DesignColor(hex: "#ffffff80"))
    #expect(half.blended(over: black, 1).red == 128)
  }

  @Test func theEarlierHuesStillReadFromAFile() throws {
    let amber = try #require(DataHue(rawValue: "amber"))
    let (design, diagnostics) = try resolve(
      ##""data": {"hue": {"amber": "#b45309"}, "hue-order": ["amber", "sky", "slate"]}"##)
    #expect(diagnostics.isEmpty)
    let tokens = design.tokens(.light)
    #expect(tokens.data.hueOrder.map(\.rawValue) == ["amber", "sky", "slate"])
    #expect(tokens.data.hue(amber).hex == "#b45309ff")
    #expect(tokens.data.step(amber, .s48).hex == "#dbac89ff")
  }
}
