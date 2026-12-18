import Foundation
import KeelDesignConfig
import KeelSnapshots
import SwiftUI
import Testing

@testable import KeelDesign

/// A unique folder under the temporary directory, removed when the test ends.
struct Scratch: ~Copyable {
  let url: URL

  init() throws {
    url = FileManager.default.temporaryDirectory
      .appendingPathComponent("keel-design-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
  }

  deinit { try? FileManager.default.removeItem(at: url) }

  /// Writes `text` to `name` in the folder by renaming a whole file over it, as editors save.
  @discardableResult
  func write(_ text: String, to name: String) throws -> URL {
    let file = url.appendingPathComponent(name)
    try Data(text.utf8).write(to: file, options: .atomic)
    return file
  }

  /// Writes `text` into the existing file `name` in the folder, truncating it, as editors that
  /// save in place do; the folder itself does not change.
  func writeInPlace(_ text: String, to name: String) throws {
    let handle = try FileHandle(forWritingTo: url.appendingPathComponent(name))
    defer { try? handle.close() }
    try handle.truncate(atOffset: 0)
    try handle.write(contentsOf: Data(text.utf8))
  }
}

/// A configuration from the JSON text of its groups, after its format version.
func configuration(_ groups: String) throws -> DesignConfiguration {
  try DesignConfiguration(data: Data((#"{"formatVersion": 1, "# + groups + "}").utf8))
}

/// A design colour's bytes, alpha as a byte, as a snapshot reports a pixel.
func bytes(_ color: DesignColor) -> [UInt8] {
  [color.red, color.green, color.blue, UInt8((color.alpha * 255).rounded())]
}

/// Whether two pixels are within `tolerance` of each other in every channel.
func near(_ pixel: [UInt8]?, _ expected: [UInt8], tolerance: Int = 2) -> Bool {
  guard let pixel, pixel.count == expected.count else { return false }
  return zip(pixel, expected).allSatisfy { abs(Int($0) - Int($1)) <= tolerance }
}

/// Fills its whole frame with the canvas colour of the tokens it is given: what a view under
/// `keelDesign()` sees.
struct CanvasProbe: View {
  @Environment(\.keelTokens) private var tokens

  var body: some View {
    Rectangle().fill(Color(tokens.color.canvas))
  }
}

/// The middle pixel of a view drawn at 20 by 20 points; nil when it cannot be drawn.
@MainActor
func middle(_ view: some View, _ appearance: SnapshotAppearance) -> [UInt8]? {
  let snapshot = try? OffscreenRenderer.render(
    view, size: CGSize(width: 20, height: 20), appearance: appearance)
  return snapshot.flatMap { $0.pixel(x: $0.pixelsWide / 2, y: $0.pixelsHigh / 2) }
}
