import KeelFixtures
import Testing

@testable import KeelYAML

// The cases of spec/yaml/, the corpus a strict YAML reader in any language passes, each read
// under every profile of spec/yaml/profiles/ as one parameterised test case
// (spec/yaml/README.md, The corpus).
@Suite struct CorpusTests {
  static let groups = ["bytes", "structure", "scalars", "multi-line"]

  static func manifest(_ group: String) throws -> Manifest {
    try SpecFolder.keel().manifest(area: "yaml", group: group)
  }

  @Test(arguments: try manifest("bytes").cases)
  func bytes(_ item: Case) throws { try Self.run(item, group: "bytes") }

  @Test(arguments: try manifest("structure").cases)
  func structure(_ item: Case) throws { try Self.run(item, group: "structure") }

  @Test(arguments: try manifest("scalars").cases)
  func scalars(_ item: Case) throws { try Self.run(item, group: "scalars") }

  @Test(arguments: try manifest("multi-line").cases)
  func multiLine(_ item: Case) throws { try Self.run(item, group: "multi-line") }

  /// Reads a case under every profile and checks the outcome its switches choose.
  static func run(_ item: Case, group: String) throws {
    let document = try ExactJSON(parsing: SpecFolder.keel().bytes("yaml/fixtures/\(group).json"))
    guard case .array(let cases) = document["cases"],
      let exact = cases.first(where: { $0["name"].map(isNamed(item.name)) ?? false })?["expected"]
    else { throw Unexpected("no case \(item.name) in \(group)") }
    let bytes = try item.inputBytes()
    for (name, profile, rules) in try Profiles.all() {
      let path = try options(item, rules: rules)
      let outcome = try walk(item.expected, path)
      let reader = YAMLReader(profile: profile, maxDepth: item["maxDepth"]?.integer ?? 8)
      switch read(bytes, reader) {
      case .success(let root):
        guard let value = try walk(exact, path)["value"] else {
          Issue.record("under \(name): read \(root.value), expected \(outcome)")
          continue
        }
        let equal = matches(root, value)
        #expect(equal, "under \(name): read \(root.value)")
        for expected in outcome["nodes"]?.array ?? [] {
          let pointer = expected["pointer"]?.string ?? ""
          guard let found = node(root, at: pointer) else {
            Issue.record("under \(name): no node at \(pointer)")
            continue
          }
          #expect(kind(found.node) == expected["kind"]?.string, "under \(name) at \(pointer)")
          #expect(found.node.span == span(expected["span"]), "under \(name) at \(pointer)")
          if expected["keySpan"] != nil {
            #expect(found.keySpan == span(expected["keySpan"]), "under \(name) at \(pointer)")
          }
        }
      case .failure(let error):
        #expect(
          .string(error.kind.rawValue) == outcome["error"]?["kind"],
          "under \(name): refused as \(error.kind) at \(error.span)")
        #expect(error.span == span(outcome["error"]?["span"]), "under \(name): \(error.kind)")
      }
    }
  }

  static func isNamed(_ name: String) -> (ExactJSON) -> Bool {
    { if case .string(let value) = $0 { same(value, name) } else { false } }
  }

  /// The options a profile sets for the switches a case names in `by`, in order, up to the first
  /// outcome. An option map must list every option of its switch, as the profile schema has them.
  static func options(_ item: Case, rules: [String: String]) throws -> [String] {
    let switches = try SpecFolder.keel().json("yaml/profile.schema.json")["$defs"]
    var path: [String] = []
    var current = item.expected
    for name in item["by"]?.array ?? [] {
      if current?["value"] != nil || current?["error"] != nil { break }
      guard let name = name.string, let option = rules[name], let map = current?.object else {
        throw Unexpected("\(item.name) can't be walked at \(name)")
      }
      try enumMatches(Array(map.keys), switches?[name]?["enum"] ?? .null)
      path.append(option)
      current = map[option]
    }
    return path
  }

  /// The outcome at the end of `path` through `expected`'s option maps.
  static func walk(_ expected: JSONValue?, _ path: [String]) throws -> JSONValue {
    var current = expected
    for option in path { current = current?[option] }
    guard let outcome = current, outcome["value"] != nil || outcome["error"] != nil else {
      throw Unexpected("no outcome at \(path)")
    }
    return outcome
  }

  static func walk(_ expected: ExactJSON, _ path: [String]) throws -> ExactJSON {
    var current: ExactJSON? = expected
    for option in path { current = current?[option] }
    guard let outcome = current else { throw Unexpected("no outcome at \(path)") }
    return outcome
  }

  @Test func errorKindsAreTheCorpusKinds() throws {
    let schema = try SpecFolder.keel().json("yaml/corpus.schema.json")
    try enumMatches(
      YAMLErrorKind.allCases.map(\.rawValue), schema["$defs"]?["kind"]?["enum"] ?? .null)
  }

  @Test func everyProfileSetsEverySwitch() throws {
    let switches = try SpecFolder.keel().json("yaml/profile.schema.json")["$defs"]?["switch"]
    for (_, _, rules) in try Profiles.all() {
      try enumMatches(Array(rules.keys), switches?["enum"] ?? .null)
    }
  }

  // Under every profile, every rule and switch has a case it accepts and a case it refuses.
  @Test func everyRuleIsAcceptedAndRefusedUnderEveryProfile() throws {
    let folder = try SpecFolder.keel()
    let switches = try folder.json("yaml/profile.schema.json")["$defs"]?["switch"]?["enum"]
    let shared = try folder.json("yaml/corpus.schema.json")["$defs"]?["rule"]?["anyOf"]?.array?
      .last?["enum"]
    let rules = ((switches?.array ?? []) + (shared?.array ?? [])).compactMap(\.string)
    #expect(rules.count > 20)
    for (name, _, options) in try Profiles.all() {
      var accepted = Set<String>()
      var refused = Set<String>()
      for group in Self.groups {
        for item in try Self.manifest(group).cases {
          let outcome = try Self.walk(item.expected, Self.options(item, rules: options))
          let named = [item.covers] + (item["by"]?.array ?? []).compactMap(\.string)
          if outcome["value"] != nil {
            accepted.formUnion(named)
          } else {
            refused.formUnion(named)
          }
        }
      }
      #expect(rules.filter { !accepted.contains($0) } == [], "accepted under \(name)")
      #expect(rules.filter { !refused.contains($0) } == [], "refused under \(name)")
    }
  }
}
