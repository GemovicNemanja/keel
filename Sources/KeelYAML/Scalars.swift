// Plain, quoted and block scalars, and how a plain scalar resolves (spec/yaml/README.md, Plain
// scalars).

/// What stopped a plain scalar on its line.
enum Stop {
  /// The line ended.
  case lineEnd
  /// A comment began, so the scalar can't continue on later lines.
  case comment
  /// A `:` mapping indicator at this offset.
  case colon(Int)
  /// A flow indicator at this offset: `,`, `]` and `}` end the scalar; `[` and `{` are invalid.
  case flow(Int)
}

/// A plain scalar's reading: a value, or the kind it is refused with.
enum Resolution {
  case value(YAMLValue)
  case refused(YAMLErrorKind)
}

enum Chomp {
  case strip
  case clip
  case keep
}

extension Parser {
  // MARK: Plain scalars

  /// A plain scalar on one line from `from`: the end of its value without trailing spaces, and
  /// what stopped it.
  func scanPlainLine(_ from: Int, flow: Bool) -> (Int, Stop) {
    let stop = lineEnd(from)
    var at = from
    var valueEnd = from
    while at < stop {
      let current = bytes[at]
      if current == Byte.colon {
        let next = byte(at + 1)
        if at + 1 >= stop || Self.isSpace(next)
          || (flow && Self.isFlowIndicator(next) && next != Byte.openBracket
            && next != Byte.openBrace)
        {
          return (valueEnd, .colon(at))
        }
      } else if current == Byte.hash && at > from && Self.isSpace(bytes[at - 1]) {
        return (valueEnd, .comment)
      } else if flow && Self.isFlowIndicator(current) {
        return (valueEnd, .flow(at))
      }
      at += 1
      if !Self.isSpace(current) { valueEnd = at }
    }
    return (valueEnd, .lineEnd)
  }

  /// Completes a plain scalar whose first line runs from `first` to `valueEnd`, folding later
  /// lines indented at least `minIndent`. Returns with `pos` at the next line in block context,
  /// or after the value in flow context.
  mutating func finishPlain(
    _ first: Int, _ valueEnd: Int, _ stop: Stop, minIndent: Int, flow: Bool, key: Bool = false
  ) throws(YAMLError) -> YAMLNode {
    var text = Array(bytes[first..<valueEnd])
    var last = valueEnd
    var index = containing(first) + 1
    var stopped = false
    if case .lineEnd = stop {} else { stopped = true }
    var empties = 0
    var continued = false
    while !stopped, let line = line(index) {
      try visit(line)
      if isBlank(line) {
        empties += 1
        index += 1
        continue
      }
      if line.indent < minIndent || isComment(line) { break }
      var from = line.start + line.indent
      while Self.isSpace(byte(from)) { from += 1 }
      if flow, let lead = byte(from), Self.isFlowIndicator(lead), lead != Byte.openBracket,
        lead != Byte.openBrace
      {
        break
      }
      let (lineValueEnd, lineStop) = scanPlainLine(from, flow: flow)
      switch lineStop {
      case .colon: throw syntax()
      case .flow(let at) where bytes[at] == Byte.openBracket || bytes[at] == Byte.openBrace:
        throw syntax()
      case .comment, .flow: stopped = true
      case .lineEnd: break
      }
      text += empties == 0 ? [Byte.space] : Array(repeating: Byte.lineFeed, count: empties)
      text += bytes[from..<lineValueEnd]
      empties = 0
      continued = true
      last = lineValueEnd
      index += 1
    }
    let span = first..<last
    if continued && profile.multiLineScalars == .refuse { throw error(.multiline, span) }
    pos = flow ? last : nextLineStart(last)
    if key {
      return YAMLNode(value: .string(try plainKey(text, span, flow: flow).text), span: span)
    }
    if flow && profile.flowPlainColon == .refuse && text.contains(Byte.colon) {
      throw error(.ambiguousScalar, span)
    }
    switch resolve(text) {
    case .value(let value): return YAMLNode(value: value, span: span)
    case .refused(let kind): throw error(kind, span)
    }
  }

  /// A plain key: a merge key is forbidden, and a key that the table refuses or that reads as
  /// anything but a string is ambiguous, whatever the table would report for it as a value.
  func plainKey(_ text: [UInt8], _ span: Range<Int>, flow: Bool) throws(YAMLError) -> Key {
    if text == [UInt8(ascii: "<"), UInt8(ascii: "<")] { throw forbidden(span) }
    let colonRefused = flow && profile.flowPlainColon == .refuse && text.contains(Byte.colon)
    guard !colonRefused, case .value(.string(let string)) = resolve(text) else {
      throw error(.ambiguousScalar, span)
    }
    return Key(text: string, span: span)
  }

  /// The first row of the plain scalar table that `text`, already folded, matches.
  func resolve(_ text: [UInt8]) -> Resolution {
    let string = String(decoding: text, as: UTF8.self)
    if text.elementsEqual("true".utf8) { return .value(.bool(true)) }
    if text.elementsEqual("false".utf8) { return .value(.bool(false)) }
    if text.elementsEqual("null".utf8) {
      return profile.null == .accept ? .value(.null) : .refused(.null)
    }
    if Number.isInteger(text) {
      guard let value = Int(string), value >= -Number.largest, value <= Number.largest else {
        return .refused(.numberOutOfRange)
      }
      return .value(.integer(value))
    }
    if Number.isDecimal(text, exponents: profile.exponents == .accept) {
      guard let value = Double(string), value.isFinite else { return .refused(.numberOutOfRange) }
      return .value(.number(value))
    }
    let lower = Number.lowercased(text)
    if Number.words.contains(lower) { return .refused(.ambiguousScalar) }
    if text == [UInt8(ascii: "~")] {
      return .refused(profile.null == .refuse ? .null : .ambiguousScalar)
    }
    if profile.plainDates == .accept && Number.isDate(text) { return .value(.string(string)) }
    if Number.isDigitLed(lower) {
      guard profile.errorKinds == .split else { return .refused(.ambiguousScalar) }
      return .refused(Number.isNumberLike(text) ? .numberForm : .mustQuote)
    }
    return .value(.string(string))
  }

  // MARK: Quoted scalars

  /// A single- or double-quoted scalar at `pos`, which may continue on lines indented at least
  /// `minIndent`. Returns with `pos` after the closing quote.
  mutating func quoted(minIndent: Int) throws(YAMLError) -> YAMLNode {
    let first = pos
    let quote = bytes[first]
    let double = quote == Byte.doubleQuote
    var at = first + 1
    var text: [UInt8] = []
    // Folding trims trailing white space, but never what an escape wrote.
    var kept = 0
    var refusedEscape = false
    var escapedBreak = false
    var continued = false
    while true {
      let stop = lineEnd(at)
      if at >= stop {
        guard at < end else { throw syntax() }
        if !escapedBreak {
          while text.count > kept, Self.isSpace(text.last) { text.removeLast() }
        }
        var index = containing(at) + 1
        var empties = 0
        while true {
          guard let line = line(index) else { throw syntax() }
          try visit(line)
          if !isBlank(line) {
            if line.indent < minIndent { throw syntax() }
            at = line.start
            break
          }
          empties += 1
          index += 1
        }
        if empties > 0 {
          text += Array(repeating: Byte.lineFeed, count: empties)
        } else if !escapedBreak {
          text.append(Byte.space)
        }
        escapedBreak = false
        continued = true
        while Self.isSpace(byte(at)) { at += 1 }
        continue
      }
      let current = bytes[at]
      if current == quote {
        if !double && byte(at + 1) == Byte.quote {
          text.append(quote)
          at += 2
          continue
        }
        at += 1
        break
      }
      if double && current == Byte.backslash {
        if at + 1 >= stop {
          escapedBreak = true
          at += 1
          continue
        }
        let (scalar, length) = try escape(at, lineEnd: stop)
        if let scalar { UTF8.encode(scalar) { text.append($0) } } else { refusedEscape = true }
        at += length
        kept = text.count
        continue
      }
      text.append(current)
      at += 1
    }
    let span = first..<at
    if refusedEscape { throw forbidden(span) }
    if continued && profile.multiLineScalars == .refuse { throw error(.multiline, span) }
    pos = at
    return YAMLNode(value: .string(String(decoding: text, as: UTF8.self)), span: span)
  }

  /// The scalar the double-quoted escape at `at` writes, nil for U+0000 or a surrogate, which the
  /// subset forbids, and the escape's length in bytes.
  func escape(_ at: Int, lineEnd: Int) throws(YAMLError) -> (Unicode.Scalar?, Int) {
    guard let code = byte(at + 1) else { throw syntax() }
    let digits: Int
    switch code {
    case UInt8(ascii: "0"): return (nil, 2)
    case UInt8(ascii: "x"): digits = 2
    case UInt8(ascii: "u"): digits = 4
    case UInt8(ascii: "U"): digits = 8
    default:
      guard let value = Self.escapes[code], let scalar = Unicode.Scalar(value) else {
        throw syntax()
      }
      return (scalar, 2)
    }
    let hex = (at + 2)..<(at + 2 + digits)
    guard hex.upperBound <= lineEnd, bytes[hex].allSatisfy(Number.isHex),
      let value = UInt32(String(decoding: bytes[hex], as: UTF8.self), radix: 16), value <= 0x10_FFFF
    else { throw syntax() }
    return (value == 0 ? nil : Unicode.Scalar(value), 2 + digits)
  }

  static let escapes: [UInt8: UInt32] = [
    UInt8(ascii: "a"): 0x07, UInt8(ascii: "b"): 0x08, UInt8(ascii: "t"): 0x09, Byte.tab: 0x09,
    UInt8(ascii: "n"): 0x0A, UInt8(ascii: "v"): 0x0B, UInt8(ascii: "f"): 0x0C,
    UInt8(ascii: "r"): 0x0D, UInt8(ascii: "e"): 0x1B, Byte.space: 0x20, Byte.doubleQuote: 0x22,
    UInt8(ascii: "/"): 0x2F, Byte.backslash: 0x5C, UInt8(ascii: "N"): 0x85,
    UInt8(ascii: "_"): 0xA0, UInt8(ascii: "L"): 0x2028, UInt8(ascii: "P"): 0x2029,
  ]

  // MARK: Block scalars

  /// A literal or folded block scalar whose header is at `pos`, with content lines indented at
  /// least `minIndent`. Returns with `pos` at the line after its last content line.
  mutating func blockScalar(minIndent: Int) throws(YAMLError) -> YAMLNode {
    let header = pos
    let literal = bytes[header] == Byte.pipe
    var at = header + 1
    var chomp = Chomp.clip
    var chompSeen = false
    var indentation = false
    while let current = byte(at) {
      if !chompSeen && (current == Byte.dash || current == Byte.plus) {
        chomp = current == Byte.dash ? .strip : .keep
        chompSeen = true
      } else if !indentation && (UInt8(ascii: "1")...UInt8(ascii: "9")).contains(current) {
        indentation = true
      } else {
        break
      }
      at += 1
    }
    let headerSpan = header..<at
    if indentation { throw forbidden(headerSpan) }
    if !literal && profile.foldedScalars == .refuse { throw error(.multiline, headerSpan) }
    if chomp == .keep && profile.keepChomping == .refuse { throw forbidden(headerSpan) }
    pos = at
    try finishLine()

    // The first line that isn't blank sets the content's indentation; blank lines before it may
    // not be indented more.
    var index = containing(pos)
    var leading = 0
    var indent: Int?
    while let line = line(index + leading) {
      try visit(line)
      if !isBlank(line) {
        if line.indent >= minIndent { indent = line.indent }
        break
      }
      leading += 1
    }
    var content: [[UInt8]] = []
    var pending = leading
    var lastEnd: Int?
    if let indent {
      for _ in 0..<leading {
        if lines[index].indent > indent { throw syntax() }
        content.append([])
        index += 1
      }
      pending = 0
      while let line = line(index) {
        try visit(line)
        // A line of white space alone is empty when it stops at the indentation or a tab falls
        // short of it; any space or tab past the indentation is content, as YAML 1.2.2 reads it.
        let empty = isBlank(line) && (line.indent < indent || line.end - line.start == indent)
        if empty {
          pending += 1
        } else {
          if line.indent < indent { break }
          content += Array(repeating: [], count: pending)
          pending = 0
          content.append(Array(bytes[(line.start + indent)..<line.end]))
          lastEnd = line.end
        }
        index += 1
      }
    }
    let value = Self.blockValue(content, trailing: pending, literal: literal, chomp: chomp)
    if let lastEnd { pos = nextLineStart(lastEnd) }
    return YAMLNode(value: .string(value), span: header..<(lastEnd ?? at))
  }

  /// Joins block scalar lines, folding them unless the scalar is literal, and applies the
  /// chomping indicator to the `trailing` empty lines after the last content line.
  static func blockValue(_ lines: [[UInt8]], trailing: Int, literal: Bool, chomp: Chomp) -> String {
    var out: [UInt8] = []
    if literal {
      out = Array(lines.joined(separator: [Byte.lineFeed]))
    } else {
      // Folding joins two lines of text with a space; an empty line, or a line that starts with
      // white space, keeps its line breaks.
      let isText = { (line: [UInt8]) in !line.isEmpty && !isSpace(line.first) }
      var index = 0
      while index < lines.count {
        if index > 0 {
          var empties = 0
          while index < lines.count && lines[index].isEmpty {
            empties += 1
            index += 1
          }
          guard index < lines.count else { break }
          let joined = isText(lines[index - empties - 1]) && isText(lines[index])
          if joined && empties == 0 {
            out.append(Byte.space)
          } else {
            out += Array(repeating: Byte.lineFeed, count: joined ? empties : empties + 1)
          }
        }
        out += lines[index]
        index += 1
      }
    }
    switch chomp {
    case .strip: break
    case .clip: if !lines.isEmpty { out.append(Byte.lineFeed) }
    case .keep: out += Array(repeating: Byte.lineFeed, count: trailing + (lines.isEmpty ? 0 : 1))
    }
    return String(decoding: out, as: UTF8.self)
  }
}

/// The number shapes of the plain scalar table, matched on bytes.
enum Number {
  /// JSON's largest safe integer, so every integer survives a double.
  static let largest = 9_007_199_254_740_991

  static let words = ["y", "yes", "n", "no", "on", "off", "true", "false", "null"].map {
    Array($0.utf8)
  }

  static func isDigit(_ byte: UInt8) -> Bool { (0x30...0x39).contains(byte) }

  static func isHex(_ byte: UInt8) -> Bool {
    isDigit(byte) || (0x41...0x46).contains(byte) || (0x61...0x66).contains(byte)
  }

  static func lowercased(_ text: [UInt8]) -> [UInt8] {
    text.map { (0x41...0x5A).contains($0) ? $0 + 0x20 : $0 }
  }

  /// The offset after the run of bytes matching `test` from `from`.
  static func run(_ text: [UInt8], _ from: Int, _ test: (UInt8) -> Bool) -> Int {
    var at = from
    while at < text.count && test(text[at]) { at += 1 }
    return at
  }

  /// The offset after `0|[1-9][0-9]*` from `from`, or nil.
  static func whole(_ text: [UInt8], _ from: Int) -> Int? {
    guard from < text.count, isDigit(text[from]) else { return nil }
    return text[from] == 0x30 ? from + 1 : run(text, from, isDigit)
  }

  /// The offset after an exponent `[eE][-+]?[0-9]+` from `from`, or nil.
  static func exponent(_ text: [UInt8], _ from: Int) -> Int? {
    guard from < text.count, text[from] == UInt8(ascii: "e") || text[from] == UInt8(ascii: "E")
    else { return nil }
    var at = from + 1
    if at < text.count && (text[at] == Byte.dash || text[at] == Byte.plus) { at += 1 }
    let after = run(text, at, isDigit)
    return after > at ? after : nil
  }

  static func signed(_ text: [UInt8], plus: Bool) -> Int {
    guard let first = text.first else { return 0 }
    return first == Byte.dash || (plus && first == Byte.plus) ? 1 : 0
  }

  /// Row 4: `-?(0|[1-9][0-9]*)`.
  static func isInteger(_ text: [UInt8]) -> Bool {
    whole(text, signed(text, plus: false)) == text.count
  }

  /// Row 5: `-?(0|[1-9][0-9]*)\.[0-9]+`, and with exponents an optional fraction then an exponent.
  static func isDecimal(_ text: [UInt8], exponents: Bool) -> Bool {
    guard var at = whole(text, signed(text, plus: false)) else { return false }
    var fraction = false
    if at < text.count && text[at] == Byte.dot {
      let after = run(text, at + 1, isDigit)
      guard after > at + 1 else { return false }
      at = after
      fraction = true
    }
    if exponents, let after = exponent(text, at) { return after == text.count }
    return fraction && at == text.count
  }

  /// Row 9: an optional sign, then a digit or a point and a digit; or `.inf` or `.nan`, signed or
  /// not. `lower` is the scalar in ASCII lowercase.
  static func isDigitLed(_ lower: [UInt8]) -> Bool {
    let at = signed(lower, plus: true)
    let rest = lower[at...]
    if let first = rest.first, isDigit(first) { return true }
    if rest.count > 1 && rest.first == Byte.dot && isDigit(rest[at + 1]) { return true }
    return rest.elementsEqual(".inf".utf8) || rest.elementsEqual(".nan".utf8)
  }

  /// The number-like expression of the plain scalar table.
  static func isNumberLike(_ text: [UInt8]) -> Bool {
    let at = signed(text, plus: true)
    let rest = Array(text[at...])
    let lower = lowercased(rest)
    if lower.elementsEqual(".inf".utf8) || lower.elementsEqual(".nan".utf8) { return true }
    if rest.count > 2 && rest[0] == 0x30 && rest[1] == UInt8(ascii: "x") {
      return rest[2...].allSatisfy(isHex)
    }
    if rest.count > 2 && rest[0] == 0x30 && rest[1] == UInt8(ascii: "o") {
      return rest[2...].allSatisfy { (0x30...0x37).contains($0) }
    }
    var end = run(rest, 0, isDigit)
    if end > 0 {
      if end < rest.count && rest[end] == Byte.dot { end = run(rest, end + 1, isDigit) }
    } else {
      guard rest.first == Byte.dot else { return false }
      end = run(rest, 1, isDigit)
      guard end > 1 else { return false }
    }
    return (exponent(rest, end) ?? end) == rest.count
  }

  /// A plain date, `[0-9]{4}-[0-9]{2}-[0-9]{2}`, alone or followed by an RFC 3339 time.
  static func isDate(_ text: [UInt8]) -> Bool {
    func digits(_ range: Range<Int>) -> Bool {
      range.upperBound <= text.count && text[range].allSatisfy(isDigit)
    }
    func byte(_ at: Int, _ allowed: String) -> Bool {
      at < text.count && allowed.utf8.contains(text[at])
    }
    guard digits(0..<4), byte(4, "-"), digits(5..<7), byte(7, "-"), digits(8..<10) else {
      return false
    }
    if text.count == 10 { return true }
    guard byte(10, "Tt"), digits(11..<13), byte(13, ":"), digits(14..<16), byte(16, ":"),
      digits(17..<19)
    else { return false }
    var at = 19
    if byte(at, ".") {
      let after = run(text, at + 1, isDigit)
      guard after > at + 1 else { return false }
      at = after
    }
    if byte(at, "Zz") { return at + 1 == text.count }
    return byte(at, "+-") && digits((at + 1)..<(at + 3)) && byte(at + 3, ":")
      && digits((at + 4)..<(at + 6)) && at + 6 == text.count
  }
}
