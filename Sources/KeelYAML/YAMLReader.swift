/// A profile: one option for each switch of the strict subset (`spec/yaml/README.md`, Switches;
/// the files in `spec/yaml/profiles/`). Every rule that is not a switch holds under every profile.
public struct YAMLProfile: Sendable, Hashable {
  /// Whether a construct a switch governs is read or refused.
  public enum Option: String, Sendable, Hashable {
    /// Read it.
    case accept
    /// Refuse it, with the kind the switch names.
    case refuse
  }

  /// What a byte-order mark at the document's start does.
  public enum ByteOrderMark: String, Sendable, Hashable {
    /// An `encoding` error spanning its three bytes.
    case refuse
    /// Ignored; the document starts after it and spans still count it.
    case skip
  }

  /// How tab indentation, number forms and digit-led scalars are reported.
  public enum ErrorKinds: String, Sendable, Hashable {
    /// As `syntax` and `ambiguous_scalar`.
    case merged
    /// As `tab_indent`, `number_form` and `must_quote`.
    case split
  }

  /// The `byte-order-mark` switch.
  public let byteOrderMark: ByteOrderMark
  /// The `null` switch: `null`, `~` and empty values.
  public let null: Option
  /// The `exponents` switch.
  public let exponents: Option
  /// The `plain-dates` switch.
  public let plainDates: Option
  /// The `flow-plain-colon` switch.
  public let flowPlainColon: Option
  /// The `multi-line-flow` switch.
  public let multiLineFlow: Option
  /// The `multi-line-scalars` switch.
  public let multiLineScalars: Option
  /// The `folded-scalars` switch.
  public let foldedScalars: Option
  /// The `keep-chomping` switch.
  public let keepChomping: Option
  /// The `error-kinds` switch.
  public let errorKinds: ErrorKinds

  /// A profile with every switch set.
  public init(
    byteOrderMark: ByteOrderMark, null: Option, exponents: Option, plainDates: Option,
    flowPlainColon: Option, multiLineFlow: Option, multiLineScalars: Option, foldedScalars: Option,
    keepChomping: Option, errorKinds: ErrorKinds
  ) {
    self.byteOrderMark = byteOrderMark
    self.null = null
    self.exponents = exponents
    self.plainDates = plainDates
    self.flowPlainColon = flowPlainColon
    self.multiLineFlow = multiLineFlow
    self.multiLineScalars = multiLineScalars
    self.foldedScalars = foldedScalars
    self.keepChomping = keepChomping
    self.errorKinds = errorKinds
  }
}

/// Reads one document of the strict YAML subset (`spec/yaml/README.md`) under a profile, with
/// collections nested at most `maxDepth` levels: each mapping and sequence is one level, and the
/// top-level collection is level 1.
public struct YAMLReader: Sendable {
  /// The switches the reader follows.
  public let profile: YAMLProfile
  /// The nesting limit. The reader recurses once per level up to it, so keep it to what a
  /// document of the kind needs.
  public let maxDepth: Int

  /// A reader for one kind of document.
  public init(profile: YAMLProfile, maxDepth: Int) {
    self.profile = profile
    self.maxDepth = maxDepth
  }

  /// Reads the document in `bytes[bounds]`, or all of `bytes` when `bounds` is nil; bounds past
  /// the bytes are clamped to them. Spans are offsets into `bytes`. An empty document, or one of
  /// comments and blank lines alone, is null spanning zero bytes at its start.
  /// Throws `YAMLError` with the first problem: an encoding problem before any other, then the
  /// first the reader meets reading forward.
  public func read(_ bytes: [UInt8], in bounds: Range<Int>? = nil) throws(YAMLError) -> YAMLNode {
    let range = (bounds ?? 0..<bytes.count).clamped(to: 0..<bytes.count)
    var start = range.lowerBound
    let marked = bytes[range].starts(with: [0xEF, 0xBB, 0xBF])
    if marked && profile.byteOrderMark == .refuse {
      throw YAMLError(kind: .encoding, span: start..<(start + 3))
    }
    if let bad = Self.encodingProblem(bytes, range) {
      throw YAMLError(kind: .encoding, span: bad..<(bad + 1))
    }
    if marked { start += 3 }
    var parser = Parser(
      bytes: bytes, start: start, end: range.upperBound, profile: profile, maxDepth: maxDepth)
    return try parser.document()
  }

  /// The offset of the first byte that is not UTF-8 (RFC 3629), a NUL or a CR not followed by LF.
  static func encodingProblem(_ bytes: [UInt8], _ range: Range<Int>) -> Int? {
    var index = range.lowerBound
    while index < range.upperBound {
      let lead = bytes[index]
      switch lead {
      case 0x00: return index
      case 0x0D:
        guard index + 1 < range.upperBound, bytes[index + 1] == 0x0A else { return index }
        index += 1
      case 0x01...0x7F: index += 1
      default:
        // The second byte's range depends on the lead, which keeps out overlong forms,
        // surrogates and scalars past U+10FFFF; every later byte is 80...BF.
        let (count, second): (Int, ClosedRange<UInt8>) =
          switch lead {
          case 0xC2...0xDF: (2, 0x80...0xBF)
          case 0xE0: (3, 0xA0...0xBF)
          case 0xED: (3, 0x80...0x9F)
          case 0xE1...0xEF: (3, 0x80...0xBF)
          case 0xF0: (4, 0x90...0xBF)
          case 0xF1...0xF3: (4, 0x80...0xBF)
          case 0xF4: (4, 0x80...0x8F)
          default: (0, 0x80...0xBF)
          }
        guard count > 0, index + count <= range.upperBound, second.contains(bytes[index + 1]),
          bytes[(index + 2)..<(index + count)].allSatisfy({ (0x80...0xBF).contains($0) })
        else { return index }
        index += count
      }
    }
    return nil
  }
}
