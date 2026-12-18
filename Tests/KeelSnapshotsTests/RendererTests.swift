import AppKit
import SwiftUI
import Testing

@testable import KeelSnapshots

/// A view in the system's own colours, so light and dark draw it differently.
private struct Swatch: View {
  @Environment(\.colorScheme) private var scheme

  var body: some View {
    Rectangle().fill(scheme == .dark ? Color.black : Color.white)
  }
}

@MainActor @Suite struct Renderer {
  @Test func aViewIsDrawnInEachAppearanceWithNoWindow() throws {
    let windows = OffscreenRenderer.windowCount()
    let light = try OffscreenRenderer.render(
      Swatch(), size: CGSize(width: 10, height: 10), appearance: .light)
    let dark = try OffscreenRenderer.render(
      Swatch(), size: CGSize(width: 10, height: 10), appearance: .dark)
    #expect(light.pixel(x: 1, y: 1) == [255, 255, 255, 255])
    #expect(dark.pixel(x: 1, y: 1) == [0, 0, 0, 255])
    #expect(OffscreenRenderer.windowCount() == windows)
    #expect(light.pixelsWide >= 10 && light.pixelsWide % 10 == 0)
    #expect(light.pixelsHigh == light.pixelsWide)
  }

  @Test func theImageIsAPNGAndBlankFramesHoldOneColour() throws {
    let snapshot = try OffscreenRenderer.render(
      Color.red, size: CGSize(width: 8, height: 8), appearance: .light)
    #expect(snapshot.png.starts(with: [0x89, 0x50, 0x4e, 0x47]))
    #expect(snapshot.distinctColors == 1)
    let image = try #require(NSBitmapImageRep(data: snapshot.png))
    #expect(image.pixelsWide == snapshot.pixelsWide)
    #expect(image.colorSpace.localizedName == NSColorSpace.sRGB.localizedName)
    #expect(snapshot.pixel(x: -1, y: 0) == nil)
    #expect(snapshot.pixel(x: 0, y: snapshot.pixelsHigh) == nil)
  }

  @Test func aViewWithNoSizeIsDrawnAtItsOwn() throws {
    let snapshot = try OffscreenRenderer.render(
      Color.blue.frame(width: 12, height: 6), appearance: .dark)
    #expect(snapshot.pixelsWide == snapshot.pixelsHigh * 2)
    #expect(throws: SnapshotError.noBitmap) {
      try OffscreenRenderer.render(Color.blue, size: .zero, appearance: .light)
    }
  }

  @Test func theStageDrawsItsBackdropBehindTheContentAndBlursIt() throws {
    let size = CGSize(width: 240, height: 160)
    let backdrop = try #require(Backdrop(size: size, blur: 40, saturation: 1.5))
    #expect(backdrop.sharp.width == Int(size.width * Backdrop.scale))
    #expect(backdrop.blurred.height == Int(size.height * Backdrop.scale))
    let windows = OffscreenRenderer.windowCount()
    let stage = BackdropStage(backdrop) {
      Color.white.frame(width: 20, height: 20).padding(10)
    }
    let snapshot = try OffscreenRenderer.render(stage, appearance: .light)
    #expect(OffscreenRenderer.windowCount() == windows)
    let scale = snapshot.pixelsWide / Int(size.width)
    #expect(snapshot.pixel(x: 20 * scale, y: 20 * scale) == [255, 255, 255, 255])
    #expect(snapshot.distinctColors > 20, "the backdrop shows round the content")
    // The blur evens the backdrop out: fewer distinct colours than the sharp one on a coarse grid.
    #expect(Self.spread(backdrop.blurred) < Self.spread(backdrop.sharp))
  }

  /// How far apart the darkest and lightest pixels of a coarse grid are, summed over channels.
  static func spread(_ image: CGImage) -> Int {
    let bitmap = NSBitmapImageRep(cgImage: image)
    var lowest = Int.max
    var highest = 0
    for y in stride(from: 0, to: bitmap.pixelsHigh, by: 16) {
      for x in stride(from: 0, to: bitmap.pixelsWide, by: 16) {
        guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
        let sum = Int((color.redComponent + color.greenComponent + color.blueComponent) * 255)
        lowest = min(lowest, sum)
        highest = max(highest, sum)
      }
    }
    return highest - lowest
  }
}
