import AppKit
import CoreGraphics
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

/// An appearance a snapshot is drawn in.
public enum SnapshotAppearance: String, CaseIterable, Sendable {
  /// The light appearance.
  case light
  /// The dark appearance.
  case dark

  var name: NSAppearance.Name { self == .light ? .aqua : .darkAqua }
}

/// Why a view could not be drawn.
public enum SnapshotError: Error, Sendable, Equatable {
  /// The view gave no bitmap to draw into, as a view of no size does.
  case noBitmap
  /// The image could not be written as a PNG.
  case noPNG
}

/// One view drawn offscreen, in sRGB.
public struct Snapshot: Sendable {
  /// The image as a PNG file's bytes, tagged sRGB.
  public let png: Data
  /// The image's width in pixels.
  public let pixelsWide: Int
  /// The image's height in pixels.
  public let pixelsHigh: Int
  let bytes: Data
  let bytesPerRow: Int

  /// The sRGB bytes of the pixel at `x` across and `y` down, alpha last and the colour not
  /// premultiplied by it; nil outside the image.
  public func pixel(x: Int, y: Int) -> [UInt8]? {
    guard (0..<pixelsWide).contains(x), (0..<pixelsHigh).contains(y) else { return nil }
    let at = y * bytesPerRow + x * 4
    let alpha = Int(bytes[at + 3])
    let colour = (0..<3).map { channel -> UInt8 in
      let value = Int(bytes[at + channel])
      return alpha == 0 ? 0 : UInt8(min(255, (value * 255 + alpha / 2) / alpha))
    }
    return colour + [UInt8(alpha)]
  }

  /// How many distinct colours a coarse grid over the image holds: a blank frame holds one.
  public var distinctColors: Int {
    var seen = Set<[UInt8]>()
    for y in stride(from: 0, to: pixelsHigh, by: 4) {
      for x in stride(from: 0, to: pixelsWide, by: 4) {
        if let pixel = pixel(x: x, y: y) { seen.insert(pixel) }
      }
    }
    return seen.count
  }
}

/// Draws SwiftUI views to images with no window. `ImageRenderer` draws only what SwiftUI draws
/// itself and leaves a placeholder where AppKit draws, so the view is hosted in a layer-backed
/// `NSHostingView` that is never put in a window, laid out at the size asked for, and its layers
/// drawn into an sRGB bitmap. Nothing is ordered on screen and the application is never activated.
@MainActor public enum OffscreenRenderer {
  /// The windows the window server lists for this process, on screen or not, so a test can show
  /// that drawing opened none.
  public static func windowCount() -> Int {
    let process = getpid()
    let list = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] ?? []
    return list.filter { ($0[kCGWindowOwnerPID as String] as? Int32) == process }.count
  }

  /// Draws `content` in `appearance`, laid out at `size`, or at its own fitting size when nil, at
  /// the backing scale AppKit would cache the view at. Throws `SnapshotError` when the view has no
  /// size to draw or the image cannot be written.
  /// Every table and list in the view makes the rows it holds before the image is drawn, as a
  /// window would make them on showing it.
  public static func render<Content: View>(
    _ content: Content, size: CGSize? = nil, appearance: SnapshotAppearance
  ) throws(SnapshotError) -> Snapshot {
    try render(content, size: size, appearance: appearance, turnRunLoop: false)
  }

  /// Draws `content` as `render(_:size:appearance:)` does; with `turnRunLoop`, the main run loop
  /// first takes one turn after the first layout, without waiting, so state set from the views'
  /// own geometry reaches them before they are laid out again. The turn may run other work queued
  /// on the main thread. Throws `SnapshotError` as `render(_:size:appearance:)` does.
  public static func render<Content: View>(
    _ content: Content, size: CGSize? = nil, appearance: SnapshotAppearance, turnRunLoop: Bool
  ) throws(SnapshotError) -> Snapshot {
    let view = host(content, size: size, appearance: appearance)
    if turnRunLoop {
      RunLoop.main.run(mode: .default, before: .distantPast)
      settle(view)
    }
    return try draw(view)
  }

  /// `content` hosted in a layer-backed view that is never put in a window, in `appearance`, laid
  /// out at `size` or its own fitting size, with every table's rows made. Throws nothing.
  public static func host<Content: View>(
    _ content: Content, size: CGSize? = nil, appearance: SnapshotAppearance
  ) -> NSHostingView<Content> {
    let view = NSHostingView(rootView: content)
    view.appearance = NSAppearance(named: appearance.name)
    view.wantsLayer = true
    view.frame = NSRect(origin: .zero, size: size ?? view.fittingSize)
    settle(view)
    return view
  }

  /// Lays `view` out and has every table and list in it make the rows it holds: a table makes its
  /// row views as a window shows them, and this view has no window. Throws nothing.
  public static func settle(_ view: NSView) {
    view.layoutSubtreeIfNeeded()
    for table in tables(in: view) {
      defer { backLayers(table) }
      for row in 0..<table.numberOfRows {
        _ = table.rowView(atRow: row, makeIfNecessary: true)
        for column in 0..<table.numberOfColumns {
          _ = table.view(atColumn: column, row: row, makeIfNecessary: true)
        }
      }
    }
    view.layoutSubtreeIfNeeded()
  }

  /// Gives `view` and every view under it a layer of its own, as a window on the screen would:
  /// with no window AppKit leaves a table SwiftUI hosts and its rows without one, and the layers
  /// drawn then leave them out. Only tables get this, so no other view, such as the system's
  /// material, draws differently.
  static func backLayers(_ view: NSView) {
    if view.layer == nil { view.wantsLayer = true }
    for subview in view.subviews { backLayers(subview) }
  }

  static func tables(in view: NSView) -> [NSTableView] {
    ((view as? NSTableView).map { [$0] } ?? []) + view.subviews.flatMap { tables(in: $0) }
  }

  /// Draws `view`, hosted with no window and laid out, into an sRGB image at the backing scale
  /// AppKit would cache it at. Throws `SnapshotError` when the view has no size or the image
  /// cannot be written.
  public static func draw(_ view: NSView) throws(SnapshotError) -> Snapshot {
    try Snapshot(image(of: view))
  }

  /// `view`'s layers drawn into an sRGB image, as `draw(_:)` draws them. Throws
  /// `SnapshotError.noBitmap` when the view has no size.
  static func image(of view: NSView) throws(SnapshotError) -> CGImage {
    view.wantsLayer = true
    view.displayIfNeeded()
    guard !view.bounds.isEmpty, let layer = view.layer,
      let cached = view.bitmapImageRepForCachingDisplay(in: view.bounds),
      let space = CGColorSpace(name: CGColorSpace.sRGB),
      let context = CGContext(
        data: nil, width: cached.pixelsWide, height: cached.pixelsHigh, bitsPerComponent: 8,
        bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { throw .noBitmap }
    let scale = CGFloat(cached.pixelsWide) / view.bounds.width
    // The layers draw top down, as a flipped view does.
    context.translateBy(x: 0, y: CGFloat(cached.pixelsHigh))
    context.scaleBy(x: scale, y: -scale)
    layer.render(in: context)
    guard let image = context.makeImage() else { throw .noBitmap }
    return image
  }
}

extension Snapshot {
  /// `image`, drawn into an sRGB bitmap where it is in another space, and its PNG. Throws
  /// `SnapshotError` when it has no bitmap or cannot be written.
  public init(_ image: CGImage) throws(SnapshotError) {
    guard let image = Self.sRGB(image), let bytes = image.dataProvider?.data as Data?
    else { throw .noBitmap }
    let png = NSMutableData()
    guard
      let destination = CGImageDestinationCreateWithData(
        png, UTType.png.identifier as CFString, 1, nil)
    else { throw .noPNG }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else { throw .noPNG }
    self.init(
      png: png as Data, pixelsWide: image.width, pixelsHigh: image.height, bytes: bytes,
      bytesPerRow: image.bytesPerRow)
  }

  /// `image` as 8-bit sRGB with its alpha last and premultiplied, the layout `pixel(x:y:)` reads.
  static func sRGB(_ image: CGImage) -> CGImage? {
    let wanted = CGImageAlphaInfo.premultipliedLast.rawValue
    if image.colorSpace?.name == CGColorSpace.sRGB, image.bitsPerComponent == 8,
      image.bitsPerPixel == 32, image.bitmapInfo.rawValue == wanted
    {
      return image
    }
    guard let space = CGColorSpace(name: CGColorSpace.sRGB),
      let context = CGContext(
        data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
        bytesPerRow: 0, space: space, bitmapInfo: wanted)
    else { return nil }
    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    return context.makeImage()
  }
}
