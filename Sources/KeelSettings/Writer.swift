import Foundation
import KeelYAML

/// One change to a line of a settings file (`spec/conventions/README.md`, Settings write-back).
public struct SettingsEdit: Sendable, Equatable {
  /// What the line is to become.
  public enum Change: Sendable, Equatable {
    /// The line holds this value.
    case set(SettingValue)
    /// The file holds no line for the path.
    case remove
  }

  /// The mapping keys from the top level to the line's key.
  public let path: [String]
  /// What the line is to become.
  public let change: Change
  /// The paragraphs of the comment block above a line the edit adds, or of the block it puts in
  /// place of `replaces`; for a removal, the block that goes with the line.
  public let block: [String]
  /// The paragraphs of the block the edit replaces above a line whose value it changes: an empty
  /// list adds `block` above the line, and nil leaves the comments above it as they are.
  public let replaces: [String]?

  /// An edit of the line at `path`.
  public init(path: [String], change: Change, block: [String] = [], replaces: [String]? = nil) {
    self.path = path
    self.change = change
    self.block = block
    self.replaces = replaces
  }
}

/// Why a settings file was left as it was.
public enum SettingsEditError: Error, Sendable, Equatable {
  /// The file does not read under the writer's profile.
  case unreadable(YAMLError)
  /// The path reaches something other than a block mapping before its last key.
  case blocked(path: [String])
  /// The edited file would not read, or would not hold the edit at this path.
  case misread(path: [String])
}

/// What a line held when a write of it failed, so that a later write makes it only while the line
/// still holds that (`spec/conventions/README.md`, Settings write-back, A failed write).
public struct SettingsHeld: Sendable {
  /// The line's path.
  public let path: [String]
  let line: YAMLValue?
}

/// Changes lines of a settings file and keeps every other byte, comments included
/// (`spec/conventions/README.md`, Settings write-back).
public struct SettingsWriter: Sendable {
  /// The reader the file is read with, under the consumer's profile.
  public let reader: YAMLReader
  /// The top-level keys in the order the file places them; a missing top-level key the order does
  /// not name goes at the end.
  public let order: [String]
  /// The pattern a text matches to be written plain, or nil for every text that reads back. A
  /// pattern that does not compile matches nothing, so every text is quoted.
  public let plain: String?

  /// A writer for files that `reader` reads.
  public init(reader: YAMLReader, order: [String] = [], plain: String? = nil) {
    self.reader = reader
    self.order = order
    self.plain = plain
  }

  /// `paragraphs` as comment lines at `indent` spaces, each starting `# ` and wrapped greedily so
  /// that no line passes 80 Unicode scalars unless one word does.
  public static func comment(_ paragraphs: [String], indent: Int) -> [String] {
    let prefix = String(repeating: " ", count: indent) + "# "
    var lines: [String] = []
    for paragraph in paragraphs {
      var line = prefix
      for word in paragraph.split(separator: " ", omittingEmptySubsequences: false) {
        let longer = line == prefix ? line + word : line + " " + word
        if longer.unicodeScalars.count > 80 && line != prefix {
          lines.append(line)
          line = prefix + word
        } else {
          line = longer
        }
      }
      lines.append(line)
    }
    return lines
  }

  /// The file `bytes` with every edit made in order, each to the bytes the one before left. Throws
  /// `unreadable` for a file that does not read, `blocked` for a path that cannot hold a line, and
  /// `misread` when the result would not read or not hold an edit.
  public func apply(_ edits: [SettingsEdit], to bytes: [UInt8]) throws(SettingsEditError)
    -> [UInt8]
  {
    var file = File(bytes: bytes, root: try read(bytes))
    for edit in edits {
      file.bytes = try edited(file, edit)
      do { file.root = try reader.read(file.bytes) } catch { throw .misread(path: edit.path) }
    }
    for edit in edits {
      let holds: Bool
      switch (file.locate(edit.path), edit.change) {
      case (.found(let entry), .set(let value)): holds = value.holds(entry.value.value)
      case (.found, .remove), (.blocked, _), (.missing, .set): holds = false
      case (.missing, .remove): holds = true
      }
      guard holds else { throw .misread(path: edit.path) }
    }
    return file.bytes
  }

  /// What the lines at `paths` hold in `bytes`, kept when a write of them fails. Throws
  /// `unreadable` for a file that does not read; hold the last file that did read instead.
  public func hold(_ paths: [[String]], in bytes: [UInt8]) throws(SettingsEditError)
    -> [SettingsHeld]
  {
    let file = File(bytes: bytes, root: try read(bytes))
    return paths.map { SettingsHeld(path: $0, line: file.line($0)) }
  }

  /// The paths of `held` whose line in `bytes` still holds what it held, in order: the lines a
  /// later write makes. Throws `unreadable` for a file that does not read.
  public func due(_ held: [SettingsHeld], in bytes: [UInt8]) throws(SettingsEditError)
    -> [[String]]
  {
    let file = File(bytes: bytes, root: try read(bytes))
    return held.filter { same(file.line($0.path), $0.line) }.map(\.path)
  }

  private func read(_ bytes: [UInt8]) throws(SettingsEditError) -> YAMLNode {
    do { return try reader.read(bytes) } catch { throw .unreadable(error) }
  }

  private func edited(_ file: File, _ edit: SettingsEdit) throws(SettingsEditError) -> [UInt8] {
    switch (file.locate(edit.path), edit.change) {
    case (.blocked, _): throw .blocked(path: edit.path)
    case (.found(let entry), .set(let value)):
      guard !value.holds(entry.value.value) else { return file.bytes }
      let start = file.lineStart(entry.keySpan.lowerBound)
      let replaced = file.replace(entry, with: text(value))
      guard let replaces = edit.replaces else { return replaced }
      let indent = entry.keySpan.lowerBound - start
      let old = file.lines(Self.comment(replaces, indent: indent))
      let from = start - old.count
      // The block stands only as whole lines: a line that merely ends with its bytes is the person's.
      guard replaced[..<start].reversed().starts(with: old.reversed()),
        from == 0 || replaced[from - 1] == 0x0A
      else { return replaced }
      let new = file.lines(Self.comment(edit.block, indent: indent))
      return File.splice(replaced, from..<start, new)
    case (.found(let entry), .remove): return file.remove(entry, block: edit.block)
    case (.missing, .remove): return file.bytes
    case (.missing(let depth, let parent), .set(let value)):
      return add(file, edit, depth: depth, parent: parent, value: text(value))
    }
  }

  /// The missing part of the path added under the deepest mapping the file holds on it.
  private func add(
    _ file: File, _ edit: SettingsEdit, depth: Int, parent: YAMLEntry?, value: String
  ) -> [UInt8] {
    let lines = { (indent: Int) -> [UInt8] in
      var text: [String] = []
      for (level, name) in edit.path[depth...].enumerated() {
        let pad = String(repeating: " ", count: indent + 2 * level)
        if level + depth + 1 < edit.path.count {
          text.append(pad + key(name) + ":")
        } else {
          text += Self.comment(edit.block, indent: indent + 2 * level)
          text.append(pad + key(name) + ": " + value)
        }
      }
      return file.lines(text)
    }
    let eol = file.eol
    guard let parent else {
      let top = file.entries(file.root) ?? []
      let own = order.firstIndex(of: edit.path[0])
      let place = { (entry: YAMLEntry) in order.firstIndex(of: entry.key) }
      if let own, let before = top.last(where: { place($0).map { $0 < own } ?? false }) {
        let at = file.lineAfter(before)
        let lead = at == 0 || file.bytes[..<at].last == 0x0A ? eol : eol + eol
        return File.splice(file.bytes, at..<at, lead + lines(0))
      }
      if let own, let after = top.first(where: { place($0).map { $0 > own } ?? false }) {
        let at = file.commentsAbove(file.lineStart(after.keySpan.lowerBound))
        return File.splice(file.bytes, at..<at, lines(0) + eol)
      }
      let ended = file.bytes.isEmpty || file.bytes.last == 0x0A
      let gap = top.isEmpty ? [] : eol
      return file.bytes + (ended ? [] : eol) + gap + lines(0)
    }
    let members = file.entries(parent.value) ?? []
    if let first = members.first, let last = members.last {
      let at = file.lineAfter(last)
      let lead = at > 0 && file.bytes[at - 1] != 0x0A ? eol : []
      return File.splice(
        file.bytes, at..<at,
        lead + lines(first.keySpan.lowerBound - file.lineStart(first.keySpan.lowerBound)))
    }
    let (at, ended) = file.nextLine(parent.keySpan.upperBound)
    let indent = parent.keySpan.lowerBound - file.lineStart(parent.keySpan.lowerBound) + 2
    return File.splice(file.bytes, at..<at, (ended ? [] : eol) + lines(indent))
  }

  /// A value as its line writes it.
  private func text(_ value: SettingValue) -> String {
    switch value {
    case .boolean(let flag): flag ? "true" : "false"
    case .integer(let number): String(number)
    case .number(let number): decimal(number)
    case .text(let text): scalar(text, inFlow: false)
    case .list(let items):
      "[" + items.map { scalar($0, inFlow: true) }.joined(separator: ", ") + "]"
    }
  }

  /// A text plain where the writer's pattern allows it and it reads back as itself, else quoted.
  private func scalar(_ text: String, inFlow: Bool) -> String {
    let plain =
      !text.isEmpty && !text.unicodeScalars.contains { $0.value < 0x20 || $0.value == 0x7F }
      && plain.map { found($0, in: text) } ?? true
    let document = inFlow ? "k: [\(text)]\n" : "k: \(text)\n"
    guard plain, case .mapping(let entries)? = try? reader.read(Array(document.utf8)).value,
      let node = entries.first?.value
    else { return Self.quoted(text) }
    let read: YAMLValue? =
      if inFlow, case .sequence(let items) = node.value, items.count == 1 { items[0].value } else {
        inFlow ? nil : node.value
      }
    return read.map { SettingValue.text(text).holds($0) } == true ? text : Self.quoted(text)
  }

  /// A mapping key plain where it reads back as itself, else quoted.
  private func key(_ name: String) -> String {
    guard !name.isEmpty, !name.contains(where: \.isNewline),
      case .mapping(let entries)? = try? reader.read(Array("\(name): 1\n".utf8)).value,
      entries.first?.key.unicodeScalars.elementsEqual(name.unicodeScalars) == true
    else { return Self.quoted(name) }
    return name
  }

  /// `text` in double quotes, escaped.
  static func quoted(_ text: String) -> String {
    var written = "\""
    for scalar in text.unicodeScalars {
      switch scalar {
      case "\"": written += "\\\""
      case "\\": written += "\\\\"
      case "\n": written += "\\n"
      case "\t": written += "\\t"
      case _ where scalar.value < 0x20 || scalar.value == 0x7F:
        written +=
          "\\u" + String(repeating: "0", count: 4 - String(scalar.value, radix: 16).count)
          + String(scalar.value, radix: 16)
      default: written.unicodeScalars.append(scalar)
      }
    }
    return written + "\""
  }

  /// A number in digits with a point and no exponent, the fewest that read back as it.
  func decimal(_ number: Double) -> String {
    let shortest = "\(number)"
    guard let mark = shortest.firstIndex(of: "e"), let exponent = Int(shortest[mark...].dropFirst())
    else { return shortest }
    let sign = number < 0 ? "-" : ""
    let mantissa = shortest[..<mark].drop { $0 == "-" }
    let whole = mantissa.prefix { $0 != "." }
    let digits = Array(whole + mantissa.drop { $0 != "." }.dropFirst())
    let point = whole.count + exponent
    if point <= 0 { return sign + "0." + String(repeating: "0", count: -point) + String(digits) }
    if point >= digits.count {
      return sign + String(digits) + String(repeating: "0", count: point - digits.count) + ".0"
    }
    return sign + String(digits[..<point]) + "." + String(digits[point...])
  }
}

/// Whether two YAML values are equal by kind, their spans aside.
func same(_ one: YAMLValue?, _ other: YAMLValue?) -> Bool {
  switch (one, other) {
  case (nil, nil): return true
  case (.sequence(let left)?, .sequence(let right)?):
    return left.count == right.count && zip(left, right).allSatisfy { same($0.value, $1.value) }
  case (.mapping(let left)?, .mapping(let right)?):
    return left.count == right.count
      && zip(left, right).allSatisfy {
        $0.key.unicodeScalars.elementsEqual($1.key.unicodeScalars)
          && same($0.value.value, $1.value.value)
      }
  case (.string(let left)?, .string(let right)?):
    return left.unicodeScalars.elementsEqual(right.unicodeScalars)
  case (let left?, let right?): return left == right
  default: return false
  }
}
