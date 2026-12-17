import Testing

@testable import KeelYAML

// What the corpus can't state: slices of a larger file, the encoding check's edges, escapes and
// folding details, and limits at the extremes.
@Suite struct ReaderTests {
  static let lenient = "multi-line-with-null"
  static let strict = "one-line-with-dates"

  static func reader(_ profile: String, maxDepth: Int = 8) throws -> YAMLReader {
    YAMLReader(profile: try Profiles.named(profile), maxDepth: maxDepth)
  }

  static func outcome(_ text: String, _ profile: String = lenient) throws -> Result<
    YAMLNode, YAMLError
  > {
    read(Array(text.utf8), try reader(profile))
  }

  static func failure(_ text: String, _ profile: String = lenient) throws -> YAMLError? {
    guard case .failure(let error) = try outcome(text, profile) else { return nil }
    return error
  }

  /// The value of a one-entry mapping's entry, or nil.
  static func entry(_ text: String, _ profile: String = lenient) throws -> YAMLValue? {
    guard case .success(let node) = try outcome(text, profile),
      case .mapping(let entries) = node.value, entries.count == 1
    else { return nil }
    return entries[0].value.value
  }

  static func string(_ text: String, _ profile: String = lenient) throws -> String? {
    guard case .string(let string) = try entry(text, profile) else { return nil }
    return string
  }

  @Test func aSliceKeepsOffsetsIntoTheWholeFile() throws {
    let file = Array("---\na: 1\n---\nbody\n".utf8)
    let node = try Self.reader(Self.strict).read(file, in: 4..<9)
    guard case .mapping(let entries) = node.value else { throw Unexpected("\(node)") }
    #expect(entries.map(\.key) == ["a"])
    #expect(entries[0].keySpan == 4..<5)
    #expect(entries[0].value == YAMLNode(value: .integer(1), span: 7..<8))
    #expect(node.span == 4..<8)
  }

  @Test func aSliceIsJudgedAlone() throws {
    let reader = try Self.reader(Self.strict)
    let syntax = read(Array("---\na: b\nc\n---\n".utf8), reader, in: 4..<11)
    #expect(syntax == .failure(YAMLError(kind: .syntax, span: 4..<11)))
    let empty = read(Array("---\n---\n".utf8), reader, in: 4..<4)
    #expect(empty == .success(YAMLNode(value: .null, span: 4..<4)))
    let outside = try reader.read(Array("x\0\na: 1\n".utf8), in: 3..<8)
    #expect(outside.span == 3..<7)
    let inside = read(Array("---\na: \u{0}\n".utf8), reader, in: 4..<8)
    #expect(inside == .failure(YAMLError(kind: .encoding, span: 7..<8)))
  }

  @Test func aByteOrderMarkIsJudgedAtTheSlicesStart() throws {
    let bytes: [UInt8] = Array("x\n".utf8) + [0xEF, 0xBB, 0xBF] + Array("a: 1\n".utf8)
    let skipped = try Self.reader(Self.strict).read(bytes, in: 2..<bytes.count)
    #expect(skipped.span == 5..<9)
    let refused = read(bytes, try Self.reader(Self.lenient), in: 2..<bytes.count)
    #expect(refused == .failure(YAMLError(kind: .encoding, span: 2..<5)))
  }

  @Test func boundsPastTheBytesAreClamped() throws {
    let bytes = Array("a: 1\n".utf8)
    let reader = try Self.reader(Self.strict)
    let whole = try reader.read(bytes)
    let past = try reader.read(bytes, in: 0..<100)
    let beyond = try reader.read(bytes, in: 50..<100)
    #expect(past == whole)
    #expect(beyond == YAMLNode(value: .null, span: 5..<5))
  }

  @Test func keysThatDifferOnlyInNormalizationAreTwoKeys() throws {
    for profile in [Self.lenient, Self.strict] {
      let node = try Self.reader(profile).read(Array("\u{E9}: 1\ne\u{301}: 2\n".utf8))
      guard case .mapping(let entries) = node.value else { throw Unexpected("not a mapping") }
      #expect(entries.map { Array($0.key.unicodeScalars) } == [["\u{E9}"], ["e", "\u{301}"]])
    }
  }

  @Test(
    arguments: [
      ([0xC0, 0x80], 0), ([0xE0, 0x80, 0x80], 0), ([0xED, 0xA0, 0x80], 0),
      ([0xF0, 0x80, 0x80, 0x80], 0), ([0xF4, 0x90, 0x80, 0x80], 0), ([0xF5], 0), ([0x80], 0),
      ([0x61, 0xE2, 0x82], 1), ([0x61, 0xC3], 1), ([0x61, 0x0D], 1), ([0x61, 0x0D, 0x61], 1),
    ] as [([UInt8], Int)])
  func encodingProblems(bytes: [UInt8], offset: Int) {
    #expect(YAMLReader.encodingProblem(bytes, 0..<bytes.count) == offset)
  }

  @Test func wellFormedBytesHaveNoEncodingProblem() {
    let bytes: [UInt8] = [0x61, 0xC3, 0xA9, 0xE2, 0x82, 0xAC, 0xF0, 0x9F, 0x98, 0x80, 0x0D, 0x0A]
    #expect(YAMLReader.encodingProblem(bytes, 0..<bytes.count) == nil)
    #expect(YAMLReader.encodingProblem([0x0D, 0x0A], 0..<1) == 0)
  }

  @Test func escapes() throws {
    let named = try Self.string(#"a: "\N\_\L\P\e\ \a""# + "\n")
    #expect(named == "\u{85}\u{A0}\u{2028}\u{2029}\u{1B} \u{07}")
    let pastUnicode = try Self.failure(#"a: "\U00110000""# + "\n")
    #expect(pastUnicode?.kind == .syntax)
    let short = try Self.failure(#"a: "\x4""# + "\n")
    #expect(short?.kind == .syntax)
    let surrogate = try Self.failure(#"a: "\uDC00""# + "\n")
    #expect(surrogate == YAMLError(kind: .forbiddenFeature, span: 3..<11))
  }

  @Test(arguments: [
    ("a: \"x\\\\\n  y\"\n", "x\\ y"), ("a: \"x\\t\n  y\"\n", "x\t y"),
    ("a: \"x  \n  y\"\n", "x y"), ("a: 'x\n\n  y'\n", "x\ny"),
  ])
  func foldingQuotedScalars(text: String, folded: String) throws {
    let string = try Self.string(text)
    #expect(string == folded)
  }

  @Test func aQuotedKeyStaysOnOneLine() throws {
    let error = try Self.failure("\"a\n b\": 1\n")
    #expect(error?.kind == .syntax)
  }

  @Test(arguments: ["a: \"b\"#c\n", "a: [b]#c\n", "a: |# c\n  x\n", "a: [b,#c\n  d]\n"])
  func aCommentNeedsWhiteSpaceBeforeIt(text: String) throws {
    let error = try Self.failure(text)
    #expect(error?.kind == .syntax)
  }

  @Test func aCommentInsideAFlowCollection() throws {
    guard case .sequence(let items) = try Self.entry("a: [b, # c\n  d]\n") else {
      throw Unexpected("not a sequence")
    }
    #expect(items.map(\.value) == [.string("b"), .string("d")])
  }

  @Test(arguments: [
    ("a: |\n  x\n  \t\n  y\n", "x\n\t\ny\n"), ("a: >\n\n  x\n", "\nx\n"),
    ("a: |+\n\n\n", "\n\n"), ("a: |\n\n\n", ""),
    ("a: |\n  x\n    \n  y\n", "x\n  \ny\n"), ("a: >\n  x\n    \n  y\n", "x\n  \ny\n"),
    ("a: |\n  x\n  \n  y\n", "x\n\ny\n"), ("a: >\n  x\n  \n  y\n", "x\ny\n"),
    ("a: |\n  x\n \t\n", "x\n"), ("a: |-\n  x\n    \n", "x\n  "),
    ("a: |+\n  x\n   \n\n", "x\n \n\n"),
  ])
  func blockScalarEdges(text: String, value: String) throws {
    let string = try Self.string(text)
    #expect(string == value)
  }

  @Test func aTabShortOfTheIndentationEndsTheBlockScalar() throws {
    let error = try Self.failure("a: |\n  x\n \t\n  y\n")
    #expect(error?.kind == .syntax)
  }

  @Test func aLineOfSpacesPastTheIndentationEndsTheBlockScalarSpan() throws {
    guard case .success(let node) = try Self.outcome("a: |\n  x\n    \nb: 1\n"),
      case .mapping(let entries) = node.value
    else { throw Unexpected("not a mapping") }
    #expect(entries[0].value == YAMLNode(value: .string("x\n  \n"), span: 3..<13))
    #expect(entries[1].keySpan == 14..<15)
  }

  @Test func aLeadingBlankLineIndentedPastTheContent() throws {
    let error = try Self.failure("a: |\n    \n  x\n")
    #expect(error?.kind == .syntax)
  }

  @Test(arguments: ["a: {b:\n", "a: {b\n", "a: [b:\n"])
  func aRefusedNullNeverHidesAnUnclosedCollection(text: String) throws {
    let error = try Self.failure(text, Self.strict)
    #expect(error?.kind == .syntax)
  }

  @Test func mergeKeysInFlowPairs() throws {
    let plain = try Self.failure("a: [<<: 1]\n")
    #expect(plain == YAMLError(kind: .forbiddenFeature, span: 4..<6))
    let quoted = try Self.failure("a: ['<<': 1]\n")
    #expect(quoted == YAMLError(kind: .forbiddenFeature, span: 4..<8))
  }

  @Test func limitsAtTheExtremes() throws {
    let none = YAMLReader(profile: try Profiles.named(Self.strict), maxDepth: 0)
    let scalar = try none.read(Array("x\n".utf8))
    #expect(scalar == YAMLNode(value: .string("x"), span: 0..<1))
    let mapping = read(Array("a: 1\n".utf8), none)
    #expect(mapping == .failure(YAMLError(kind: .depthExceeded, span: 0..<1)))
    for text in ["a: -9223372036854775808\n", "a: 99999999999999999999\n"] {
      let error = try Self.failure(text)
      #expect(error?.kind == .numberOutOfRange)
    }
    let deep = String(repeating: "[", count: 10_000) + String(repeating: "]", count: 10_000)
    let error = try Self.failure(deep)
    #expect(error == YAMLError(kind: .depthExceeded, span: 8..<9))
  }
}
