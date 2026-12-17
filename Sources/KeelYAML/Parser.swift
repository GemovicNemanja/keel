// The reader proper: a hand-written recursive descent over the document's lines, so every node
// keeps the byte span that wrote it and everything the subset leaves out is refused where it
// stands instead of being accepted silently. The bytes have passed the encoding check, so they are
// UTF-8, every CR is followed by LF, and every indicator the parser looks for is ASCII.

/// The ASCII bytes the grammar names.
enum Byte {
  static let tab = UInt8(ascii: "\t")
  static let space = UInt8(ascii: " ")
  static let colon = UInt8(ascii: ":")
  static let hash = UInt8(ascii: "#")
  static let dash = UInt8(ascii: "-")
  static let plus = UInt8(ascii: "+")
  static let comma = UInt8(ascii: ",")
  static let question = UInt8(ascii: "?")
  static let ampersand = UInt8(ascii: "&")
  static let star = UInt8(ascii: "*")
  static let bang = UInt8(ascii: "!")
  static let pipe = UInt8(ascii: "|")
  static let greater = UInt8(ascii: ">")
  static let quote = UInt8(ascii: "'")
  static let doubleQuote = UInt8(ascii: "\"")
  static let backslash = UInt8(ascii: "\\")
  static let openBracket = UInt8(ascii: "[")
  static let closeBracket = UInt8(ascii: "]")
  static let openBrace = UInt8(ascii: "{")
  static let closeBrace = UInt8(ascii: "}")
  static let at = UInt8(ascii: "@")
  static let backtick = UInt8(ascii: "`")
  static let percent = UInt8(ascii: "%")
  static let dot = UInt8(ascii: ".")
  static let lineFeed = UInt8(ascii: "\n")
}

/// A mapping key: its text and the bytes that wrote it.
struct Key {
  let text: String
  let span: Range<Int>
}

struct Parser {
  /// One line of the document: content bounds without the terminator, and the count of spaces
  /// that start it.
  struct Line {
    let start: Int
    let end: Int
    let indent: Int
  }

  let bytes: [UInt8]
  let start: Int
  let end: Int
  let profile: YAMLProfile
  let maxDepth: Int
  let lines: [Line]
  var pos: Int
  var depth = 0

  init(bytes: [UInt8], start: Int, end: Int, profile: YAMLProfile, maxDepth: Int) {
    var lines: [Line] = []
    var lineStart = start
    while lineStart < end {
      var lineEnd = lineStart
      while lineEnd < end && bytes[lineEnd] != Byte.lineFeed { lineEnd += 1 }
      let next = lineEnd < end ? lineEnd + 1 : end
      if lineEnd > lineStart && bytes[lineEnd - 1] == 0x0D { lineEnd -= 1 }
      var indent = 0
      while lineStart + indent < lineEnd && bytes[lineStart + indent] == Byte.space { indent += 1 }
      lines.append(Line(start: lineStart, end: lineEnd, indent: indent))
      lineStart = next
    }
    self.bytes = bytes
    self.start = start
    self.end = end
    self.profile = profile
    self.maxDepth = maxDepth
    self.lines = lines
    self.pos = start
  }

  // MARK: Errors

  func error(_ kind: YAMLErrorKind, _ span: Range<Int>) -> YAMLError {
    YAMLError(kind: kind, span: span)
  }

  /// Text that isn't valid YAML spans the whole document.
  func syntax() -> YAMLError { error(.syntax, start..<end) }

  func forbidden(_ span: Range<Int>) -> YAMLError { error(.forbiddenFeature, span) }

  /// A tab among the whitespace that starts a line holding a block node.
  func tabIndent(_ at: Int) -> YAMLError {
    profile.errorKinds == .split ? error(.tabIndent, at..<(at + 1)) : syntax()
  }

  /// An anchor, alias or tag: from its indicator to the next space or flow indicator.
  func token(_ from: Int) -> YAMLError {
    let stop = lineEnd(from)
    var to = from + 1
    while to < stop, let byte = byte(to), !Self.isSpace(byte), !Self.isFlowIndicator(byte) {
      to += 1
    }
    return forbidden(from..<to)
  }

  /// An empty node at `at`, or its refusal when the profile refuses null.
  func empty(_ at: Int) throws(YAMLError) -> YAMLNode {
    if profile.null == .refuse { throw error(.null, at..<at) }
    return YAMLNode(value: .null, span: at..<at)
  }

  // MARK: Bytes and lines

  func byte(_ at: Int) -> UInt8? { at >= start && at < end ? bytes[at] : nil }

  static func isSpace(_ byte: UInt8?) -> Bool { byte == Byte.space || byte == Byte.tab }

  static func isFlowIndicator(_ byte: UInt8?) -> Bool {
    switch byte {
    case Byte.comma, Byte.openBracket, Byte.closeBracket, Byte.openBrace, Byte.closeBrace: true
    default: false
    }
  }

  /// The index of the line holding `at`, or the line count at the document's end.
  func containing(_ at: Int) -> Int {
    guard at < end else { return lines.count }
    var low = 0
    var high = lines.count
    while low < high {
      let middle = (low + high) / 2
      if lines[middle].start <= at { low = middle + 1 } else { high = middle }
    }
    return max(low - 1, 0)
  }

  func line(_ index: Int) -> Line? { index < lines.count ? lines[index] : nil }

  func lineEnd(_ at: Int) -> Int { line(containing(at))?.end ?? end }

  func lineStart(_ at: Int) -> Int { line(containing(at))?.start ?? end }

  func nextLineStart(_ at: Int) -> Int { line(containing(at) + 1)?.start ?? end }

  func isBlank(_ line: Line) -> Bool { bytes[line.start..<line.end].allSatisfy(Self.isSpace) }

  func isComment(_ line: Line) -> Bool {
    bytes[line.start..<line.end].first { !Self.isSpace($0) } == Byte.hash
  }

  /// Refuses a directive or a document marker wherever the parser meets its line.
  func visit(_ line: Line) throws(YAMLError) {
    let content = bytes[line.start..<line.end]
    if content.first == Byte.percent { throw forbidden(line.start..<line.end) }
    let marker =
      content.starts(with: [Byte.dash, Byte.dash, Byte.dash])
      || content.starts(with: [Byte.dot, Byte.dot, Byte.dot])
    if marker && (content.count == 3 || Self.isSpace(bytes[line.start + 3])) {
      throw forbidden(line.start..<(line.start + 3))
    }
  }

  /// The first line from `index` that holds a node, skipping blank and comment lines.
  func nextContentLine(_ from: Int) throws(YAMLError) -> Int? {
    var index = from
    while let line = line(index) {
      try visit(line)
      if isBlank(line) || isComment(line) {
        index += 1
        continue
      }
      // Indentation is spaces only, so a block node can't start after a tab.
      if byte(line.start + line.indent) == Byte.tab { throw tabIndent(line.start + line.indent) }
      return index
    }
    return nil
  }

  /// Whether the indicator at `at` is followed by a space, a tab or the line's end.
  func indicator(_ at: Int) -> Bool { at + 1 >= lineEnd(at) || Self.isSpace(byte(at + 1)) }

  mutating func skipSpaces() {
    while Self.isSpace(byte(pos)) { pos += 1 }
  }

  /// After an inline node only spaces and a comment may follow on its line; moves to the next one.
  mutating func finishLine() throws(YAMLError) {
    let before = pos
    skipSpaces()
    if pos < lineEnd(pos) && !(byte(pos) == Byte.hash && pos > before) { throw syntax() }
    pos = nextLineStart(pos)
  }

  /// One more level of nesting for the collection whose first byte is at `at`.
  mutating func enter(_ at: Int) throws(YAMLError) {
    depth += 1
    if depth > maxDepth { throw error(.depthExceeded, at..<(at + 1)) }
  }

  // MARK: Document and block nodes

  mutating func document() throws(YAMLError) -> YAMLNode {
    guard let index = try nextContentLine(0) else {
      return YAMLNode(value: .null, span: start..<start)
    }
    pos = lines[index].start + lines[index].indent
    let node = try blockNode(minIndent: 0)
    if try nextContentLine(containing(pos)) != nil { throw syntax() }
    return node
  }

  /// The node at `pos`, the first content byte of a line or the byte after a `- `. Lines that
  /// continue or nest inside it are indented at least `minIndent`. Returns with `pos` at the start
  /// of the first line it didn't consume.
  mutating func blockNode(minIndent: Int) throws(YAMLError) -> YAMLNode {
    let first = pos
    let column = first - lineStart(first)
    guard let lead = byte(first) else { throw syntax() }
    switch lead {
    case Byte.ampersand, Byte.star, Byte.bang: throw token(first)
    case Byte.pipe, Byte.greater: return try blockScalar(minIndent: minIndent)
    case Byte.quote, Byte.doubleQuote:
      let scalar = try quoted(minIndent: minIndent)
      guard let colon = mappingColon(pos) else {
        try finishLine()
        return scalar
      }
      if containing(first) != containing(scalar.span.upperBound - 1) { throw syntax() }
      try enter(first)
      let key = try quotedKey(scalar)
      pos = colon
      return try blockMapping(first: key, indent: column)
    case Byte.openBracket, Byte.openBrace:
      let node = try flowNode(minIndent: minIndent)
      if mappingColon(pos) != nil { throw forbidden(node.span) }
      try finishLine()
      return node
    case Byte.dash where indicator(first): return try blockSequence(indent: column)
    case Byte.question where indicator(first): throw forbidden(first..<(first + 1))
    case Byte.colon where indicator(first):
      try enter(first)
      throw error(.ambiguousScalar, first..<first)
    case Byte.at, Byte.backtick, Byte.comma, Byte.closeBracket, Byte.closeBrace, Byte.percent,
      Byte.hash:
      throw syntax()
    default:
      let (valueEnd, stop) = scanPlainLine(first, flow: false)
      guard case .colon(let colon) = stop else {
        return try finishPlain(first, valueEnd, stop, minIndent: minIndent, flow: false)
      }
      try enter(first)
      let key = try plainKey(Array(bytes[first..<valueEnd]), first..<valueEnd, flow: false)
      pos = colon
      return try blockMapping(first: key, indent: column)
    }
  }

  /// The offset of a `:` mapping indicator after optional spaces from `at`, if there is one.
  func mappingColon(_ at: Int) -> Int? {
    var at = at
    while Self.isSpace(byte(at)) { at += 1 }
    return byte(at) == Byte.colon && at < lineEnd(at) && indicator(at) ? at : nil
  }

  /// A block mapping whose level is entered and whose first key ends at `pos`, its colon.
  mutating func blockMapping(first: Key, indent: Int) throws(YAMLError) -> YAMLNode {
    var entries: [YAMLEntry] = []
    var seen = Set<[UInt8]>()
    var key = first
    while true {
      if !seen.insert(Array(key.text.utf8)).inserted { throw error(.duplicateKey, key.span) }
      pos += 1
      let value = try mappingValue(indent: indent)
      entries.append(YAMLEntry(key: key.text, keySpan: key.span, value: value))
      guard let index = try nextContentLine(containing(pos)) else {
        pos = end
        break
      }
      let line = lines[index]
      if line.indent < indent {
        pos = line.start
        break
      }
      if line.indent > indent { throw syntax() }
      pos = line.start + indent
      key = try nextKey()
    }
    depth -= 1
    let last = entries.last?.value.span.upperBound ?? first.span.upperBound
    return YAMLNode(value: .mapping(entries), span: first.span.lowerBound..<last)
  }

  /// A later key of a block mapping at `pos`, leaving `pos` at its colon.
  mutating func nextKey() throws(YAMLError) -> Key {
    let first = pos
    guard let lead = byte(first) else { throw syntax() }
    switch lead {
    case Byte.ampersand, Byte.star, Byte.bang: throw token(first)
    case Byte.question where indicator(first): throw forbidden(first..<(first + 1))
    case Byte.colon where indicator(first): throw error(.ambiguousScalar, first..<first)
    case Byte.quote, Byte.doubleQuote:
      let scalar = try quoted(minIndent: .max)
      guard let colon = mappingColon(pos) else { throw syntax() }
      let key = try quotedKey(scalar)
      pos = colon
      return key
    case Byte.openBracket, Byte.openBrace:
      let node = try flowNode(minIndent: .max)
      throw mappingColon(pos) != nil ? forbidden(node.span) : syntax()
    case Byte.dash where indicator(first): throw syntax()
    case Byte.pipe, Byte.greater, Byte.at, Byte.backtick, Byte.comma, Byte.closeBracket,
      Byte.closeBrace, Byte.percent, Byte.hash:
      throw syntax()
    default:
      let (valueEnd, stop) = scanPlainLine(first, flow: false)
      guard case .colon(let colon) = stop else { throw syntax() }
      let key = try plainKey(Array(bytes[first..<valueEnd]), first..<valueEnd, flow: false)
      pos = colon
      return key
    }
  }

  /// A quoted scalar used as a key; a merge key is refused in any style.
  func quotedKey(_ scalar: YAMLNode) throws(YAMLError) -> Key {
    guard case .string(let text) = scalar.value else { throw syntax() }
    if text.unicodeScalars.elementsEqual("<<".unicodeScalars) { throw forbidden(scalar.span) }
    return Key(text: text, span: scalar.span)
  }

  /// The value after a block mapping entry's colon, at `pos`.
  mutating func mappingValue(indent: Int) throws(YAMLError) -> YAMLNode {
    let afterColon = pos
    skipSpaces()
    let first = pos
    guard first < lineEnd(first), let lead = byte(first), lead != Byte.hash else {
      return try indentedValue(afterColon: afterColon, indent: indent)
    }
    switch lead {
    case Byte.ampersand, Byte.star, Byte.bang: throw token(first)
    case Byte.pipe, Byte.greater: return try blockScalar(minIndent: indent + 1)
    case Byte.quote, Byte.doubleQuote:
      let scalar = try quoted(minIndent: indent + 1)
      try finishLine()
      return scalar
    case Byte.openBracket, Byte.openBrace:
      let node = try flowNode(minIndent: indent + 1)
      try finishLine()
      return node
    case Byte.question where indicator(first): throw forbidden(first..<(first + 1))
    case Byte.dash where indicator(first), Byte.colon where indicator(first): throw syntax()
    case Byte.at, Byte.backtick, Byte.comma, Byte.closeBracket, Byte.closeBrace, Byte.percent:
      throw syntax()
    default:
      let (valueEnd, stop) = scanPlainLine(first, flow: false)
      if case .colon = stop { throw syntax() }
      return try finishPlain(first, valueEnd, stop, minIndent: indent + 1, flow: false)
    }
  }

  /// A mapping value on the lines after its key: a node indented more than the key, a sequence
  /// at the key's indentation, or an empty node.
  mutating func indentedValue(afterColon: Int, indent: Int) throws(YAMLError) -> YAMLNode {
    pos = afterColon
    try finishLine()
    guard let index = try nextContentLine(containing(pos)) else {
      pos = end
      return try empty(afterColon)
    }
    let line = lines[index]
    let content = line.start + line.indent
    if line.indent > indent {
      pos = content
      return try blockNode(minIndent: indent + 1)
    }
    if line.indent == indent && byte(content) == Byte.dash && indicator(content) {
      pos = content
      return try blockSequence(indent: indent)
    }
    pos = line.start
    return try empty(afterColon)
  }

  mutating func blockSequence(indent: Int) throws(YAMLError) -> YAMLNode {
    let first = pos
    try enter(first)
    var items: [YAMLNode] = []
    while true {
      let afterDash = pos + 1
      pos = afterDash
      skipSpaces()
      if pos < lineEnd(pos) && byte(pos) != Byte.hash {
        items.append(try blockNode(minIndent: indent + 1))
      } else {
        pos = afterDash
        try finishLine()
        let next = try nextContentLine(containing(pos)).map { lines[$0] }
        if let next, next.indent > indent {
          pos = next.start + next.indent
          items.append(try blockNode(minIndent: indent + 1))
        } else {
          pos = next?.start ?? end
          items.append(try empty(afterDash))
        }
      }
      guard let index = try nextContentLine(containing(pos)) else {
        pos = end
        break
      }
      let line = lines[index]
      if line.indent < indent {
        pos = line.start
        break
      }
      if line.indent > indent { throw syntax() }
      let content = line.start + indent
      guard byte(content) == Byte.dash && indicator(content) else {
        pos = line.start
        break
      }
      pos = content
    }
    depth -= 1
    return YAMLNode(value: .sequence(items), span: first..<(items.last?.span.upperBound ?? first))
  }
}
