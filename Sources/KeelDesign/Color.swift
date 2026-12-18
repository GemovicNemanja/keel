import KeelDesignConfig
import SwiftUI

extension Color {
  /// A resolved design colour as SwiftUI draws it: sRGB, with its opacity unrounded.
  public init(_ color: DesignColor) {
    self.init(
      .sRGB, red: Double(color.red) / 255, green: Double(color.green) / 255,
      blue: Double(color.blue) / 255, opacity: color.alpha)
  }

  /// A resolved design colour with its opacity dropped.
  init(opaque color: DesignColor) {
    self.init(
      .sRGB, red: Double(color.red) / 255, green: Double(color.green) / 255,
      blue: Double(color.blue) / 255)
  }
}
