import CoreGraphics
import CoreImage
import SwiftUI

/// A fixed desktop for glass to be drawn over offscreen. A view drawn with no window has nothing
/// behind it, so a system material would show nothing through its tint; a snapshot draws the glass
/// over this instead, with the material made by blurring and saturating the backdrop as the design
/// configuration's `glass.backdrop-blur` and `glass.backdrop-saturation` say. Its colours stand in
/// for a person's desktop, a gradient with bright shapes and a dark panel of lines; they are no
/// part of any design.
public struct Backdrop {
  /// The pixels to a point the backdrop is drawn at.
  public static let scale: CGFloat = 2

  /// The backdrop's size in points.
  public let size: CGSize
  /// The backdrop as it is.
  public let sharp: CGImage
  /// The backdrop as glass sees it: blurred and saturated.
  public let blurred: CGImage

  /// The backdrop at `size`, and its view through glass that blurs it by `blur` points and
  /// multiplies its saturation by `saturation`; nil when an image cannot be made.
  public init?(size: CGSize, blur: Double, saturation: Double) {
    guard let sharp = Self.draw(size) else { return nil }
    let input = CIImage(cgImage: sharp)
    let output = input.clampedToExtent()
      .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: blur * Self.scale])
      .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: saturation])
      .cropped(to: input.extent)
    guard let blurred = CIContext().createCGImage(output, from: input.extent) else { return nil }
    self.size = size
    self.sharp = sharp
    self.blurred = blurred
  }

  /// The desktop, its shapes placed by its size so a surface over any part of it has some behind.
  static func draw(_ size: CGSize) -> CGImage? {
    guard let space = CGColorSpace(name: CGColorSpace.sRGB),
      let context = CGContext(
        data: nil, width: Int(size.width * scale), height: Int(size.height * scale),
        bitsPerComponent: 8, bytesPerRow: 0, space: space,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return nil }
    context.scaleBy(x: scale, y: scale)
    // Drawn top down, as views are laid out.
    context.translateBy(x: 0, y: size.height)
    context.scaleBy(x: 1, y: -1)
    func color(_ rgb: UInt32) -> CGColor {
      CGColor(
        srgbRed: CGFloat(rgb >> 16 & 0xff) / 255, green: CGFloat(rgb >> 8 & 0xff) / 255,
        blue: CGFloat(rgb & 0xff) / 255, alpha: 1)
    }
    let ends = [color(0x25_63eb), color(0x7c_3aed), color(0xdb_2777)] as CFArray
    if let gradient = CGGradient(colorsSpace: space, colors: ends, locations: [0, 0.55, 1]) {
      context.drawLinearGradient(
        gradient, start: .zero, end: CGPoint(x: size.width, y: size.height), options: [])
    }
    let width = size.width
    let height = size.height
    context.setFillColor(color(0xf9_7316))
    context.fillEllipse(in: CGRect(x: width * 0.08, y: -height * 0.02, width: 220, height: 220))
    context.setFillColor(color(0x22_c55e))
    context.addPath(
      CGPath(
        roundedRect: CGRect(x: width * 0.72, y: height * 0.3, width: 240, height: 180),
        cornerWidth: 36, cornerHeight: 36, transform: nil))
    context.fillPath()
    context.setFillColor(color(0x38_bdf8))
    context.fillEllipse(in: CGRect(x: -40, y: height * 0.62, width: 260, height: 260))
    let panel = CGRect(x: width * 0.4, y: height - 150, width: min(420, width * 0.55), height: 170)
    context.setFillColor(color(0x0f_172a))
    context.addPath(
      CGPath(roundedRect: panel, cornerWidth: 12, cornerHeight: 12, transform: nil))
    context.fillPath()
    let lines: [(UInt32, CGFloat)] = [
      (0x34_d399, 0.6), (0xe2_e8f0, 0.8), (0xe2_e8f0, 0.45), (0xfb_bf24, 0.7), (0xe2_e8f0, 0.55),
    ]
    for (index, line) in lines.enumerated() {
      context.setFillColor(color(line.0))
      context.fill(
        CGRect(
          x: panel.minX + 20, y: panel.minY + 24 + CGFloat(index) * 22,
          width: (panel.width - 40) * line.1, height: 8))
    }
    return context.makeImage()
  }
}

/// A view over a backdrop, the stage its size: the content is laid out from the stage's top-left
/// corner over the sharp backdrop. The stage draws no glass itself: content that stands for glass
/// draws the part of `Backdrop.blurred` under it.
public struct BackdropStage<Content: View>: View {
  let backdrop: Backdrop
  let content: Content

  /// `content` over `backdrop`.
  public init(_ backdrop: Backdrop, @ViewBuilder content: () -> Content) {
    self.backdrop = backdrop
    self.content = content()
  }

  /// The sharp backdrop with the content over it.
  public var body: some View {
    ZStack(alignment: .topLeading) {
      Image(decorative: backdrop.sharp, scale: Backdrop.scale)
        .resizable()
        .frame(width: backdrop.size.width, height: backdrop.size.height)
      content
    }
    .frame(width: backdrop.size.width, height: backdrop.size.height, alignment: .topLeading)
  }
}
