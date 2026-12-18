import Darwin

/// The watched paths, as the watcher was given them and as the file system resolves them. FSEvents
/// reports resolved paths (`/private/var` for `/var`), so a reported path is placed against both
/// and handed on in the given spelling.
struct Roots: Sendable {
  let given: [String]
  let resolved: [String]

  init(_ paths: [String]) {
    given = paths.map(Self.trimmed)
    resolved = given.map(Self.resolved)
  }

  /// Where a reported path lies.
  enum Placement: Equatable {
    /// At or below a watched path, spelled as that path was given.
    case under(String)
    /// Above these watched paths, which a change there may have moved.
    case above([String])
    /// Under no watched path, so it can't be placed.
    case outside
  }

  func place(_ reported: String) -> Placement {
    let path = Self.trimmed(reported)
    for (given, resolved) in zip(given, resolved) {
      for spelling in [resolved, given] where Self.path(path, isWithin: spelling) {
        // Only the root ends in a slash, and its children lose it with `dropFirst`.
        let rest = path.dropFirst(spelling.count)
        let joint = spelling.hasSuffix("/") && !given.hasSuffix("/") && !rest.isEmpty ? "/" : ""
        return .under(given + joint + rest)
      }
    }
    let above = zip(given, resolved).filter { given, resolved in
      Self.path(given, isWithin: path) || Self.path(resolved, isWithin: path)
    }
    return above.isEmpty ? .outside : .above(above.map(\.0))
  }

  /// Whether `path` is `folder` or lies below it, compared by whole components.
  static func path(_ path: String, isWithin folder: String) -> Bool {
    path == folder || path.hasPrefix(folder.hasSuffix("/") ? folder : folder + "/")
  }

  /// `path` without the trailing slashes FSEvents puts after a folder, except the root's own.
  static func trimmed(_ path: String) -> String {
    var path = Substring(path)
    while path.count > 1 && path.hasSuffix("/") { path.removeLast() }
    return String(path)
  }

  /// `path` with its nearest existing folder's symbolic links resolved, so a path that does not
  /// exist yet is spelled as FSEvents will report it once it does; `path` itself when nothing on
  /// its way resolves.
  static func resolved(_ path: String) -> String {
    var head = path
    var tail: [Substring] = []
    while true {
      if let real = realPath(head) {
        guard !tail.isEmpty else { return real }
        return (real == "/" ? "" : real) + "/" + tail.reversed().joined(separator: "/")
      }
      guard let slash = head.lastIndex(of: "/"), head != "/" else { return path }
      tail.append(head[head.index(after: slash)...])
      head = slash == head.startIndex ? "/" : String(head[..<slash])
    }
  }

  private static func realPath(_ path: String) -> String? {
    guard let real = realpath(path, nil) else { return nil }
    defer { free(real) }
    return String(cString: real)
  }
}
