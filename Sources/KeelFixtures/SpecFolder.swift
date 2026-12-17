import Foundation

/// A `spec/` folder: the contracts and fixture manifests a test reads. Nothing is cached or copied;
/// every read happens when a test asks.
public struct SpecFolder: Sendable, Hashable {
  /// The folder itself.
  public let url: URL

  /// The spec folder at `url`, as given.
  public init(url: URL) {
    self.url = url
  }

  /// Keel's own spec folder, read from the Keel checkout this package was built from, so a
  /// consumer reads the corpora of the version it pins (decision record 0007). Throws
  /// `FixtureError.specFolderNotFound` when the build no longer sits beside its sources.
  public static func keel() throws(FixtureError) -> SpecFolder {
    try enclosing(#filePath)
  }

  /// The folder named `spec` in the nearest ancestor of `filePath` that holds one. Called from a
  /// test with no argument, it finds the spec folder of the repository the test's file sits in.
  /// Throws `FixtureError.specFolderNotFound` when no ancestor holds one.
  public static func enclosing(_ filePath: String = #filePath) throws(FixtureError) -> SpecFolder {
    var folder = URL(fileURLWithPath: filePath).deletingLastPathComponent()
    while true {
      let candidate = folder.appendingPathComponent("spec", isDirectory: true)
      var isFolder: ObjCBool = false
      if FileManager.default.fileExists(atPath: candidate.path, isDirectory: &isFolder),
        isFolder.boolValue
      {
        return SpecFolder(url: candidate)
      }
      let parent = folder.deletingLastPathComponent()
      if parent.path == folder.path { throw .specFolderNotFound(from: filePath) }
      folder = parent
    }
  }

  /// The location of a path given relative to the folder, such as `design/default.json`.
  public func path(_ relative: String) -> URL {
    url.appendingPathComponent(relative)
  }

  /// The bytes of a file in the folder. Throws `FixtureError.read` when it cannot be read.
  public func bytes(_ relative: String) throws(FixtureError) -> [UInt8] {
    try Self.read(path(relative))
  }

  /// A text file in the folder. Throws `FixtureError.read` when it cannot be read or is not UTF-8.
  public func text(_ relative: String) throws(FixtureError) -> String {
    let location = path(relative)
    guard let text = String(validating: try Self.read(location), as: UTF8.self) else {
      throw .read(path: location.path, reason: "not UTF-8")
    }
    return text
  }

  /// A JSON document in the folder. Throws `FixtureError.read` or `FixtureError.json`.
  public func json(_ relative: String) throws(FixtureError) -> JSONValue {
    let location = path(relative)
    return try JSONValue(parsing: try Self.read(location), path: location.path)
  }

  /// The manifest `<area>/fixtures/<group>.json`, with every case checked for a unique name and a
  /// `covers`. Throws when it is missing, is not JSON, is not format version 1 or holds no cases.
  public func manifest(area: String, group: String) throws(FixtureError) -> Manifest {
    let folder = path(area).appendingPathComponent("fixtures", isDirectory: true)
    return try Manifest(url: folder.appendingPathComponent("\(group).json"))
  }

  static func read(_ location: URL) throws(FixtureError) -> [UInt8] {
    do {
      return [UInt8](try Data(contentsOf: location))
    } catch {
      throw .read(path: location.path, reason: error.localizedDescription)
    }
  }
}
