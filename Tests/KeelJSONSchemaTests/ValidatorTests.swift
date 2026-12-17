import Testing

@testable import KeelJSONSchema

// What the corpus does not state: the keyword each failure names, which refusal each bad schema
// gets, and how patterns read ECMA-262's `$`.
@Suite struct ValidatorTests {
  @Test(arguments: [
    (##"{"type": "string"}"##, "1", "", "type"),
    (##"{"const": 1}"##, "2", "", "const"),
    (##"{"enum": [1]}"##, "2", "", "enum"),
    (##"{"allOf": [false]}"##, "1", "", "allOf"),
    (##"{"anyOf": [false]}"##, "1", "", "anyOf"),
    (##"{"oneOf": [true, true]}"##, "1", "", "oneOf"),
    (##"{"not": true}"##, "1", "", "not"),
    (##"{"if": true, "then": false}"##, "1", "", "then"),
    (##"{"if": false, "else": false}"##, "1", "", "else"),
    (##"{"required": ["a"]}"##, "{}", "", "required"),
    (##"{"dependentRequired": {"a": ["b"]}}"##, ##"{"a": 1}"##, "", "dependentRequired"),
    (##"{"maxProperties": 0}"##, ##"{"a": 1}"##, "", "maxProperties"),
    (##"{"minProperties": 1}"##, "{}", "", "minProperties"),
    (##"{"propertyNames": false}"##, ##"{"a": 1}"##, "/a", "propertyNames"),
    (##"{"properties": {"a": false}}"##, ##"{"a": 1}"##, "/a", "properties"),
    (##"{"additionalProperties": false}"##, ##"{"a": 1}"##, "/a", "additionalProperties"),
    (##"{"minItems": 1}"##, "[]", "", "minItems"),
    (##"{"maxItems": 0}"##, "[1]", "", "maxItems"),
    (##"{"uniqueItems": true}"##, "[1, 1]", "/1", "uniqueItems"),
    (##"{"items": false}"##, "[1]", "/0", "items"),
    (##"{"contains": false}"##, "[1]", "", "contains"),
    (##"{"minLength": 2}"##, ##""a""##, "", "minLength"),
    (##"{"maxLength": 0}"##, ##""a""##, "", "maxLength"),
    (##"{"pattern": "^b"}"##, ##""a""##, "", "pattern"),
    (##"{"minimum": 2}"##, "1", "", "minimum"),
    (##"{"maximum": 0}"##, "1", "", "maximum"),
    (##"{"exclusiveMinimum": 1}"##, "1", "", "exclusiveMinimum"),
    (##"{"exclusiveMaximum": 1}"##, "1", "", "exclusiveMaximum"),
    (##"{"$defs": {"no": false}, "$ref": "#/$defs/no"}"##, "1", "", "$ref"),
    ("false", "1", "", ""),
  ])
  func namesTheKeywordThatFailed(
    _ schema: String, _ instance: String, _ pointer: String, _ keyword: String
  ) throws {
    let found = try failure(schema, instance)
    #expect(found?.pointer == pointer)
    #expect(found?.keyword == keyword)
  }

  @Test func reportsEachRefusalAsItsOwnKind() throws {
    let cases: [(String, JSONSchemaError)] = [
      (##"{"format": "date"}"##, .unsupportedKeyword(at: "/format")),
      (##"{"maxLength": "1"}"##, .invalidValue(at: "/maxLength")),
      (##"{"items": 1}"##, .invalidValue(at: "/items")),
      (##"{"pattern": "("}"##, .invalidPattern(at: "/pattern")),
      (##"{"$ref": "#/$defs/none"}"##, .unresolvedReference(at: "/$ref")),
      (##"{"$ref": "other.json#/$defs/a"}"##, .unresolvedReference(at: "/$ref")),
      (##"{"$ref": 1}"##, .invalidValue(at: "/$ref")),
      (##"{"$ref": "#/const/a", "const": {"a": {}}}"##, .unresolvedReference(at: "/$ref")),
      (##"{"$ref": "#/$defs", "$defs": {}}"##, .unresolvedReference(at: "/$ref")),
      (##"{"oneOf": [{"$ref": "#"}]}"##, .referenceCycle(at: "/oneOf/0/$ref")),
      (##"{"not": {"$ref": "#"}}"##, .referenceCycle(at: "/not/$ref")),
    ]
    for (schema, expected) in cases {
      let json = try JSON(schema)
      #expect(refusal { () throws(JSONSchemaError) in try JSONSchema(json) } == expected)
    }
  }

  @Test func acceptsReferencesThatDescend() throws {
    for schema in [
      ##"{"items": {"$ref": "#"}}"##, ##"{"properties": {"a": {"$ref": "#"}}}"##,
      ##"{"additionalProperties": {"$ref": "#"}}"##, ##"{"contains": {"$ref": "#"}}"##,
      ##"{"propertyNames": {"$ref": "#/$defs/n"}, "$defs": {"n": {"type": "string"}}}"##,
      ##"{"$defs": {"a": {"$ref": "#/$defs/b"}, "b": {"type": "string"}}, "allOf": [{"$ref": "#/$defs/a"}, {"$ref": "#/$defs/a"}]}"##,
    ] {
      let json = try JSON(schema)
      #expect(refusal { () throws(JSONSchemaError) in try JSONSchema(json) } == nil, "\(schema)")
    }
  }

  @Test(arguments: [
    (##"{"pattern": "a$"}"##, ##""a\n""##, false),
    (##"{"pattern": "a\\$"}"##, ##""a$b""##, true),
    (##"{"pattern": "^[$]$"}"##, ##""$""##, true),
    (##"{"pattern": "^[a$]+$"}"##, ##""a$\n""##, false),
    (##"{"pattern": "^(?=.*x)"}"##, ##""abc""##, false),
    (##"{"pattern": "^(?=.*x)"}"##, ##""axc""##, true),
  ])
  func readsDollarAsTheEndOfTheString(_ schema: String, _ instance: String, _ valid: Bool) throws {
    let found = try failure(schema, instance)
    #expect((found == nil) == valid)
  }

  @Test func comparesNumbersByValue() {
    #expect(Evaluation.same(.integer(1), .number(1)))
    #expect(Evaluation.same(.number(2), .integer(2)))
    #expect(!Evaluation.same(.integer(1), .number(1.5)))
    #expect(!Evaluation.same(.object(["a": .integer(1)]), .object(["b": .integer(1)])))
    #expect(!Evaluation.same(.array([.integer(1)]), .array([.integer(1), .integer(1)])))
  }

  @Test func validatesFromSeveralTasksAtOnce() async throws {
    let schema = try JSONSchema(JSON(##"{"items": {"pattern": "^[a-z]+$"}}"##))
    let instance = try JSON(##"["abc", "def"]"##)
    let results = await withTaskGroup(of: Bool.self) { group in
      for _ in 0..<8 {
        group.addTask {
          do {
            try schema.validate(instance)
            return true
          } catch {
            return false
          }
        }
      }
      return await group.reduce(into: true) { $0 = $0 && $1 }
    }
    #expect(results)
  }
}
