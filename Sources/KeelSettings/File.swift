import KeelYAML

/// A settings file's bytes and the tree they read as, with the line arithmetic its edits need.
struct File {
  var bytes: [UInt8]
  var root: YAMLNode

  /// Where a path of mapping keys stands.
  enum Located {
    /// The entry the whole path names.
    case found(YAMLEntry)
    /// The first `depth` keys are there, the last of them `parent` (nil at the top level).
    case missing(depth: Int, parent: YAMLEntry?)
    /// A key on the way holds something other than a block mapping.
    case blocked
  }

  /// The line end the file uses: CRLF when its first line ends so, LF otherwise.
  var eol: [UInt8] {
    guard let at = bytes.firstIndex(of: 0x0A), at > 0, bytes[at - 1] == 0x0D else { return [0x0A] }
    return [0x0D, 0x0A]
  }

  /// The entries of a block mapping, none for an empty value, nil for anything else.
  func entries(_ node: YAMLNode) -> [YAMLEntry]? {
    switch node.value {
    case .null where node.span.isEmpty: []
    case .mapping(let entries)
    where bytes.dropFirst(node.span.lowerBound).first != UInt8(ascii: "{"):
      entries
    default: nil
    }
  }

  func locate(_ path: [String]) -> Located {
    guard var level = entries(root), !path.isEmpty else { return .blocked }
    var parent: YAMLEntry?
    for (depth, name) in path.enumerated() {
      guard
        let entry = level.first(where: { $0.key.unicodeScalars.elementsEqual(name.unicodeScalars) })
      else { return .missing(depth: depth, parent: parent) }
      if depth + 1 == path.count { return .found(entry) }
      guard let inner = entries(entry.value) else { return .blocked }
      level = inner
      parent = entry
    }
    return .blocked
  }

  /// The value of the line at `path`, or nil when the file has none.
  func line(_ path: [String]) -> YAMLValue? {
    if case .found(let entry) = locate(path) { entry.value.value } else { nil }
  }

  /// Where the line holding `offset` starts.
  func lineStart(_ offset: Int) -> Int {
    bytes[..<offset].lastIndex(of: 0x0A).map { $0 + 1 } ?? 0
  }

  /// Where the line after the one holding `offset` starts, and whether that line ended; the end of
  /// the bytes when it did not.
  func nextLine(_ offset: Int) -> (Int, Bool) {
    bytes[offset...].firstIndex(of: 0x0A).map { ($0 + 1, true) } ?? (bytes.count, false)
  }

  /// Where the line on which an entry's value ends, or its key's when the value is empty, ends.
  func lineAfter(_ entry: YAMLEntry) -> Int {
    let span = entry.value.span
    return nextLine(span.isEmpty ? entry.keySpan.upperBound : span.upperBound - 1).0
  }

  /// Where the comment lines directly above the line starting at `start` begin.
  func commentsAbove(_ start: Int) -> Int {
    var at = start
    while at > 0 {
      let before = lineStart(at - 1)
      guard bytes[before..<at].first(where: { $0 != 0x20 && $0 != 0x09 }) == UInt8(ascii: "#")
      else { break }
      at = before
    }
    return at
  }

  /// Comment lines, or any lines, as bytes, each ended as the file ends its lines.
  func lines(_ lines: [String]) -> [UInt8] {
    lines.flatMap { Array($0.utf8) + eol }
  }

  /// The entry's value replaced by `value`: where it stands on its key's line, or, for a value on
  /// the lines below, from the key's colon on, keeping the key line's comment.
  func replace(_ entry: YAMLEntry, with value: String) -> [UInt8] {
    let span = entry.value.span
    if span.isEmpty { return Self.splice(bytes, span, Array((" " + value).utf8)) }
    let (keyLineEnd, _) = nextLine(entry.keySpan.upperBound)
    if span.lowerBound < keyLineEnd { return Self.splice(bytes, span, Array(value.utf8)) }
    let colon =
      bytes[entry.keySpan.upperBound...].firstIndex(of: UInt8(ascii: ":"))
      ?? entry.keySpan.upperBound
    let rest = trimmed(bytes[(colon + 1)..<keyLineEnd])
    let comment: [UInt8] = rest.first == UInt8(ascii: "#") ? [0x20, 0x20] + rest : []
    return Self.splice(bytes, (colon + 1)..<span.upperBound, Array((" " + value).utf8) + comment)
  }

  /// The entry's lines removed, with the comment lines directly above it from the first that is
  /// the first line of `block`, wrapped at the key's indentation.
  func remove(_ entry: YAMLEntry, block: [String]) -> [UInt8] {
    let start = lineStart(entry.keySpan.lowerBound)
    var from = start
    if let first = SettingsWriter.comment(block, indent: entry.keySpan.lowerBound - start).first {
      var at = commentsAbove(start)
      while at < start {
        let (next, _) = nextLine(at)
        var line = bytes[at..<next]
        while line.last == 0x0A || line.last == 0x0D { line = line.dropLast() }
        if line.elementsEqual(first.utf8) {
          from = at
          break
        }
        at = next
      }
    }
    return Self.splice(bytes, from..<lineAfter(entry), [])
  }

  /// `slice` without the spaces, tabs and line ends around it.
  private func trimmed(_ slice: ArraySlice<UInt8>) -> [UInt8] {
    let space: Set<UInt8> = [0x20, 0x09, 0x0D, 0x0A]
    return Array(
      slice.drop(while: space.contains).reversed().drop(while: space.contains).reversed())
  }

  static func splice(_ bytes: [UInt8], _ range: Range<Int>, _ text: [UInt8]) -> [UInt8] {
    Array(bytes[..<range.lowerBound]) + text + Array(bytes[range.upperBound...])
  }
}
