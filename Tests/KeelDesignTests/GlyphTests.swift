import CoreGraphics
import Foundation
import KeelFixtures
import SwiftUI
import Testing

@testable import KeelDesign

@Suite struct Glyphs {
  /// The glyphs with a 20 point drawing for sizes above 16.
  static let withLarge: Set<KeelGlyph> = [
    .key, .pencil, .file, .link, .list, .folder, .folderPlus, .recent, .settings, .logOut,
    .contrast,
  ]

  /// Keel's own drawings: every part stroked 1 point wide on the 16 point grid, and none filled
  /// but the calendar's dot.
  static let keelDrawn: Set<KeelGlyph> = [
    .heart, .checkSquare, .flame, .scale, .pill, .bandage, .calendarDot, .cup, .trendUp,
    .trendDown,
  ]

  @Test func wondersOutlinesAreFilledAndOnlyTheChecksAndKeelsOwnAreStroked() {
    for glyph in KeelGlyph.allCases where glyph != .fingerprint {
      for drawing in [glyph.drawing, glyph.large].compactMap({ $0 }) {
        #expect([16, 20].contains(drawing.grid), "\(glyph)")
        if glyph == .circleCheck {
          // The minus circle's ring, filled, and a check stroked 1 in place of its bar.
          #expect(drawing.grid == 16)
          #expect(drawing.parts.map(\.filled) == [true, false])
          #expect(drawing.parts.map(\.lineWidth) == [0, 1])
        } else if Self.keelDrawn.contains(glyph) {
          #expect(drawing.grid == 16, "\(glyph)")
          let lines = glyph == .calendarDot ? drawing.parts.dropLast() : drawing.parts[...]
          #expect(lines.allSatisfy { !$0.filled && $0.lineWidth == 1 }, "\(glyph)")
          if glyph == .calendarDot {
            // The marked day is a filled dot, as Wonder's outlines are filled.
            #expect(drawing.parts.last.map { $0.filled && $0.lineWidth == 0 } == true)
          }
        } else {
          #expect(drawing.parts.allSatisfy { $0.filled && $0.lineWidth == 0 }, "\(glyph)")
        }
      }
    }
    // Keel's own have no 20 point drawing: the 16 point one is scaled up.
    #expect(Self.keelDrawn.allSatisfy { $0.large == nil })
    // The eye struck through is the eye with a slash over it.
    let eye = KeelGlyph.eye.drawing.parts
    #expect(Array(KeelGlyph.eyeOff.drawing.parts.prefix(eye.count)) == eye)
    #expect(KeelGlyph.eyeOff.drawing.parts.count == eye.count + 1)
    // The check in a square is the check in the circle.
    #expect(
      KeelGlyph.checkSquare.drawing.parts.last?.data
        == KeelGlyph.circleCheck.drawing.parts.last?.data)
  }

  /// Every part, its stroke included, lies on its grid, and its path data keeps a space after
  /// each command letter.
  @Test func everyPartLiesOnItsGridWithASpaceAfterEachCommand() {
    for glyph in KeelGlyph.allCases {
      for drawing in [glyph.drawing, glyph.large].compactMap({ $0 }) {
        for part in drawing.parts {
          let box = GlyphPath.parse(part.data).boundingRect
            .insetBy(dx: -part.lineWidth / 2, dy: -part.lineWidth / 2)
          #expect(box.width > 0 && box.height > 0, "\(glyph)")
          #expect(
            box.minX >= 0 && box.minY >= 0 && box.maxX <= drawing.grid
              && box.maxY <= drawing.grid, "\(glyph)")
          if glyph != .fingerprint {
            #expect(
              part.data.range(of: "[MLHVCSQTAmlhvcsqta][^ ]", options: .regularExpression) == nil,
              "\(glyph)")
          }
        }
      }
    }
  }

  /// The fingerprint is Lucide's, not Wonder's: the one drawing on the 24 point grid, every part
  /// stroked 2 and none filled, at every size.
  @Test func theFingerprintIsStroked2OnThe24PointGrid() {
    let drawing = KeelGlyph.fingerprint.drawing
    #expect(drawing.grid == 24)
    #expect(drawing.parts.count == 9)
    #expect(drawing.parts.allSatisfy { !$0.filled && $0.lineWidth == 2 })
    #expect(KeelGlyph.fingerprint.large == nil)
    #expect(KeelGlyph.fingerprint.drawing(size: 20) == drawing)
    let on24 = KeelGlyph.allCases.filter { glyph in
      [glyph.drawing, glyph.large].compactMap { $0 }.contains { $0.grid == 24 }
    }
    #expect(on24 == [.fingerprint])
    for part in drawing.parts {
      let box = GlyphPath.parse(part.data).boundingRect
      #expect(box.width + box.height > 0)
      #expect(box.minX >= 0 && box.maxX <= 24 && box.minY >= 0 && box.maxY <= 24)
    }
  }

  @Test func aGlyphAbove16DrawsIts20PointDrawing() {
    for glyph in KeelGlyph.allCases {
      #expect((glyph.large != nil) == Self.withLarge.contains(glyph), "\(glyph)")
      #expect(glyph.drawing(size: 14) == glyph.drawing)
      #expect(glyph.drawing(size: 16) == glyph.drawing)
      if let large = glyph.large {
        #expect(large.grid == 20)
        #expect(glyph.drawing(size: 18) == large)
      } else {
        #expect(glyph.drawing(size: 18) == glyph.drawing, "a 16 point drawing is scaled up")
      }
    }
  }

  @Test(arguments: KeelGlyph.allCases)
  @MainActor func eachGlyphFillsItsSquareAndDraws(_ glyph: KeelGlyph) throws {
    for size in [12.0, 16, 18, 20] {
      let image = try #require(Self.image(glyph, size: size, scale: 1))
      #expect(image.width == Int(size))
      #expect(image.height == Int(size))
      #expect(Self.inked(image) > 0, "\(glyph) at \(size)")
    }
  }

  @Test @MainActor func anOutlineIsFilledWithItsCounterLeftOpen() throws {
    // The square is two outlines wound against each other: its frame is filled and its middle
    // stays open, as a nonzero fill leaves it.
    let scale = 4.0
    let square = try #require(Self.image(.square, size: 16, scale: scale))
    #expect(Self.alpha(square, x: 8 * scale, y: 8 * scale) == 0, "the counter stays open")
    #expect(Self.alpha(square, x: 3.5 * scale, y: 8 * scale) > 200, "the frame is filled")
    let check = try #require(Self.image(.circleCheck, size: 16, scale: scale))
    #expect(Self.alpha(check, x: 5 * scale, y: 5 * scale) == 0)
    #expect(Self.alpha(check, x: 2.5 * scale, y: 8 * scale) > 200, "the ring is filled")
    #expect(Self.alpha(check, x: 7.25 * scale, y: 10.05 * scale) > 100, "the check is stroked")
    let warning = try #require(Self.image(.warning, size: 16, scale: scale))
    #expect(Self.alpha(warning, x: 6 * scale, y: 10 * scale) == 0, "the triangle stays open")
    #expect(Self.alpha(warning, x: 8 * scale, y: 12.5 * scale) > 200, "its base is filled")
    #expect(Self.alpha(warning, x: 8 * scale, y: 6.5 * scale) > 200, "the bar is filled")
    #expect(Self.alpha(warning, x: 8 * scale, y: 10.25 * scale) > 200, "the dot is filled")
    #expect(Self.alpha(warning, x: 8 * scale, y: 9 * scale) == 0, "the bar stands apart")
    let droplet = try #require(Self.image(.droplet, size: 16, scale: scale))
    #expect(Self.alpha(droplet, x: 8 * scale, y: 9 * scale) == 0, "the drop stays open")
    #expect(Self.alpha(droplet, x: 8 * scale, y: 14 * scale) > 200, "its foot is filled")
    let crescent = try #require(Self.image(.crescent, size: 16, scale: scale))
    #expect(Self.alpha(crescent, x: 11 * scale, y: 5 * scale) == 0, "the bite stays empty")
    #expect(Self.alpha(crescent, x: 2.5 * scale, y: 8 * scale) > 200, "the outer edge is filled")
    // Keel's own are stroked 1 point wide: the line is inked, either side of it is not.
    let box = try #require(Self.image(.checkSquare, size: 16, scale: scale))
    #expect(Self.alpha(box, x: 2.5 * scale, y: 8 * scale) > 200, "the square's side is stroked")
    #expect(Self.alpha(box, x: 4 * scale, y: 4 * scale) == 0, "the square stays open")
    #expect(Self.alpha(box, x: 1.5 * scale, y: 8 * scale) == 0, "the stroke is 1 point wide")
    #expect(Self.alpha(box, x: 7.25 * scale, y: 10.05 * scale) > 100, "the check is stroked")
    let calendar = try #require(Self.image(.calendarDot, size: 16, scale: scale))
    #expect(Self.alpha(calendar, x: 8 * scale, y: 10 * scale) > 200, "the dot is filled")
    #expect(Self.alpha(calendar, x: 5 * scale, y: 10 * scale) == 0, "the page stays open")
    #expect(Self.alpha(calendar, x: 8 * scale, y: 6.5 * scale) > 200, "the header line is stroked")
    let pill = try #require(Self.image(.pill, size: 16, scale: scale))
    #expect(Self.alpha(pill, x: 8 * scale, y: 8 * scale) > 200, "the split is stroked")
    #expect(Self.alpha(pill, x: 9.5 * scale, y: 9.5 * scale) > 200, "it runs across the capsule")
    #expect(Self.alpha(pill, x: 9.5 * scale, y: 6.5 * scale) == 0, "one half stays open")
    #expect(Self.alpha(pill, x: 6.5 * scale, y: 9.5 * scale) == 0, "the other half stays open")
    #expect(Self.alpha(pill, x: 3 * scale, y: 3 * scale) == 0, "the capsule lies corner to corner")
  }

  @Test @MainActor func anAppDrawsItsOwnDrawingStrokedOnItsGrid() throws {
    let mark = GlyphDrawing(grid: 24, parts: [.stroke("M 2 12 H 22", lineWidth: 4)])
    let view = GlyphView(mark, size: 24, color: .black)
    let renderer = ImageRenderer(content: view)
    renderer.scale = 1
    let image = try #require(renderer.cgImage)
    #expect(Self.alpha(image, x: 12, y: 12) > 200, "the stroke is drawn")
    #expect(Self.alpha(image, x: 12, y: 4) == 0, "the part is not filled")
  }

  @Test func theNoticeCoversTheIcons() throws {
    let root = try SpecFolder.keel().url.deletingLastPathComponent()
    let notices = try String(
      contentsOf: root.appendingPathComponent("THIRD_PARTY_NOTICES.md"), encoding: .utf8)
    let icons = try #require(notices.components(separatedBy: "## Wonder Icons").dropFirst().first)
    #expect(icons.contains("Sources/KeelDesign/Glyphs.swift"))
    #expect(icons.contains("MIT License"))
    #expect(
      icons.contains("The above copyright notice and this permission notice shall be included"))
    #expect(icons.contains("but the fingerprint, which is Lucide's (below)"))
    // Keel's own drawings are Keel's, under its licence, and the notice says which they are.
    let own = try #require(icons.components(separatedBy: "Keel draws itself:").dropFirst().first)
    let listed = try #require(own.components(separatedBy: "which are Keel's own").first)
    #expect(listed.components(separatedBy: "`").count == Self.keelDrawn.count * 2 + 1)
    for glyph in Self.keelDrawn {
      #expect(listed.contains("`\(glyph.rawValue)`"), "\(glyph)")
    }
    // The fingerprint, the one Lucide glyph, has Lucide's ISC notice, scoped to it alone.
    let lucide = try #require(
      notices.components(separatedBy: "## Lucide (lucide-icons/lucide)").dropFirst().first)
    #expect(lucide.contains("`fingerprint` icon alone"))
    #expect(lucide.contains("`KeelGlyph.fingerprint` in `Sources/KeelDesign/Glyphs.swift`"))
    #expect(lucide.contains("ISC License"))
    #expect(!lucide.contains("Feather"), "the Feather part covers icons Keel doesn't draw")
  }

  // MARK: Drawing

  /// A glyph drawn black at `size` points, `scale` pixels to the point.
  @MainActor static func image(_ glyph: KeelGlyph, size: Double, scale: Double) -> CGImage? {
    let renderer = ImageRenderer(content: GlyphView(glyph, size: size, color: .black))
    renderer.scale = scale
    return renderer.cgImage
  }

  /// The image's pixels as RGBA, row by row from the top.
  static func rgba(_ image: CGImage) -> [UInt8] {
    var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
    let context = CGContext(
      data: &bytes, width: image.width, height: image.height, bitsPerComponent: 8,
      bytesPerRow: image.width * 4, space: CGColorSpaceCreateDeviceRGB(),
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    context?.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    return bytes
  }

  /// How many of the image's pixels the glyph covers.
  static func inked(_ image: CGImage) -> Int {
    let bytes = rgba(image)
    return stride(from: 3, to: bytes.count, by: 4).filter { bytes[$0] > 0 }.count
  }

  /// The coverage of the pixel at `x`, `y` from the top left.
  static func alpha(_ image: CGImage, x: Double, y: Double) -> UInt8 {
    rgba(image)[(Int(y) * image.width + Int(x)) * 4 + 3]
  }
}

@Suite struct PathData {
  func bounds(_ data: String) -> CGRect {
    GlyphPath.parse(data).boundingRect
  }

  @Test func absoluteAndRelativeLinesMoveTheCurrentPoint() {
    #expect(bounds("M 1 2 L 5 6") == CGRect(x: 1, y: 2, width: 4, height: 4))
    #expect(bounds("m 1 2 l 4 4") == CGRect(x: 1, y: 2, width: 4, height: 4))
    #expect(bounds("M 1 1 H 9 V 5") == CGRect(x: 1, y: 1, width: 8, height: 4))
    #expect(bounds("M 1 1 h 8 v 4") == CGRect(x: 1, y: 1, width: 8, height: 4))
    // Pairs after a move are lines, and numbers may run together with signs and dots.
    #expect(bounds("M1,1 9,1 9-4") == CGRect(x: 1, y: -4, width: 8, height: 5))
    #expect(bounds("M .5.5 L 1e1 1E1") == CGRect(x: 0.5, y: 0.5, width: 9.5, height: 9.5))
  }

  @Test func curvesAndArcsStayWithinTheirPoints() {
    let cubic = bounds("M 0 0 C 0 10 10 10 10 0")
    #expect(cubic.minX == 0 && cubic.maxX == 10 && cubic.maxY > 5 && cubic.maxY < 10)
    let smooth = bounds("M 0 0 C 0 5 5 5 5 0 S 10 -5 10 0")
    #expect(smooth.minY < 0 && smooth.maxY > 0 && smooth.maxX == 10)
    let quadratic = bounds("M 0 0 Q 5 10 10 0 T 20 0")
    #expect(quadratic.maxY > 0 && quadratic.minY < 0 && quadratic.maxX == 20)
    // A half circle of radius 5 from (0, 5) to (10, 5).
    let arc = bounds("M 0 5 A 5 5 0 0 1 10 5")
    #expect(abs(arc.minY) < 0.01 && abs(arc.maxY - 5) < 0.01 && abs(arc.width - 10) < 0.01)
    // Arc flags may be written without a separator after them.
    #expect(bounds("M 0 5 a5 5 0 0110 0") == arc)
  }

  @Test func aCloseReturnsToTheStartAndBadDataStops() {
    let closed = GlyphPath.parse("M 0 0 L 4 0 L 4 4 Z l 1 1")
    #expect(closed.boundingRect == CGRect(x: 0, y: 0, width: 4, height: 4))
    #expect(bounds("M 0 0 L 4 4 X 9 9") == CGRect(x: 0, y: 0, width: 4, height: 4))
    // A close takes no numbers: numbers after it with no command stop the path.
    #expect(bounds("M 0 0 L 4 4 Z 9 9") == CGRect(x: 0, y: 0, width: 4, height: 4))
    #expect(bounds("M 0 0 L 4 4 Z x") == CGRect(x: 0, y: 0, width: 4, height: 4))
    #expect(bounds("M 0 0 L 4") == .null || bounds("M 0 0 L 4").isEmpty)
    #expect(GlyphPath.parse("").isEmpty)
  }
}
