import Testing

@testable import KeelFixtures

// The input cases of spec/conventions/fixtures/inputs.json, the corpus a loader in any language
// passes, run as one parameterised test case each.
@Suite struct CorpusTests {
  static func manifest() throws -> Manifest {
    try SpecFolder.keel().manifest(area: "conventions", group: "inputs")
  }

  @Test(arguments: try manifest().cases)
  func buildsEachInput(_ item: Case) throws {
    let expected = try #require(item.expected)
    if expected["refused"] == .bool(true) {
      #expect(throws: FixtureError.self) { try item.inputBytes() }
      return
    }
    let bytes = try item.inputBytes()
    if let text = expected["text"]?.string {
      #expect(bytes == Array(text.utf8))
    } else {
      #expect(bytes.count == expected["length"]?.integer)
      #expect(SHA256.hex(bytes) == expected["sha256"]?.string)
    }
  }

  @Test func everyExpectedOutcomeHasOneShape() throws {
    let shapes: [Set<String>] = [["text"], ["length", "sha256"], ["refused"]]
    try Self.manifest().checkCases { item in
      let members = Set(item.expected?.object?.keys.map { $0 } ?? [])
      guard shapes.contains(members) else { throw Unexpected("expected members \(members)") }
    }
  }
}

/// A test's own failure, with what it found.
struct Unexpected: Error, CustomStringConvertible {
  let description: String
  init(_ description: String) { self.description = description }
}
