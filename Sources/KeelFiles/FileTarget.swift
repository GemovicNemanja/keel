import Foundation

/// A file a write may replace or create: a path below a root folder. The root is the folder
/// itself, never a symbolic link to one.
public struct FileTarget: Sendable, Hashable {
  /// The root folder, as a file URL.
  public let root: URL
  /// The path below the root, segments joined by `/`.
  public let path: String

  let rootPath: String
  let segments: [String]

  /// A target at `path` below `root`. Throws `FileError.invalidPath` unless `path` is one or more
  /// segments joined by `/`, each neither empty, `.` nor `..`, and none holding a NUL byte.
  public init(root: URL, path: String) throws(FileError) {
    let segments = path.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
    for segment in segments
    where segment.isEmpty || segment == "." || segment == ".."
      || segment.utf8.contains(0)
    {
      throw .invalidPath(path)
    }
    var rootPath = root.path
    while rootPath.count > 1 && rootPath.hasSuffix("/") { rootPath.removeLast() }
    self.root = root
    self.path = path
    self.rootPath = rootPath
    self.segments = segments
  }

  /// The target's file name, its last segment.
  var name: String { segments[segments.count - 1] }

  /// The target's path on disk.
  var filePath: String { join(rootPath, segments) }

  /// The folders from the root to the target's parent, the root first.
  var folderPaths: [String] {
    (0..<segments.count).map { join(rootPath, segments[0..<$0]) }
  }
}

/// What a write expects at its target before it changes anything.
public enum FileExpectation: Sendable, Hashable {
  /// Nothing is there: the write creates the file and its missing folders.
  case absent
  /// A regular file holding exactly these bytes is there: the write replaces it.
  case holding([UInt8])
}

private func join<S: Sequence<String>>(_ root: String, _ segments: S) -> String {
  segments.reduce(root) { $0 == "/" ? "/" + $1 : $0 + "/" + $1 }
}
