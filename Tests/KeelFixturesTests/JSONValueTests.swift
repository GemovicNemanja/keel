import Testing

@testable import KeelFixtures

@Suite struct JSONValueTests {
  static func parse(_ json: String) throws -> JSONValue {
    try JSONValue(parsing: Array(json.utf8), path: "test")
  }

  @Test func readsEveryKindOfValue() throws {
    #expect(try Self.parse("null") == .null)
    #expect(try Self.parse("true") == .bool(true))
    #expect(try Self.parse("0") == .integer(0))
    #expect(try Self.parse("-12") == .integer(-12))
    #expect(try Self.parse("1048576") == .integer(1_048_576))
    #expect(try Self.parse("2.5") == .number(2.5))
    #expect(try Self.parse("1e300") == .number(1e300))
    #expect(try Self.parse(#""aé""#) == .string("aé"))
    #expect(try Self.parse("[1, [2]]") == .array([.integer(1), .array([.integer(2)])]))
    #expect(try Self.parse(#"{"a": {}}"#) == .object(["a": .object([:])]))
  }

  @Test func refusesTextThatIsNotJSON() throws {
    #expect(thrown { try Self.parse("{\"a\": }") }?.caseName == "json")
    #expect(thrown { try Self.parse("") }?.caseName == "json")
  }

  @Test func readsMembersOnlyOfTheirKind() throws {
    let value = try Self.parse(#"{"s": "x", "i": 1, "b": false, "a": [], "o": {}}"#)
    #expect(value["s"]?.string == "x")
    #expect(value["i"]?.integer == 1)
    #expect(value["b"]?.bool == false)
    #expect(value["a"]?.array == [])
    #expect(value["o"]?.object == [:])
    #expect(value["s"]?.integer == nil)
    #expect(value["i"]?.string == nil)
    #expect(value["s"]?.bool == nil)
    #expect(value["s"]?.array == nil)
    #expect(value["s"]?.object == nil)
    #expect(value["s"]?["x"] == nil)
  }

  @Test func readsTheValueAtAPointer() throws {
    let document = try Self.parse(#"{"a": {"b": [1, 2]}, "c/d": 3, "e~f": 4, "": 5, "0": 6}"#)
    #expect(try document.value(at: "") == document)
    #expect(try document.value(at: "/a/b/1") == .integer(2))
    #expect(try document.value(at: "/c~1d") == .integer(3))
    #expect(try document.value(at: "/e~0f") == .integer(4))
    #expect(try document.value(at: "/") == .integer(5))
    #expect(try document.value(at: "/0") == .integer(6))
  }

  @Test(arguments: ["a", "/a/c", "/a/b/2", "/a/b/01", "/a/b/-", "/a/b/x", "/~2", "/a~", "/a/b/1/x"])
  func refusesAPointerThatNamesNothing(_ pointer: String) throws {
    let document = try Self.parse(#"{"a": {"b": [1, 2]}}"#)
    #expect(thrown { try document.value(at: pointer) } == .pointer(pointer))
  }

  @Test func replacesTheValueAtAPointer() throws {
    var document = try Self.parse(#"{"a": {"b": [1, 2]}}"#)
    try document.set(.integer(9), at: "/a/b/0")
    let expected = try Self.parse(#"{"a": {"b": [9, 2]}}"#)
    #expect(document == expected)
    try document.set(.string("x"), at: "/a")
    #expect(document == .object(["a": .string("x")]))
    try document.set(.null, at: "")
    #expect(document == .null)
  }

  @Test(arguments: ["/missing", "/a/b/2", "/a/x/0", "a"])
  func refusesToReplaceWhereNothingIs(_ pointer: String) throws {
    let original = try Self.parse(#"{"a": {"b": [1, 2]}}"#)
    var document = original
    #expect(thrown { try document.set(.integer(0), at: pointer) } == .pointer(pointer))
    #expect(document == original)
  }

  @Test func serializesCompactlyWithEscapesOnlyWhereJSONNeedsThem() throws {
    let value = JSONValue.object([
      "b": .array([.null, .bool(false), .integer(-3), .number(0.5)]),
      "a": .string("q\" b\\ /\u{08}\u{0C}\n\r\t\u{01}\u{1F} \u{7F}é"),
      "é": .object([:]), "Z": .array([]),
    ])
    let expected =
      #"{"Z":[],"a":"q\" b\\ /\b\f\n\r\t\u0001\u001f \#u{7F}é","b":[null,false,-3,0.5],"é":{}}"#
    #expect(value.compactText == expected)
    #expect(try JSONValue(parsing: Array(value.compactText.utf8), path: "test") == value)
  }
}
