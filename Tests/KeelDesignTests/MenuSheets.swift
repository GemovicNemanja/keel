import Foundation
import KeelDesignConfig
import KeelSnapshots
import SwiftUI
import Testing

@testable import KeelDesign

/// The menu over the backdrop stage in light and dark: with room for its rows, crowded past its
/// bound so its sections scroll, and with Reduce Transparency and Increase Contrast. Offscreen, a
/// scroll view draws none of its content, so the menu at its bound shows its head and foot around
/// an empty region; its scrolling is proven by `MenuLayout`.
extension DesignInForce.Snapshots {
  func menuSnapshots() throws -> [(String, SnapshotAppearance, Snapshot)] {
    let variants: [(String, Int, CGFloat, GlassOverrides)] = [
      ("menu", 3, 720, GlassOverrides()),
      ("menu-at-its-bound", 40, 480, GlassOverrides()),
      ("menu-reduce-transparency", 3, 720, GlassOverrides(reduceTransparency: true)),
      ("menu-increase-contrast", 3, 720, GlassOverrides(increaseContrast: true)),
    ]
    var shots: [(String, SnapshotAppearance, Snapshot)] = []
    for appearance in SnapshotAppearance.allCases {
      let tokens = KeelDesign.resolved.tokens(appearance == .dark ? .dark : .light)
      let image = try #require(
        Backdrop(
          size: CGSize(width: 440, height: 760), blur: tokens.glass.backdropBlur,
          saturation: tokens.glass.backdropSaturation))
      for (name, rows, tallest, overrides) in variants {
        let stage = BackdropStage(image) {
          sampleMenu(rows: rows, tallest: tallest, tokens: tokens).padding(36)
        }
        let view = stage.keelGlassBackdrop(image.blurred, size: image.size)
          .environment(\.keelGlassOverrides, overrides)
        shots.append((name, appearance, try OffscreenRenderer.render(view, appearance: appearance)))
      }
    }
    return shots
  }
}
