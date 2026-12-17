import Foundation
import KeelFixtures

// A unique folder under the temporary directory, removed when the test is done with it. Tests that
// need a malformed manifest build it here, never in spec/.
final class Scratch {
  let url: URL

  init() throws {
    url = FileManager.default.temporaryDirectory
      .appendingPathComponent("keel-fixtures-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
  }

  deinit { try? FileManager.default.removeItem(at: url) }

  /// Writes `bytes` at a path relative to the folder, creating the folders above it.
  func write(_ relative: String, _ bytes: [UInt8]) throws {
    let file = url.appendingPathComponent(relative)
    try FileManager.default.createDirectory(
      at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data(bytes).write(to: file)
  }

  func write(_ relative: String, _ text: String) throws {
    try write(relative, Array(text.utf8))
  }
}

/// The `FixtureError` that `body` throws, or nil when it throws nothing or another error.
func thrown<T>(_ body: () throws -> T) -> FixtureError? {
  do {
    _ = try body()
    return nil
  } catch {
    return error as? FixtureError
  }
}

/// The `Failures` that `body` throws, or nil when it throws nothing.
func caught(_ body: () throws(Failures) -> Void) -> Failures? {
  do {
    try body()
    return nil
  } catch {
    return error
  }
}

extension FixtureError {
  /// The name of the error's case, such as "editNotUnique", for tests that check which case a
  /// refusal is without matching its system-dependent messages.
  var caseName: String { Mirror(reflecting: self).children.first?.label ?? "\(self)" }
}
