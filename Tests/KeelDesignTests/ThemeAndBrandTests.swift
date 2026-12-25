import AppKit
import CoreText
import Foundation
import KeelDesignConfig
import KeelSnapshots
import SwiftUI
import Testing

@testable import KeelDesign

/// A mark of the shape a product supplies, on a 24 point grid: two back bars and a front bar
/// between them, each stroked 3 wide.
enum SampleMark {
  static let back = GlyphDrawing(
    grid: 24,
    parts: [.stroke("M 4 6 L 20 6", lineWidth: 3), .stroke("M 4 18 L 20 18", lineWidth: 3)])
  static let front = GlyphDrawing(grid: 24, parts: [.stroke("M 4 12 L 20 12", lineWidth: 3)])

  @MainActor static func mark(size: Double = 24) -> KeelMark {
    KeelMark(back: back, front: front, size: size)
  }
}

/// `top` laid over the opaque `ground`, as the renderer composites it.
func composite(_ top: DesignColor, over ground: DesignColor) -> [UInt8] {
  func mix(_ a: UInt8, _ b: UInt8) -> UInt8 {
    UInt8((Double(a) * top.alpha + Double(b) * (1 - top.alpha)).rounded())
  }
  return [
    mix(top.red, ground.red), mix(top.green, ground.green), mix(top.blue, ground.blue), 255,
  ]
}

/// The height of one line of `role` in a line box `multiple` times its size: never shorter than
/// the face's own line.
func box(_ tokens: DesignTokens, _ role: TypeRole, _ multiple: Double) -> Double {
  let face = tokens.face(role, weight: .regular)
  return max(face.size * multiple, LineBox.faceLine(Faces.font(face)))
}

/// The width of `text` set in `font`, tracked `tracking` points, as AppKit measures it.
func measured(_ text: String, _ font: NSFont, tracking: Double) -> Double {
  Double(NSAttributedString(string: text, attributes: [.font: font, .kern: tracking]).size().width)
}

@MainActor @Suite struct Brand {
  @Test func theMarkDrawsItsFrontInTheMarkColourAndItsBackFaintWithNoTile() throws {
    for appearance in [DesignAppearance.light, .dark] {
      let tokens = try tokens(appearance)
      let ground = tokens.color.surface
      let view = SampleMark.mark().background(Color(ground)).environment(\.keelTokens, tokens)
      let snapshot = try OffscreenRenderer.render(
        view, appearance: appearance == .dark ? .dark : .light)
      let scale = Double(snapshot.pixelsWide) / 24
      func at(_ x: Double, _ y: Double) -> [UInt8]? {
        snapshot.pixel(x: Int(x * scale), y: Int(y * scale))
      }
      let front = composite(tokens.brand.mark, over: ground)
      let back = composite(tokens.brand.markBack, over: ground)
      #expect(back != front && back != bytes(ground), "\(appearance)")
      #expect(near(at(12, 12), front), "the front bar in \(appearance)")
      #expect(near(at(12, 6), back), "the first back bar in \(appearance)")
      #expect(near(at(12, 18), back), "the second back bar in \(appearance)")
      for (x, y) in [(0.5, 0.5), (23.5, 0.5), (0.5, 23.5), (23.5, 23.5), (12, 9), (1, 12)] {
        #expect(near(at(x, y), bytes(ground)), "no tile at \(x), \(y) in \(appearance)")
      }
    }
  }

  @Test func theMarksTonesComeFromTheDesign() throws {
    let tokens = try tokens(.light, ##""brand": {"mark": "{color.ok}", "mark-back": "#ff0000"}"##)
    let ground = tokens.color.surface
    let view = SampleMark.mark().background(Color(ground)).environment(\.keelTokens, tokens)
    let snapshot = try OffscreenRenderer.render(view, appearance: .light)
    let scale = Double(snapshot.pixelsWide) / 24
    #expect(
      near(snapshot.pixel(x: Int(12 * scale), y: Int(12 * scale)), bytes(tokens.color.ok)))
    #expect(near(snapshot.pixel(x: Int(12 * scale), y: Int(6 * scale)), [255, 0, 0, 255]))
  }

  @Test func theWordmarkSetsItsStrongPartBoldAndTheRestRegular() throws {
    let tokens = try tokens(.light)
    let words = KeelWordmark.words(strong: "Sample", rest: "mark", role: .heading, tokens: tokens)
    #expect(String(words.characters) == "Samplemark", "heard as one word")
    let runs = words.runs.map { run in
      (
        run[AttributeScopes.SwiftUIAttributes.FontAttribute.self],
        run[AttributeScopes.SwiftUIAttributes.ForegroundColorAttribute.self]
      )
    }
    #expect(runs.count == 2)
    #expect(runs.first?.0 == tokens.font(.heading, weight: .bold))
    #expect(runs.first?.1 == Color(tokens.brand.wordmark))
    #expect(runs.last?.0 == tokens.font(.heading))
    #expect(runs.last?.1 == Color(tokens.brand.wordmarkRest))

    // Its width is the bold part and the regular part side by side, each letter tracked by the
    // design's wordmark spacing, so it is wider than the name all in the regular face.
    let tracking = tokens.type.tracking.wordmark
    let view = KeelWordmark(strong: "Sample", rest: "mark").environment(\.keelTokens, tokens)
    let width = Double(NSHostingView(rootView: view).fittingSize.width)
    let expected =
      measured("Sample", tokens.nsFont(.heading, weight: .bold), tracking: tracking)
      + measured("mark", tokens.nsFont(.heading), tracking: tracking)
    #expect(abs(width - expected) <= 2, "\(width) against \(expected)")
    #expect(expected > measured("Samplemark", tokens.nsFont(.heading), tracking: tracking) + 1)
  }

  @Test func theWordmarksSpacingAndLineAreTheAppsWhenItGivesThem() throws {
    let tokens = try tokens(.light)
    func size(_ view: KeelWordmark) -> CGSize {
      NSHostingView(rootView: view.environment(\.keelTokens, tokens)).fittingSize
    }
    let tight = size(KeelWordmark(strong: "Sample", rest: "mark", tracking: -1))
    let loose = size(KeelWordmark(strong: "Sample", rest: "mark", tracking: 1))
    #expect(loose.width - tight.width >= 15, "ten letters two points further apart")
    let code = tokens.type.lineHeight.code
    let tall = size(KeelWordmark(strong: "Sample", rest: "mark", role: .display, lineHeight: code))
    #expect(abs(Double(tall.height) - tokens.type.size.display * code) <= 1)
  }

  @Test func theLockupSetsItsMarkTheGapAndItsWordmarkOnOneLine() throws {
    let tokens = try tokens(.light)
    func size(_ view: some View) -> CGSize {
      NSHostingView(rootView: view.environment(\.keelTokens, tokens)).fittingSize
    }
    let wordmark = KeelWordmark(strong: "Sample", rest: "mark")
    let word = size(wordmark)
    let head = size(
      KeelLockup(name: "Samplemark", mark: SampleMark.mark(size: 20), wordmark: wordmark))
    #expect(abs(head.width - (20 + tokens.space.s8 + word.width)) <= 0.5)
    #expect(abs(head.height - max(20, word.height)) <= 0.5)

    // A larger lockup: the mark at 28, 6 before the wordmark at the display size on its line.
    let line = tokens.type.lineHeight.display
    let large = KeelWordmark(
      strong: "Sample", rest: "mark", role: .display, tracking: tokens.type.tracking.display,
      lineHeight: line)
    let lockup = size(
      KeelLockup(name: "Samplemark", gap: 6, mark: SampleMark.mark(size: 28), wordmark: large))
    #expect(abs(lockup.width - (28 + 6 + size(large).width)) <= 0.5)
    #expect(abs(lockup.height - box(tokens, .display, line)) <= 1)
  }
}

@Suite struct Theme {
  @Test func eachPreferenceNamesItsSchemeAndItsAppearance() {
    #expect(AppearancePreference.allCases.map(\.rawValue) == ["system", "light", "dark"])
    #expect(AppearancePreference.system.colorScheme == nil)
    #expect(AppearancePreference.light.colorScheme == .light)
    #expect(AppearancePreference.dark.colorScheme == .dark)
    #expect(AppearancePreference.system.appearanceName == nil)
    #expect(AppearancePreference.light.appearanceName == .aqua)
    #expect(AppearancePreference.dark.appearanceName == .darkAqua)
    #expect(AppearancePreference.system.appearance == nil)
    #expect(AppearancePreference.light.appearance?.name == .aqua)
    #expect(AppearancePreference.dark.appearance?.name == .darkAqua)
    #expect(AppearancePreference(rawValue: "Dark") == nil, "the settings word is lowercase")
  }

  @Test @MainActor func aViewDrawnInAPreferencesAppearanceTakesItsTokens() throws {
    let design = DesignResolver.resolve(nil).design
    for preference in [AppearancePreference.light, .dark] {
      let host = NSHostingView(rootView: CanvasProbe().keelDesign().frame(width: 20, height: 20))
      host.appearance = preference.appearance
      host.frame = NSRect(x: 0, y: 0, width: 20, height: 20)
      host.layoutSubtreeIfNeeded()
      let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
      host.cacheDisplay(in: host.bounds, to: bitmap)
      let pixel = try #require(bitmap.colorAt(x: bitmap.pixelsWide / 2, y: bitmap.pixelsHigh / 2))
      let srgb = try #require(pixel.usingColorSpace(.sRGB))
      let drawn = [srgb.redComponent, srgb.greenComponent, srgb.blueComponent, 1].map {
        UInt8(($0 * 255).rounded())
      }
      let appearance: DesignAppearance = preference == .dark ? .dark : .light
      #expect(near(drawn, bytes(design.tokens(appearance).color.canvas)), "\(preference)")
    }
  }

  @Test func theAppKitFontIsTheFaceTheRoleFinds() throws {
    let tokens = try tokens(.light)
    for role in TypeRole.allCases {
      for weight in TypeWeight.allCases {
        let font = tokens.nsFont(role, weight: weight)
        let face = Faces.font(tokens.face(role, weight: weight))
        #expect(font.fontName == CTFontCopyPostScriptName(face) as String, "\(role) \(weight)")
        #expect(Double(font.pointSize) == tokens.face(role, weight: weight).size)
      }
    }
    #expect(tokens.nsFont(.mono).isFixedPitch)
    #expect(!tokens.nsFont(.body).isFixedPitch)
  }

  @Test @MainActor func eachLineHeightMakesALineBoxThatManyTimesItsSize() throws {
    let tokens = try tokens(.light)
    let heights = tokens.type.lineHeight
    let all = [
      heights.display, heights.tight, heights.heading, heights.standard, heights.normal,
      heights.relaxed, heights.notice, heights.code,
    ]
    #expect(all == [1.2, 1.25, 1.4, 1.45, 1.5, 1.6, 1.67, 2])
    for (role, multiple) in [
      (TypeRole.display, heights.display), (.title, heights.tight), (.heading, heights.heading),
      (.body, heights.standard), (.caption, heights.normal), (.body, heights.relaxed),
      (.caption, heights.notice), (.mono, heights.code),
    ] {
      let view = Text(verbatim: "Hg").keelType(role, lineHeight: multiple).fixedSize()
        .environment(\.keelTokens, tokens)
      let height = Double(NSHostingView(rootView: view).fittingSize.height)
      let expected = box(tokens, role, multiple)
      #expect(abs(height - expected) <= 1, "\(role) at \(multiple): \(height)")
    }
  }

  @Test func theLetterSpacingTightensTitlesAndTheWordmark() throws {
    let spacing = try tokens(.dark).type.tracking
    #expect([spacing.display, spacing.title, spacing.wordmark] == [-0.6, -0.5, -0.3])
  }

  /// Every text role keeps 4.5 to 1 against every surface it is drawn on, in every appearance:
  /// the words on the grounds, the strong and quiet words on a raised row, the text on the action
  /// and the destructive fill, each tone on its badge's fill over a panel, and the quoted words on
  /// the light grounds the quote keeps in both appearances.
  @Test func everyTextRoleKeepsItsContrastOnTheSurfacesItIsDrawnOn() throws {
    let light = try tokens(.light).color
    for appearance in DesignAppearance.allCases {
      let roles = try tokens(appearance).color
      for ink in [roles.ink, roles.body, roles.muted, roles.ok, roles.warn, roles.danger] {
        for ground in [roles.canvas, roles.surface, roles.inset] {
          #expect(contrast(ink, on: nil, over: ground) >= 4.5, "\(ink.hex) on \(ground.hex)")
        }
      }
      for ink in [roles.ink, roles.muted] {
        #expect(contrast(ink, on: roles.raised, over: roles.surface) >= 4.5, "\(ink.hex)")
      }
      #expect(contrast(roles.actionText, on: nil, over: roles.action) >= 4.5, "\(appearance)")
      #expect(contrast(roles.onDanger, on: nil, over: roles.dangerFill) >= 4.5, "\(appearance)")
      for (tone, fill) in [(roles.ok, roles.okBg), (roles.warn, roles.warnBg)]
        + [(roles.danger, roles.dangerBg)]
      {
        #expect(contrast(tone, on: fill, over: roles.surface) >= 4.5, "\(tone.hex) \(appearance)")
      }
      for ground in [light.canvas, light.surface] {
        #expect(contrast(roles.paperInk, on: nil, over: ground) >= 4.5, "\(appearance)")
      }
    }
  }

  @Test @MainActor func theTooltipCardStandsOverItsShadow() throws {
    let tokens = try tokens(.light)
    let shadow = tokens.shadow.tooltip
    #expect(shadow.y == 1 && shadow.blur == 3 && shadow.color.alpha == 0.1)
    let card = TooltipCard(text: "Help").environment(\.keelTokens, tokens)
    let size = NSHostingView(rootView: card).fittingSize
    // SwiftUI's own renderer, since a layer's offscreen render leaves masks, and so this
    // shadow, out.
    let renderer = ImageRenderer(content: card.padding(8).background(Color(tokens.color.canvas)))
    renderer.scale = 2
    let image = try #require(renderer.cgImage)
    let bitmap = NSBitmapImageRep(cgImage: image)
    func pixel(_ x: Double, _ y: Double) throws -> Int {
      let color = try #require(bitmap.colorAt(x: Int(x * 2), y: Int(y * 2)))
      return Int((color.redComponent * 255).rounded())
    }
    let middle = 8 + Double(size.width) / 2
    let canvas = Int(tokens.color.canvas.red)
    #expect(abs(try pixel(middle, 2) - canvas) <= 1, "above the card, out of the shadow's reach")
    #expect(try pixel(middle, 8 + Double(size.height) + 1) < canvas - 2, "the shadow under it")
  }

  /// Every face a primitive or component sets comes from the type tokens, so no text falls back
  /// to a face the design did not name.
  @Test func everyFaceComesFromTheTypeTokens() throws {
    let sources = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("Sources/KeelDesign")
    let files = try FileManager.default.contentsOfDirectory(
      at: sources, includingPropertiesForKeys: nil
    ).filter { $0.pathExtension == "swift" }
    #expect(!files.isEmpty)
    for file in files where file.lastPathComponent != "Typography.swift" {
      let text = try String(contentsOf: file, encoding: .utf8)
      for system in [
        ".system(size", "Font.system(", "systemFont(", "monospacedSystemFont(", ".custom(",
      ] {
        #expect(!text.contains(system), "\(file.lastPathComponent) names \(system)")
      }
    }
  }
}

/// The brand drawn for review: the mark in its two tones, the wordmark, and the lockup at the
/// heading and display sizes, with the type tokens' line heights and spacing beside them.
@MainActor struct BrandSheet: View {
  @Environment(\.keelTokens) private var tokens

  var body: some View {
    let heights = tokens.type.lineHeight
    let lines: [(String, Double)] = [
      ("display", heights.display), ("tight", heights.tight), ("heading", heights.heading),
      ("standard", heights.standard), ("normal", heights.normal), ("relaxed", heights.relaxed),
      ("notice", heights.notice), ("code", heights.code),
    ]
    Sheet(title: "Brand, line heights and spacing") {
      HStack(alignment: .center, spacing: tokens.space.s24) {
        SampleMark.mark(size: 48)
        KeelWordmark(strong: "Sample", rest: "mark")
        KeelLockup(
          name: "Samplemark", mark: SampleMark.mark(size: 20),
          wordmark: KeelWordmark(strong: "Sample", rest: "mark"))
        KeelLockup(
          name: "Samplemark", gap: 6, mark: SampleMark.mark(size: 28),
          wordmark: KeelWordmark(
            strong: "Sample", rest: "mark", role: .display,
            tracking: tokens.type.tracking.display, lineHeight: heights.display))
      }
      HStack(alignment: .top, spacing: tokens.space.s12) {
        ForEach(lines, id: \.0) { line in
          Text(verbatim: "\(line.0) \(line.1)\nsecond line")
            .keelType(.caption, lineHeight: line.1)
            .foregroundStyle(Color(tokens.color.body))
            .background(Color(tokens.color.raised))
        }
      }
      Text(verbatim: "Title tracked \(tokens.type.tracking.title)")
        .keelType(.title, weight: .semibold, lineHeight: heights.tight)
        .tracking(tokens.type.tracking.title)
        .foregroundStyle(Color(tokens.color.ink))
      HStack(spacing: tokens.space.s8) {
        Text(verbatim: "Quoted words")
          .keelType(.caption, weight: .medium)
          .foregroundStyle(Color(tokens.color.paperInk))
          .padding(.horizontal, tokens.space.s10)
          .padding(.vertical, tokens.space.s6)
          .background(
            RoundedRectangle(cornerRadius: tokens.radius.lg)
              .fill(Color(KeelDesign.resolved.tokens(.light).color.surface))
          )
          .overlay(
            RoundedRectangle(cornerRadius: tokens.radius.lg)
              .strokeBorder(Color(tokens.color.paperBorder), lineWidth: 1))
        TooltipCard(text: "A tooltip over its shadow")
      }
    }
  }
}
