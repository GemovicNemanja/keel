// Flow collections: `[...]` and `{...}`, nested, with `k: v` pairs inside sequences.

extension Parser {
  /// Whether the `-` or `:` at `at` is an indicator inside a flow collection: followed by a space,
  /// a tab, a flow indicator or the line's end.
  func flowIndicator(_ at: Int) -> Bool {
    indicator(at) || Self.isFlowIndicator(byte(at + 1))
  }

  /// Skips spaces, comments and line breaks inside a flow collection, refusing a continuation
  /// line indented less than `minIndent`.
  mutating func skipFlowSpace(minIndent: Int) throws(YAMLError) {
    while true {
      skipSpaces()
      let comment = byte(pos) == Byte.hash && (pos == lineStart(pos) || Self.isSpace(byte(pos - 1)))
      if pos < lineEnd(pos) && !comment { return }
      guard pos < end, let line = line(containing(pos) + 1) else {
        pos = end
        return
      }
      try visit(line)
      if !isBlank(line) && !isComment(line) && line.indent < minIndent { throw syntax() }
      pos = line.start + line.indent
    }
  }

  mutating func flowNode(minIndent: Int) throws(YAMLError) -> YAMLNode {
    switch byte(pos) {
    case Byte.openBracket: return try flowSequence(minIndent: minIndent)
    case Byte.openBrace: return try flowMapping(minIndent: minIndent)
    default: throw syntax()
    }
  }

  /// A node inside a flow collection at `pos`, returning with `pos` after its last byte. A plain
  /// scalar followed by a `:` indicator, or any plain scalar when `key` is set, reads as a key.
  mutating func flowValue(minIndent: Int, key: Bool) throws(YAMLError) -> YAMLNode {
    let first = pos
    guard let lead = byte(first) else { throw syntax() }
    switch lead {
    case Byte.ampersand, Byte.star, Byte.bang: throw token(first)
    case Byte.question where indicator(first): throw forbidden(first..<(first + 1))
    case Byte.openBracket, Byte.openBrace: return try flowNode(minIndent: minIndent)
    case Byte.quote, Byte.doubleQuote: return try quoted(minIndent: minIndent)
    case Byte.pipe, Byte.greater, Byte.at, Byte.backtick, Byte.percent, Byte.hash, Byte.comma,
      Byte.closeBracket, Byte.closeBrace:
      throw syntax()
    case Byte.dash where flowIndicator(first), Byte.colon where flowIndicator(first):
      throw syntax()
    default:
      let (valueEnd, stop) = scanPlainLine(first, flow: true)
      switch stop {
      case .flow(let at) where bytes[at] == Byte.openBracket || bytes[at] == Byte.openBrace:
        throw syntax()
      case .colon(let colon):
        let key = try plainKey(Array(bytes[first..<valueEnd]), first..<valueEnd, flow: true)
        pos = colon
        return YAMLNode(value: .string(key.text), span: key.span)
      default:
        return try finishPlain(first, valueEnd, stop, minIndent: minIndent, flow: true, key: key)
      }
    }
  }

  /// Refuses an empty key at `pos`, the start of a flow entry, once its level is judged.
  mutating func refuseEmptyKey(pair: Bool) throws(YAMLError) {
    guard byte(pos) == Byte.colon && flowIndicator(pos) else { return }
    if pair { try enter(pos) }
    throw error(.ambiguousScalar, pos..<pos)
  }

  /// A flow collection whose closing byte is just before `pos`, refused when it spans lines and
  /// the profile refuses that.
  func closed(_ open: Int, _ value: YAMLValue) throws(YAMLError) -> YAMLNode {
    let span = open..<pos
    if profile.multiLineFlow == .refuse && containing(open) != containing(pos - 1) {
      throw error(.multiline, span)
    }
    return YAMLNode(value: value, span: span)
  }

  mutating func flowSequence(minIndent: Int) throws(YAMLError) -> YAMLNode {
    let open = pos
    try enter(open)
    pos += 1
    var items: [YAMLNode] = []
    while true {
      try skipFlowSpace(minIndent: minIndent)
      guard let lead = byte(pos), lead != Byte.comma else { throw syntax() }
      if lead == Byte.closeBracket { break }
      try refuseEmptyKey(pair: true)
      let item = try flowValue(minIndent: minIndent, key: false)
      items.append(try flowPair(item, minIndent: minIndent))
      try skipFlowSpace(minIndent: minIndent)
      if byte(pos) == Byte.closeBracket { break }
      guard byte(pos) == Byte.comma else { throw syntax() }
      pos += 1
    }
    pos += 1
    depth -= 1
    return try closed(open, .sequence(items))
  }

  /// Inside a flow sequence, `key: value` is a mapping of one entry.
  mutating func flowPair(_ node: YAMLNode, minIndent: Int) throws(YAMLError) -> YAMLNode {
    guard let colon = flowColon(pos, after: node) else { return node }
    let key = try flowKey(node)
    try enter(node.span.lowerBound)
    pos = colon + 1
    let value = try flowPairValue(colon, minIndent: minIndent)
    depth -= 1
    let entry = YAMLEntry(key: key.text, keySpan: key.span, value: value)
    return YAMLNode(value: .mapping([entry]), span: node.span.lowerBound..<value.span.upperBound)
  }

  /// A `:` after a flow key. After a plain key it needs a following space, line end or flow
  /// indicator; after a quoted key or a collection, as in JSON, anything may follow.
  func flowColon(_ at: Int, after node: YAMLNode) -> Int? {
    var at = at
    while Self.isSpace(byte(at)) { at += 1 }
    guard byte(at) == Byte.colon && at < lineEnd(at) else { return nil }
    switch byte(node.span.lowerBound) {
    case Byte.quote, Byte.doubleQuote, Byte.openBracket, Byte.openBrace: return at
    default: return flowIndicator(at) ? at : nil
    }
  }

  func flowKey(_ node: YAMLNode) throws(YAMLError) -> Key {
    switch node.value {
    case .string(let text):
      if text.unicodeScalars.elementsEqual("<<".unicodeScalars) { throw forbidden(node.span) }
      return Key(text: text, span: node.span)
    case .sequence, .mapping: throw forbidden(node.span)
    default: throw error(.ambiguousScalar, node.span)
    }
  }

  /// The value after a flow entry's colon at `colon`, or an empty node when none follows.
  mutating func flowPairValue(_ colon: Int, minIndent: Int) throws(YAMLError) -> YAMLNode {
    try skipFlowSpace(minIndent: minIndent)
    switch byte(pos) {
    case nil: throw syntax()
    case Byte.comma, Byte.closeBracket, Byte.closeBrace: return try empty(colon + 1)
    default:
      let value = try flowValue(minIndent: minIndent, key: false)
      if flowColon(pos, after: value) != nil { throw syntax() }
      return value
    }
  }

  mutating func flowMapping(minIndent: Int) throws(YAMLError) -> YAMLNode {
    let open = pos
    try enter(open)
    pos += 1
    var entries: [YAMLEntry] = []
    var seen = Set<[UInt8]>()
    while true {
      try skipFlowSpace(minIndent: minIndent)
      guard let lead = byte(pos), lead != Byte.comma else { throw syntax() }
      if lead == Byte.closeBrace { break }
      try refuseEmptyKey(pair: false)
      let keyNode = try flowValue(minIndent: minIndent, key: true)
      let key = try flowKey(keyNode)
      if !seen.insert(Array(key.text.utf8)).inserted { throw error(.duplicateKey, key.span) }
      let value: YAMLNode
      if let colon = flowColon(pos, after: keyNode) {
        pos = colon + 1
        value = try flowPairValue(colon, minIndent: minIndent)
      } else {
        try skipFlowSpace(minIndent: minIndent)
        guard byte(pos) == Byte.comma || byte(pos) == Byte.closeBrace else { throw syntax() }
        value = try empty(keyNode.span.upperBound)
      }
      entries.append(YAMLEntry(key: key.text, keySpan: key.span, value: value))
      try skipFlowSpace(minIndent: minIndent)
      if byte(pos) == Byte.closeBrace { break }
      guard byte(pos) == Byte.comma else { throw syntax() }
      pos += 1
    }
    pos += 1
    depth -= 1
    return try closed(open, .mapping(entries))
  }
}
