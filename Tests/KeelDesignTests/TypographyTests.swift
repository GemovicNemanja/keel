import AppKit
import CoreText
import KeelDesignConfig
import SwiftUI
import Testing

@testable import KeelDesign

@Suite struct Typography {
  let tokens = DesignResolver.resolve(nil).design.tokens(.light)

  @Test func eachRoleReadsItsSizeAndFaceFromTheTokens() {
    let sizes = tokens.type.size
    let expected: [TypeRole: Double] = [
      .display: sizes.display, .title: sizes.title, .metric: sizes.metric,
      .heading: sizes.heading, .body: sizes.body, .caption: sizes.caption,
      .section: sizes.section, .mono: sizes.mono,
    ]
    for role in TypeRole.allCases {
      let face = tokens.face(role, weight: .regular)
      #expect(face.size == expected[role], "\(role)")
      #expect(face.families == (role == .mono ? tokens.type.family.mono : tokens.type.family.text))
    }
    let weights: [TypeWeight: Int] = [
      .regular: tokens.type.weight.regular, .medium: tokens.type.weight.medium,
      .semibold: tokens.type.weight.semibold, .bold: tokens.type.weight.bold,
    ]
    for weight in TypeWeight.allCases {
      #expect(tokens.face(.body, weight: weight).weight == weights[weight])
    }
  }

  @Test func eachWeightFindsTheNearestUprightFaceOfNormalWidth() {
    // A family every Mac has, with upright, italic and condensed faces of several weights.
    let family = "Helvetica Neue"
    let faces: [Int: String] = [
      300: "HelveticaNeue-Light", 400: "HelveticaNeue", 500: "HelveticaNeue-Medium",
      600: "HelveticaNeue-Medium", 700: "HelveticaNeue-Bold",
    ]
    for (weight, name) in faces {
      let face = FaceSpec(families: [family], size: 13, weight: weight)
      #expect(Faces.find(face) == .named(name), "\(weight)")
      let font = Faces.font(face)
      #expect(CTFontCopyPostScriptName(font) as String == name)
      #expect(CTFontGetSize(font) == 13)
    }
    // The family name matches whatever its case.
    #expect(Faces.member(of: "helvetica neue", weight: 0) == "HelveticaNeue")
  }

  @Test func theBundledFilesAreTheDefaultTextFacesFourWeights() throws {
    let urls = BundledFaces.urls
    var names: [String] = []
    for url in urls {
      let descriptors = try #require(
        CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor])
      #expect(descriptors.count == 1, "\(url.lastPathComponent)")
      for descriptor in descriptors {
        let font = CTFontCreateWithFontDescriptor(descriptor, 12, nil)
        #expect(tokens.type.family.text.first == CTFontCopyFamilyName(font) as String)
        names.append(CTFontCopyPostScriptName(font) as String)
      }
    }
    #expect(names == ["Inter-Bold", "Inter-Medium", "Inter-Regular", "Inter-SemiBold"])
  }

  @Test func theDefaultTextFaceIsFoundAtEachWeight() {
    let faces: [TypeWeight: String] = [
      .regular: "Inter-Regular", .medium: "Inter-Medium", .semibold: "Inter-SemiBold",
      .bold: "Inter-Bold",
    ]
    for (weight, name) in faces {
      for role in TypeRole.allCases where role != .mono {
        #expect(Faces.find(tokens.face(role, weight: weight)) == .named(name), "\(role) \(weight)")
      }
      let font = Faces.font(tokens.face(.body, weight: weight))
      #expect(CTFontCopyPostScriptName(font) as String == name)
    }
  }

  @Test func thePlatformNamesAndAMissingFamilyFallBack() {
    let regular = Faces.trait(400)
    #expect(
      Faces.find(FaceSpec(families: ["system-ui"], size: 12, weight: 400)) == .system(regular))
    #expect(
      Faces.find(FaceSpec(families: ["ui-monospace", "Menlo"], size: 12, weight: 400))
        == .monospaced(regular))
    let missing = "Keel No Such Family"
    #expect(
      Faces.find(FaceSpec(families: [missing, "ui-monospace"], size: 12, weight: 700))
        == .monospaced(Faces.trait(700)))
    #expect(Faces.find(FaceSpec(families: [missing], size: 12, weight: 400)) == .system(regular))
    #expect(Faces.find(tokens.face(.mono, weight: .regular)) == .monospaced(regular))
    let system = Faces.font(FaceSpec(families: [missing], size: 12, weight: 400))
    #expect(CTFontGetSize(system) == 12)
    #expect(
      (CTFontCopyFamilyName(system) as String)
        == (CTFontCopyFamilyName(NSFont.systemFont(ofSize: 12) as CTFont) as String))
  }

  @Test func aWeightMapsOntoAppKitsNamedWeights() {
    #expect(Faces.trait(400) == Double(NSFont.Weight.regular.rawValue))
    #expect(Faces.trait(500) == Double(NSFont.Weight.medium.rawValue))
    #expect(Faces.trait(700) == Double(NSFont.Weight.bold.rawValue))
    #expect(Faces.trait(1) == Double(NSFont.Weight.ultraLight.rawValue))
    #expect(Faces.trait(1000) == Double(NSFont.Weight.black.rawValue))
    let between = Faces.trait(450)
    let regular = Double(NSFont.Weight.regular.rawValue)
    let medium = Double(NSFont.Weight.medium.rawValue)
    #expect(abs(between - (regular + medium) / 2) < 1e-9)
  }

  @Test func aLineBoxAddsTheSpaceOverTheFacesOwnLine() {
    let font = Faces.font(FaceSpec(families: ["Helvetica Neue"], size: 12, weight: 400))
    let line = LineBox.faceLine(font)
    #expect(line == Double(CTFontGetAscent(font).rounded() + CTFontGetDescent(font).rounded()))
    #expect(LineBox.extra(font, multiple: nil) == 0)
    #expect(LineBox.extra(font, multiple: 2) == 24 - line)
    #expect(LineBox.extra(font, multiple: 0.5) == 0, "a box smaller than the line adds nothing")
  }

  @Test func anOverrideChangesTheFaceARoleFinds() throws {
    let override = try configuration(
      #""type": {"family": {"text": ["system-ui"]}, "size": {"body": 20}, "weight": {"bold": 800}}"#
    )
    let tokens = DesignResolver.resolve(override).design.tokens(.light)
    let face = tokens.face(.body, weight: .bold)
    #expect(face == FaceSpec(families: ["system-ui"], size: 20, weight: 800))
    #expect(Faces.find(face) == .system(Faces.trait(800)))
  }
}
