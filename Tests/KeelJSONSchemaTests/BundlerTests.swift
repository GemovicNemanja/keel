import Testing

@testable import KeelJSONSchema

// The refusals the corpus states only as refused, with the kind and place each one names.
@Suite struct BundlerTests {
  static func bundle(_ documents: [String: String], _ root: String) throws -> Result<
    JSON, JSONSchemaError
  > {
    let bundler = JSONSchemaBundler(documents: try documents.mapValues { try JSON($0) })
    return Result { () throws(JSONSchemaError) in try bundler.bundle(root) }
  }

  @Test func namesWhereEachReferenceFails() throws {
    let cases: [([String: String], String, JSONSchemaError)] = [
      (["a.json": "{}"], "b.json", .unresolvedReference(at: "b.json")),
      (["a.json": "{}"], "a.json#/x", .unresolvedReference(at: "a.json#/x")),
      (
        ["a.json": ##"{"properties": {"x": {"$ref": "#/$defs/none"}}}"##], "a.json",
        .unresolvedReference(at: "a.json#/properties/x/$ref")
      ),
      (
        ["a.json": ##"{"items": {"$ref": "#/items"}}"##], "a.json",
        .notADefinition(at: "a.json#/items/$ref")
      ),
      (
        ["d/a.json": ##"{"items": {"$ref": "../../b.json#/$defs/b"}}"##, "b.json": "{}"],
        "d/a.json",
        .unresolvedReference(at: "d/a.json#/items/$ref")
      ),
      (
        ["a.json": ##"{"$defs": {"p": {"$ref": "#/$defs/q"}, "q": {"$ref": "#/$defs/p"}}}"##],
        "a.json#/$defs/p", .unresolvedReference(at: "a.json#/$defs/p")
      ),
      (
        [
          "a.json":
            ##"{"items": {"$ref": "b.json#/$defs/x"}, "$defs": {"x": {"$ref": "b.json#/$defs/x"}}}"##,
          "b.json": ##"{"$defs": {"x": {"$ref": "a.json#/$defs/x"}}}"##,
        ], "a.json", .unresolvedReference(at: "a.json#/items/$ref")
      ),
    ]
    for (documents, root, expected) in cases {
      let result = try Self.bundle(documents, root)
      guard case .failure(let error) = result else {
        Issue.record("\(root) bundled as \(result)")
        continue
      }
      #expect(error == expected)
    }
  }

  @Test func followsAnAliasOnlyToADefinitionOfTheSameName() throws {
    let documents = [
      "a.json": ##"{"items": {"$ref": "#/$defs/x"}, "$defs": {"x": {"$ref": "b.json#/$defs/y"}}}"##,
      "b.json": ##"{"$defs": {"y": {"type": "string"}}}"##,
    ]
    let bundled = try Self.bundle(documents, "a.json").get()
    let expected = try JSON(
      ##"{"items": {"$ref": "#/$defs/x"}, "$defs": {"x": {"$ref": "#/$defs/y"}, "y": {"type": "string"}}}"##
    )
    #expect(bundled == expected)
  }

  @Test func bundlesABooleanRoot() throws {
    let bundled = try Self.bundle(["a.json": ##"{"$defs": {"t": true}}"##], "a.json#/$defs/t").get()
    #expect(bundled == .bool(true))
  }
}
