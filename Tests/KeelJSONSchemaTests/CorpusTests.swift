import KeelFixtures
import Testing

@testable import KeelJSONSchema

// The cases of spec/jsonschema/, the corpus a validator and bundler in any language passes, run as
// one parameterised test case each.
@Suite struct CorpusTests {
  static func manifest(_ group: String) throws -> Manifest {
    try SpecFolder.keel().manifest(area: "jsonschema", group: group)
  }

  @Test(arguments: try manifest("validate").cases)
  func validatesEachInstance(_ item: Case) throws {
    let schema = try JSONSchema(JSON(#require(item["schema"])))
    let instance = JSON(try #require(item["input"]?["json"]))
    let expected = try #require(item.expected)
    do {
      try schema.validate(instance)
      #expect(expected["valid"] == .bool(true))
    } catch {
      #expect(expected["valid"] == .bool(false))
      #expect(.string(error.pointer) == expected["pointer"])
    }
  }

  @Test(arguments: try manifest("refusals").cases)
  func refusesEachSchema(_ item: Case) throws {
    let schema = JSON(try #require(item["schema"]))
    let error = try #require(refusal { () throws(JSONSchemaError) in try JSONSchema(schema) })
    let pointer: String? =
      switch error {
      case .unsupportedKeyword(let at), .invalidValue(let at), .invalidPattern(let at),
        .unresolvedReference(let at), .referenceCycle(let at):
        at
      default: nil
      }
    #expect(pointer.map(JSONValue.string) == item.expected?["pointer"])
  }

  @Test(arguments: try manifest("bundle").cases)
  func bundlesEachRoot(_ item: Case) throws {
    let documents = try #require(item["documents"]?.object).mapValues(JSON.init)
    let root = try #require(item["root"]?.string)
    let expected = try #require(item.expected)
    let bundler = JSONSchemaBundler(documents: documents)
    if expected["refused"] == .bool(true) {
      #expect(refusal { () throws(JSONSchemaError) in try bundler.bundle(root) } != nil)
      return
    }
    let bundled = try bundler.bundle(root)
    let schema = JSON(try #require(expected["schema"]))
    #expect(bundled == schema)
  }

  @Test func everyExpectedOutcomeHasOneShape() throws {
    let shapes: [String: [Set<String>]] = [
      "validate": [["valid"], ["valid", "pointer"]],
      "refusals": [["pointer"]],
      "bundle": [["schema"], ["refused"]],
    ]
    for (group, allowed) in shapes {
      try Self.manifest(group).checkCases { item in
        let members = Set(item.expected?.object?.keys.map { $0 } ?? [])
        guard allowed.contains(members) else { throw Unexpected("expected members \(members)") }
      }
    }
  }

  // Every bundled schema holds every definition its references name, so no reference leaves it,
  // and compiles as a schema on its own.
  @Test func bundledSchemasAreSelfContained() throws {
    try Self.manifest("bundle").checkCases { item in
      guard item.expected?["schema"] != nil, let documents = item["documents"]?.object,
        let root = item["root"]?.string
      else { return }
      let bundled = try JSONSchemaBundler(documents: documents.mapValues(JSON.init)).bundle(root)
      let leaving = Self.referencesLeave(bundled)
      guard leaving.isEmpty else { throw Unexpected("references leave the bundle: \(leaving)") }
      _ = try JSONSchema(bundled)
    }
  }

  // The references in `schema` that name nothing inside it.
  static func referencesLeave(_ schema: JSON) -> [String] {
    var leaving: [String] = []
    func walk(_ node: JSON) {
      switch node {
      case .object(let members):
        for (key, value) in members where !["const", "enum", "default", "examples"].contains(key) {
          if key == "$ref", case .string(let reference) = value {
            if !reference.hasPrefix("#") || schema.value(at: reference.dropFirst()) == nil {
              leaving.append(reference)
            }
          } else {
            walk(value)
          }
        }
      case .array(let items): items.forEach(walk)
      default: return
      }
    }
    walk(schema)
    return leaving
  }
}
