import Foundation
import Testing

@testable import KeelJSONSchema

@Suite struct JSONTests {
  @Test func readsEveryKindOfValue() throws {
    let value = try JSON(
      ##"{"n": null, "b": true, "i": 2, "f": 2.5, "s": "x", "a": [1], "o": {}}"##)
    let expected = JSON.object([
      "n": .null, "b": .bool(true), "i": .integer(2), "f": .number(2.5), "s": .string("x"),
      "a": .array([.integer(1)]), "o": .object([:]),
    ])
    #expect(value == expected)
    let integral = try JSON("2.0")
    #expect(integral == .integer(2))
    let fragment = try JSON(##""x""##)
    #expect(fragment == .string("x"))
  }

  @Test func refusesWhatIsNotJSON() {
    for text in ["", "{", "[1 2]", "{'a': 1}", "nul"] {
      let error = refusal { () throws(JSONSchemaError) in try JSON(parsing: Array(text.utf8)) }
      guard case .notJSON? = error else {
        Issue.record("\(String(reflecting: text)) gave \(String(describing: error))")
        continue
      }
    }
  }

  // What Foundation's decoder reads beyond strict JSON, as the documentation says.
  @Test func readsWhatTheDecoderAccepts() throws {
    let array = try JSON("[1,]")
    #expect(array == .array([.integer(1)]))
    let object = try JSON(##"{"a": 1,}"##)
    #expect(object == .object(["a": .integer(1)]))
    let repeated = try JSON(##"{"a": 1, "a": 2}"##)
    #expect(repeated == .object(["a": .integer(1)]) || repeated == .object(["a": .integer(2)]))
  }

  @Test func readsNestingUpToItsLimit() throws {
    let deepest = String(repeating: "[", count: 128) + String(repeating: "]", count: 128)
    #expect(throws: Never.self) { try JSON(parsing: Array(deepest.utf8)) }
    let deeper = "[" + deepest + "]"
    #expect(
      refusal { () throws(JSONSchemaError) in try JSON(parsing: Array(deeper.utf8)) }
        == .nestedTooDeep)
    let mixed =
      String(repeating: ##"{"a":"##, count: 129) + "1" + String(repeating: "}", count: 129)
    #expect(
      refusal { () throws(JSONSchemaError) in try JSON(parsing: Array(mixed.utf8)) }
        == .nestedTooDeep)
  }

  @Test func countsNoBracketInsideAString() throws {
    let brackets = String(repeating: "[", count: 200)
    let text = ##"["\"\##(brackets)\\"]"##
    let value = try JSON(text)
    #expect(value == .array([.string("\"" + brackets + "\\")]))
  }

  @Test func encodesTheValueItHolds() throws {
    let value = JSON.object([
      "a": .array([.null, .bool(false), .integer(-3), .number(0.25), .string("t")])
    ])
    let decoded = try JSON(parsing: Array(JSONEncoder().encode(value)))
    #expect(decoded == value)
    #expect(throws: EncodingError.self) { try JSONEncoder().encode(JSON.number(.infinity)) }
  }

  @Test func readsValuesAtPointers() throws {
    let value = try JSON(##"{"a/b": [10, {"m~n": true}], "": 1}"##)
    #expect(value.value(at: "") == value)
    #expect(value.value(at: "/a~1b/0") == .integer(10))
    #expect(value.value(at: "/a~1b/1/m~0n") == .bool(true))
    #expect(value.value(at: "/") == .integer(1))
    for missing in ["a", "/a~1b/2", "/a~1b/01", "/a~1b/-", "/x", "/a~2b", "/a~1b/0/x"] {
      #expect(value.value(at: missing) == nil, "\(missing)")
    }
  }
}
